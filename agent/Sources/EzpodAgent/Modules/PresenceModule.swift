import Foundation
import CoreGraphics
import EzpodCore

/// Mac keyboard/mouse activity. The pod wakes on activity and goes ambient on idle; when a phone is
/// attached over adb, its screen brightness follows (bright while you work, dim when idle).
final class PresenceModule: @unchecked Sendable {
    struct State: Codable, Equatable { var active: Bool; var idleSeconds: Int; var ambientAfter: Int; var lastActive: Double }

    let hub: Hub
    let config: ConfigHolder
    let adb: AdbWatcher
    private var wasActive: Bool?
    private var lastActive = Date()

    init(hub: Hub, config: ConfigHolder, adb: AdbWatcher) { self.hub = hub; self.config = config; self.adb = adb }

    static func idleSeconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    func start() {
        hub.on("pod.wake") { [self] _ in await setPhoneBrightness(active: true) }
        every(1) { [self] in
            let cfg = config.value.pod
            let idle = Self.idleSeconds()
            let active = idle < Double(cfg.idleSeconds)
            if idle < 2 { lastActive = Date() }
            // Publish only on transitions (plus a coarse idle counter) so the pod isn't spammed.
            hub.publish("presence", State(active: active, idleSeconds: Int(idle) / 10 * 10, ambientAfter: cfg.idleSeconds,
                                          lastActive: lastActive.timeIntervalSince1970 * 1000))
            if wasActive != active {
                wasActive = active
                await setPhoneBrightness(active: active)
            }
        }
    }

    func setPhoneBrightness(active: Bool) async {
        let cfg = config.value.pod
        guard let level = active ? cfg.brightnessActive : cfg.brightnessIdle else { return }
        await adb.shell(["settings", "put", "system", "screen_brightness_mode", "0"])
        await adb.shell(["settings", "put", "system", "screen_brightness", String(max(0, min(255, level)))])
    }
}
