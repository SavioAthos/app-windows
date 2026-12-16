import SwiftUI

/// Chiede dove estrarre: propone una cartella di default (creata all'avvio) e permette di cambiarla.
struct DestinationSheet: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var task: ArchiveTask
    @State private var parent: URL = FileManager.default.homeDirectoryForCurrentUser
    @State private var folderName = ""
    @State private var password = ""
    @State private var applyToAll = false
    @State private var didLoad = false

    private var finalURL: URL { AppStore.uniqueFolder(in: parent, name: folderName) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: task.set.kind.symbol)
                    .font(.system(size: 28)).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dove vuoi estrarre?").font(.title2.bold())
                    Text(task.displayName).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }

            // Riepilogo dell'archivio e dei dati di recupero trovati
            VStack(alignment: .leading, spacing: 6) {
                infoRow("shippingbox", "Formato", task.set.kind.label)
                if task.set.volumes.count > 1 { infoRow("square.stack.3d.up", "Volumi", "\(task.set.volumes.count)") }
                if !task.set.missingVolumes.isEmpty {
                    infoRow("exclamationmark.triangle.fill", "Mancanti", task.set.missingVolumes.joined(separator: ", "), .orange)
                }
                infoRow("bandage", "File .rev",
                        task.set.revFiles.isEmpty ? "nessuno" : "\(task.set.revFiles.count) – usati automaticamente se serve",
                        task.set.revFiles.isEmpty ? .secondary : .green)
                infoRow("checkmark.shield", "File PAR2",
                        task.set.par2Files.isEmpty ? "nessuno" : "\(task.set.par2Files.count) – usati automaticamente se serve",
                        task.set.par2Files.isEmpty ? .secondary : .green)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 8) {
                Text("Nome della nuova cartella").font(.headline)
                TextField("Nome cartella", text: $folderName).textFieldStyle(.roundedBorder)

                Text("Posizione").font(.headline).padding(.top, 4)
                HStack {
                    Image(systemName: "folder.fill").foregroundStyle(.tint)
                    Text(parent.path).lineLimit(1).truncationMode(.head)
                    Spacer()
                    Button("Cambia…") {
                        AppStore.chooseFolder(startingAt: parent) { parent = $0 }
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

                HStack(spacing: 8) {
                    quick("Accanto all'archivio", task.set.directory)
                    quick("Download", store.downloads)
                    if let desk = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first {
                        quick("Scrivania", desk)
                    }
                    if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                        quick("Documenti", docs)
                    }
                }

                Label("Verrà creata: \(finalURL.path)", systemImage: "folder.badge.plus")
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).truncationMode(.middle)
            }

            DisclosureGroup("Password (solo se l'archivio è protetto)") {
                SecureField("Password", text: $password).textFieldStyle(.roundedBorder).padding(.top, 6)
            }

            if store.pendingDestinationCount > 0 {
                Toggle("Usa questa posizione anche per gli altri \(store.pendingDestinationCount) archivi in attesa (una cartella per ciascuno)",
                       isOn: $applyToAll)
                    .font(.callout)
            }

            HStack {
                Button("Annulla", role: .cancel) { store.cancelDestination(for: task) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button {
                    store.confirmDestination(for: task, parent: parent, folderName: folderName,
                                             password: password, applyToRemaining: applyToAll)
                } label: {
                    Label("Crea cartella ed estrai", systemImage: "arrow.down.circle.fill")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(folderName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 560)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            parent = store.defaultParent(for: task)
            folderName = task.set.baseName
        }
    }

    private func quick(_ title: String, _ url: URL) -> some View {
        Button(title) { parent = url }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(parent.standardizedFileURL == url.standardizedFileURL ? .accentColor : .secondary)
    }

    private func infoRow(_ symbol: String, _ title: String, _ value: String, _ color: Color = .primary) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: symbol).frame(width: 18).foregroundStyle(.secondary)
            Text(title).foregroundStyle(.secondary).frame(width: 80, alignment: .leading)
            Text(value).foregroundStyle(color).lineLimit(2)
            Spacer()
        }
        .font(.callout)
    }
}
