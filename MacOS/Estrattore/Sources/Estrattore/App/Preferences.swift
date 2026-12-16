import SwiftUI

enum PrefKey {
    static let theme = "theme"
    static let appearance = "appearance"
    static let destinationMode = "destinationMode"
    static let fixedFolder = "fixedFolder"
    static let autoRepair = "autoRepair"
    static let preTest = "preTest"
    static let gpuVerify = "gpuVerify"
    static let openWhenDone = "openWhenDone"
    static let maxParallel = "maxParallel"
}

enum DestinationMode: String, CaseIterable, Identifiable {
    case accantoArchivio
    case cartellaFissa
    case download

    var id: String { rawValue }
    var label: String {
        switch self {
        case .accantoArchivio: return "Accanto all'archivio"
        case .cartellaFissa: return "Cartella scelta da me"
        case .download: return "Cartella Download"
        }
    }
}

/// Lettura delle preferenze fuori dalle viste SwiftUI.
enum Prefs {
    private static var d: UserDefaults { .standard }

    static func registerDefaults() {
        d.register(defaults: [
            PrefKey.theme: "aurora",
            PrefKey.appearance: AppearanceMode.sistema.rawValue,
            PrefKey.destinationMode: DestinationMode.accantoArchivio.rawValue,
            PrefKey.autoRepair: true,
            PrefKey.preTest: false,
            PrefKey.gpuVerify: true,
            PrefKey.openWhenDone: true,
            PrefKey.maxParallel: 1
        ])
    }

    static var autoRepair: Bool { d.bool(forKey: PrefKey.autoRepair) }
    static var preTest: Bool { d.bool(forKey: PrefKey.preTest) }
    static var gpuVerify: Bool { d.bool(forKey: PrefKey.gpuVerify) }
    static var openWhenDone: Bool { d.bool(forKey: PrefKey.openWhenDone) }
    static var maxParallel: Int { max(1, min(4, d.integer(forKey: PrefKey.maxParallel))) }
    static var destinationMode: DestinationMode {
        DestinationMode(rawValue: d.string(forKey: PrefKey.destinationMode) ?? "") ?? .accantoArchivio
    }
    static var fixedFolder: URL? {
        guard let p = d.string(forKey: PrefKey.fixedFolder), !p.isEmpty else { return nil }
        return URL(fileURLWithPath: p, isDirectory: true)
    }
}
