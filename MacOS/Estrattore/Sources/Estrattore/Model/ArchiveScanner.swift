import Foundation

/// Riconosce gli archivi, raggruppa i volumi e trova automaticamente i file .rev e .par2.
enum ArchiveScanner {
    static let archiveExtensions: Set<String> = [
        "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz", "tbz2", "xz", "txz",
        "zst", "tzst", "lz", "lzma", "tlz", "z", "cab", "iso", "arj", "lzh", "lha",
        "cpio", "rpm", "deb", "wim", "xar", "jar", "apk", "dmg", "cbz", "cbr", "cb7"
    ]

    // MARK: - Espansione di file e cartelle trascinati

    /// Restituisce un URL per ogni archivio (il primo volume), senza doppioni.
    static func collectArchives(from urls: [URL]) -> [URL] {
        var result: [URL] = []
        var seen = Set<String>()
        func addCandidate(_ url: URL, sniff: Bool) {
            guard isCandidate(url, sniff: sniff) else { return }
            let first = firstVolume(for: url)
            let key = first.standardizedFileURL.path.lowercased()
            if seen.insert(key).inserted { result.append(first) }
        }
        let fm = FileManager.default
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue && url.pathExtension.lowercased() != "app" {
                let keys: [URLResourceKey] = [.isRegularFileKey]
                guard let en = fm.enumerator(at: url, includingPropertiesForKeys: keys,
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
                for case let file as URL in en {
                    if en.level > 3 { en.skipDescendants(); continue }
                    if (try? file.resourceValues(forKeys: Set(keys)).isRegularFile) == true {
                        addCandidate(file, sniff: false)
                    }
                }
            } else {
                addCandidate(url, sniff: true)
            }
        }
        return result
    }

