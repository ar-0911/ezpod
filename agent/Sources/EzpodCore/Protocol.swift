import Foundation

/// Wire protocol between the Mac agent and the pod (web UI).
///
/// Mac -> pod:  {"type":"hello", ...}
///              {"type":"state", "topic": "...", "data": {...}}
///              {"type":"result", "id": "...", "ok": true|false, "error": "..."?, "data": ...?}
/// pod -> Mac:  {"type":"action", "id": "...", "name": "...", "args": {...}}
///              {"type":"ping"}  (answered with {"type":"pong"})
public enum ProtocolVersion { public static let current = 1 }

public struct ActionArgs: Sendable, Equatable {
    public var raw: [String: JSONValue]
    public init(_ raw: [String: JSONValue] = [:]) { self.raw = raw }
    public subscript(key: String) -> JSONValue? { raw[key] }
    public func string(_ k: String) -> String? { raw[k]?.stringValue }
    public func double(_ k: String) -> Double? { raw[k]?.doubleValue }
    public func int(_ k: String) -> Int? { raw[k]?.intValue }
    public func bool(_ k: String) -> Bool? { raw[k]?.boolValue }
}

public enum Inbound: Equatable, Sendable {
    case action(id: String, name: String, args: ActionArgs)
    case ping
}

public enum ProtocolError: Error, Equatable, CustomStringConvertible {
    case notJSON
    case missingField(String)
    case unknownType(String)

    public var description: String {
        switch self {
        case .notJSON: return "message is not a JSON object"
        case .missingField(let f): return "missing field '\(f)'"
        case .unknownType(let t): return "unknown message type '\(t)'"
        }
    }
}

public enum WireCodec {
    public static func decodeInbound(_ text: String) throws -> Inbound {
        guard let data = text.data(using: .utf8),
              let v = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object(let o) = v else { throw ProtocolError.notJSON }
        guard let type = o["type"]?.stringValue else { throw ProtocolError.missingField("type") }
        switch type {
        case "ping": return .ping
        case "action":
            guard let id = o["id"]?.stringValue ?? o["id"]?.doubleValue.map({ String(Int($0)) }) else {
                throw ProtocolError.missingField("id")
            }
            guard let name = o["name"]?.stringValue, !name.isEmpty else { throw ProtocolError.missingField("name") }
            var args: [String: JSONValue] = [:]
            if case .object(let a)? = o["args"] { args = a }
            return .action(id: id, name: name, args: ActionArgs(args))
        default:
            throw ProtocolError.unknownType(type)
        }
    }

    private static func encode(_ obj: [String: JSONValue]) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = (try? enc.encode(JSONValue.object(obj))) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    public static func state(topic: String, data: JSONValue) -> String {
        encode(["type": .string("state"), "topic": .string(topic), "data": data])
    }

    public static func result(id: String, ok: Bool, error: String? = nil, data: JSONValue? = nil) -> String {
        var o: [String: JSONValue] = ["type": .string("result"), "id": .string(id), "ok": .bool(ok)]
        if let error { o["error"] = .string(error) }
        if let data { o["data"] = data }
        return encode(o)
    }

    public static func hello(version: String, host: String) -> String {
        encode(["type": .string("hello"), "protocol": .number(Double(ProtocolVersion.current)),
                "version": .string(version), "host": .string(host)])
    }

    public static let pong = #"{"type":"pong"}"#
}
