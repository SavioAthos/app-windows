import Foundation

/// Esegue un programma esterno leggendo l'output in tempo reale. Annullabile.
final class ProcessRunner {
    struct Result {
        let exitCode: Int32
        let output: String      // ultima parte dell'output (stdout + stderr)
        let cancelled: Bool
    }

    private final class Buffer {
        let lock = NSLock()
        var text = ""
        func append(_ s: String) {
            lock.lock()
            text += s
            if text.count > 60_000 { text = String(text.suffix(30_000)) }
            lock.unlock()
        }
        var value: String { lock.lock(); defer { lock.unlock() }; return text }
    }

    private var process: Process?
    private(set) var wasCancelled = false

    func run(_ executable: URL,
             _ arguments: [String],
             in directory: URL? = nil,
             stdoutTo file: URL? = nil,
             onOutput: @escaping (String) -> Void) async -> Result {
        await withCheckedContinuation { (cont: CheckedContinuation<Result, Never>) in
            let p = Process()
            p.executableURL = executable
            p.arguments = arguments
            if let directory { p.currentDirectoryURL = directory }
            var env = ProcessInfo.processInfo.environment
            env["LC_ALL"] = "en_US.UTF-8"
            env["LANG"] = "en_US.UTF-8"
            p.environment = env
            p.standardInput = FileHandle.nullDevice

            let errPipe = Pipe()
            let buffer = Buffer()
            var outHandle: FileHandle?
            var outPipe: Pipe?
            if let file {
                FileManager.default.createFile(atPath: file.path, contents: nil)
                outHandle = try? FileHandle(forWritingTo: file)
                p.standardOutput = outHandle
                p.standardError = errPipe
            } else {
                let pipe = Pipe()
                outPipe = pipe
                p.standardOutput = pipe
                p.standardError = errPipe
            }

            let reader: (FileHandle) -> Void = { h in
                let data = h.availableData
                guard !data.isEmpty else { return }
                let s = String(decoding: data, as: UTF8.self)
                buffer.append(s)
                onOutput(s)
            }
            outPipe?.fileHandleForReading.readabilityHandler = reader
            errPipe.fileHandleForReading.readabilityHandler = reader

            p.terminationHandler = { [weak self] proc in
                outPipe?.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                if let rest = try? outPipe?.fileHandleForReading.readToEnd(), !rest.isEmpty {
                    let s = String(decoding: rest, as: UTF8.self); buffer.append(s); onOutput(s)
                }
                if let rest = try? errPipe.fileHandleForReading.readToEnd(), !rest.isEmpty {
                    let s = String(decoding: rest, as: UTF8.self); buffer.append(s); onOutput(s)
                }
                try? outHandle?.close()
                cont.resume(returning: Result(exitCode: proc.terminationStatus,
                                              output: buffer.value,
                                              cancelled: self?.wasCancelled ?? false))
            }

            do {
                try p.run()
                self.process = p
            } catch {
                outPipe?.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                cont.resume(returning: Result(exitCode: -1,
                                              output: "Impossibile avviare \(executable.lastPathComponent): \(error.localizedDescription)",
                                              cancelled: false))
            }
        }
    }

    func cancel() {
        wasCancelled = true
        if let p = process, p.isRunning { p.terminate() }
    }
}
