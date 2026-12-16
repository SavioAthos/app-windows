import SwiftUI
import AppKit

struct TaskRowView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject var task: ArchiveTask
    @State private var showLog = false
    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(task.status.color.opacity(0.18))
                        .frame(width: 42, height: 42)
                    Image(systemName: task.set.kind.symbol)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(task.status.color)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.displayName).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text(task.subtitle).font(.caption).foregroundStyle(.secondary)
                    Label(task.status.label, systemImage: task.status.symbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(task.status.color)
                        .lineLimit(2)
                }
                Spacer()
                actions
            }

            if task.status.isRunning || task.status == .inCoda {
                VStack(alignment: .leading, spacing: 4) {
                    if let p = task.progress {
                        ProgressView(value: p)
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                    HStack {
                        Text(task.currentItem.isEmpty ? " " : task.currentItem)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        if let p = task.progress { Text("\(Int(p * 100))%").monospacedDigit() }
                        if task.itemsDone > 0 { Text("· \(task.itemsDone) file").monospacedDigit() }
                        if !task.backend.isEmpty { Text("· \(task.backend)") }
                    }
                    .font(.caption2).foregroundStyle(.secondary)
                }
            }

            if !task.set.missingVolumes.isEmpty && !task.status.isFinished {
                badge("Volumi mancanti: \(task.set.missingVolumes.prefix(4).joined(separator: ", "))\(task.set.missingVolumes.count > 4 ? "…" : "")",
                      "exclamationmark.triangle.fill", .orange)
            }
            if let note = task.repairNote { badge(note, "bandage.fill", .pink) }
            if let note = task.verifyNote { badge(note, "cpu.fill", .purple) }

            if task.status == .richiedePassword {
                HStack {
                    SecureField("Password dell'archivio", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { store.retry(task, password: password) }
                    Button("Riprova") { store.retry(task, password: password) }
                        .buttonStyle(GlassButtonStyle(prominent: true))
                        .disabled(password.isEmpty)
                }
            }

            if let dest = task.destination {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill").foregroundStyle(.secondary)
                    Text(dest.path).lineLimit(1).truncationMode(.head)
                    Spacer()
                    if let s = task.startedAt {
                        Text(elapsed(from: s, to: task.finishedAt)).monospacedDigit()
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }

            if !task.logLines.isEmpty {
                DisclosureGroup(isExpanded: $showLog) {
                    ScrollView {
                        Text(task.logLines.suffix(200).joined(separator: "\n"))
                            .font(.system(size: 10, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 140)
                } label: {
                    Text("Dettagli").font(.caption)
                }
            }
        }
        .padding(14)
        .background(.thinMaterial.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.15)))
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 6) {
            if task.status.isRunning || task.status == .inCoda {
                iconButton("stop.fill", "Annulla") { store.cancel(task) }
            }
            if case .errore = task.status { iconButton("arrow.clockwise", "Riprova") { store.retry(task) } }
            if task.status == .annullato { iconButton("arrow.clockwise", "Riprova") { store.retry(task) } }
            if let dest = task.destination, task.status.isFinished, FileManager.default.fileExists(atPath: dest.path) {
                iconButton("magnifyingglass", "Mostra nel Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                }
            }
            if !task.status.isRunning {
                iconButton("xmark", "Rimuovi dalla lista") { store.remove(task) }
            }
        }
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
        }
        .buttonStyle(.plain)
        .background(.ultraThinMaterial, in: Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.2)))
        .help(help)
    }

    private func badge(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func elapsed(from start: Date, to end: Date?) -> String {
        let s = Int((end ?? Date()).timeIntervalSince(start))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
