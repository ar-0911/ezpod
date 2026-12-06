import Foundation
import EventKit
import EzpodCore

/// Next (and current) calendar event through EventKit. Needs Calendars access (full access on macOS 14+).
final class CalendarModule: @unchecked Sendable {
    struct Event: Codable, Equatable {
        var title: String; var start: Double; var end: Double; var location: String?; var color: String?; var joinUrl: String?
    }
    struct State: Codable, Equatable { var access: String; var next: Event?; var current: Event? }

    let hub: Hub
    let store = EKEventStore()
    private let lock = NSLock()
    private var latest = State(access: "unknown", next: nil, current: nil)

    init(hub: Hub) { self.hub = hub }

    var currentEvent: Event? { lock.withLock { latest.current } }

    func start(requestAccess: Bool) {
        hub.on("calendar.requestAccess") { [self] _ in await request() }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: nil) { [self] _ in refresh() }
        if requestAccess { Task { await request() } } else { refresh() }
        every(60) { [self] in refresh() }
    }

    func request() async {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .notDetermined {
            _ = try? await store.requestFullAccessToEvents()
        }
        refresh()
    }

    static func accessString(_ s: EKAuthorizationStatus) -> String {
        switch s {
        case .fullAccess, .authorized: return "granted"
        case .writeOnly: return "writeOnly"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "notDetermined"
        @unknown default: return "unknown"
        }
    }

    static func joinURL(_ e: EKEvent) -> String? {
        let hay = [e.url?.absoluteString, e.location, e.notes].compactMap { $0 }.joined(separator: " ")
        let patterns = [#"https://[\w.-]*zoom\.us/j/[^\s>"]+"#, #"https://meet\.google\.com/[a-z\-]+"#,
                        #"https://teams\.microsoft\.com/l/meetup-join/[^\s>"]+"#]
        for p in patterns {
            if let r = hay.range(of: p, options: .regularExpression) { return String(hay[r]) }
        }
        return nil
    }

    func refresh() {
        let status = EKEventStore.authorizationStatus(for: .event)
        var state = State(access: Self.accessString(status), next: nil, current: nil)
        if status == .fullAccess || status == .authorized {
            let now = Date()
            let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-6 * 3600), end: now.addingTimeInterval(36 * 3600), calendars: nil)
            let events = store.events(matching: pred)
                .filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled }
                .filter { ev in
                    // Skip events I declined.
                    !(ev.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined }
                }
                .sorted { $0.startDate < $1.startDate }
            func map(_ e: EKEvent) -> Event {
                var hex: String?
                if let c = e.calendar.cgColor, let comps = c.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components, comps.count >= 3 {
                    hex = String(format: "#%02X%02X%02X", Int(comps[0] * 255), Int(comps[1] * 255), Int(comps[2] * 255))
                }
                return Event(title: e.title ?? "Busy", start: e.startDate.timeIntervalSince1970 * 1000, end: e.endDate.timeIntervalSince1970 * 1000,
                             location: e.location, color: hex, joinUrl: Self.joinURL(e))
            }
            state.current = events.first { $0.startDate <= now }.map(map)
            state.next = events.first { $0.startDate > now }.map(map)
        }
        lock.withLock { latest = state }
        hub.publish("calendar", state)
    }
}
