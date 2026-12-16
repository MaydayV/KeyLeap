import Foundation

/// Runs a non-interactive subprocess and drains its stdout before waiting for exit,
/// preventing macOS 64 KB pipe-buffer deadlocks and enforcing an upper-bound timeout.
public enum SubprocessOutputReader {
    public struct Result: Sendable, Equatable {
        public let data: Data
        public let terminationStatus: Int32
        public let timedOut: Bool

        public var succeeded: Bool {
            !timedOut && terminationStatus == 0
        }
    }

    /// Must be called on a dedicated worker queue (never on MainActor or Swift's cooperative pool).
    public static func runSync(
        executableURL: URL,
        arguments: [String],
        timeout: TimeInterval = 3.0
    ) -> Result? {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        final class TimeoutFlag: @unchecked Sendable {
            private let lock = NSLock()
            private var value = false

            func markTimedOut() {
                lock.lock()
                value = true
                lock.unlock()
            }

            var isTimedOut: Bool {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
        }

        let timeoutFlag = TimeoutFlag()
        let watchdog = DispatchWorkItem {
            guard process.isRunning else { return }
            timeoutFlag.markTimedOut()
            process.terminate()
        }

        do {
            try process.run()
        } catch {
            try? pipe.fileHandleForWriting.close()
            try? pipe.fileHandleForReading.close()
            return nil
        }

        // Close parent's write end so reading reaches EOF cleanly once the child exits or is terminated.
        try? pipe.fileHandleForWriting.close()

        let effectiveTimeout = max(0.05, timeout)
        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + effectiveTimeout,
            execute: watchdog
        )

        // Drain stdout BEFORE waitUntilExit so outputs > 64 KB never block the child on write().
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        try? pipe.fileHandleForReading.close()
        process.waitUntilExit()
        watchdog.cancel()

        let didTimeout = timeoutFlag.isTimedOut || process.terminationReason != .exit
        return Result(
            data: didTimeout ? Data() : data,
            terminationStatus: process.terminationStatus,
            timedOut: didTimeout
        )
    }
}
