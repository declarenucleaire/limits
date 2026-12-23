// Finding Claude Code and running it.
import Foundation

enum ClaudeCode {
    struct Result { var code: Int32; var output: String }

    static func find() async -> String? {
        let home = NSHomeDirectory(), files = FileManager.default
        var places = [".local/bin", ".claude/local", ".homebrew/bin"].map { "\(home)/\($0)/claude" }
        places += ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        if let known = places.first(where: { files.isExecutableFile(atPath: $0) }) { return known }
        // Installed some other way, such as npm with nvm: ask the person's own shell where it is.
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let answer = await run(shell, ["-l", "-i", "-c", "command -v claude"], timeout: 10).output
        return answer.split(separator: "\n").map(String.init).last { $0.hasPrefix("/") && files.isExecutableFile(atPath: $0) }
    }

    /// Runs a program and returns what it printed. It always comes back: at the latest a few seconds after the timeout,
    /// even if the program leaves something running that keeps its output open.
    static func run(_ program: String, _ arguments: [String], timeout: TimeInterval) async -> Result {
        await withCheckedContinuation { done in
            Thread.detachNewThread { done.resume(returning: runAndWait(program, arguments, timeout: timeout)) }
        }
    }

    private static func runAndWait(_ program: String, _ arguments: [String], timeout: TimeInterval) -> Result {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var environment = ProcessInfo.processInfo.environment
        environment["ANTHROPIC_API_KEY"] = nil // report the plan's limits, not an API key's
        environment["ANTHROPIC_AUTH_TOKEN"] = nil
        let beside = (program as NSString).deletingLastPathComponent // where npm keeps node too
        environment["PATH"] = "\(beside):\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return Result(code: 127, output: "") }

        // Reading waits for every program holding the pipe, so it gets a thread that this one can walk away from.
        let printed = Printed(), reader = pipe.fileHandleForReading
        Thread.detachNewThread {
            while true {
                let piece = reader.availableData
                if piece.isEmpty { break }
                printed.add(piece)
            }
            printed.end()
        }

        let start = Date()
        var exited: Date?, asked = false
        while true {
            let now = Date()
            if !process.isRunning, exited == nil { exited = now }
            if let exited, printed.ended || now.timeIntervalSince(exited) > 1 { break }
            if exited == nil {
                let over = now.timeIntervalSince(start) - timeout
                if over > 4 { break }
                if over > 2 { kill(process.processIdentifier, SIGKILL) } else if over > 0, !asked { asked = true; process.terminate() }
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return Result(code: exited == nil ? -1 : process.terminationStatus, output: String(decoding: printed.all, as: UTF8.self))
    }

    /// What a program has printed so far, shared between the thread that reads it and the one that waits.
    private final class Printed: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data(), done = false
        func add(_ piece: Data) { lock.lock(); data.append(piece); lock.unlock() }
        func end() { lock.lock(); done = true; lock.unlock() }
        var all: Data { lock.lock(); defer { lock.unlock() }; return data }
        var ended: Bool { lock.lock(); defer { lock.unlock() }; return done }
    }
}
