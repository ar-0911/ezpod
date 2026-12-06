import Foundation
import CoreAudio
import IOKit.ps
import EzpodCore

/// Output volume/mute, mic mute, output device switching, and Bluetooth headphone battery (best effort).
final class AudioModule: @unchecked Sendable {
    struct Output: Codable, Equatable { var id: UInt32; var name: String; var kind: String; var battery: Int? }
    struct Mic: Codable, Equatable { var muted: Bool; var available: Bool; var name: String?; var live: Bool }
    struct State: Codable, Equatable {
        var volume: Double; var muted: Bool; var mic: Mic; var outputs: [Output]; var output: UInt32?; var outputName: String?
    }

    let hub: Hub
    private let lock = NSLock()
    /// Input volume before we "muted" a mic that has no mute switch.
    private var savedInputVolume: [AudioObjectID: Float] = [:]
    private var batteries: [String: Int] = [:]
    private var profilerBatteries: [String: Int] = [:]

    init(hub: Hub) { self.hub = hub }

    func start() {
        hub.on("audio.setVolume") { [self] a in
            guard let v = a.double("value"), let dev = CA.defaultDevice(input: false) else { throw AgentError("no output device") }
            if !CA.setVolume(dev, input: false, Float(v)) { throw AgentError("this output has no volume control") }
            if v > 0, let muted = CA.get(dev, CA.muteAddress(input: false), UInt32(0)), muted != 0 {
                CA.set(dev, CA.muteAddress(input: false), UInt32(0))
            }
            publish()
        }
        hub.on("audio.toggleMute") { [self] _ in
            guard let dev = CA.defaultDevice(input: false) else { throw AgentError("no output device") }
            let cur = CA.get(dev, CA.muteAddress(input: false), UInt32(0)) ?? 0
            if !CA.set(dev, CA.muteAddress(input: false), UInt32(cur == 0 ? 1 : 0)) { throw AgentError("this output cannot be muted") }
            publish()
        }
        hub.on("audio.toggleMic") { [self] a in
            let target = a.bool("muted")
            try setMic(muted: target)
            publish()
        }
        hub.on("audio.setOutput") { [self] a in
            guard let id = a.int("id") else { throw AgentError("missing id") }
            let dev = AudioObjectID(id)
            guard CA.devices.contains(dev), CA.streamCount(dev, input: false) > 0 else { throw AgentError("no such output") }
            CA.set(CA.system, CA.address(kAudioHardwarePropertyDefaultOutputDevice), dev)
            CA.set(CA.system, CA.address(kAudioHardwarePropertyDefaultSystemOutputDevice), dev)
            publish()
        }
        every(1) { [self] in publish() }
        every(60) { [self] in
            let found = Self.accessoryBatteries()
            lock.withLock { batteries = profilerBatteries.merging(found) { _, ps in ps } }
        }
        every(300) { [self] in await refreshBatteries() }
        // First publish shouldn't wait for the timers.
        Task { try? await Task.sleep(nanoseconds: 300_000_000); publish() }
    }

    var micMuted: Bool { state().mic.muted }

    func setMic(muted target: Bool?) throws {
        guard let dev = CA.defaultDevice(input: true) else { throw AgentError("no microphone") }
        let muteAddr = CA.muteAddress(input: true)
        if CA.settable(dev, muteAddr) {
            let cur = (CA.get(dev, muteAddr, UInt32(0)) ?? 0) != 0
            let want = target ?? !cur
            CA.set(dev, muteAddr, UInt32(want ? 1 : 0))
            return
        }
        // No hardware mute: drop the input volume to zero and remember the old level.
        let vol = CA.volume(dev, input: true) ?? 1
        let isMuted = vol < 0.001
        let want = target ?? !isMuted
        if want {
            if !isMuted { lock.withLock { savedInputVolume[dev] = vol } }
            guard CA.setVolume(dev, input: true, 0) else { throw AgentError("this microphone cannot be muted") }
        } else {
            let restore = lock.withLock { savedInputVolume[dev] } ?? 0.75
            CA.setVolume(dev, input: true, restore)
        }
    }

