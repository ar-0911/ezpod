import Foundation
import EzpodCore

/// Watches `adb devices` every 3 s. For each new authorised phone: reverse-forwards tcp:8765 so the
/// pod app (or Chrome) reaches the Mac at http://localhost:8765, keeps its screen on while on USB power,
/// and opens the pod page.
final class AdbWatcher: @unchecked Sendable {
    struct State: Codable, Equatable {
        var adb: Bool; var device: String?; var serial: String?; var deviceState: String?; var wifiEnabled: Bool; var clients: Int
    }

    let hub: Hub
    let config: ConfigHolder
    private let lock = NSLock()
    private var ready = Set<String>()
    private var current: AdbDevice?
    private var checks = 0
    var onChange: (@Sendable (State) -> Void)?
    /// Wi-Fi pairing details handed to the pod app over USB, so it can fall back to Wi-Fi later.
    var pairing: (@Sendable () -> Pairing?)?

    init(hub: Hub, config: ConfigHolder) { self.hub = hub; self.config = config }

    var adbPath: String? { Shell.which("adb") }
    var state: State {
        lock.withLock {
            State(adb: adbPath != nil, device: current?.model ?? current?.serial, serial: current?.serial,
                  deviceState: current?.state, wifiEnabled: config.value.wifi.enabled, clients: hub.clientCount)
        }
    }

    func start() {
        hub.on("pod.reconnect") { [self] _ in
            lock.withLock { ready.removeAll() }
            await poll()
        }
        every(3) { [self] in await poll() }
    }

    func publish() {
        let s = state
        hub.publish("link", s)
        onChange?(s)
    }

    @discardableResult
    func shell(_ args: [String]) async -> ShellResult? {
        guard let adb = adbPath, let serial = lock.withLock({ current?.isReady == true ? current?.serial : nil }) else { return nil }
        return await Shell.run(adb, ["-s", serial, "shell"] + args, timeout: 10)
    }

    func poll() async {
        guard let adb = adbPath else { publish(); return }
        let r = await Shell.run(adb, ["devices", "-l"], timeout: 10)
        let devices = AdbParser.parseDevices(r.out)
        let dev = AdbParser.pick(devices, serial: config.value.pod.serial)
        lock.withLock { current = dev; ready = ready.intersection(Set(devices.filter(\.isReady).map(\.serial))) }
        checks += 1
        if let dev, dev.isReady {
            let isNew = lock.withLock { !ready.contains(dev.serial) }
            // Re-check the reverse mapping every ~15 s in case adb restarted.
            var lost = false
            if !isNew && checks % 5 == 0 {
                let list = await Shell.run(adb, ["-s", dev.serial, "reverse", "--list"], timeout: 5)
                lost = !list.out.contains("tcp:\(config.value.port)")
            }
            if isNew || lost { await setUp(dev, adb: adb, openPage: isNew) }
        }
        publish()
    }

    private func setUp(_ dev: AdbDevice, adb: String, openPage: Bool) async {
        let port = config.value.port
        let rev = await Shell.run(adb, ["-s", dev.serial, "reverse", "tcp:\(port)", "tcp:\(port)"], timeout: 10)
        guard rev.ok else { Log.error("adb reverse failed: \(rev.err)"); return }
        lock.withLock { _ = ready.insert(dev.serial) }
        Log.info("phone \(dev.model ?? dev.serial) connected; reversed tcp:\(port)")
        let pod = config.value.pod
        if pod.stayAwake { _ = await Shell.run(adb, ["-s", dev.serial, "shell", "svc", "power", "stayon", "usb"], timeout: 10) }
        guard openPage && pod.launchChrome else { return }
        // Prefer the native pod app (android/) when it is installed; otherwise open the UI in Chrome.
        let native = await Shell.run(adb, ["-s", dev.serial, "shell", "pm", "path", "dev.ezpod.pod"], timeout: 5)
        if native.ok && native.out.contains("package:") {
            var args = ["-s", dev.serial, "shell", "am", "start", "-n", "dev.ezpod.pod/.MainActivity"]
            // `adb shell` runs through the phone's shell: single-quote the link (and escape quotes inside it).
            if let p = pairing?() { args += ["--es", "pair", "'" + p.url.replacingOccurrences(of: "'", with: "%27") + "'"] }
            _ = await Shell.run(adb, args, timeout: 10)
        } else {
            _ = await Shell.run(adb, ["-s", dev.serial, "shell", "am", "start", "-a", "android.intent.action.VIEW",
                                      "-d", "http://localhost:\(port)/", "com.android.chrome"], timeout: 10)
        }
    }
}
