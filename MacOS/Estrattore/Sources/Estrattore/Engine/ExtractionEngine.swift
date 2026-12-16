import Foundation
import AppKit

/// Gestisce un'attività: analisi → (riparazione) → estrazione → (riparazione + nuovo tentativo) → verifica CRC su GPU.
@MainActor
final class ExtractionEngine {
    enum Outcome {
        case success
        case warnings(String)
        case corrupt(String)
        case needsPassword
        case cancelled
        case failed(String)
    }

    /// Usata al posto di "nessuna password" con 7-Zip: evita che 7zz resti in attesa
    /// della password su stdin. Negli archivi non cifrati viene ignorata.
    private static let noPasswordPlaceholder = "-p\u{1}estrattore-nessuna-password"

    let task: ArchiveTask
    private let runner = ProcessRunner()
    private var cancelled = false
    private let tools = ToolLocator.shared
    var onFinish: (() -> Void)?

    init(task: ArchiveTask) { self.task = task }

    func cancel() {
        cancelled = true
        runner.cancel()
        currentRepairRunner?.cancel()
    }
    private var currentRepairRunner: ProcessRunner?

    // MARK: - Flusso principale

    func start() async {
        defer {
            task.finishedAt = Date()
            onFinish?()
        }
        task.resetForRun()
        task.status = .analisi
        task.set = ArchiveScanner.resolveSet(for: task.set.primary)
        var set = task.set
        task.log("Archivio: \(set.primary.path)")
        task.log("Tipo: \(set.kind.label) · volumi trovati: \(set.volumes.count)")
        if !set.revFiles.isEmpty { task.log("Volumi di recupero .rev selezionati automaticamente: \(set.revFiles.map { $0.lastPathComponent }.joined(separator: ", "))") }
        if !set.par2Files.isEmpty { task.log("File PAR2 selezionati automaticamente: \(set.par2Files.count)") }

        guard let dest = task.destination else { task.status = .errore("Nessuna destinazione"); return }
        do {
            try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        } catch {
            task.status = .errore("Impossibile creare la cartella: \(error.localizedDescription)")
            return
        }

        var archiveURL = set.primary
        var repaired = false

        // 1. Volumi mancanti o vuoti: ripara prima di estrarre.
        if set.looksDamaged {
            task.log("Rilevati volumi mancanti/danneggiati: \((set.missingVolumes + set.suspectVolumes.map { $0.lastPathComponent }).joined(separator: ", "))")
            if Prefs.autoRepair {
                let r = await RecoveryManager(task: task, runnerFactory: makeRepairRunner).repair(set: set, reason: "volumi mancanti")
                repaired = true
                if let u = r.replacementArchive { archiveURL = u }
                set = ArchiveScanner.resolveSet(for: set.primary)
                task.set = set
            }
        }
        if cancelled { task.status = .annullato; return }

        // 2. Test preventivo (opzionale) quando sono disponibili dati di recupero.
        if Prefs.preTest && !repaired && set.hasRecoveryData {
            task.status = .test
            let ok = await testArchive(archiveURL, kind: set.kind)
            if cancelled { task.status = .annullato; return }
            if !ok && Prefs.autoRepair {
                let r = await RecoveryManager(task: task, runnerFactory: makeRepairRunner).repair(set: set, reason: "test di integrità fallito")
                repaired = true
                if let u = r.replacementArchive { archiveURL = u }
            }
        }

        // 3. Estrazione
        var outcome = await extract(archiveURL, kind: set.kind, to: dest)

        // 4. Archivio corrotto: usa automaticamente .rev / PAR2 / recovery record e riprova.
        if case .corrupt(let why) = outcome, Prefs.autoRepair, !cancelled {
            task.log("Corruzione rilevata: \(why)")
            let r = await RecoveryManager(task: task, runnerFactory: makeRepairRunner).repair(set: set, reason: why)
            if r.repaired {
                if let u = r.replacementArchive { archiveURL = u }
                task.log("Nuovo tentativo di estrazione dopo la riparazione…")
                outcome = await extract(archiveURL, kind: set.kind, to: dest)
            }
        }

        switch outcome {
        case .cancelled:
            task.status = .annullato
            return
        case .needsPassword:
            task.status = .richiedePassword
            task.log("L'archivio è protetto da password.")
            return
        case .failed(let msg):
            task.status = .errore(msg)
            return
        case .corrupt(let msg):
            let hint = set.hasRecoveryData ? "dati di recupero insufficienti" : "nessun file .rev/.par2 trovato"
            task.status = .errore("archivio danneggiato (\(hint)). \(msg)")
            return
        case .success, .warnings:
            break
        }

        task.progress = 1

        // 5. Verifica CRC32 dei file estratti sulla GPU (Metal).
        var warning: String?
        if case .warnings(let w) = outcome { warning = w }
        if Prefs.gpuVerify && set.kind.hasPerFileCRC && !cancelled {
            task.status = .verifica
            let bad = await verifyWithGPU(archiveURL, dest: dest)
            if let bad, bad > 0 { warning = "\(bad) file con CRC errato" }
        }

        if let warning { task.status = .completatoConAvvisi(warning) } else { task.status = .completato }
        if Prefs.openWhenDone { NSWorkspace.shared.activateFileViewerSelecting([dest]) }
    }

