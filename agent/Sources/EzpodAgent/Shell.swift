import Foundation

struct ShellResult: Sendable {
    var status: Int32
    var out: String
    var err: String
    var ok: Bool { status == 0 }
}

enum Shell {
    /// PATH used for every child process: an app launched from Finder gets only /usr/bin:/bin.
    static let path = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    static func which(_ tool: String) -> String? {
        for dir in path.split(separator: ":") {
            let p = "\(dir)/\(tool)"
            if FileManager.default.isExecutableFile(atPath: p) { return p }
        }
        return nil
    }

    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = path
        return env
    }

    /// Runs a program and collects its output. Kills it after `timeout` seconds.
    static func run(_ exe: String, _ args: [String], timeout: TimeInterval = 15, cwd: String? = nil) async -> ShellResult {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                cont.resume(returning: runSync(exe, args, timeout: timeout, cwd: cwd))
            }
        }
    }

    static func runSync(_ exe: String, _ args: [String], timeout: TimeInterval = 15, cwd: String? = nil) -> ShellResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.environment = environment
        if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch {
            return ShellResult(status: -1, out: "", err: "\(error)")
        }
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async { outData = outPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        p.waitUntilExit()
        killer.cancel()
        group.wait()
        return ShellResult(status: p.terminationStatus,
                           out: String(decoding: outData, as: UTF8.self),
                           err: String(decoding: errData, as: UTF8.self))
    }

    /// Runs AppleScript through osascript. Throws with the script error on failure.
    @discardableResult
    static func osascript(_ script: String, timeout: TimeInterval = 10) async throws -> String {
        let r = await run("/usr/bin/osascript", ["-e", script], timeout: timeout)
        guard r.ok else { throw AgentError(r.err.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return r.out.trimmingCharacters(in: .newlines)
    }

    /// Quotes a string for use inside an AppleScript string literal.
    static func asString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

/// Repeats `body` every `interval` seconds until the task is cancelled.
@discardableResult
func every(_ interval: TimeInterval, _ body: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
    Task.detached(priority: .utility) {
        while !Task.isCancelled {
            await body()
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }
}
