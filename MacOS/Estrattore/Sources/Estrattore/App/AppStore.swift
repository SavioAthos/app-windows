import SwiftUI
import AppKit

/// Stato dell'app: coda delle attività, richiesta della destinazione, esecuzione.
@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published var tasks: [ArchiveTask] = []
    @Published var destinationRequest: ArchiveTask?
    private var awaitingDestination: [ArchiveTask] = []
    private var engines: [UUID: ExtractionEngine] = [:]

    private init() {
        Prefs.registerDefaults()
        ToolLocator.shared.refresh()
    }

    var pendingDestinationCount: Int { awaitingDestination.count }
    var runningCount: Int { tasks.filter { $0.status.isRunning }.count }

    // MARK: Aggiunta

    func add(urls: [URL]) {
        let archives = ArchiveScanner.collectArchives(from: urls)
        guard !archives.isEmpty else { NSSound.beep(); return }
        for url in archives {
            // Evita doppioni già in lista e non terminati
            if tasks.contains(where: { $0.set.primary == url && !$0.status.isFinished }) { continue }
            let task = ArchiveTask(set: ArchiveScanner.resolveSet(for: url))
            tasks.insert(task, at: 0)
            awaitingDestination.append(task)
        }
        presentNextDestination()
    }

    private func presentNextDestination() {
        guard destinationRequest == nil, !awaitingDestination.isEmpty else { return }
        destinationRequest = awaitingDestination.removeFirst()
    }

    /// Cartella proposta di default per un archivio.
    func defaultParent(for task: ArchiveTask) -> URL {
        switch Prefs.destinationMode {
        case .accantoArchivio:
            let dir = task.set.directory
            return FileManager.default.isWritableFile(atPath: dir.path) ? dir : downloads
        case .cartellaFissa:
            return Prefs.fixedFolder ?? downloads
        case .download:
            return downloads
        }
    }

    var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    static func uniqueFolder(in parent: URL, name: String) -> URL {
        let clean = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let base = clean.isEmpty ? "Estratto" : clean
        var candidate = parent.appendingPathComponent(base, isDirectory: true)
        var i = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = parent.appendingPathComponent("\(base) \(i)", isDirectory: true)
            i += 1
        }
        return candidate
    }

    // MARK: Conferma della destinazione

    func confirmDestination(for task: ArchiveTask, parent: URL, folderName: String,
                            password: String?, applyToRemaining: Bool) {
        task.destination = Self.uniqueFolder(in: parent, name: folderName)
        task.password = (password?.isEmpty ?? true) ? nil : password
        task.status = .inCoda
        if applyToRemaining {
            for other in awaitingDestination {
                other.destination = Self.uniqueFolder(in: parent, name: other.set.baseName)
                other.status = .inCoda
            }
            awaitingDestination.removeAll()
        }
        destinationRequest = nil
        scheduleNext()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.presentNextDestination() }
    }

    func cancelDestination(for task: ArchiveTask) {
        tasks.removeAll { $0.id == task.id }
        destinationRequest = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.presentNextDestination() }
    }

    // MARK: Esecuzione

    func scheduleNext() {
        let limit = Prefs.maxParallel
        while engines.count < limit,
              let next = tasks.last(where: { $0.status == .inCoda }) {
            start(next)
        }
    }

    private func start(_ task: ArchiveTask) {
        let engine = ExtractionEngine(task: task)
        engines[task.id] = engine
        task.status = .analisi
        engine.onFinish = { [weak self, weak task] in
            guard let self, let task else { return }
            self.engines[task.id] = nil
            self.objectWillChange.send()
            self.scheduleNext()
        }
        Task { await engine.start() }
    }

    func cancel(_ task: ArchiveTask) {
        if let e = engines[task.id] { e.cancel() } else if task.status == .inCoda { task.status = .annullato }
    }

    func retry(_ task: ArchiveTask, password: String? = nil) {
        if let password, !password.isEmpty { task.password = password }
        task.status = .inCoda
        scheduleNext()
    }

    func remove(_ task: ArchiveTask) {
        cancel(task)
        tasks.removeAll { $0.id == task.id }
    }

    func clearFinished() {
        tasks.removeAll { $0.status.isFinished }
    }

    // MARK: Pannelli di apertura

    func openFilesPanel() {
        let panel = NSOpenPanel()
        panel.title = "Scegli uno o più archivi"
        panel.prompt = "Estrai"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.begin { [weak self] resp in
            guard resp == .OK else { return }
            let urls = panel.urls
            Task { @MainActor in self?.add(urls: urls) }
        }
    }

    func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.title = "Scegli una cartella: verranno cercati tutti gli archivi al suo interno"
        panel.prompt = "Cerca archivi"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.begin { [weak self] resp in
            guard resp == .OK else { return }
            let urls = panel.urls
            Task { @MainActor in self?.add(urls: urls) }
        }
    }

    static func chooseFolder(startingAt url: URL?, completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.title = "Scegli dove estrarre"
        panel.prompt = "Scegli"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = url
        panel.begin { resp in
            if resp == .OK, let u = panel.url { completion(u) }
        }
    }
}
