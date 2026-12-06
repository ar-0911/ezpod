import Foundation
import AppKit
import EzpodCore

/// Spotify through its AppleScript dictionary. "Like" has no AppleScript command, so it sends
/// Spotify's own Save-to-Liked-Songs shortcut (⌥⇧B) and returns focus to the previous app.
final class SpotifyModule: @unchecked Sendable {
    struct Track: Codable, Equatable { var title: String; var artist: String; var art: String? }
    struct State: Codable, Equatable {
        var running: Bool
        var state: String = "stopped"
        var title: String = ""
        var artist: String = ""
        var album: String = ""
        var art: String?
        var duration: Double = 0
        var position: Double = 0
        var positionAt: Double = 0
        var shuffle: Bool = false
        var repeating: Bool = false
        var liked: Bool?
        var id: String = ""
        var history: [Track] = []
    }

    static let bundleId = "com.spotify.client"
    let hub: Hub
    let keys: KeySender
    private let lock = NSLock()
    private var last = State(running: false)
    private var history: [Track] = []
    private var likedIds = Set<String>()

    init(hub: Hub, keys: KeySender) { self.hub = hub; self.keys = keys }

    var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleId).isEmpty }

    func start() {
        func cmd(_ name: String, _ script: String) {
            hub.on(name) { [self] _ in
                guard isRunning else { throw AgentError("Spotify is not running") }
                try await Shell.osascript("tell application \"Spotify\" to \(script)")
                await poll()
            }
        }
        cmd("spotify.playpause", "playpause")
        cmd("spotify.next", "next track")
        cmd("spotify.previous", "previous track")
        hub.on("spotify.seek") { [self] a in
            guard isRunning, let pos = a.double("position") else { throw AgentError("Spotify is not running") }
            try await Shell.osascript("tell application \"Spotify\" to set player position to \(String(format: "%.2f", pos))")
            await poll()
        }
        hub.on("spotify.shuffle") { [self] a in
            guard isRunning else { throw AgentError("Spotify is not running") }
            let on = a.bool("on") ?? !lock.withLock { last.shuffle }
            try await Shell.osascript("tell application \"Spotify\" to set shuffling to \(on)")
            await poll()
        }
        hub.on("spotify.repeat") { [self] a in
            guard isRunning else { throw AgentError("Spotify is not running") }
            let on = a.bool("on") ?? !lock.withLock { last.repeating }
            try await Shell.osascript("tell application \"Spotify\" to set repeating to \(on)")
            await poll()
        }
        hub.on("spotify.like") { [self] _ in
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleId).first else {
                throw AgentError("Spotify is not running")
            }
            try await keys.send("opt+shift+b", to: app, restoreFocus: true)
            lock.withLock {
                let id = last.id
                if likedIds.contains(id) { likedIds.remove(id) } else { likedIds.insert(id) }
            }
            await poll()
        }
        hub.on("spotify.open") { _ in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleId) else { throw AgentError("Spotify is not installed") }
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
        every(1) { [self] in await poll() }
    }

    private static let script = """
    tell application "Spotify"
      set t to current track
      set out to (player state as string) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t)
      set out to out & linefeed & (artwork url of t) & linefeed & (duration of t) & linefeed & (player position as string)
      set out to out & linefeed & shuffling & linefeed & repeating & linefeed & (id of t)
      return out
    end tell
    """

    func poll() async {
        guard isRunning else {
            let s = lock.withLock { () -> State in last = State(running: false, history: history); return last }
            hub.publish("spotify", s); return
        }
        guard let out = try? await Shell.osascript(Self.script, timeout: 5) else { return }
        let f = out.components(separatedBy: "\n")
        guard f.count >= 10 else { return }
        var s = State(running: true)
        s.state = f[0]
        s.title = f[1]; s.artist = f[2]; s.album = f[3]
        s.art = f[4].isEmpty || f[4] == "missing value" ? nil : f[4]
        s.duration = (Double(f[5]) ?? 0) / 1000
        s.position = Double(f[6].replacingOccurrences(of: ",", with: ".")) ?? 0
        s.positionAt = Date().timeIntervalSince1970 * 1000
        s.shuffle = f[7] == "true"
        s.repeating = f[8] == "true"
        s.id = f[9]
        let snapshot: State = lock.withLock {
            if !last.id.isEmpty, last.id != s.id, !last.title.isEmpty {
                history.removeAll { $0.title == last.title && $0.artist == last.artist }
                history.insert(Track(title: last.title, artist: last.artist, art: last.art), at: 0)
                history = Array(history.prefix(6))
            }
            s.history = history
            s.liked = likedIds.contains(s.id) ? true : nil
            last = s
            return s
        }
        // Position changes every second; round so unchanged playback still dedupes well enough.
        hub.publish("spotify", snapshot)
    }
}
