import Foundation

public struct AdbDevice: Equatable, Sendable {
    public var serial: String
    public var state: String   // device, unauthorized, offline, ...
    public var model: String?
    public var isReady: Bool { state == "device" }
}

public enum AdbParser {
    /// Parses `adb devices -l`.
    public static func parseDevices(_ output: String) -> [AdbDevice] {
        output.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("List of devices") || line.hasPrefix("*") { return nil }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 2 else { return nil }
            var model: String?
            for p in parts.dropFirst(2) where p.hasPrefix("model:") {
                model = String(p.dropFirst("model:".count)).replacingOccurrences(of: "_", with: " ")
            }
            return AdbDevice(serial: String(parts[0]), state: String(parts[1]), model: model)
        }
    }
}