    private func makeRepairRunner() -> ProcessRunner {
        let r = ProcessRunner()
        currentRepairRunner = r
        return r
    }

    // MARK: - Estrazione

    private enum Backend { case sevenZip(URL), unrar(URL), bsdtar(URL), ditto(URL), stream(URL, String) }

    private func backend(for kind: ArchiveKind) -> Backend? {
        let sz = tools.url(for: .sevenZip).map(Backend.sevenZip)
        let ur = tools.url(for: .unrar).map(Backend.unrar)
        let bt = tools.url(for: .bsdtar).map(Backend.bsdtar)
        switch kind {
        case .rar: return ur ?? sz ?? bt
        case .tar, .compressedTar: return bt ?? sz
        case .zip: return sz ?? tools.url(for: .ditto).map(Backend.ditto) ?? bt
        case .gzip: return sz ?? tools.url(for: .gzip).map { Backend.stream($0, "gz") }
        case .bzip2: return sz ?? tools.url(for: .bzip2).map { Backend.stream($0, "bz2") }
        case .sevenZip, .split, .xz, .zstd, .lzip, .iso, .cab, .other: return sz ?? bt
        }
    }

    private func extract(_ archive: URL, kind: ArchiveKind, to dest: URL) async -> Outcome {
        guard let backend = backend(for: kind) else {
            return .failed("nessun motore disponibile per \(kind.label). Installa 7-Zip: brew install sevenzip")
        }
        task.status = .estrazione
        task.progress = nil
        let pw = task.password

        let exe: URL
        var args: [String]
        var stdoutFile: URL?
        var toolKind: Tool
        switch backend {
        case .sevenZip(let u):
            exe = u; toolKind = .sevenZip
            args = ["x", archive.path, "-o\(dest.path)", "-y", "-aoa", "-bsp1", "-bb1", "-bse1"]
            args.append(pw.map { "-p\($0)" } ?? Self.noPasswordPlaceholder)
        case .unrar(let u):
            exe = u; toolKind = .unrar
            args = ["x", "-y", "-o+", pw.map { "-p\($0)" } ?? "-p-", archive.path, dest.path + "/"]
        case .bsdtar(let u):
            exe = u; toolKind = .bsdtar
            args = ["-xvf", archive.path, "-C", dest.path]
            if let pw { args.insert(contentsOf: ["--passphrase", pw], at: 0) }
        case .ditto(let u):
            exe = u; toolKind = .ditto
            args = ["-x", "-k", archive.path, dest.path]
        case .stream(let u, let ext):
            exe = u; toolKind = ext == "gz" ? .gzip : .bzip2
            args = ["-dc", archive.path]
            var name = archive.deletingPathExtension().lastPathComponent
            if name.isEmpty { name = "estratto" }
            stdoutFile = dest.appendingPathComponent(name)
        }
        task.backend = toolKind.displayName
        task.log("Motore: \(toolKind.displayName)")

        let t = task
        let result = await runner.run(exe, args, in: dest, stdoutTo: stdoutFile) { chunk in
            Task { @MainActor in ExtractionEngine.parse(chunk, into: t) }
        }
        return classify(result, tool: toolKind)
    }

