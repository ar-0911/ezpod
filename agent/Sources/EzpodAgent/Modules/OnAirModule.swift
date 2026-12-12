import Foundation
import AppKit
import CoreMediaIO
import CoreAudio
import EzpodCore

/// On-air detection (camera via CoreMediaIO, mic via CoreAudio "running somewhere") and meeting controls
/// sent as each meeting app's own keyboard shortcuts.
final class OnAirModule: @unchecked Sendable {
    struct Supports: Codable, Equatable { var mute: Bool; var camera: Bool; var share: Bool; var leave: Bool }
    struct State: Codable, Equatable {
        var active: Bool; var camera: Bool; var mic: Bool; var since: Double?; var app: String?; var title: String?
        var supports: Supports; var micMuted: Bool
    }

    let hub: Hub
    let config: ConfigHolder
    let keys: KeySender
    let audio: AudioModule
    let calendar: CalendarModule
    let browser: BrowserMediaModule
    private let lock = NSLock()
    private var since: Date?
    /// Where the last browser meeting tab was found: which browser, and its window and tab index.
    private var meetTab: (browser: BrowserRef, w: Int, t: Int)?

    struct BrowserRef: Equatable { var name: String; var bundleId: String }
    /// Chromium browsers with an AppleScript tab dictionary. A Meet call can be in any of them,
    /// not only the configured one (e.g. Dia as the main browser, Brave as a fallback).
    static let knownBrowsers: [BrowserRef] = [
        .init(name: "Dia", bundleId: "company.thebrowser.dia"),
        .init(name: "Brave Browser", bundleId: "com.brave.Browser"),
        .init(name: "Google Chrome", bundleId: "com.google.Chrome"),
        .init(name: "Arc", bundleId: "company.thebrowser.Browser"),
        .init(name: "Microsoft Edge", bundleId: "com.microsoft.edgemac"),
    ]

    /// Running browsers to search, the configured one first.
    func runningBrowsers() -> [BrowserRef] {
        let configured = BrowserRef(name: browser.appName, bundleId: config.value.browser.bundleId)
        var seen = Set<String>(), out: [BrowserRef] = []
        for b in [configured] + Self.knownBrowsers where !b.bundleId.isEmpty && seen.insert(b.bundleId).inserted {
            if !NSRunningApplication.runningApplications(withBundleIdentifier: b.bundleId).isEmpty { out.append(b) }
        }
        return out
    }

    init(hub: Hub, config: ConfigHolder, keys: KeySender, audio: AudioModule, calendar: CalendarModule, browser: BrowserMediaModule) {
        self.hub = hub; self.config = config; self.keys = keys; self.audio = audio; self.calendar = calendar; self.browser = browser
    }

    func start() {
        for action in ["mute", "camera", "share", "leave"] {
            hub.on("meeting.\(action)") { [self] _ in try await meeting(action) }
        }
        every(1) { [self] in await publish() }
    }

