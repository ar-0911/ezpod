import Foundation
import AppKit
import EzpodCore

/// Focus / Timer / Stopwatch, owned by the agent so every pod shows the same clock.
final class TimerModule: @unchecked Sendable {
    struct State: Codable, Equatable {
        var mode: String; var running: Bool; var duration: Double; var elapsed: Double; var at: Double; var finishedAt: Double?
    }

    let hub: Hub
    private let lock = NSLock()
    private var model = TimerModel()
    private var finishedAt: Date?

    init(hub: Hub) { self.hub = hub }

    func start() {
        hub.on("timer.mode") { [self] a in
            guard let m = a.string("mode").flatMap(TimerModel.Mode.init(rawValue:)) else { throw AgentError("bad mode") }
            mutate { $0.setMode(m) }
        }
        hub.on("timer.start") { [self] _ in mutate { $0.start(at: Date()) } }
        hub.on("timer.pause") { [self] _ in mutate { $0.pause(at: Date()) } }
        hub.on("timer.toggle") { [self] _ in mutate { m in m.isRunning ? m.pause(at: Date()) : m.start(at: Date()) } }
        hub.on("timer.reset") { [self] _ in mutate { $0.reset() } }
        hub.on("timer.set") { [self] a in
            guard let s = a.double("seconds"), s > 0 else { throw AgentError("bad duration") }
            mutate { $0.setDuration(s) }
        }
        publish()
        every(0.5) { [self] in
            let done = lock.withLock { () -> Bool in
                let d = model.settle(at: Date()); if d { finishedAt = Date() }; return d
            }
            if done { NSSound(named: "Glass")?.play(); publish() }
        }
    }

    private func mutate(_ f: (inout TimerModel) -> Void) {
        lock.withLock { f(&model); finishedAt = nil }
        publish()
    }

    func publish() {
        let now = Date()
        let s = lock.withLock {
            State(mode: model.mode.rawValue, running: model.isRunning, duration: model.duration,
                  elapsed: model.elapsed(at: now), at: now.timeIntervalSince1970 * 1000,
                  finishedAt: finishedAt.map { $0.timeIntervalSince1970 * 1000 })
        }
        hub.publish("timer", s)
    }
}