    /// Interpreta l'output dei motori: percentuale e file corrente.
    static func parse(_ chunk: String, into task: ArchiveTask) {
        let pieces = chunk.components(separatedBy: CharacterSet(charactersIn: "\r\n\u{8}"))
        for raw in pieces {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if let m = ArchiveScanner.capture(line, #"(\d{1,3})%"#), let p = Double(m[1]), p <= 100 {
                task.progress = p / 100
            }
            var item: String?
            if line.hasPrefix("- ") { item = String(line.dropFirst(2)) }                     // 7-Zip -bb1
            else if line.hasPrefix("x ") { item = String(line.dropFirst(2)) }                // bsdtar -v
            else if line.hasPrefix("Extracting ") && !line.hasPrefix("Extracting from") {   // unrar
                item = String(line.dropFirst("Extracting ".count))
                    .replacingOccurrences(of: #"\s+(\d{1,3}%|OK)\s*$"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }
            if let item, !item.isEmpty {
                task.currentItem = item
                task.itemsDone += 1
            } else if !(line.range(of: #"^\d{1,3}%"#, options: .regularExpression) != nil) {
                task.log(line)
            }
        }
    }

    private func classify(_ r: ProcessRunner.Result, tool: Tool) -> Outcome {
        if r.cancelled || cancelled { return .cancelled }
        let out = r.output.lowercased()
        let corruptMarkers = ["crc failed", "checksum error", "data error", "unexpected end", "is corrupt",
                              "corrupt", "cannot find volume", "missing volume", "headers error",
                              "unavailable data", "packed data checksum", "damaged", "truncated",
                              "unexpected eof", "bad archive"]
        let passwordMarkers = ["wrong password", "incorrect password", "password is incorrect",
                               "enter password", "can not open encrypted archive", "encrypted file",
                               "passphrase"]
        let isCorrupt = corruptMarkers.contains { out.contains($0) } || (tool == .unrar && r.exitCode == 3)
        let isPassword = passwordMarkers.contains { out.contains($0) } || (tool == .unrar && r.exitCode == 11)

        if r.exitCode == 0 { return .success }
        if isPassword && (task.password == nil || !isCorrupt) { return .needsPassword }
        if isCorrupt { return .corrupt(lastMeaningfulLine(r.output)) }
        if tool == .sevenZip && r.exitCode == 1 { return .warnings(lastMeaningfulLine(r.output)) }
        if tool == .unrar && r.exitCode == 1 { return .warnings(lastMeaningfulLine(r.output)) }
        return .failed("codice \(r.exitCode): \(lastMeaningfulLine(r.output))")
    }

    private func lastMeaningfulLine(_ s: String) -> String {
        let lines = s.components(separatedBy: CharacterSet(charactersIn: "\r\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.range(of: #"^\d{1,3}%"#, options: .regularExpression) == nil }
        let important = lines.last { l in
            let x = l.lowercased()
            return x.contains("error") || x.contains("errore") || x.contains("crc") || x.contains("corrupt") || x.contains("volume")
        }
        return String((important ?? lines.last ?? "errore sconosciuto").prefix(200))
    }

    // MARK: - Test di integrità

    private func testArchive(_ archive: URL, kind: ArchiveKind) async -> Bool {
        let exe: URL
        let args: [String]
        let tool: Tool
        if kind == .rar, let u = tools.url(for: .unrar) {
            exe = u; tool = .unrar; args = ["t", "-p-", archive.path]
        } else if let u = tools.url(for: .sevenZip) {
            exe = u; tool = .sevenZip; args = ["t", archive.path, "-bsp1", Self.noPasswordPlaceholder]
        } else { return true }
        task.log("Test di integrità con \(tool.displayName)…")
        let t = task
        let r = await runner.run(exe, args) { chunk in
            Task { @MainActor in
                if let m = ArchiveScanner.capture(chunk, #"(\d{1,3})%"#), let p = Double(m[1]) { t.progress = p / 100 }
            }
        }
        if case .corrupt = classify(r, tool: tool) { task.log("Test fallito: archivio danneggiato."); return false }
        return true
    }

    // MARK: - Verifica CRC32 su GPU

    /// Restituisce il numero di file con CRC errato (nil se la verifica non è possibile).
    private func verifyWithGPU(_ archive: URL, dest: URL) async -> Int? {
        let entries = await listCRCs(archive)
        guard !entries.isEmpty else {
            task.verifyNote = "Verifica saltata: l'archivio non espone CRC32 (es. RAR5 con BLAKE2)."
            return nil
        }
        let gpu = GPUChecksum.shared
        task.log("Verifica di \(entries.count) file su \(gpu.isAvailable ? "GPU " + gpu.deviceName : "CPU (Metal non disponibile)")…")
        task.progress = 0
        SystemMonitor.shared.appGPUJobs += 1
        defer { SystemMonitor.shared.appGPUJobs -= 1 }

        let t = task
        let total = entries.count
        let started = Date()
        let (bad, bytes) = await Task.detached(priority: .userInitiated) { () -> ([String], Int64) in
            var bad: [String] = []
            var bytes: Int64 = 0
            for (i, e) in entries.enumerated() {
                let file = dest.appendingPathComponent(e.path)
                if let crc = try? gpu.crc32(of: file, progress: { bytes += $0 }) {
                    if crc != e.crc { bad.append(e.path) }
                } else {
                    bad.append(e.path)
                }
                let done = Double(i + 1) / Double(total)
                await MainActor.run { t.progress = done; t.currentItem = e.path }
            }
            return (bad, bytes)
        }.value

        let secs = max(Date().timeIntervalSince(started), 0.001)
        let mbps = Double(bytes) / 1_048_576 / secs
        let engine = gpu.isAvailable ? "GPU (\(gpu.deviceName))" : "CPU"
        if bad.isEmpty {
            task.verifyNote = "CRC32 verificato su \(engine): \(total) file corretti · \(String(format: "%.0f", mbps)) MB/s"
        } else {
            task.verifyNote = "CRC32 su \(engine): \(bad.count) file NON corrispondono"
            bad.prefix(20).forEach { task.log("CRC errato: \($0)") }
        }
        task.log(task.verifyNote ?? "")
        return bad.count
    }

    struct CRCEntry: Sendable { let path: String; let crc: UInt32 }

    /// Legge l'elenco dei file con il CRC32 memorizzato nell'archivio.
    private func listCRCs(_ archive: URL) async -> [CRCEntry] {
        let pwArg7 = task.password.map { "-p\($0)" } ?? Self.noPasswordPlaceholder
        let pwArgRar = task.password.map { "-p\($0)" } ?? "-p-"
        var exe: URL?
        var args: [String] = []
        var rarStyle = false
        if let u = tools.url(for: .sevenZip) {
            exe = u; args = ["l", "-slt", "-ba", pwArg7, archive.path]
        } else if task.set.kind == .rar, let u = tools.url(for: .unrar) {
            exe = u; args = ["lt", pwArgRar, archive.path]; rarStyle = true
        }
        guard let exe else { return [] }
        let r = await ProcessRunner().run(exe, args) { _ in }
        guard r.exitCode == 0 || r.exitCode == 1 else { return [] }

        var entries: [CRCEntry] = []
        var path: String?
        var crc: UInt32?
        var isDir = false
        func flush() {
            if let p = path, let c = crc, !isDir { entries.append(CRCEntry(path: p, crc: c)) }
            path = nil; crc = nil; isDir = false
        }
        for raw in r.output.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if rarStyle {
                if line.hasPrefix("Name: ") { flush(); path = String(line.dropFirst(6)) }
                else if line.hasPrefix("CRC32: ") { crc = UInt32(line.dropFirst(7).trimmingCharacters(in: .whitespaces), radix: 16) }
                else if line.hasPrefix("Type: "), line.lowercased().contains("directory") { isDir = true }
            } else {
                if line.hasPrefix("Path = ") { flush(); path = String(line.dropFirst(7)) }
                else if line.hasPrefix("CRC = ") { crc = UInt32(line.dropFirst(6).trimmingCharacters(in: .whitespaces), radix: 16) }
                else if line == "Folder = +" { isDir = true }
                else if line.hasPrefix("Attributes = "), line.dropFirst(13).hasPrefix("D") { isDir = true }
            }
        }
        flush()
        return entries
    }
}
