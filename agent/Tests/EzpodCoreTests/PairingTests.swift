import Testing
@testable import EzpodCore

@Suite struct PairingTests {
    @Test func roundTrips() {
        let p = Pairing(host: "192.168.29.10", port: 8765, token: "abc-_123", name: "Adi's MacBook Air")
        #expect(Pairing.parse(p.url) == p)
        #expect(p.url.hasPrefix("ezpod://pair?host=192.168.29.10&port=8765"))
    }

    @Test func rejectsOtherURLs() {
        #expect(Pairing.parse("https://pair?host=x&token=y") == nil)
        #expect(Pairing.parse("ezpod://pair?host=x") == nil)
        #expect(Pairing.parse("ezpod://pair?token=y") == nil)
    }

    @Test func defaultsPortAndName() {
        let p = Pairing.parse("ezpod://pair?host=10.0.0.2&token=t")
        #expect(p?.port == 8765)
        #expect(p?.name == "Mac")
    }

    @Test func picksTheWiFiAddress() {
        let addrs = [("lo0", "127.0.0.1"), ("utun3", "10.8.0.2"), ("en0", "192.168.29.10"), ("en5", "169.254.3.1")]
        #expect(Pairing.lanAddress(addrs.map { (iface: $0.0, ip: $0.1) }) == "192.168.29.10")
        #expect(Pairing.lanAddress([(iface: "lo0", ip: "127.0.0.1")]) == nil)
    }
}
