import Foundation
import AppKit
import EzpodCore

/// Launcher tiles from config: open an app, a URL (optionally in a given app) or run a Shortcut.
final class LauncherModule: @unchecked Sendable {
    struct Tile: Codable, Equatable {
        var id: String; var label: String; var kind: String; var target: String; var color: String?
        var icon: String?; var installed: Bool
    }

    let hub: Hub
    let config: ConfigHolder
    init(hub: Hub, config: ConfigHolder) { self.hub = hub; self.config = config }

    func start() {
        hub.on("launcher.open") { [self] a in
            guard let id = a.string("id"), let tile = config.value.launchers.first(where: { $0.id == id }) else {
                throw AgentError("unknown launcher")
            }
            try await open(tile, shortcutOverride: a.string("shortcut"))
        }
        hub.on("app.open") { a in
            guard let bid = a.string("bundleId"), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) else {
                throw AgentError("app not installed")
            }
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
        publish()
        every(30) { [self] in publish() }
    }

    func publish() {
        let tiles = config.value.launchers.map { l -> Tile in
            var icon: String?
            var installed = true
            switch l.kind {
            case "app":
                installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: l.target) != nil
                icon = installed ? "/icon/bundle/\(l.target).png" : nil
            case "url":
                if let app = l.app, NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) != nil { icon = nil }
            default: break
            }
            return Tile(id: l.id, label: l.label, kind: l.kind, target: l.target, color: l.color, icon: icon, installed: installed)
        }
        hub.publish("launchers", tiles)
    }

    func open(_ l: Config.Launcher, shortcutOverride: String?) async throws {
        switch l.kind {
        case "app":
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: l.target) else {
                throw AgentError("\(l.label) is not installed")
            }
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        case "url":
            guard let url = URL(string: l.target) else { throw AgentError("bad URL") }
            if let app = l.app, let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
                _ = try await NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: .init())
            } else {
                NSWorkspace.shared.open(url)
            }
        case "shortcut":
            let name = shortcutOverride ?? l.target
            guard !name.isEmpty else { throw AgentError("pick a Shortcut") }
            try await ShortcutsModule.run(name)
        default:
            throw AgentError("nothing to open")
        }
    }
}
