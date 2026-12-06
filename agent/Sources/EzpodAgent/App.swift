import Foundation
import AppKit
import ServiceManagement
import Security
import EzpodCore

/// Shared, reloadable config.
final class ConfigHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var cfg: Config
    let url: URL
    init(url: URL) {
        self.url = url
        let (c, err) = ConfigStore.load(from: url)
        cfg = c
        if let err { Log.error(err) }
        for p in c.validate() { Log.error("config: \(p)") }
    }
    var value: Config { lock.withLock { cfg } }
    func reload() {
        let (c, err) = ConfigStore.load(from: url)
        if let err { Log.error(err) }
        lock.withLock { cfg = c }
    }
}

struct Options {
    var port: Int?
    var webRoot: String?
    var openBrowser = false
    var pair = false
    var configPath: String?

    static func parse(_ args: [String]) -> Options {
        var o = Options()
        var it = args.dropFirst().makeIterator()
        while let a = it.next() {
            switch a {
            case "--port": o.port = it.next().flatMap(Int.init)
            case "--web": o.webRoot = it.next()
            case "--config": o.configPath = it.next()
            case "--open": o.openBrowser = true
            case "--pair": o.pair = true
            default: break
            }
        }
        return o
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, @unchecked Sendable {
    let options = Options.parse(CommandLine.arguments)
    var config: ConfigHolder!
    var hub: Hub!
    var statusItem: NSStatusItem!
    var statusLine = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
    var deviceLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    var loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    var adb: AdbWatcher!
    var display: DisplayModule!
    var dev: DevModule!
    var bonjour: NetService?
    lazy var pairWindow = PairWindow()
    let keys = KeySender()

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev" }
    static var isBundled: Bool { Bundle.main.bundleIdentifier == "dev.ezpod.agent" }
    /// EZPOD_NO_PROMPTS=1 skips permission prompts (for automated test runs).
    static var mayPrompt: Bool { isBundled && ProcessInfo.processInfo.environment["EZPOD_NO_PROMPTS"] == nil }

    var port: Int { options.port ?? config.value.port }

    func applicationDidFinishLaunching(_ note: Notification) {
        config = ConfigHolder(url: options.configPath.map { URL(fileURLWithPath: $0) } ?? ConfigStore.defaultURL)
        hub = Hub(version: Self.version)
        setUpMenu()

        let audio = AudioModule(hub: hub)
        let calendar = CalendarModule(hub: hub)
        let browser = BrowserMediaModule(hub: hub, config: config, keys: keys)
        adb = AdbWatcher(hub: hub, config: config)
        let holder = config!, livePort = port
        adb.pairing = { Self.makePairing(holder, port: livePort) }
        display = DisplayModule(hub: hub)
        dev = DevModule(hub: hub, config: config)

        audio.start()
        SpotifyModule(hub: hub, keys: keys).start()
        ProcessesModule(hub: hub).start()
        LauncherModule(hub: hub, config: config).start()
        StatsModule(hub: hub).start()
        display.start()
        browser.start()
        ShortcutsModule(hub: hub, config: config).start()
        // TCC prompts need the usage strings in the app's Info.plist: only ask when running as ezpod.app.
        calendar.start(requestAccess: Self.mayPrompt)
        WeatherModule(hub: hub, config: config).start()
        dev.start()
        TimerModule(hub: hub).start()
        OnAirModule(hub: hub, config: config, keys: keys, audio: audio, calendar: calendar, browser: browser).start()
        adb.start()
        PresenceModule(hub: hub, config: config, adb: adb).start()

        hub.on("config.open") { [self] _ in await MainActor.run { openConfig() } }
        hub.on("permissions.accessibility") { [self] _ in keys.promptForAccess() }
        hub.publish("agent", ["version": Self.version, "accessibility": keys.isTrusted ? "granted" : "missing"])
        every(10) { [self] in hub.publish("agent", ["version": Self.version, "accessibility": keys.isTrusted ? "granted" : "missing"]) }

        hub.onClientsChanged = { [weak self] _ in DispatchQueue.main.async { self?.adb.publish(); self?.refreshMenu() } }
        adb.onChange = { [weak self] _ in DispatchQueue.main.async { self?.refreshMenu() } }

        ensureWiFiToken()
        let cfg = config.value
        let server = PodServer(hub: hub, port: port, webRoot: webRoot(), lanEnabled: cfg.wifi.enabled, token: cfg.wifi.token)
        Task.detached {
            do { try await server.run() } catch {
                Log.error("server stopped: \(error)")
                await MainActor.run { self.statusLine.title = "Server error: port \(self.port) in use?" }
            }
        }
        if cfg.wifi.enabled && Self.mayPrompt { publishBonjour() }
        Log.info("ezpod \(Self.version) on http://127.0.0.1:\(port) (web root \(webRoot()))\(cfg.wifi.enabled ? " + LAN" : "")")
        if options.pair { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.pairPhone() } }
        if options.openBrowser { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.openUI() } }
    }

    func applicationWillTerminate(_ note: Notification) {
        display?.stop()
        dev?.stopAll()
        bonjour?.stop()
    }

