import Foundation

/// Riparazione automatica di archivi danneggiati o incompleti.
///
/// Ordine dei tentativi:
///  1. PAR2  – `par2 r` ripara/ricrea i file danneggiati usando i blocchi di parità .par2.
///  2. .rev  – `rar rc` ricostruisce i volumi RAR mancanti o corrotti con i volumi di recupero .rev.
///  3. Recovery record – `rar r` ripara un archivio RAR che contiene un recovery record interno.
@MainActor
struct RecoveryManager {
    struct Result {
        var repaired = false
        var replacementArchive: URL?
    }

    let task: ArchiveTask
    let runnerFactory: @MainActor () -> ProcessRunner
    private let tools = ToolLocator.shared

    init(task: ArchiveTask, runnerFactory: @escaping @MainActor () -> ProcessRunner) {
        self.task = task
        self.runnerFactory = runnerFactory
    }

    func repair(set: ArchiveSet, reason: String) async -> Result {
        let previous = task.status
        task.status = .riparazione
        task.progress = nil
        defer { if task.status == .riparazione { task.status = previous } }
        task.log("Avvio riparazione automatica (\(reason))…")
        var notes: [String] = []
        var result = Result()

        // 1. PAR2
        if let main = set.par2Files.first {
            if let par2 = tools.url(for: .par2) {
                task.log("PAR2: riparazione con \(set.par2Files.count) file di parità…")
                let r = await run(par2, ["r", "-q", main.path], in: set.directory)
                if r.exitCode == 0 {
                    notes.append("riparato con PAR2")
                    result.repaired = true
                } else {
                    notes.append("PAR2 non sufficiente")
                }
            } else {
                notes.append("file .par2 trovati ma par2 non installato (brew install par2)")
            }
        }

        // 2. Volumi di recupero .rev
        if !result.repaired, set.kind == .rar, !set.revFiles.isEmpty {
            if let rar = tools.url(for: .rar) {
                task.log("RAR: ricostruzione dei volumi con \(set.revFiles.count) file .rev: \(set.revFiles.map { $0.lastPathComponent }.joined(separator: ", "))")
                let firstExisting = set.volumes.first ?? set.primary
                let r = await run(rar, ["rc", "-y", firstExisting.path], in: set.directory)
                if r.exitCode == 0 {
                    notes.append("volumi ricostruiti con \(set.revFiles.count) file .rev")
                    result.repaired = true
                } else {
                    notes.append("i file .rev non bastano a ricostruire i volumi")
                }
            } else {
                notes.append("file .rev trovati ma serve il programma RAR (brew install --cask rar)")
            }
        }

        // 3. Recovery record interno (solo archivi a volume singolo)
        if !result.repaired, set.kind == .rar, set.volumes.count <= 1,
           let rar = tools.url(for: .rar), FileManager.default.fileExists(atPath: set.primary.path) {
            task.log("RAR: tentativo con il recovery record interno…")
            let before = Date()
            let r = await run(rar, ["r", "-y", set.primary.path], in: set.directory)
            if r.exitCode == 0 || r.exitCode == 1,
               let fixed = newestRepairedCopy(of: set.primary, after: before) {
                notes.append("riparato con il recovery record → \(fixed.lastPathComponent)")
                result.repaired = true
                result.replacementArchive = fixed
            } else {
                notes.append("nessun recovery record utilizzabile")
            }
        }

        if notes.isEmpty { notes.append("nessun dato di recupero disponibile (.rev, .par2 o recovery record)") }
        task.repairNote = (result.repaired ? "Riparazione riuscita: " : "Riparazione non riuscita: ") + notes.joined(separator: "; ")
        task.log(task.repairNote ?? "")
        return result
    }

    private func run(_ exe: URL, _ args: [String], in dir: URL) async -> ProcessRunner.Result {
        let t = task
        let runner = runnerFactory()
        return await runner.run(exe, args, in: dir) { chunk in
            Task { @MainActor in
                if let m = ArchiveScanner.capture(chunk, #"(\d{1,3})%"#), let p = Double(m[1]), p <= 100 {
                    t.progress = p / 100
                }
                for line in chunk.components(separatedBy: CharacterSet(charactersIn: "\r\n\u{8}"))
                where line.range(of: #"^\s*\d{1,3}%\s*$"#, options: .regularExpression) == nil {
                    t.log(line)
                }
            }
        }
    }

    /// `rar r` salva l'archivio riparato come "fixed.<nome>" (RAR4) o "rebuilt.<nome>" (RAR5).
    private func newestRepairedCopy(of archive: URL, after date: Date) -> URL? {
        let dir = archive.deletingLastPathComponent()
        let name = archive.lastPathComponent.lowercased()
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter {
            let n = $0.lastPathComponent.lowercased()
            let mod = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return (n == "fixed." + name || n == "rebuilt." + name) && mod >= date.addingTimeInterval(-2)
        }.first
    }
}
