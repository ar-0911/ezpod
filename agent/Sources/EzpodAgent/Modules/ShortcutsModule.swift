import Foundation
import EzpodCore

/// The Shortcuts app (`shortcuts list` / `shortcuts run`) and Focus modes driven by named Shortcuts.
/// macOS has no public API to set a Focus, so each mode is a Shortcut the user makes once
/// ("ezpod Focus Work" = Set Focus: Work, On; "ezpod Focus Off" = Turn Do Not Disturb Off).
final class ShortcutsModule: @unchecked Sendable {
    struct Pinned: Codable, Equatable { var label: String; var shortcut: String; var icon: String?; var available: Bool }
    struct ShortcutsState: Codable, Equatable { var all: [String]; var pinned: [Pinned] }
    struct Mode: Codable, Equatable { var label: String; var icon: String?; var available: Bool }
    struct FocusState: Codable, Equatable { var modes: [Mode]; var current: String?; var offAvailable: Bool }

    let hub: Hub
    let config: ConfigHolder
    private let lock = NSLock()
    private var names: [String] = []
    private var current: String?

    init(hub: Hub, config: ConfigHolder) { self.hub = hub; self.config = config }

    static func run(_ name: String) async throws {
        let r = await Shell.run("/usr/bin/shortcuts", ["run", name], timeout: 60)
        if !r.ok {
            let msg = r.err.trimmingCharacters(in: .whitespacesAndNewlines)
            throw AgentError(msg.isEmpty ? "Shortcut \"\(name)\" failed" : msg)
        }
    }

    func start() {
        hub.on("shortcut.run") { a in
            guard let name = a.string("name"), !name.isEmpty else { throw AgentError("missing name") }
            try await Self.run(name)
        }
        hub.on("shortcuts.refresh") { [self] _ in await refresh() }
        hub.on("focus.set") { [self] a in
            let cfg = config.value
            let mode = a.string("mode")
            if let mode, let m = cfg.focusModes.first(where: { $0.label == mode }) {
                try await Self.run(m.shortcut)
                lock.withLock { current = mode }
            } else {
                try await Self.run(cfg.focusOffShortcut)
                lock.withLock { current = nil }
            }
            publish()
        }
        Task { await refresh() }
        every(300) { [self] in await refresh() }
    }

    func refresh() async {
        let r = await Shell.run("/usr/bin/shortcuts", ["list"], timeout: 20)
        let list = r.out.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        lock.withLock { names = list }
        publish()
    }

    func publish() {
        let cfg = config.value
        let (all, cur) = lock.withLock { (names, current) }
        let set = Set(all)
        hub.publish("shortcuts", ShortcutsState(
            all: all.filter { !$0.hasPrefix("ezpod Focus") },
            pinned: cfg.shortcuts.map { Pinned(label: $0.label, shortcut: $0.shortcut, icon: $0.icon, available: set.contains($0.shortcut)) }))
        hub.publish("focus", FocusState(
            modes: cfg.focusModes.map { Mode(label: $0.label, icon: $0.icon, available: set.contains($0.shortcut)) },
            current: cur, offAvailable: set.contains(cfg.focusOffShortcut)))
    }
}