    func webRoot() -> String {
        if let w = options.webRoot { return (w as NSString).expandingTildeInPath }
        if let r = Bundle.main.resourceURL?.appendingPathComponent("web"),
           FileManager.default.fileExists(atPath: r.appendingPathComponent("index.html").path) { return r.path }
        // Development: look for web/dist above the executable (agent/.build/...).
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<8 {
            let cand = dir.appendingPathComponent("web/dist")
            if FileManager.default.fileExists(atPath: cand.appendingPathComponent("index.html").path) { return cand.path }
            dir = dir.deletingLastPathComponent()
        }
        return FileManager.default.currentDirectoryPath + "/web/dist"
    }

    /// The LAN fallback needs a pairing token; make one the first time Wi-Fi is enabled.
    func ensureWiFiToken() {
        var cfg = config.value
        guard cfg.wifi.enabled, cfg.wifi.token.count < 16 else { return }
        var bytes = [UInt8](repeating: 0, count: 18)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        cfg.wifi.token = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        try? ConfigStore.save(cfg, to: config.url)
        config.reload()
        Log.info("generated a Wi-Fi pairing token")
    }

    var lanURL: String? {
        let cfg = config.value
        guard cfg.wifi.enabled else { return nil }
        let host = (ProcessInfo.processInfo.hostName as NSString).deletingPathExtension
        return "http://\(host).local:\(port)/?token=\(cfg.wifi.token)"
    }

    /// Pairing details for the pod app, when Wi-Fi is on and the Mac has a LAN address.
    var pairing: Pairing? { Self.makePairing(config, port: port) }

    nonisolated static func makePairing(_ config: ConfigHolder, port: Int) -> Pairing? {
        let cfg = config.value
        guard cfg.wifi.enabled, !cfg.wifi.token.isEmpty, let ip = Pairing.lanAddress(ipv4Addresses()) else { return nil }
        return Pairing(host: ip, port: port, token: cfg.wifi.token, name: Host.current().localizedName ?? "Mac")
    }

    @objc func pairPhone() {
        if !config.value.wifi.enabled {
            let a = NSAlert()
            a.messageText = "Turn on Wi-Fi for the pod?"
            a.informativeText = "ezpod will also listen on your local network (with a pairing token) and restart. The pod keeps using USB whenever it's plugged in."
            a.addButton(withTitle: "Turn On and Restart")
            a.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard a.runModal() == .alertFirstButtonReturn else { return }
            var cfg = config.value
            cfg.wifi.enabled = true
            try? ConfigStore.save(cfg, to: config.url)
            config.reload()
            ensureWiFiToken()
            relaunch(thenPair: true)
            return
        }
        guard let p = pairing else {
            let a = NSAlert()
            a.messageText = "The Mac isn't on a network"
            a.informativeText = "Connect to Wi-Fi or Ethernet, then try again."
            a.runModal()
            return
        }
        pairWindow.show(p)
    }

    /// Restarts the app (Wi-Fi changes need it), optionally reopening the pairing window.
    func relaunch(thenPair: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; open -n \"$0\" --args \(thenPair ? "--pair" : "")", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }

    @objc func copyLanURL() {
        guard let url = lanURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
    }

    func publishBonjour() {
        let s = NetService(domain: "local.", type: "_ezpod._tcp.", name: Host.current().localizedName ?? "ezpod", port: Int32(port))
        s.setTXTRecord(NetService.data(fromTXTRecord: ["path": Data("/".utf8)]))
        s.publish()
        bonjour = s
    }

    // MARK: menu

    func setUpMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "square.grid.3x2", accessibilityDescription: "ezpod")
            b.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        deviceLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(deviceLine)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open UI in Browser", action: #selector(openUI), keyEquivalent: "o").target = self
        menu.addItem(withTitle: "Pair Phone over Wi-Fi…", action: #selector(pairPhone), keyEquivalent: "").target = self
        let lan = NSMenuItem(title: "Copy Wi-Fi Pod URL", action: #selector(copyLanURL), keyEquivalent: "")
        lan.target = self
        lan.isHidden = !config.value.wifi.enabled
        menu.addItem(lan)
        menu.addItem(withTitle: "Open Config…", action: #selector(openConfig), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Show Log", action: #selector(showLog), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Grant Accessibility…", action: #selector(askAccessibility), keyEquivalent: "").target = self
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ezpod", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        refreshMenu()
    }

    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }

    func refreshMenu() {
        guard let adb else { return }
        let s = adb.state
        let n = hub.clientCount
        statusLine.title = n > 0 ? "Pod connected (\(n) client\(n == 1 ? "" : "s"))" : "No pod connected · port \(port)"
        if !s.adb { deviceLine.title = "adb not found (brew install android-platform-tools)" }
        else if let d = s.device {
            deviceLine.title = s.deviceState == "device" ? "USB: \(d)" : "USB: \(d) — \(s.deviceState ?? "?") (accept the prompt on the phone)"
        } else { deviceLine.title = "USB: no phone attached" }
        statusItem.button?.appearsDisabled = n == 0
        if Self.isBundled {
            loginItem.isHidden = false
            loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        } else {
            loginItem.isHidden = true
        }
    }

    @objc func openUI() { NSWorkspace.shared.open(URL(string: "http://localhost:\(port)/")!) }
    @objc func openConfig() { NSWorkspace.shared.open(config.url) }
    @objc func reloadConfig() {
        config.reload()
        Log.info("config reloaded (port and Wi-Fi changes need a restart)")
    }
    @objc func showLog() { NSWorkspace.shared.open(Log.fileURL) }
    @objc func askAccessibility() {
        keys.promptForAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { Log.error("launch at login: \(error)") }
        refreshMenu()
    }
}