    static func kind(name: String, transport: UInt32) -> String {
        let n = name.lowercased()
        if transport == kAudioDeviceTransportTypeBuiltIn { return n.contains("display") ? "display" : "laptop" }
        if transport == kAudioDeviceTransportTypeDisplayPort || transport == kAudioDeviceTransportTypeHDMI { return "display" }
        if transport == kAudioDeviceTransportTypeAirPlay { return "airplay" }
        if transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE {
            let phones = ["wh-", "wf-", "xm", "airpods", "buds", "beats", "headphone", "bose", "jabra"]
            return phones.contains { n.contains($0) } ? "headphones" : "speaker"
        }
        if n.contains("headphone") { return "headphones" }
        return "speaker"
    }

    func state() -> State {
        let out = CA.defaultDevice(input: false)
        var volume: Double = 0, muted = false
        if let out {
            volume = Double(CA.volume(out, input: false) ?? 0)
            muted = (CA.get(out, CA.muteAddress(input: false), UInt32(0)) ?? 0) != 0
        }
        var mic = Mic(muted: false, available: false, name: nil, live: false)
        if let inDev = CA.defaultDevice(input: true) {
            let hwMute = (CA.get(inDev, CA.muteAddress(input: true), UInt32(0)) ?? 0) != 0
            let vol = CA.volume(inDev, input: true)
            mic = Mic(muted: hwMute || (vol ?? 1) < 0.001, available: true, name: CA.string(inDev, kAudioObjectPropertyName), live: false)
        }
        mic.live = CA.devices.contains { CA.streamCount($0, input: true) > 0 && CA.isRunningSomewhere($0) }
        let bats = lock.withLock { batteries }
        let outputs = CA.devices.compactMap { dev -> Output? in
            guard CA.streamCount(dev, input: false) > 0, let name = CA.string(dev, kAudioObjectPropertyName) else { return nil }
            let t = CA.transport(dev)
            if t == kAudioDeviceTransportTypeAggregate || t == kAudioDeviceTransportTypeVirtual || t == kAudioDeviceTransportTypeUnknown { return nil }
            return Output(id: dev, name: name, kind: Self.kind(name: name, transport: t), battery: bats[name])
        }
        return State(volume: (volume * 100).rounded() / 100, muted: muted, mic: mic, outputs: outputs, output: out,
                     outputName: out.flatMap { CA.string($0, kAudioObjectPropertyName) })
    }

    func publish() { hub.publish("audio", state()) }

    /// Bluetooth accessories that report battery appear as IOPowerSources (same data as `pmset -g accps`):
    /// this is where the Sony WH-1000XM5's level shows up (reported over HFP, in 10 % steps), as in Control Center.
    /// The public IOPSCopyPowerSourcesInfo only lists the Mac's own battery. Accessories come from
    /// IOKit's exported (undocumented) IOPSCopyPowerSourcesByType(kIOPSSourceForAccessories = 4),
    /// which is what `pmset -g accps` uses.
    private typealias ByType = @convention(c) (Int32) -> Unmanaged<CFTypeRef>?
    private static let copyByType: ByType? = {
        guard let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
              let sym = dlsym(h, "IOPSCopyPowerSourcesByType") else { return nil }
        return unsafeBitCast(sym, to: ByType.self)
    }()

    static func accessoryBatteries() -> [String: Int] {
        guard let blob = copyByType?(4)?.takeRetainedValue() ?? IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return [:] }
        let descs = list.compactMap { IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any] }
        return AccessoryBattery.parse(descs)
    }

    /// Fallback for devices macOS only reports through system_profiler (some AirPods/Beats).
    func refreshBatteries() async {
        let r = await Shell.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"], timeout: 20)
        guard r.ok, let data = r.out.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["SPBluetoothDataType"] as? [[String: Any]] else { return }
        var found: [String: Int] = [:]
        for item in items {
            guard let connected = item["device_connected"] as? [[String: Any]] else { continue }
            for entry in connected {
                for (name, value) in entry {
                    guard let info = value as? [String: Any] else { continue }
                    let keys = ["device_batteryLevelMain", "device_batteryLevel", "device_batteryLevelLeft"]
                    if let s = keys.compactMap({ info[$0] as? String }).first,
                       let pct = Int(s.replacingOccurrences(of: "%", with: "")) {
                        found[name] = pct
                    }
                }
            }
        }
        lock.withLock {
            profilerBatteries = found
            batteries = found.merging(Self.accessoryBatteries()) { _, ps in ps }
        }
    }
}