    static func isCandidate(_ url: URL, sniff: Bool) -> Bool {
        let name = url.lastPathComponent.lowercased()
        let ext = url.pathExtension.lowercased()
        if ext == "rev" || ext == "par2" || ext == "sfv" || ext == "nfo" { return false }
        if archiveExtensions.contains(ext) { return true }
        if matches(name, #"\.r\d{2,3}$"#) { return true }
        if matches(name, #"\.\d{3}$"#) { return true }
        return sniff ? sniffKind(url) != nil : false
    }

    // MARK: - Tipo di archivio

    static func kind(for url: URL) -> ArchiveKind {
        let n = url.lastPathComponent.lowercased()
        let tarSuffixes = [".tar.gz", ".tgz", ".tar.bz2", ".tbz", ".tbz2", ".tar.xz", ".txz",
                           ".tar.zst", ".tzst", ".tar.lz", ".tar.lzma", ".tlz", ".tar.z"]
        if tarSuffixes.contains(where: { n.hasSuffix($0) }) { return .compressedTar }
        if matches(n, #"\.r\d{2,3}$"#) { return .rar }
        if matches(n, #"\.\d{3}$"#) {
            if matches(n, #"\.rar\.\d{3}$"#) { return .rar }
            return .split
        }
        switch url.pathExtension.lowercased() {
        case "rar", "cbr": return .rar
        case "7z", "cb7": return .sevenZip
        case "zip", "jar", "apk", "cbz": return .zip
        case "tar": return .tar
        case "gz", "z": return .gzip
        case "bz2": return .bzip2
        case "xz": return .xz
        case "zst": return .zstd
        case "lz", "lzma": return .lzip
        case "iso": return .iso
        case "cab": return .cab
        default: return sniffKind(url) ?? .other
        }
    }

    /// Riconosce il formato dai primi byte del file ("magic number").
    static func sniffKind(_ url: URL) -> ArchiveKind? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let data = try? h.read(upToCount: 512), data.count >= 4 else { return nil }
        let b = [UInt8](data)
        func starts(_ sig: [UInt8]) -> Bool { b.count >= sig.count && Array(b[0..<sig.count]) == sig }
        if starts([0x52, 0x61, 0x72, 0x21]) { return .rar }
        if starts([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]) { return .sevenZip }
        if starts([0x50, 0x4B, 0x03, 0x04]) || starts([0x50, 0x4B, 0x05, 0x06]) { return .zip }
        if starts([0x1F, 0x8B]) { return .gzip }
        if starts([0x42, 0x5A, 0x68]) { return .bzip2 }
        if starts([0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00]) { return .xz }
        if starts([0x28, 0xB5, 0x2F, 0xFD]) { return .zstd }
        if starts([0x4D, 0x53, 0x43, 0x46]) { return .cab }
        if b.count >= 262, String(bytes: b[257..<262], encoding: .ascii) == "ustar" { return .tar }
        return nil
    }

    // MARK: - Volumi

    /// Dato un volume qualsiasi, restituisce il primo volume dell'insieme.
    static func firstVolume(for url: URL) -> URL {
        let dir = url.deletingLastPathComponent()
        let name = url.lastPathComponent
        if let m = capture(name, #"^(.*)\.part(\d+)\.rar$"#) {
            let width = m[2].count
            return dir.appendingPathComponent("\(m[1]).part\(pad(1, width)).rar")
        }
        if let m = capture(name, #"^(.*)\.r\d{2,3}$"#), !name.lowercased().hasSuffix(".rar") {
            let rar = dir.appendingPathComponent("\(m[1]).rar")
            if FileManager.default.fileExists(atPath: rar.path) { return rar }
            return rar
        }
        if let m = capture(name, #"^(.*)\.(\d{3})$"#) {
            return dir.appendingPathComponent("\(m[1]).\(pad(1, m[2].count))")
        }
        return url
    }

    /// Analizza l'archivio e i file vicini: volumi, volumi mancanti, .rev e .par2.
    static func resolveSet(for input: URL) -> ArchiveSet {
        let primary = firstVolume(for: input)
        let dir = primary.deletingLastPathComponent()
        let name = primary.lastPathComponent
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey],
                                                 options: [.skipsHiddenFiles])) ?? []
        var arcKind = Self.kind(for: primary.pathExtension.isEmpty ? input : primary)
        var volumes: [URL] = []
        var missing: [String] = []
        var stem = primary.deletingPathExtension().lastPathComponent
        var revPrefix = stem.lowercased() + "."

        if let m = capture(name, #"^(.*)\.part(\d+)\.rar$"#) {
            // RAR nuovo stile: nome.part01.rar, nome.part02.rar … e nome.part01.rev …
            arcKind = .rar
            stem = m[1]
            let width = m[2].count
            let re = "^" + NSRegularExpression.escapedPattern(for: stem) + #"\.part(\d+)\.rar$"#
            var numbered: [(Int, URL)] = []
            for f in files {
                if let c = capture(f.lastPathComponent, re), let n = Int(c[1]) { numbered.append((n, f)) }
            }
            numbered.sort { $0.0 < $1.0 }
            volumes = numbered.map { $0.1 }
            let present = Set(numbered.map { $0.0 })
            let maxN = max(present.max() ?? 1, 1)
            missing = (1...maxN).filter { !present.contains($0) }.map { "\(stem).part\(pad($0, width)).rar" }
            revPrefix = stem.lowercased() + ".part"
        } else if arcKind == .rar, primary.pathExtension.lowercased() == "rar" {
            // RAR vecchio stile: nome.rar, nome.r00, nome.r01 …
            let re = "^" + NSRegularExpression.escapedPattern(for: stem) + #"\.r(\d{2,3})$"#
            var numbered: [(Int, URL)] = []
            for f in files {
                if let c = capture(f.lastPathComponent, re), let n = Int(c[1]) { numbered.append((n, f)) }
            }
            numbered.sort { $0.0 < $1.0 }
            if fm.fileExists(atPath: primary.path) { volumes = [primary] } else { missing.append(name) }
            volumes += numbered.map { $0.1 }
            if let maxN = numbered.map({ $0.0 }).max() {
                let present = Set(numbered.map { $0.0 })
                let width = numbered.first.map { $0.1.pathExtension.count - 1 } ?? 2
                missing += (0...maxN).filter { !present.contains($0) }.map { "\(stem).r\(pad($0, width))" }
            }
        } else if let m = capture(name, #"^(.*)\.(\d{3})$"#) {
            // Archivio diviso: nome.7z.001, nome.zip.001, nome.001 …
            stem = m[1]
            let re = "^" + NSRegularExpression.escapedPattern(for: stem) + #"\.(\d{3})$"#
            var numbered: [(Int, URL)] = []
            for f in files {
                if let c = capture(f.lastPathComponent, re), let n = Int(c[1]) { numbered.append((n, f)) }
            }
            numbered.sort { $0.0 < $1.0 }
            volumes = numbered.map { $0.1 }
            let present = Set(numbered.map { $0.0 })
            let maxN = max(present.max() ?? 1, 1)
            missing = (1...maxN).filter { !present.contains($0) }.map { "\(stem).\(pad($0, 3))" }
            if arcKind == .split, stem.lowercased().hasSuffix(".rar") { arcKind = .rar }
        } else {
            volumes = fm.fileExists(atPath: primary.path) ? [primary] : []
            if volumes.isEmpty { missing = [name] }
        }

        // Volumi sospetti: 0 byte
        let suspect = volumes.filter {
            ((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) == 0
        }

        // File .rev (volumi di recupero RAR) che appartengono a questo archivio
        let revs = files.filter {
            let n = $0.lastPathComponent.lowercased()
            return n.hasSuffix(".rev") && (n.hasPrefix(revPrefix) || n.hasPrefix(stem.lowercased() + "."))
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }

        // File .par2 che appartengono a questo archivio
        let archiveRoot = rootName(stem).lowercased()
        let par2 = files.filter { f in
            let n = f.lastPathComponent.lowercased()
            guard n.hasSuffix(".par2") else { return false }
            var s = String(n.dropLast(5))
            if let r = s.range(of: #"\.vol\d+[+-]\d+$"#, options: .regularExpression) { s.removeSubrange(r) }
            let p2root = rootName(s)
            return !p2root.isEmpty && (archiveRoot.hasPrefix(p2root) || p2root.hasPrefix(archiveRoot))
        }.sorted { $0.lastPathComponent.count < $1.lastPathComponent.count }

        return ArchiveSet(primary: primary, kind: arcKind, volumes: volumes, missingVolumes: missing,
                          suspectVolumes: suspect, revFiles: revs, par2Files: par2,
                          baseName: folderName(for: primary, stem: stem))
    }

    /// Nome "pulito" per la cartella di destinazione.
    static func folderName(for url: URL, stem: String) -> String {
        var n = stem
        for suf in [".tar", ".7z", ".zip", ".rar"] where n.lowercased().hasSuffix(suf) {
            n = String(n.dropLast(suf.count))
        }
        let tarExt = ["tgz", "tbz", "tbz2", "txz", "tzst", "tlz"]
        if tarExt.contains(url.pathExtension.lowercased()) { n = url.deletingPathExtension().lastPathComponent }
        return n.isEmpty ? "Estratto" : n
    }

    private static func rootName(_ s: String) -> String {
        var r = s.lowercased()
        for pattern in [#"\.part\d+$"#, #"\.(rar|7z|zip|tar|\d{3})$"#] {
            if let range = r.range(of: pattern, options: .regularExpression) { r.removeSubrange(range) }
        }
        return r
    }

    // MARK: - Utilità

    static func pad(_ n: Int, _ width: Int) -> String {
        let s = String(n)
        return s.count >= width ? s : String(repeating: "0", count: width - s.count) + s
    }

    static func matches(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Restituisce i gruppi catturati (indice 0 = intera corrispondenza).
    static func capture(_ s: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map {
            let r = m.range(at: $0)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }
}
