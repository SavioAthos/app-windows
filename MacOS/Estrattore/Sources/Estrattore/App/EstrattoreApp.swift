import SwiftUI
import AppKit

@main
struct EstrattoreApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = AppStore.shared
    @StateObject private var monitor = SystemMonitor.shared
    @AppStorage(PrefKey.appearance) private var appearance = AppearanceMode.sistema.rawValue

    private var scheme: ColorScheme? { AppearanceMode(rawValue: appearance)?.colorScheme }

    var body: some Scene {
        WindowGroup("Estrattore") {
            ContentView()
                .environmentObject(store)
                .environmentObject(monitor)
                .preferredColorScheme(scheme)
                .frame(minWidth: 1000, minHeight: 660)
        }
        .windowStyle(.hiddenTitleBar)
        .commands { AppCommands() }

        Window("Informazioni su Estrattore", id: "about") {
            AboutView()
                .environmentObject(monitor)
                .preferredColorScheme(scheme)
                .frame(width: 520, height: 560)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(monitor)
                .preferredColorScheme(scheme)
        }
    }
}

struct AppCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Informazioni su Estrattore") { openWindow(id: "about") }
            Button("Dona con PayPal…") { Branding.openDonation() }
        }
        CommandGroup(replacing: .newItem) {
            Button("Apri archivi…") { AppStore.shared.openFilesPanel() }
                .keyboardShortcut("o", modifiers: [.command])
            Button("Apri cartella…") { AppStore.shared.openFolderPanel() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Divider()
            Button("Rimuovi attività completate") { AppStore.shared.clearFinished() }
                .keyboardShortcut("k", modifiers: [.command])
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        ToolLocator.shared.refresh()
    }

    /// File aperti con "Apri con…" dal Finder o trascinati sull'icona nel Dock.
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in AppStore.shared.add(urls: urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
