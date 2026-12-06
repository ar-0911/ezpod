import Foundation

public struct AdbDevice: Equatable, Sendable {
    public var serial: String
    public var state: String   // device, unauthorized, offline, ...
    public var model: String?
    /// True for a phone on a cable; false for `adb connect host:port` devices (TVs, wireless debugging).
    public var isUSB: Bool = true
    public var isReady: Bool { state == "device" }
}

public enum AdbParser {
    /// The phone to use as the pod: the configured serial if given, else the first USB device,
    /// preferring one that is authorised. Network devices (a TV on `adb connect`) are never picked
    /// unless named in config.
    public static func pick(_ devices: [AdbDevice], serial: String?) -> AdbDevice? {
        if let serial, !serial.isEmpty { return devices.first { $0.serial == serial } }
        let usb = devices.filter(\.isUSB)
        return usb.first { $0.isReady } ?? usb.first
    }

    /// Parses `adb devices -l`.
    public static func parseDevices(_ output: String) -> [AdbDevice] {
        output.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("List of devices") || line.hasPrefix("*") { return nil }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 2 else { return nil }
            var model: String?
            var usbField = false
            for p in parts.dropFirst(2) {
                if p.hasPrefix("model:") { model = String(p.dropFirst("model:".count)).replacingOccurrences(of: "_", with: " ") }
                if p.hasPrefix("usb:") { usbField = true }
            }
            let serial = String(parts[0])
            let networked = serial.contains(":") || serial.hasPrefix("adb-")
            return AdbDevice(serial: serial, state: String(parts[1]), model: model, isUSB: usbField || !networked)
        }
    }
}
