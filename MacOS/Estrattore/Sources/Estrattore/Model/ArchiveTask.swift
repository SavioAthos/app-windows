import Foundation
import SwiftUI

@MainActor
final class ArchiveTask: ObservableObject, Identifiable {
    enum Status: Equatable {
        case inAttesaDestinazione
        case inCoda
        case analisi
        case test
        case riparazione
        case estrazione
        case verifica
        case completato
        case completatoConAvvisi(String)
        case richiedePassword
        case errore(String)
        case annullato

        var label: String {
            switch self {
            case .inAttesaDestinazione: return "In attesa della destinazione"
            case .inCoda: return "In coda"
            case .analisi: return "Analisi dell'archivio"
            case .test: return "Test di integrità"
            case .riparazione: return "Riparazione con dati di recupero"
            case .estrazione: return "Estrazione in corso"
            case .verifica: return "Verifica CRC32 sulla GPU"
            case .completato: return "Completato"
            case .completatoConAvvisi(let s): return "Completato con avvisi: \(s)"
            case .richiedePassword: return "Password richiesta"
            case .errore(let s): return "Errore: \(s)"
            case .annullato: return "Annullato"
            }
        }

        var symbol: String {
            switch self {
            case .inAttesaDestinazione: return "folder.badge.questionmark"
            case .inCoda: return "clock"
            case .analisi: return "magnifyingglass"
            case .test: return "checklist"
            case .riparazione: return "bandage.fill"
            case .estrazione: return "arrow.down.doc.fill"
            case .verifica: return "cpu"
            case .completato: return "checkmark.circle.fill"
            case .completatoConAvvisi: return "exclamationmark.triangle.fill"
            case .richiedePassword: return "key.fill"
            case .errore: return "xmark.octagon.fill"
            case .annullato: return "stop.circle"
            }
        }

        var color: Color {
            switch self {
            case .completato: return .green
            case .completatoConAvvisi, .richiedePassword: return .orange
            case .errore: return .red
            case .annullato: return .secondary
            case .riparazione: return .pink
            case .verifica: return .purple
            default: return .accentColor
            }
        }

        var isRunning: Bool {
            switch self {
            case .analisi, .test, .riparazione, .estrazione, .verifica: return true
            default: return false
            }
        }

        var isFinished: Bool {
            switch self {
            case .completato, .completatoConAvvisi, .errore, .annullato: return true
            default: return false
            }
        }
    }

    nonisolated let id = UUID()
    @Published var set: ArchiveSet
    @Published var status: Status = .inAttesaDestinazione
    @Published var progress: Double?          // 0…1, nil = indeterminato
    @Published var currentItem = ""
    @Published var itemsDone = 0
    @Published var backend = ""
    @Published var repairNote: String?
    @Published var verifyNote: String?
    @Published var logLines: [String] = []
    @Published var destination: URL?
    @Published var startedAt: Date?
    @Published var finishedAt: Date?
    var password: String?

    init(set: ArchiveSet) { self.set = set }

    var displayName: String { self.set.primary.lastPathComponent }

    var subtitle: String {
        var parts = [set.kind.label]
        if set.volumes.count > 1 { parts.append("\(set.volumes.count) volumi") }
        if !set.revFiles.isEmpty { parts.append("\(set.revFiles.count) file .rev") }
        if !set.par2Files.isEmpty { parts.append("\(set.par2Files.count) file PAR2") }
        return parts.joined(separator: " · ")
    }

    func log(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        logLines.append(trimmed)
        if logLines.count > 500 { logLines.removeFirst(logLines.count - 500) }
    }

    func resetForRun() {
        progress = nil
        currentItem = ""
        itemsDone = 0
        repairNote = nil
        verifyNote = nil
        finishedAt = nil
        startedAt = Date()
    }
}
