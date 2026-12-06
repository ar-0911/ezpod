import Foundation
import AppKit
import EzpodCore

/// YouTube playing in Dia (or another Chromium browser with an AppleScript dictionary).
/// Reads the <video> element with the browser's `execute javascript`; that needs the browser's
/// "Allow JavaScript from Apple Events" setting. Without it, falls back to tab titles and the
/// YouTube keyboard shortcuts (k, j, l, f) sent to the tab.
final class BrowserMediaModule: @unchecked Sendable {
    struct Tab: Codable, Equatable {
        var title: String; var playing: Bool?; var position: Double?; var duration: Double?; var positionAt: Double; var url: String
    }
    struct State: Codable, Equatable { var app: String; var running: Bool; var jsAllowed: Bool?; var tab: Tab? }

    let hub: Hub
    let config: ConfigHolder
    let keys: KeySender
    private let lock = NSLock()
    private var jsAllowed: Bool?
    /// Window and tab index of the last YouTube tab we found.
    private var location: (w: Int, t: Int)?

    init(hub: Hub, config: ConfigHolder, keys: KeySender) { self.hub = hub; self.config = config; self.keys = keys }

    var appName: String { config.value.browser.appName }
    var app: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: config.value.browser.bundleId).first
    }

    func start() {
        hub.on("browser.media") { [self] a in
            guard let cmd = a.string("cmd") else { throw AgentError("missing cmd") }
            try await control(cmd)
            try? await Task.sleep(nanoseconds: 300_000_000)
            await poll()
        }
        every(2) { [self] in await poll() }
    }

    private var finder: String {
        """
        tell application \(Shell.asString(appName))
          set wi to 0
          repeat with w in windows
            set wi to wi + 1
            set ti to 0
            repeat with t in tabs of w
              set ti to ti + 1
              set u to URL of t
              if u contains "youtube.com/watch" or u contains "youtube.com/shorts" or u contains "music.youtube.com" then
                return (wi as string) & linefeed & (ti as string) & linefeed & u & linefeed & (title of t)
              end if
            end repeat
          end repeat
          return ""
        end tell
        """
    }

    static let readJS = #"(function(){var v=document.querySelector('video');if(!v)return '';return JSON.stringify({p:!v.paused,c:v.currentTime,d:v.duration||0,t:document.title.replace(/^\(\d+\)\s*/,'').replace(/ - YouTube( Music)?$/,'')});})()"#

    func js(_ code: String, w: Int, t: Int) async throws -> String {
        try await Shell.osascript("tell application \(Shell.asString(appName)) to execute tab \(t) of window \(w) javascript \(Shell.asString(code))", timeout: 4)
    }

    func poll() async {
        let name = appName
        guard app != nil else {
            lock.withLock { location = nil }
            hub.publish("browser", State(app: name, running: false, jsAllowed: nil, tab: nil)); return
        }
        guard let found = try? await Shell.osascript(finder, timeout: 5), !found.isEmpty else {
            lock.withLock { location = nil }
            hub.publish("browser", State(app: name, running: true, jsAllowed: lock.withLock { jsAllowed }, tab: nil)); return
        }
        let f = found.components(separatedBy: "\n")
        guard f.count >= 4, let w = Int(f[0]), let t = Int(f[1]) else { return }
        lock.withLock { location = (w, t) }
        var tab = Tab(title: f[3].replacingOccurrences(of: " - YouTube", with: ""), playing: nil, position: nil, duration: nil,
                      positionAt: Date().timeIntervalSince1970 * 1000, url: f[2])
        do {
            let out = try await js(Self.readJS, w: w, t: t)
            lock.withLock { jsAllowed = true }
            if let data = out.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                tab.playing = o["p"] as? Bool
                tab.position = o["c"] as? Double
                tab.duration = o["d"] as? Double
                if let title = o["t"] as? String, !title.isEmpty { tab.title = title }
            }
        } catch {
            lock.withLock { jsAllowed = false }
        }
        hub.publish("browser", State(app: name, running: true, jsAllowed: lock.withLock { jsAllowed }, tab: tab))
    }

    func control(_ cmd: String) async throws {
        guard let loc = lock.withLock({ location }) else { throw AgentError("no YouTube tab open in \(appName)") }
        let code: String?
        switch cmd {
        case "playpause": code = "(function(){var v=document.querySelector('video');if(!v)return 'none';if(v.paused)v.play();else v.pause();return 'ok'})()"
        case "back10": code = "(function(){var v=document.querySelector('video');if(v)v.currentTime=Math.max(0,v.currentTime-10);return 'ok'})()"
        case "fwd10": code = "(function(){var v=document.querySelector('video');if(v)v.currentTime=Math.min(v.duration||1e9,v.currentTime+10);return 'ok'})()"
        case "fullscreen": code = nil   // needs a real user gesture: always the "f" key
        default: throw AgentError("unknown command \(cmd)")
        }
        if let code, lock.withLock({ jsAllowed }) == true {
            _ = try await js(code, w: loc.w, t: loc.t)
            return
        }
        // Keyboard fallback: focus the tab, then press YouTube's own shortcut.
        let key = ["playpause": "k", "back10": "j", "fwd10": "l", "fullscreen": "f"][cmd]!
        try await Shell.osascript("""
        tell application \(Shell.asString(appName))
          set index of window \(loc.w) to 1
          focus tab \(loc.t) of window 1
        end tell
        """)
        guard let app else { throw AgentError("\(appName) is not running") }
        try await keys.send(key, to: app, restoreFocus: cmd != "fullscreen")
    }
}
