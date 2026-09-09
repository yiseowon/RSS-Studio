import Foundation
import Darwin

/// Bridges cancellation to the worker that owns a blocking native/CLI operation.
func cancellableWorker<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
    let worker = Task.detached(priority: .utility) {
        try Task.checkCancellation()
        return try operation()
    }
    return try await withTaskCancellationHandler {
        try await worker.value
    } onCancel: {
        worker.cancel()
    }
}

enum ProcessExecution {
    private static let modelSlot = NSLock()

    static func acquireModelSlot() throws {
        while !modelSlot.try() {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    static func releaseModelSlot() { modelSlot.unlock() }

    /// One large model process at a time, including requests from other documents.
    static func run(_ executable: URL, arguments: [String], environment: [String: String]? = nil, directory: URL? = nil, timeout: TimeInterval = 7200) throws -> (Int32, String) {
        try acquireModelSlot()
        defer { releaseModelSlot() }
        try Task.checkCancellation()
        let log = FileManager.default.temporaryDirectory.appending(path: "rss-process-\(UUID()).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = directory
        process.standardError = handle
        process.standardOutput = handle
        try process.run()
        let started = Date()
        while process.isRunning {
            if Task.isCancelled || Date().timeIntervalSince(started) > timeout {
                process.terminate()
                let deadline = Date().addingTimeInterval(2)
                while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                process.waitUntilExit()
                if Task.isCancelled { throw CancellationError() }
                throw RenderError.unsupportedRequest("The model exceeded its processing time limit. Retry a shorter shot.")
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        process.waitUntilExit()
        let reader = try FileHandle(forReadingFrom: log)
        defer { try? reader.close() }
        let end = try reader.seekToEnd()
        try reader.seek(toOffset: end > 32768 ? end - 32768 : 0)
        let text = String(decoding: try reader.readToEnd() ?? Data(), as: UTF8.self)
        try Task.checkCancellation()
        return (process.terminationStatus, text)
    }
}
