import Foundation

/// The pod's timer: Focus (pomodoro-style countdown), Timer (countdown) or Stopwatch (counts up).
/// Pure value type so the agent owns it and tests can drive it with explicit clocks.
public struct TimerModel: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable, CaseIterable { case focus, timer, stopwatch }

    public var mode: Mode
    /// Countdown length in seconds for focus / timer.
    public var duration: TimeInterval
    /// Seconds accumulated before the current run started.
    public var accumulated: TimeInterval
    /// When the current run started, or nil when paused/stopped.
    public var startedAt: Date?

    public init(mode: Mode = .focus, duration: TimeInterval = 25 * 60) {
        self.mode = mode; self.duration = duration; self.accumulated = 0; self.startedAt = nil
    }

    public static func defaultDuration(_ mode: Mode) -> TimeInterval {
        switch mode { case .focus: 25 * 60; case .timer: 5 * 60; case .stopwatch: 0 }
    }

    public var isRunning: Bool { startedAt != nil }

    public func elapsed(at now: Date) -> TimeInterval {
        accumulated + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// Seconds left for countdowns (never negative); elapsed seconds for the stopwatch.
    public func displaySeconds(at now: Date) -> TimeInterval {
        mode == .stopwatch ? elapsed(at: now) : max(0, duration - elapsed(at: now))
    }

    /// 0…1 ring progress. The stopwatch fills once per minute.
    public func progress(at now: Date) -> Double {
        if mode == .stopwatch { return elapsed(at: now).truncatingRemainder(dividingBy: 60) / 60 }
        guard duration > 0 else { return 0 }
        return min(1, elapsed(at: now) / duration)
    }

    public func isFinished(at now: Date) -> Bool { mode != .stopwatch && elapsed(at: now) >= duration }

    public mutating func start(at now: Date) {
        guard startedAt == nil else { return }
        if isFinished(at: now) { accumulated = 0 }
        startedAt = now
    }

    public mutating func pause(at now: Date) {
        guard let s = startedAt else { return }
        accumulated += max(0, now.timeIntervalSince(s))
        if mode != .stopwatch { accumulated = min(accumulated, duration) }
        startedAt = nil
    }

    public mutating func reset() { accumulated = 0; startedAt = nil }

    public mutating func setMode(_ m: Mode) {
        mode = m; duration = Self.defaultDuration(m); reset()
    }

    public mutating func setDuration(_ seconds: TimeInterval) {
        duration = max(1, seconds); if mode == .stopwatch { mode = .timer }; reset()
    }

    /// Stops a countdown that ran out. Returns true the first time it is noticed.
    public mutating func settle(at now: Date) -> Bool {
        guard isRunning, isFinished(at: now) else { return false }
        accumulated = duration; startedAt = nil
        return true
    }
}
