import Foundation
import AppKit
import EzpodCore

/// Running apps (NSWorkspace) and the current user's background processes (ps).
/// Root/system processes and ezpod itself are never listed or killed (see ProcessFilter).
final class ProcessesModule: @unchecked Sendable {
    struct Item: Codable, Equatable {
        var pid: Int32; var name: String; var kind: String; var bundleId: String?; var icon: String?
        var cpu: Double; var mem: Int64; var path: String?
    }
    struct State: Codable, Equatable { var apps: [Item]; var background: [Item]; var top: [Item] }

    let hub: Hub
    let filter: ProcessFilter
    private let selfPID = getpid()

    init(hub: Hub) {
        self.hub = hub
        self.filter = ProcessFilter(currentUID: getuid(), protectedPIDs: [getpid(), getppid()])
    }

    func start() {
        hub.on("process.quit") { [self] a in try await kill(a, force: false) }
        hub.on("process.forceQuit") { [self] a in try await kill(a, force: true) }
        every(2) { [self] in await publish() }
    }

    /// `ps` rows with the real executable path (ps's `comm` is sometimes just argv[0], e.g. "sleep").
    func rows() async -> [PSRow] {
        let r = await Shell.run("/bin/ps", ["-axo", "pid=,uid=,%cpu=,rss=,comm="], timeout: 5)
        return PSParser.parse(r.out).map { row in
            var row = row
            if let p = Self.executablePath(row.pid) { row.path = p }
            return row
        }
    }

    static func executablePath(_ pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(cString: buf) : nil
    }

    func snapshot() async -> State {
        let rows = await rows()
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != selfPID && !$0.isTerminated
        }
        var appItems: [Item] = []
        var appPIDs = Set<Int32>()
        for app in apps {
            let pid = app.processIdentifier
            appPIDs.insert(pid)
            let bundlePath = app.bundleURL?.path ?? ""
            // Sum the app's own helpers (Electron/Chromium renderers etc.) into the app row.
            let mine = rows.filter { $0.pid == pid || (!bundlePath.isEmpty && $0.path.hasPrefix(bundlePath + "/")) }
            let cpu = mine.reduce(0) { $0 + $1.cpu }
            let mem = mine.reduce(Int64(0)) { $0 + Int64($1.rssKB) * 1024 }
            let protected = bundlePath.hasPrefix("/System/") || filter.protectedNames.contains(app.localizedName ?? "")
            appItems.append(Item(pid: pid, name: app.localizedName ?? "App", kind: protected ? "System" : "App",
                                 bundleId: app.bundleIdentifier, icon: "/icon/app/\(pid).png",
                                 cpu: (cpu * 10).rounded() / 10, mem: mem, path: bundlePath))
        }
        appItems.sort { $0.cpu == $1.cpu ? $0.mem > $1.mem : $0.cpu > $1.cpu }
        let bg = filter.background(rows, excludingAppPIDs: appPIDs, limit: 40).map {
            Item(pid: $0.pid, name: $0.name, kind: "Background", bundleId: nil, icon: nil,
                 cpu: ($0.cpu * 10).rounded() / 10, mem: Int64($0.rssKB) * 1024, path: $0.path)
        }
        let top = (appItems.filter { $0.kind == "App" } + bg).sorted { $0.cpu > $1.cpu }.prefix(3).map { $0 }
        return State(apps: appItems, background: bg, top: top)
    }

    func publish() async { hub.publish("processes", await snapshot()) }

    private func kill(_ a: ActionArgs, force: Bool) async throws {
        guard let raw = a.int("pid") else { throw AgentError("missing pid") }
        let pid = Int32(raw)
        guard pid != selfPID else { throw AgentError("ezpod will not quit itself") }
        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
            let path = app.bundleURL?.path ?? ""
            if path.hasPrefix("/System/") || filter.protectedNames.contains(app.localizedName ?? "") {
                throw AgentError("\(app.localizedName ?? "This app") is part of macOS and cannot be quit from the pod")
            }
            let ok = force ? app.forceTerminate() : app.terminate()
            if !ok { throw AgentError("\(app.localizedName ?? "The app") refused to quit") }
        } else {
            // Re-check ownership and location right before signalling.
            guard let row = await rows().first(where: { $0.pid == pid }) else { throw AgentError("process \(pid) is gone") }
            guard filter.mayKill(pid: row.pid, uid: row.uid, path: row.path) else {
                throw AgentError("\(row.name) is a system process and cannot be killed from the pod")
            }
            if Darwin.kill(pid, force ? SIGKILL : SIGTERM) != 0 { throw AgentError(String(cString: strerror(errno))) }
        }
        try? await Task.sleep(nanoseconds: 400_000_000)
        await publish()
    }
}
