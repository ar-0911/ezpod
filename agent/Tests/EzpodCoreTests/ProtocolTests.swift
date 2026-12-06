import Foundation
import Testing
@testable import EzpodCore

@Suite struct ProtocolTests {
    @Test func decodesAction() throws {
        let msg = try WireCodec.decodeInbound(#"{"type":"action","id":"7","name":"audio.setVolume","args":{"value":0.4}}"#)
        guard case .action(let id, let name, let args) = msg else { Issue.record("not an action"); return }
        #expect(id == "7")
        #expect(name == "audio.setVolume")
        #expect(args.double("value") == 0.4)
    }

    @Test func acceptsNumericIdAndMissingArgs() throws {
        let msg = try WireCodec.decodeInbound(#"{"type":"action","id":12,"name":"spotify.next"}"#)
        #expect(msg == .action(id: "12", name: "spotify.next", args: ActionArgs()))
    }

    @Test func decodesPing() throws {
        #expect(try WireCodec.decodeInbound(#"{"type":"ping"}"#) == .ping)
    }

    @Test func rejectsBadMessages() {
        #expect(throws: ProtocolError.notJSON) { try WireCodec.decodeInbound("nope") }
        #expect(throws: ProtocolError.notJSON) { try WireCodec.decodeInbound("[1,2]") }
        #expect(throws: ProtocolError.missingField("type")) { try WireCodec.decodeInbound(#"{"id":"1"}"#) }
        #expect(throws: ProtocolError.missingField("id")) { try WireCodec.decodeInbound(#"{"type":"action","name":"x"}"#) }
        #expect(throws: ProtocolError.missingField("name")) { try WireCodec.decodeInbound(#"{"type":"action","id":"1"}"#) }
        #expect(throws: ProtocolError.unknownType("state")) { try WireCodec.decodeInbound(#"{"type":"state"}"#) }
    }

    @Test func encodesStateAndResult() throws {
        let s = WireCodec.state(topic: "audio", data: .object(["volume": .number(0.5), "muted": .bool(false)]))
        #expect(s == #"{"data":{"muted":false,"volume":0.5},"topic":"audio","type":"state"}"#)
        #expect(WireCodec.result(id: "3", ok: true) == #"{"id":"3","ok":true,"type":"result"}"#)
        #expect(WireCodec.result(id: "4", ok: false, error: "nope") == #"{"error":"nope","id":"4","ok":false,"type":"result"}"#)
    }

    @Test func jsonValueRoundTripsEncodables() throws {
        struct S: Codable { var a: Int; var b: String?; var c: [Bool] }
        let v = try JSONValue.from(S(a: 1, b: nil, c: [true]))
        #expect(v["a"]?.intValue == 1)
        #expect(v["c"] == .array([.bool(true)]))
    }

    @Test func parsesAdbDevices() {
        let out = """
        List of devices attached
        * daemon started successfully
        R58N12ABCDE            device usb:1-1 product:f41ins model:SM_F415F device:f41 transport_id:2
        emulator-5554          unauthorized transport_id:1

        """
        let devices = AdbParser.parseDevices(out)
        #expect(devices.count == 2)
        #expect(devices[0] == AdbDevice(serial: "R58N12ABCDE", state: "device", model: "SM F415F"))
        #expect(devices[0].isReady)
        #expect(!devices[1].isReady)
    }

    @Test func picksTheUSBPhoneNotANetworkTV() {
        let out = """
        List of devices attached
        192.168.29.58:5555     device product:SW4_TG model:SWTV_20AE device:SW4H transport_id:1
        RZ8N92PM26E            device usb:537919488X product:f41dd model:SM_F415F device:f41 transport_id:2

        """
        let devices = AdbParser.parseDevices(out)
        #expect(devices.map(\.isUSB) == [false, true])
        #expect(AdbParser.pick(devices, serial: nil)?.serial == "RZ8N92PM26E")
        #expect(AdbParser.pick(devices, serial: "192.168.29.58:5555")?.model == "SWTV 20AE")
        #expect(AdbParser.pick([devices[0]], serial: nil) == nil)
    }

    @Test func parsesKeyCombos() {
        let k = KeyCombo("cmd+shift+a")
        #expect(k?.command == true && k?.shift == true && k?.option == false && k?.keyCode == 0)
        #expect(KeyCombo("cmd+shift+space")?.keyCode == 49)
        #expect(KeyCombo("hyper+a") == nil)
        #expect(KeyCombo("") == nil)
    }
}
