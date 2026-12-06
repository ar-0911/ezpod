import Foundation

/// User configuration, stored at ~/Library/Application Support/ezpod/config.json.
/// Every field is optional in the file; missing fields fall back to `Config.default`.
public struct Config: Codable, Equatable, Sendable {
    public struct Launcher: Codable, Equatable, Sendable {
        /// "app" (target = bundle id), "url" (target = URL, optional `app` bundle id to open it with),
        /// "shortcut" (target = Shortcuts name) or "add" (the + tile).
        public var id: String
        public var label: String
        public var kind: String
        public var target: String
        public var app: String?
        public var color: String?
        public init(id: String, label: String, kind: String, target: String, app: String? = nil, color: String? = nil) {
            self.id = id; self.label = label; self.kind = kind; self.target = target; self.app = app; self.color = color
        }
    }
    public struct ShortcutButton: Codable, Equatable, Sendable {
        public var label: String
        public var shortcut: String
        public var icon: String?
        public init(label: String, shortcut: String, icon: String? = nil) { self.label = label; self.shortcut = shortcut; self.icon = icon }
    }
    public struct FocusMode: Codable, Equatable, Sendable {
        public var label: String
        /// Name of the Shortcut that turns this Focus on. Turning it off runs `focusOffShortcut`.
        public var shortcut: String
        public var icon: String?
        public init(label: String, shortcut: String, icon: String? = nil) { self.label = label; self.shortcut = shortcut; self.icon = icon }
    }
    public struct Service: Codable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var command: String
        public var cwd: String?
        public var detail: String?
        public init(id: String, name: String, command: String, cwd: String? = nil, detail: String? = nil) {
            self.id = id; self.name = name; self.command = command; self.cwd = cwd; self.detail = detail
        }
    }
    public struct Docker: Codable, Equatable, Sendable {
        public var enabled: Bool
        /// Container names to show. Empty shows every container.
        public var containers: [String]
        public init(enabled: Bool = true, containers: [String] = []) { self.enabled = enabled; self.containers = containers }
    }
    public struct Weather: Codable, Equatable, Sendable {
        public var latitude: Double
        public var longitude: Double
        public var name: String
        public var units: String   // "celsius" or "fahrenheit"
        public init(latitude: Double, longitude: Double, name: String, units: String = "celsius") {
            self.latitude = latitude; self.longitude = longitude; self.name = name; self.units = units
        }
    }
    public struct MeetingApp: Codable, Equatable, Sendable {
        public var name: String
        /// Bundle id of a native app, or empty for a browser meeting matched by `urlContains`.
        public var bundleId: String
        public var urlContains: String?
        /// Key combos such as "cmd+shift+a". Empty means not supported.
        public var mute: String
        public var camera: String
        public var share: String
        public var leave: String
        public init(name: String, bundleId: String, urlContains: String? = nil, mute: String, camera: String, share: String, leave: String) {
            self.name = name; self.bundleId = bundleId; self.urlContains = urlContains
            self.mute = mute; self.camera = camera; self.share = share; self.leave = leave
        }
    }
    public struct GitHub: Codable, Equatable, Sendable {
        public var author: String
        /// Optional "owner/name" filter. Empty means every repo.
        public var repos: [String]
        public var refreshSeconds: Int
        public init(author: String, repos: [String] = [], refreshSeconds: Int = 120) {
            self.author = author; self.repos = repos; self.refreshSeconds = refreshSeconds
        }
    }
    public struct Pod: Codable, Equatable, Sendable {
        public var launchChrome: Bool
        public var stayAwake: Bool
        /// Phone screen brightness (0–255) set over adb when the Mac is in use / idle. nil leaves it alone.
        public var brightnessActive: Int?
        public var brightnessIdle: Int?
        /// Seconds without keyboard or mouse input on the Mac before the pod goes ambient.
        public var idleSeconds: Int
        /// adb serial of the pod phone. Empty: the first phone on USB.
        public var serial: String?
        public init(launchChrome: Bool = true, stayAwake: Bool = true, brightnessActive: Int? = 160,
                    brightnessIdle: Int? = 10, idleSeconds: Int = 180, serial: String? = nil) {
            self.launchChrome = launchChrome; self.stayAwake = stayAwake
            self.brightnessActive = brightnessActive; self.brightnessIdle = brightnessIdle; self.idleSeconds = idleSeconds
            self.serial = serial
        }
    }
    public struct WiFi: Codable, Equatable, Sendable {
        public var enabled: Bool
        /// Pairing token the pod must send as ?token=… when it connects over the LAN.
        public var token: String
        public init(enabled: Bool = false, token: String = "") { self.enabled = enabled; self.token = token }
    }
    public struct Browser: Codable, Equatable, Sendable {
        /// The Chromium browser that plays YouTube: Dia by default, Brave or Chrome also work.
        public var appName: String
        public var bundleId: String
        public init(appName: String, bundleId: String) { self.appName = appName; self.bundleId = bundleId }
    }

    public var port: Int
    public var launchers: [Launcher]
    public var shortcuts: [ShortcutButton]
    public var focusModes: [FocusMode]
    public var focusOffShortcut: String
    public var services: [Service]
    public var docker: Docker
    public var weather: Weather
    public var meetingApps: [MeetingApp]
    public var github: GitHub
    public var pod: Pod
    public var wifi: WiFi
    public var browser: Browser

    public static let `default` = Config(
        port: 8765,
        launchers: [
            .init(id: "spotify", label: "Spotify", kind: "app", target: "com.spotify.client", color: "#1DB954"),
            .init(id: "youtube", label: "YouTube", kind: "url", target: "https://www.youtube.com", app: "company.thebrowser.dia", color: "#FF0033"),
            .init(id: "dia", label: "Dia", kind: "app", target: "company.thebrowser.dia", color: "#5E5CE6"),
            .init(id: "terminal", label: "Terminal", kind: "app", target: "com.mitchellh.ghostty", color: "#3A3A3C"),
            .init(id: "vscode", label: "VS Code", kind: "app", target: "com.microsoft.VSCode", color: "#0A84FF"),
            .init(id: "shortcut", label: "Shortcut", kind: "shortcut", target: "", color: "#FF9F0A"),
            .init(id: "whatsapp", label: "WhatsApp", kind: "app", target: "net.whatsapp.WhatsApp", color: "#30D158"),
            .init(id: "add", label: "Add", kind: "add", target: ""),
        ],
        shortcuts: [
            .init(label: "Shortcut 1", shortcut: "", icon: "bolt"),
            .init(label: "Shortcut 2", shortcut: "", icon: "bolt"),
            .init(label: "Shortcut 3", shortcut: "", icon: "bolt"),
            .init(label: "Shortcut 4", shortcut: "", icon: "bolt"),
        ],
        focusModes: [
            .init(label: "Do Not Disturb", shortcut: "ezpod Focus Do Not Disturb", icon: "moon"),
            .init(label: "Work", shortcut: "ezpod Focus Work", icon: "briefcase"),
            .init(label: "Personal", shortcut: "ezpod Focus Personal", icon: "person"),
            .init(label: "Sleep", shortcut: "ezpod Focus Sleep", icon: "bed"),
        ],
        focusOffShortcut: "ezpod Focus Off",
        services: [],
        docker: Docker(),
        weather: Weather(latitude: 12.9716, longitude: 77.5946, name: "Bengaluru"),
        meetingApps: [
            .init(name: "Zoom", bundleId: "us.zoom.xos", mute: "cmd+shift+a", camera: "cmd+shift+v", share: "cmd+shift+s", leave: "cmd+w"),
            .init(name: "Teams", bundleId: "com.microsoft.teams2", mute: "cmd+shift+m", camera: "cmd+shift+o", share: "cmd+shift+e", leave: "cmd+shift+h"),
            .init(name: "Google Meet", bundleId: "", urlContains: "meet.google.com", mute: "cmd+d", camera: "cmd+e", share: "", leave: ""),
            .init(name: "Slack", bundleId: "com.tinyspeck.slackmacgap", mute: "cmd+shift+space", camera: "cmd+shift+v", share: "cmd+shift+s", leave: "cmd+shift+h"),
            .init(name: "FaceTime", bundleId: "com.apple.FaceTime", mute: "", camera: "", share: "", leave: ""),
        ],
        github: GitHub(author: "ar-0911"),
        pod: Pod(),
        wifi: WiFi(),
        browser: Browser(appName: "Dia", bundleId: "company.thebrowser.dia")
    )

    public init(port: Int, launchers: [Launcher], shortcuts: [ShortcutButton], focusModes: [FocusMode],
                focusOffShortcut: String, services: [Service], docker: Docker, weather: Weather,
                meetingApps: [MeetingApp], github: GitHub, pod: Pod, wifi: WiFi, browser: Browser) {
        self.port = port; self.launchers = launchers; self.shortcuts = shortcuts; self.focusModes = focusModes
        self.focusOffShortcut = focusOffShortcut; self.services = services; self.docker = docker
        self.weather = weather; self.meetingApps = meetingApps; self.github = github; self.pod = pod
        self.wifi = wifi; self.browser = browser
    }

    enum CodingKeys: String, CodingKey {
        case port, launchers, shortcuts, focusModes, focusOffShortcut, services, docker, weather, meetingApps, github, pod, wifi, browser
    }

    public init(from decoder: Decoder) throws {
        let d = Config.default
        let c = try decoder.container(keyedBy: CodingKeys.self)
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? d.port
        launchers = try c.decodeIfPresent([Launcher].self, forKey: .launchers) ?? d.launchers
        shortcuts = try c.decodeIfPresent([ShortcutButton].self, forKey: .shortcuts) ?? d.shortcuts
        focusModes = try c.decodeIfPresent([FocusMode].self, forKey: .focusModes) ?? d.focusModes
        focusOffShortcut = try c.decodeIfPresent(String.self, forKey: .focusOffShortcut) ?? d.focusOffShortcut
        services = try c.decodeIfPresent([Service].self, forKey: .services) ?? d.services
        docker = try c.decodeIfPresent(Docker.self, forKey: .docker) ?? d.docker
        weather = try c.decodeIfPresent(Weather.self, forKey: .weather) ?? d.weather
        meetingApps = try c.decodeIfPresent([MeetingApp].self, forKey: .meetingApps) ?? d.meetingApps
        github = try c.decodeIfPresent(GitHub.self, forKey: .github) ?? d.github
        pod = try c.decodeIfPresent(Pod.self, forKey: .pod) ?? d.pod
        wifi = try c.decodeIfPresent(WiFi.self, forKey: .wifi) ?? d.wifi
        browser = try c.decodeIfPresent(Browser.self, forKey: .browser) ?? d.browser
    }

    /// Checks the config for mistakes the agent cannot work around. Returns human-readable problems.
    public func validate() -> [String] {
        var problems: [String] = []
        if !(1024...65535).contains(port) { problems.append("port must be between 1024 and 65535") }
        var ids = Set<String>()
        for l in launchers {
            if !ids.insert(l.id).inserted { problems.append("duplicate launcher id '\(l.id)'") }
            if !["app", "url", "shortcut", "add"].contains(l.kind) { problems.append("launcher '\(l.id)' has unknown kind '\(l.kind)'") }
            if l.kind == "url", URL(string: l.target)?.scheme == nil { problems.append("launcher '\(l.id)' needs a full URL") }
        }
        var sids = Set<String>()
        for s in services where !sids.insert(s.id).inserted { problems.append("duplicate service id '\(s.id)'") }
        if !(-90...90).contains(weather.latitude) || !(-180...180).contains(weather.longitude) {
            problems.append("weather latitude/longitude out of range")
        }
        if wifi.enabled && wifi.token.count < 16 { problems.append("wifi.token must be at least 16 characters when Wi-Fi is enabled") }
        return problems
    }
}

