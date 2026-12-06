import Foundation
import EzpodCore

struct AgentError: Error, CustomStringConvertible {
    let description: String
    init(_ d: String) { description = d }
}

/// Central state + action router. Modules publish state by topic; every connected pod gets the
/// latest value of every topic on connect and each change afterwards.
final class Hub: @unchecked Sendable {
    typealias Handler = @Sendable (ActionArgs) async throws -> JSONValue?

    private let lock = NSLock()
    private var states: [String: String] = [:]
    private var clients: [UUID: (cont: AsyncStream<String>.Continuation, remote: Bool)] = [:]
    private var handlers: [String: Handler] = [:]
    private var activityHandlers: [() -> Void] = []

    let version: String
    var onClientsChanged: (@Sendable (Int) -> Void)?

    init(version: String) { self.version = version }

    // MARK: state

    func publish<T: Encodable>(_ topic: String, _ value: T) {
        guard let json = try? JSONValue.from(value) else {
            Log.error("could not encode topic \(topic)"); return
        }
        publishJSON(topic, json)
    }

    func publishJSON(_ topic: String, _ json: JSONValue) {
        let msg = WireCodec.state(topic: topic, data: json)
        lock.lock()
        if states[topic] == msg { lock.unlock(); return }
        states[topic] = msg
        let targets = clients.values.map(\.cont)
        lock.unlock()
        for c in targets { c.yield(msg) }
    }

    func latest(_ topic: String) -> String? { lock.withLock { states[topic] } }

    // MARK: clients

    var clientCount: Int { lock.withLock { clients.count } }

    func connect(remote: Bool) -> (UUID, AsyncStream<String>) {
        let id = UUID()
        let (stream, cont) = AsyncStream<String>.makeStream(bufferingPolicy: .bufferingNewest(500))
        cont.yield(WireCodec.hello(version: version, host: Host.current().localizedName ?? "Mac")
            .replacingOccurrences(of: "}", with: #","now":\#(Int(Date().timeIntervalSince1970 * 1000))}"#))
        lock.lock()
        for s in states.values.sorted() { cont.yield(s) }
        clients[id] = (cont, remote)
        let n = clients.count
        lock.unlock()
        onClientsChanged?(n)
        Log.info("pod connected (\(remote ? "LAN" : "local")); \(n) client(s)")
        return (id, stream)
    }

    func disconnect(_ id: UUID) {
        lock.lock()
        clients.removeValue(forKey: id)?.cont.finish()
        let n = clients.count
        lock.unlock()
        onClientsChanged?(n)
        Log.info("pod disconnected; \(n) client(s)")
    }

    var hasRemoteClient: Bool { lock.withLock { clients.values.contains { $0.remote } } }

    // MARK: actions

    func register(_ name: String, _ handler: @escaping Handler) {
        lock.withLock { handlers[name] = handler }
    }

    /// Registers a handler that returns nothing.
    func on(_ name: String, _ handler: @escaping @Sendable (ActionArgs) async throws -> Void) {
        register(name) { args in try await handler(args); return nil }
    }

    var actionNames: [String] { lock.withLock { handlers.keys.sorted() } }

    /// Handles one inbound text frame and returns the reply, if any.
    func handle(_ text: String) async -> String? {
        let inbound: Inbound
        do { inbound = try WireCodec.decodeInbound(text) } catch {
            Log.error("bad message: \(error)")
            return nil
        }
        switch inbound {
        case .ping: return WireCodec.pong
        case .action(let id, let name, let args):
            guard let h = lock.withLock({ handlers[name] }) else {
                return WireCodec.result(id: id, ok: false, error: "unknown action \(name)")
            }
            do {
                let data = try await h(args)
                return WireCodec.result(id: id, ok: true, data: data)
            } catch {
                Log.error("action \(name) failed: \(error)")
                return WireCodec.result(id: id, ok: false, error: "\(error)")
            }
        }
    }
}

enum Log {
    static let fileURL: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ezpod")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("agent.log")
    }()
    private static let queue = DispatchQueue(label: "ezpod.log")
    private static let fmt: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); return f }()

    static func info(_ s: String) { write("INFO", s) }
    static func error(_ s: String) { write("ERROR", s) }

    private static func write(_ level: String, _ s: String) {
        let line = "\(fmt.string(from: Date())) \(level) \(s)\n"
        queue.async {
            FileHandle.standardError.write(Data(line.utf8))
            if let h = try? FileHandle(forWritingTo: fileURL) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? Data(line.utf8).write(to: fileURL)
            }
        }
    }
}