    static func cameraLive() -> Bool {
        var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                             mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                             mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &size) == 0, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, size, &used, &ids) == 0 else { return false }
        for id in ids {
            var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                              mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                              mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
            var running: UInt32 = 0
            var u: UInt32 = 0
            if CMIOObjectGetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &u, &running) == 0, running != 0 { return true }
        }
        return false
    }

    static func micLive() -> Bool {
        CA.devices.contains { CA.streamCount($0, input: true) > 0 && CA.isRunningSomewhere($0) }
    }

    /// Finds the meeting app: a running native app from config, else a Meet tab in the browser.
    func detectApp() async -> Config.MeetingApp? {
        let apps = config.value.meetingApps
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let running = apps.filter { !$0.bundleId.isEmpty && !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleId).isEmpty }
        if let f = running.first(where: { $0.bundleId == front }) { return f }
        // A meeting tab next: Zoom and Teams often stay open in the background without a call,
        // while a Meet tab is usually only open during one.
        for app in apps where app.bundleId.isEmpty {
            if let needle = app.urlContains, let loc = await findTab(containing: needle) {
                lock.withLock { meetTab = loc }
                return app
            }
        }
        lock.withLock { meetTab = nil }
        // Zoom/Teams before Slack/FaceTime, which are often open without a call.
        if let r = running.first(where: { $0.name == "Zoom" || $0.name == "Teams" }) { return r }
        return running.first
    }

    func findTab(containing needle: String) async -> (browser: BrowserRef, w: Int, t: Int)? {
        for b in runningBrowsers() {
            if let loc = await findTab(containing: needle, in: b) { return (b, loc.w, loc.t) }
        }
        return nil
    }

    func findTab(containing needle: String, in b: BrowserRef) async -> (w: Int, t: Int)? {
        let s = """
        tell application \(Shell.asString(b.name))
          set wi to 0
          repeat with w in windows
            set wi to wi + 1
            set ti to 0
            repeat with t in tabs of w
              set ti to ti + 1
              if (URL of t) contains \(Shell.asString(needle)) then return (wi as string) & "," & (ti as string)
            end repeat
          end repeat
          return ""
        end tell
        """
        guard let out = try? await Shell.osascript(s, timeout: 4) else { return nil }
        let p = out.split(separator: ",").compactMap { Int($0) }
        return p.count == 2 ? (p[0], p[1]) : nil
    }

    private var lastApp: Config.MeetingApp?
    private var appCheckedAt = Date.distantPast

    func publish() async {
        let cam = Self.cameraLive(), mic = Self.micLive()
        let active = cam || mic
        var app: Config.MeetingApp?
        if active {
            // Looking for a Meet tab costs an AppleScript round trip; do it every 5 s at most.
            if Date().timeIntervalSince(appCheckedAt) > 5 { lastApp = await detectApp(); appCheckedAt = Date() }
            app = lastApp
        } else { lastApp = nil; appCheckedAt = .distantPast }
        let start: Date? = lock.withLock {
            if active { if since == nil { since = Date() } } else { since = nil }
            return since
        }
        let isMeet = app?.bundleId.isEmpty == true
        let sup = Supports(mute: true, camera: isMeet || !(app?.camera.isEmpty ?? true),
                           share: isMeet || !(app?.share.isEmpty ?? true), leave: isMeet || !(app?.leave.isEmpty ?? true))
        let title = active ? (calendar.currentEvent?.title) : nil
        hub.publish("onair", State(active: active, camera: cam, mic: mic, since: start.map { $0.timeIntervalSince1970 * 1000 },
                                   app: app?.name ?? (active ? "Mic or camera in use" : nil), title: title, supports: sup,
                                   micMuted: audio.micMuted))
    }

    static let meetJS: [String: String] = [
        "mute": #"(function(){var b=document.querySelector('[aria-label*="microphone" i][role="button"],button[aria-label*="microphone" i]');if(b){b.click();return 'ok'}return 'none'})()"#,
        "camera": #"(function(){var b=document.querySelector('[aria-label*="camera" i][role="button"],button[aria-label*="camera" i]');if(b){b.click();return 'ok'}return 'none'})()"#,
        "share": #"(function(){var b=document.querySelector('button[aria-label*="Share screen" i],button[aria-label*="Present now" i]');if(b){b.click();return 'ok'}return 'none'})()"#,
        "leave": #"(function(){var b=document.querySelector('button[aria-label*="Leave call" i]');if(b){b.click();return 'ok'}return 'none'})()"#,
    ]

    func meeting(_ action: String) async throws {
        let app = await detectApp()
        guard let app else {
            if action == "mute" { try audio.setMic(muted: nil); return }
            throw AgentError("no meeting app found")
        }
        if app.bundleId.isEmpty {
            // Google Meet in the browser: click its buttons with JavaScript, else use its shortcuts.
            guard let loc = lock.withLock({ meetTab }) else { throw AgentError("Meet tab not found") }
            let name = Shell.asString(loc.browser.name)
            var jsError: Error?
            if let js = Self.meetJS[action] {
                do {
                    if try await Shell.osascript("tell application \(name) to execute tab \(loc.t) of window \(loc.w) javascript \(Shell.asString(js))") == "ok" { return }
                } catch { jsError = error }
            }
            let combo = ["mute": app.mute, "camera": app.camera, "share": app.share, "leave": app.leave][action] ?? ""
            guard !combo.isEmpty,
                  let b = NSRunningApplication.runningApplications(withBundleIdentifier: loc.browser.bundleId).first else {
                if jsError != nil {
                    throw AgentError("turn on View > Developer > Allow JavaScript from Apple Events in \(loc.browser.name)")
                }
                throw AgentError("\(app.name) has no shortcut for \(action)")
            }
            // Dia selects a tab with `focus`; Chrome, Brave and Edge with the window's active tab index.
            let select = loc.browser.bundleId == "company.thebrowser.dia"
                ? "focus tab \(loc.t) of window 1" : "set active tab index of window 1 to \(loc.t)"
            try await Shell.osascript("tell application \(name)\nset index of window \(loc.w) to 1\n\(select)\nend tell")
            try await keys.send(combo, to: b, restoreFocus: true)
            return
        }
        let combo = ["mute": app.mute, "camera": app.camera, "share": app.share, "leave": app.leave][action] ?? ""
        if combo.isEmpty {
            if action == "mute" { try audio.setMic(muted: nil); return }
            throw AgentError("\(app.name) has no shortcut for \(action)")
        }
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleId).first else {
            throw AgentError("\(app.name) is not running")
        }
        try await keys.send(combo, to: running, restoreFocus: action != "share")
        if action == "leave" && app.name == "Zoom" {
            // Zoom asks to confirm; Return picks "Leave Meeting".
            try? await Task.sleep(nanoseconds: 500_000_000)
            try await keys.send("return", to: running, restoreFocus: true)
        }
    }
}
