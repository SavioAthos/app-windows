import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label("Generale", systemImage: "gearshape") }
            AppearanceSettings()
                .tabItem { Label("Temi", systemImage: "paintpalette") }
            EngineSettings()
                .tabItem { Label("Motori", systemImage: "wrench.and.screwdriver") }
            AboutView()
                .tabItem { Label("Informazioni", systemImage: "info.circle") }
        }
        .frame(width: 620, height: 520)
    }
}

struct GeneralSettings: View {
    @AppStorage(PrefKey.destinationMode) private var destinationMode = DestinationMode.accantoArchivio.rawValue
    @AppStorage(PrefKey.fixedFolder) private var fixedFolder = ""
    @AppStorage(PrefKey.autoRepair) private var autoRepair = true
    @AppStorage(PrefKey.preTest) private var preTest = false
    @AppStorage(PrefKey.gpuVerify) private var gpuVerify = true
    @AppStorage(PrefKey.openWhenDone) private var openWhenDone = true
    @AppStorage(PrefKey.maxParallel) private var maxParallel = 1

    var body: some View {
        Form {
            Section("Destinazione") {
                Picker("Cartella proposta", selection: $destinationMode) {
                    ForEach(DestinationMode.allCases) { Text($0.label).tag($0.rawValue) }
                }
                if destinationMode == DestinationMode.cartellaFissa.rawValue {
                    HStack {
                        Text(fixedFolder.isEmpty ? "Nessuna cartella scelta" : fixedFolder)
                            .lineLimit(1).truncationMode(.head).foregroundStyle(.secondary)
                        Spacer()
                        Button("Scegli…") {
                            AppStore.chooseFolder(startingAt: fixedFolder.isEmpty ? nil : URL(fileURLWithPath: fixedFolder)) {
                                fixedFolder = $0.path
                            }
                        }
                    }
                }
                Text("Per ogni attività viene creata una nuova cartella col nome dell'archivio e ti viene sempre chiesto dove estrarre.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Mostra la cartella nel Finder al termine", isOn: $openWhenDone)
            }
            Section("Riparazione") {
                Toggle("Ripara automaticamente con .rev, PAR2 e recovery record", isOn: $autoRepair)
                Toggle("Test di integrità prima di estrarre (se ci sono file .rev/.par2)", isOn: $preTest)
            }
            Section("GPU") {
                Toggle("Verifica CRC32 dei file estratti sulla GPU (Metal)", isOn: $gpuVerify)
                Text("Gli algoritmi di decompressione (LZMA, RAR, Deflate) sono sequenziali e restano sulla CPU. La GPU verifica in parallelo l'integrità dei file estratti.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Prestazioni") {
                Stepper("Estrazioni in parallelo: \(maxParallel)", value: $maxParallel, in: 1...4)
            }
        }
        .formStyle(.grouped)
    }
}

struct AppearanceSettings: View {
    @AppStorage(PrefKey.theme) private var themeID = "aurora"
    @AppStorage(PrefKey.appearance) private var appearance = AppearanceMode.sistema.rawValue

    var body: some View {
        Form {
            Section("Aspetto") {
                Picker("Modalità", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
            }
            Section("Tema") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 12)], spacing: 12) {
                    ForEach(AppTheme.all) { theme in
                        Button { themeID = theme.id } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    if theme.isPureGlass {
                                        RoundedRectangle(cornerRadius: 12).fill(.ultraThinMaterial)
                                    } else {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    }
                                    RoundedRectangle(cornerRadius: 8).fill(.ultraThinMaterial).padding(14)
                                    if themeID == theme.id {
                                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.white, theme.accent)
                                    }
                                }
                                .frame(height: 72)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(themeID == theme.id ? theme.accent : .clear, lineWidth: 2.5))
                                Text(theme.name).font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .formStyle(.grouped)
    }
}

struct EngineSettings: View {
    @State private var refreshID = UUID()

    var body: some View {
        Form {
            Section {
                ForEach(Tool.allCases) { tool in
                    let url = ToolLocator.shared.url(for: tool)
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: url == nil ? "xmark.circle" : "checkmark.circle.fill")
                            .foregroundStyle(url == nil ? Color.secondary : Color.green)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(tool.displayName).bold()
                                if ToolLocator.shared.isBundled(tool) {
                                    Text("incluso").font(.caption2.bold())
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .background(.green.opacity(0.2), in: Capsule())
                                }
                            }
                            Text(tool.purpose).font(.caption).foregroundStyle(.secondary)
                            if let url {
                                Text(url.path).font(.caption2.monospaced()).foregroundStyle(.tertiary)
                            } else if let hint = tool.installHint {
                                Text("Non trovato. Installa con: \(hint)").font(.caption2.monospaced()).foregroundStyle(.orange)
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Motori di estrazione e riparazione")
                    Spacer()
                    Button("Aggiorna") { ToolLocator.shared.refresh(); refreshID = UUID() }
                }
            }
        }
        .formStyle(.grouped)
        .id(refreshID)
    }
}