public enum ConfigStore {
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ezpod/config.json")
    }

    /// Loads the config, writing the default file on first run. A malformed file is kept and the defaults are used.
    public static func load(from url: URL = defaultURL) -> (Config, String?) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else {
            let cfg = Config.default
            try? save(cfg, to: url)
            return (cfg, nil)
        }
        do {
            let data = try Data(contentsOf: url)
            return (try decode(data), nil)
        } catch {
            return (Config.default, "config.json could not be read (\(error.localizedDescription)); using defaults")
        }
    }

    /// Decodes a config where any key may be missing, at any depth: the file is merged over the defaults
    /// first (objects merge key by key; arrays and values replace), so `"pod": { "serial": "x" }` keeps
    /// the other pod settings.
    public static func decode(_ data: Data) throws -> Config {
        let user = try JSONSerialization.jsonObject(with: data)
        let defaults = try JSONSerialization.jsonObject(with: encode(Config.default))
        let merged = try JSONSerialization.data(withJSONObject: merge(defaults, user))
        return try JSONDecoder().decode(Config.self, from: merged)
    }

    static func merge(_ base: Any, _ over: Any) -> Any {
        guard let b = base as? [String: Any], let o = over as? [String: Any] else { return over }
        var out = b
        for (k, v) in o { out[k] = b[k].map { merge($0, v) } ?? v }
        return out
    }

    public static func encode(_ config: Config) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try enc.encode(config)
    }

    public static func save(_ config: Config, to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(config).write(to: url, options: .atomic)
    }
}
