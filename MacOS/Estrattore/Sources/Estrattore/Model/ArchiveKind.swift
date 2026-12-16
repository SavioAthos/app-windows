import Foundation

enum ArchiveKind: String {
    case rar, sevenZip, zip, tar, compressedTar, gzip, bzip2, xz, zstd, lzip, iso, cab, split, other

    var label: String {
        switch self {
        case .rar: return "RAR"
        case .sevenZip: return "7-Zip"
        case .zip: return "ZIP"
        case .tar: return "TAR"
        case .compressedTar: return "TAR compresso"
        case .gzip: return "GZip"
        case .bzip2: return "BZip2"
        case .xz: return "XZ"
        case .zstd: return "Zstandard"
        case .lzip: return "LZip/LZMA"
        case .iso: return "Immagine ISO"
        case .cab: return "CAB"
        case .split: return "Archivio diviso"
        case .other: return "Archivio"
        }
    }

    var symbol: String {
        switch self {
        case .rar: return "shippingbox.fill"
        case .sevenZip: return "archivebox.fill"
        case .zip: return "doc.zipper"
        case .tar, .compressedTar: return "tray.full.fill"
        case .iso: return "opticaldisc.fill"
        case .split: return "square.stack.3d.up.fill"
        default: return "doc.fill"
        }
    }

    /// Formati per cui l'archivio contiene un CRC32 per file, verificabile dopo l'estrazione.
    var hasPerFileCRC: Bool {
        switch self {
        case .rar, .sevenZip, .zip, .split, .cab: return true
        default: return false
        }
    }
}

/// Un archivio completo: primo volume + volumi, file di recupero (.rev) e di parità (.par2).
struct ArchiveSet {
    var primary: URL
    var kind: ArchiveKind
    var volumes: [URL]
    var missingVolumes: [String]
    var suspectVolumes: [URL]      // volumi di 0 byte o illeggibili
    var revFiles: [URL]
    var par2Files: [URL]
    var baseName: String

    var directory: URL { primary.deletingLastPathComponent() }
    var hasRecoveryData: Bool { !revFiles.isEmpty || !par2Files.isEmpty }
    var looksDamaged: Bool { !missingVolumes.isEmpty || !suspectVolumes.isEmpty }
}
