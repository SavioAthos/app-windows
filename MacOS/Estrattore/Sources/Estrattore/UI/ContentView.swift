import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var store: AppStore
    @AppStorage(PrefKey.theme) private var themeID = "aurora"
    @State private var isTargeted = false

    private var theme: AppTheme { AppTheme.byID(themeID) }

    var body: some View {
        ZStack {
            ThemeBackground(theme: theme)

            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 16) {
                    HeaderBar()
                    DropZoneView(isTargeted: isTargeted, compact: !store.tasks.isEmpty)
                    if !store.tasks.isEmpty { TaskListView() }
                    Spacer(minLength: 0)
                    FooterBar()
                }
                .frame(maxWidth: .infinity)

                MonitorPanel()
                    .frame(width: 300)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
            .padding(.top, 34)
        }
        .tint(theme.accent)
        .dropDestination(for: URL.self) { urls, _ in
            store.add(urls: urls)
            return !urls.isEmpty
        } isTargeted: { isTargeted = $0 }
        .sheet(item: $store.destinationRequest) { task in
            DestinationSheet(task: task)
                .environmentObject(store)
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.tasks.count)
    }
}

struct HeaderBar: View {
    @EnvironmentObject private var store: AppStore
    @AppStorage(PrefKey.theme) private var themeID = "aurora"

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(AppTheme.byID(themeID).accent.gradient)
                    .frame(width: 38, height: 38)
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Estrattore").font(.system(size: 20, weight: .bold, design: .rounded))
                Text("ZIP · RAR · 7Z · TAR · GZ · XZ · ISO e altri — riparazione automatica .rev / PAR2")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { store.openFilesPanel() } label: {
                Label("Scegli file", systemImage: "doc.badge.plus")
            }
            .buttonStyle(GlassButtonStyle(prominent: true))
            .help("Scegli uno o più archivi (⌘O)")

            Button { store.openFolderPanel() } label: {
                Label("Scegli cartella", systemImage: "folder.badge.plus")
            }
            .buttonStyle(GlassButtonStyle())
            .help("Cerca tutti gli archivi in una cartella (⇧⌘O)")

            SettingsButton()
        }
        .padding(14)
        .glassPanel(cornerRadius: 22)
    }
}

struct SettingsButton: View {
    var body: some View {
        if #available(macOS 14.0, *) {
            SettingsLink { Image(systemName: "gearshape.fill") }
                .buttonStyle(GlassButtonStyle())
                .help("Impostazioni e informazioni (⌘,)")
        } else {
            Button {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            } label: { Image(systemName: "gearshape.fill") }
                .buttonStyle(GlassButtonStyle())
                .help("Impostazioni e informazioni (⌘,)")
        }
    }
}

struct DropZoneView: View {
    @EnvironmentObject private var store: AppStore
    let isTargeted: Bool
    let compact: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Group {
            if compact {
                HStack(spacing: 14) {
                    Image(systemName: isTargeted ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                        .font(.system(size: 26, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isTargeted ? "Rilascia per aggiungere" : "Trascina qui altri archivi o cartelle")
                            .font(.headline)
                        Text("I volumi multipli, i file .rev e .par2 vengono riconosciuti da soli")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(18)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: isTargeted ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                        .font(.system(size: 64, weight: .light))
                        .symbolRenderingMode(.hierarchical)
                        .scaleEffect(isTargeted ? 1.12 : 1)
                    Text(isTargeted ? "Rilascia per estrarre" : "Trascina qui archivi o cartelle")
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                    Text("Oppure usa i pulsanti per scegliere un file o una cartella.\nTi chiederò dove estrarre e creerò una cartella dedicata.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button { store.openFilesPanel() } label: { Label("Scegli file…", systemImage: "doc") }
                            .buttonStyle(GlassButtonStyle(prominent: true))
                        Button { store.openFolderPanel() } label: { Label("Scegli cartella…", systemImage: "folder") }
                            .buttonStyle(GlassButtonStyle())
                    }
                    .padding(.top, 4)
                    FormatStrip().padding(.top, 10)
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .glassPanel(cornerRadius: 24, tint: isTargeted ? .accentColor : nil)
        .overlay(
            shape.strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.white.opacity(0.25))
                .padding(6)
        )
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isTargeted)
    }
}

struct FormatStrip: View {
    private let formats = ["ZIP", "RAR", "7Z", "TAR", "GZ", "BZ2", "XZ", "ZST", "ISO", "CAB", "001", "REV", "PAR2"]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(formats, id: \.self) { f in
                Text(f)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(.thinMaterial, in: Capsule())
            }
        }
    }
}

struct TaskListView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Attività").font(.headline)
                Text("\(store.tasks.count)").font(.caption.bold())
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(.thinMaterial, in: Capsule())
                Spacer()
                if store.tasks.contains(where: { $0.status.isFinished }) {
                    Button("Rimuovi completate") { store.clearFinished() }
                        .buttonStyle(GlassButtonStyle())
                }
            }
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(store.tasks) { task in
                        TaskRowView(task: task)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(16)
        .glassPanel(cornerRadius: 24)
        .frame(maxHeight: .infinity)
    }
}
