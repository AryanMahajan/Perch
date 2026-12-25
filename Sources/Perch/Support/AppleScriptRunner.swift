import Foundation

enum AppleScriptRunner {
    enum Failure: Error { case notAllowed, failed }

    /// Runs in a separate process, so Perch stays responsive while macOS shows a permission prompt.
    static func run(_ source: String) async -> Result<String, Failure> {
        await withCheckedContinuation { continuation in
            let process = Process()
            let output = Pipe()
            let errors = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
            process.standardOutput = output
            process.standardError = errors
            process.terminationHandler = { @Sendable finished in
                let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                let error = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                if finished.terminationStatus == 0 {
                    continuation.resume(returning: .success(text.trimmingCharacters(in: .newlines)))
                } else {
                    // -1743: the user hasn't allowed Perch to control that app.
                    continuation.resume(returning: .failure(error.contains("-1743") ? .notAllowed : .failed))
                }
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: .failure(.failed))
            }
        }
    }
}
