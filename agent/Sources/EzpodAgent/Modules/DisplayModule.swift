import Foundation
import CoreGraphics
import EzpodCore

/// Built-in display brightness (DisplayServices, private), Night Shift (CoreBrightness, private),
/// lock screen, display sleep and keep-awake (caffeinate).
final class DisplayModule: @unchecked Sendable {
    struct State: Codable, Equatable { var brightness: Double?; var nightShift: Bool?; var keepAwake: Bool }

    let hub: Hub
    private let lock = NSLock()
    private var caffeinate: Process?

    private typealias GetBrightness = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (UInt32, Float) -> Int32
    private let getB: GetBrightness?
    private let setB: SetBrightness?
    private let blueLight: NSObject?

    init(hub: Hub) {
        self.hub = hub
        let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        getB = ds.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: GetBrightness.self) }
        setB = ds.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: SetBrightness.self) }
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        if let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type { blueLight = cls.init() } else { blueLight = nil }
    }

    func start() {
        hub.on("display.setBrightness") { [self] a in
            guard let v = a.double("value"), let id = builtinDisplay(), let setB else {
                throw AgentError("no built-in display (lid closed?)")
            }
            if setB(id, Float(max(0.02, min(1, v)))) != 0 { throw AgentError("brightness change failed") }
            publish()
        }
        hub.on("display.nightShift") { [self] a in
            let want = a.bool("on") ?? !(nightShift() ?? false)
            try setNightShift(want)
            publish()
        }
        hub.on("display.lock") { _ in try await Self.lockScreen() }
        hub.on("display.sleep") { _ in
            let r = await Shell.run("/usr/bin/pmset", ["displaysleepnow"])
            if !r.ok { throw AgentError(r.err) }
        }
        hub.on("display.keepAwake") { [self] a in
            setKeepAwake(a.bool("on") ?? !keepAwake)
            publish()
        }
        every(2) { [self] in publish() }
    }

    func builtinDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var n: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &n) == .success else { return nil }
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    func brightness() -> Double? {
        guard let id = builtinDisplay(), let getB else { return nil }
        var v: Float = 0
        return getB(id, &v) == 0 ? (Double(v) * 100).rounded() / 100 : nil
    }

    /// CBBlueLightClient's status struct: active, enabled, sunSchedulePermitted (BOOLs), mode (int), ...
    func nightShift() -> Bool? {
        guard let bl = blueLight else { return nil }
        let sel = NSSelectorFromString("getBlueLightStatus:")
        guard bl.responds(to: sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        let fn = unsafeBitCast(bl.method(for: sel), to: Fn.self)
        let buf = UnsafeMutableRawPointer.allocate(byteCount: 128, alignment: 8)
        defer { buf.deallocate() }
        memset(buf, 0, 128)
        guard fn(bl, sel, buf) else { return nil }
        return buf.load(fromByteOffset: 1, as: Bool.self)
    }

    func setNightShift(_ on: Bool) throws {
        guard let bl = blueLight else { throw AgentError("Night Shift is not available") }
        let sel = NSSelectorFromString("setEnabled:")
        guard bl.responds(to: sel) else { throw AgentError("Night Shift is not available") }
        typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Bool
        let fn = unsafeBitCast(bl.method(for: sel), to: Fn.self)
        if !fn(bl, sel, on) { throw AgentError("Night Shift change failed") }
    }

    static func lockScreen() async throws {
        // SACLockScreenImmediate from the private login framework locks without a keystroke.
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
            return
        }
        try await Shell.osascript(#"tell application "System Events" to keystroke "q" using {control down, command down}"#)
    }

    var keepAwake: Bool { lock.withLock { caffeinate?.isRunning ?? false } }

    func setKeepAwake(_ on: Bool) {
        lock.lock(); defer { lock.unlock() }
        if on {
            guard caffeinate?.isRunning != true else { return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            // -d display, -i idle sleep; -w ties it to ezpod so it never outlives the agent.
            p.arguments = ["-di", "-w", String(getpid())]
            try? p.run()
            caffeinate = p
        } else {
            caffeinate?.terminate(); caffeinate = nil
        }
    }

    func stop() { setKeepAwake(false) }

    func publish() { hub.publish("display", State(brightness: brightness(), nightShift: nightShift(), keepAwake: keepAwake)) }
}
