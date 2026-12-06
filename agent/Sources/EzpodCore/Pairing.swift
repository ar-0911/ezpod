import Foundation

/// What a phone needs to reach the agent over the LAN: the Mac's address, port and pairing token.
/// Shown as a QR code (`ezpod://pair?...`, which the phone camera opens in the pod app) and passed
/// to the pod app over adb while it is on USB.
public struct Pairing: Equatable, Sendable {
    public var host: String
    public var port: Int
    public var token: String
    public var name: String

    public init(host: String, port: Int, token: String, name: String) {
        self.host = host; self.port = port; self.token = token; self.name = name
    }

    public var url: String {
        var c = URLComponents()
        c.scheme = "ezpod"; c.host = "pair"
        c.queryItems = [.init(name: "host", value: host), .init(name: "port", value: String(port)),
                        .init(name: "token", value: token), .init(name: "name", value: name)]
        return c.string ?? ""
    }

    public static func parse(_ s: String) -> Pairing? {
        guard let c = URLComponents(string: s), c.scheme == "ezpod", c.host == "pair" else { return nil }
        func q(_ k: String) -> String? { c.queryItems?.first { $0.name == k }?.value }
        guard let host = q("host"), !host.isEmpty, let token = q("token"), !token.isEmpty else { return nil }
        return Pairing(host: host, port: Int(q("port") ?? "") ?? 8765, token: token, name: q("name") ?? "Mac")
    }

    /// Picks the Mac's LAN address from (interface, IPv4) pairs: Wi-Fi/Ethernet (en*) first, never loopback,
    /// link-local or VPN tunnels.
    public static func lanAddress(_ addrs: [(iface: String, ip: String)]) -> String? {
        let ok = addrs.filter { $0.iface.hasPrefix("en") && !$0.ip.hasPrefix("127.") && !$0.ip.hasPrefix("169.254.") }
        return ok.sorted { $0.iface < $1.iface }.first?.ip
    }
}
