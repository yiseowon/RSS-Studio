import Foundation

// Bounded standalone demonstrations of the patterns in the process adapters.
let parent = Task {
    await Task.detached {
        try? await Task.sleep(for: .milliseconds(100))
        return Task.isCancelled
    }.value
}
parent.cancel()
let childWasCancelled = await parent.value
print("Parent cancelled; detached child cancelled: \(childWasCancelled)")

let process = Process()
let pipe = Pipe()
process.executableURL = URL(filePath: "/usr/bin/python3")
process.arguments = ["-c", "import os; os.write(2, b'x' * (2 * 1024 * 1024))"]
process.standardError = pipe
try process.run()
try await Task.sleep(for: .milliseconds(500))
print("Child still running before draining 2MiB stderr: \(process.isRunning)")
// Drain now, so this audit never leaves the child blocked.
let data = pipe.fileHandleForReading.readDataToEndOfFile()
process.waitUntilExit()
print("After drain: \(data.count) bytes; exit status \(process.terminationStatus)")
