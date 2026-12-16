import Foundation

/// Programmi esterni usati come motori di estrazione/riparazione.
enum Tool: String, CaseIterable, Identifiable {
    case sevenZip, unrar, rar, par2, bsdtar, ditto, gzip, bzip2

    var id: String { rawValue }

    var executableNames: [String] {
        switch self {
        case .sevenZip: return ["7zz", "7z", "7za"]
        case .unrar: return ["unrar"]
        case .rar: return ["rar"]
        case .par2: return ["par2", "par2cmdline"]
        case .bsdtar: return ["bsdtar", "tar"]
        case .ditto: return ["ditto"]
        case .gzip: return ["gzip"]
        case .bzip2: return ["bzip2"]
        }
    }

    var displayName: String {
        switch self {
        case .sevenZip: return "7-Zip (7zz)"
        case .unrar: return "UnRAR"
        case .rar: return "RAR"
        case .par2: return "par2cmdline"
        case .bsdtar: return "bsdtar (libarchive, di sistema)"
        case .ditto: return "ditto (di sistema)"
        case .gzip: return "gzip (di sistema)"
        case .bzip2: return "bzip2 (di sistema)"
        }
    }

    var purpose: String {
        switch self {
        case .sevenZip: return "Motore principale: 7z, ZIP, RAR, ISO, CAB, XZ, ZST, archivi divisi e decine di altri formati."
        case .unrar: return "Estrazione RAR di riferimento (RAR4 e RAR5, multivolume)."
        case .rar: return "Ricostruzione con i volumi .rev (rar rc) e riparazione con il recovery record (rar r)."
        case .par2: return "Verifica e riparazione con i file di parità .par2."
        case .bsdtar: return "Sempre presente su macOS: TAR, TAR.GZ/BZ2/XZ, ZIP e altri."
        case .ditto: return "Sempre presente su macOS: ZIP."
        case .gzip: return "File .gz singoli."
        case .bzip2: return "File .bz2 singoli."
        }
    }

    var installHint: String? {
        switch self {
        case .sevenZip: return "brew install sevenzip"
        case .unrar, .rar: return "brew install --cask rar"
        case .par2: return "brew install par2"
        default: return nil
        }
    }
}

final class ToolLocator {
    static let shared = ToolLocator()
    private var cache: [Tool: URL] = [:]
    private let lock = NSLock()

    private var searchDirectories: [URL] {
        var dirs: [URL] = []
        if let res = Bundle.main.resourceURL { dirs.append(res.appendingPathComponent("bin", isDirectory: true)) }
        dirs.append(Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("bin", isDirectory: true))
        for p in ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin", "/bin"] {
            dirs.append(URL(fileURLWithPath: p, isDirectory: true))
        }
        return dirs
    }

    func refresh() {
        let fm = FileManager.default
        var found: [Tool: URL] = [:]
        for tool in Tool.allCases {
            outer: for dir in searchDirectories {
                for name in tool.executableNames {
                    let candidate = dir.appendingPathComponent(name)
                    if fm.isExecutableFile(atPath: candidate.path) { found[tool] = candidate; break outer }
                }
            }
        }
        lock.lock(); cache = found; lock.unlock()
    }

    func url(for tool: Tool) -> URL? {
        lock.lock(); defer { lock.unlock() }
        return cache[tool]
    }

    func isBundled(_ tool: Tool) -> Bool {
        guard let u = url(for: tool), let res = Bundle.main.resourceURL else { return false }
        return u.path.hasPrefix(res.path)
    }
}
