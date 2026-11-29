import Foundation
import os

/// Runs a command-line tool and suspends until it exits. Cancelling the calling task terminates the tool.
enum ProcessRunner {
    /// The lock serializes launch, cancellation and exit, so a cancellation cannot miss a
    /// just-launched process or signal a process ID that has already been reused.
    /// Streams left nil are inherited from Shark. Returns the exit status.
    static func run(_ executable: String, _ arguments: [String],
                    standardOutput: FileHandle? = nil, standardError: FileHandle? = nil) async throws -> Int32 {
        try Task.checkCancellation()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let standardOutput { process.standardOutput = standardOutput }
        if let standardError { process.standardError = standardError }
        let runningPID = OSAllocatedUnfairLock<pid_t>(initialState: 0)
        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { process in
                    runningPID.withLock { $0 = 0 }
                    continuation.resume(returning: process.terminationStatus)
                }
                do {
                    try runningPID.withLock { pid in
                        try Task.checkCancellation()
                        try process.run()
                        pid = process.processIdentifier
                        if Task.isCancelled { kill(pid, SIGTERM) }
                    }
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            runningPID.withLock { pid in if pid > 0 { kill(pid, SIGTERM) } }
        }
        try Task.checkCancellation()
        return status
    }
}
