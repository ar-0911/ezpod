import Foundation
import AppKit
import CoreGraphics
import ApplicationServices
import EzpodCore

/// Sends keyboard shortcuts to apps with CGEvent. Needs the Accessibility permission.
final class KeySender: @unchecked Sendable {
    var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that adds ezpod to Accessibility.
    func promptForAccess() {
        guard AppDelegate.mayPrompt else { return }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    func post(_ combo: KeyCombo) {
        let src = CGEventSource(stateID: .hidSystemState)
        var flags: CGEventFlags = []
        if combo.command { flags.insert(.maskCommand) }
        if combo.shift { flags.insert(.maskShift) }
        if combo.option { flags.insert(.maskAlternate) }
        if combo.control { flags.insert(.maskControl) }
        let down = CGEvent(keyboardEventSource: src, virtualKey: combo.keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: combo.keyCode, keyDown: false)
        down?.flags = flags; up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    /// Brings `app` forward, sends the shortcut, and optionally gives focus back to the app that had it.
    func send(_ text: String, to app: NSRunningApplication, restoreFocus: Bool) async throws {
        guard let combo = KeyCombo(text) else { throw AgentError("bad shortcut \(text)") }
        guard isTrusted else {
            promptForAccess()
            throw AgentError("ezpod needs Accessibility permission (System Settings > Privacy & Security > Accessibility)")
        }
        let previous = NSWorkspace.shared.frontmostApplication
        if previous?.processIdentifier != app.processIdentifier {
            app.activate()
            for _ in 0..<15 {
                try await Task.sleep(nanoseconds: 50_000_000)
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { break }
            }
            try await Task.sleep(nanoseconds: 120_000_000)
        }
        post(combo)
        if restoreFocus, let previous, previous.processIdentifier != app.processIdentifier {
            try await Task.sleep(nanoseconds: 250_000_000)
            previous.activate()
        }
    }
}
