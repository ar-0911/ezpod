import Foundation
import EzpodCore

/// Pull requests and their checks (`gh api graphql`, using the local gh login), configured local
/// services run as child processes, and Docker containers (docker CLI).
final class DevModule: @unchecked Sendable {
    struct PR: Codable, Equatable {
        var repo: String; var number: Int; var title: String; var status: String; var url: String
        var updatedAt: String; var draft: Bool; var review: String?; var additions: Int; var deletions: Int
    }
    struct PRState: Codable, Equatable { var items: [PR]; var error: String?; var updatedAt: Double }
    struct Svc: Codable, Equatable { var id: String; var name: String; var kind: String; var running: Bool; var detail: String? }
    struct SvcState: Codable, Equatable { var items: [Svc]; var docker: String }

    let hub: Hub
    let config: ConfigHolder
    private let lock = NSLock()
    private var children: [String: pid_t] = [:]
    private var dockerStatus = "missing"
    private var containers: [Svc] = []

    init(hub: Hub, config: ConfigHolder) { self.hub = hub; self.config = config }

    func start() {
        hub.on("dev.refresh") { [self] _ in await refreshPRs() }
        hub.on("service.toggle") { [self] a in
            guard let id = a.string("id") else { throw AgentError("missing id") }
            try await toggle(id, on: a.bool("on"))
        }
        every(Double(max(30, config.value.github.refreshSeconds))) { [self] in await refreshPRs() }
        every(5) { [self] in await refreshServices() }
    }

    // MARK: pull requests

    static let query = """
    query($q: String!) { search(query: $q, type: ISSUE, first: 12) { nodes { ... on PullRequest {
      number title url state isDraft updatedAt reviewDecision additions deletions
      repository { nameWithOwner }
      commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
    } } } }
    """

    static func status(state: String, rollup: String?) -> String {
        switch state {
        case "MERGED": return "merged"
        case "CLOSED": return "closed"
        default:
            switch rollup {
            case "SUCCESS": return "passing"
            case "PENDING", "EXPECTED": return "running"
            case "FAILURE", "ERROR": return "failed"
            default: return "open"
            }
        }
    }

    func refreshPRs() async {
        guard let gh = Shell.which("gh") else {
            hub.publish("dev.prs", PRState(items: [], error: "GitHub CLI (gh) is not installed", updatedAt: Date().timeIntervalSince1970 * 1000)); return
        }
        let gcfg = config.value.github
        var q = "is:pr author:\(gcfg.author) archived:false sort:updated-desc"
        for r in gcfg.repos { q += " repo:\(r)" }
        let r = await Shell.run(gh, ["api", "graphql", "-f", "query=\(Self.query)", "-f", "q=\(q)"], timeout: 30)
        guard r.ok, let data = r.out.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nodes = ((root["data"] as? [String: Any])?["search"] as? [String: Any])?["nodes"] as? [[String: Any]] else {
            let msg = r.err.contains("auth") ? "Run `gh auth login` on the Mac" : "Could not load pull requests"
            hub.publish("dev.prs", PRState(items: [], error: msg, updatedAt: Date().timeIntervalSince1970 * 1000)); return
        }
        let prs = nodes.compactMap { n -> PR? in
            guard let num = n["number"] as? Int, let title = n["title"] as? String else { return nil }
            let rollup = ((((n["commits"] as? [String: Any])?["nodes"] as? [[String: Any]])?.first?["commit"] as? [String: Any])?["statusCheckRollup"] as? [String: Any])?["state"] as? String
            return PR(repo: (n["repository"] as? [String: Any])?["nameWithOwner"] as? String ?? "",
                      number: num, title: title, status: Self.status(state: n["state"] as? String ?? "", rollup: rollup),
                      url: n["url"] as? String ?? "", updatedAt: n["updatedAt"] as? String ?? "",
                      draft: n["isDraft"] as? Bool ?? false, review: n["reviewDecision"] as? String,
                      additions: n["additions"] as? Int ?? 0, deletions: n["deletions"] as? Int ?? 0)
        }
        hub.publish("dev.prs", PRState(items: prs, error: nil, updatedAt: Date().timeIntervalSince1970 * 1000))
    }

    // MARK: services

    private func isAlive(_ pid: pid_t) -> Bool {
        var status: Int32 = 0
        let r = waitpid(pid, &status, WNOHANG)   // reaps the child if it exited
        return r == 0
    }

    func toggle(_ id: String, on: Bool?) async throws {
        if id.hasPrefix("docker:") {
            let name = String(id.dropFirst("docker:".count))
            guard let docker = Shell.which("docker") else { throw AgentError("docker is not installed") }
            let running = lock.withLock { containers.first { $0.id == id }?.running ?? false }
            let want = on ?? !running
            let r = await Shell.run(docker, [want ? "start" : "stop", name], timeout: 60)
            if !r.ok { throw AgentError(r.err.trimmingCharacters(in: .whitespacesAndNewlines)) }
            await refreshServices(); return
        }
        guard let svc = config.value.services.first(where: { $0.id == id }) else { throw AgentError("unknown service") }
        let pid = lock.withLock { children[id] }
        let running = pid.map(isAlive) ?? false
        let want = on ?? !running
        if want && !running { try startService(svc) }
        if !want, running, let pid { stopService(id: id, pid: pid) }
        try? await Task.sleep(nanoseconds: 300_000_000)
        await refreshServices()
    }

    private func startService(_ svc: Config.Service) throws {
        let logDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ezpod")
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let logPath = logDir.appendingPathComponent("service-\(svc.id).log").path
        let cwd = (svc.cwd ?? "~").replacingOccurrences(of: "~", with: FileManager.default.homeDirectoryForCurrentUser.path, options: .anchored)

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        // New process group so stopping kills the whole tree (npm -> node -> ...).
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP))
        posix_spawnattr_setpgroup(&attr, 0)
        var fa: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fa)
        defer { posix_spawn_file_actions_destroy(&fa) }
        posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&fa, 1, logPath, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        posix_spawn_file_actions_adddup2(&fa, 1, 2)
        posix_spawn_file_actions_addchdir_np(&fa, cwd)
        let args = ["/bin/zsh", "-lc", svc.command]
        var env = Shell.environment.map { "\($0.key)=\($0.value)" }
        var cargs = args.map { strdup($0) } + [nil]
        var cenv = env.map { strdup($0) } + [nil]
        defer { cargs.forEach { free($0) }; cenv.forEach { free($0) }; env.removeAll() }
        var pid: pid_t = 0
        let rc = posix_spawn(&pid, "/bin/zsh", &fa, &attr, &cargs, &cenv)
        guard rc == 0 else { throw AgentError("could not start \(svc.name): \(String(cString: strerror(rc)))") }
        lock.withLock { children[svc.id] = pid }
        Log.info("service \(svc.id) started (pid \(pid))")
    }

    private func stopService(id: String, pid: pid_t) {
        Darwin.kill(-pid, SIGTERM)
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { [self] in
            if isAlive(pid) { Darwin.kill(-pid, SIGKILL); _ = isAlive(pid) }
        }
        Log.info("service \(id) stopped")
    }

    /// Stops every service ezpod started (on quit).
    func stopAll() {
        let all = lock.withLock { children }
        for (id, pid) in all where isAlive(pid) {
            Darwin.kill(-pid, SIGTERM)
            Log.info("service \(id) stopped on quit")
        }
    }

    func refreshServices() async {
        let cfg = config.value
        var items: [Svc] = cfg.services.map { s in
            let pid = lock.withLock { children[s.id] }
            return Svc(id: s.id, name: s.name, kind: "command", running: pid.map(isAlive) ?? false, detail: s.detail ?? s.command)
        }
        var dstatus = "missing"
        var dItems: [Svc] = []
        if cfg.docker.enabled, let docker = Shell.which("docker") {
            let r = await Shell.run(docker, ["ps", "-a", "--format", "{{.Names}}\t{{.State}}\t{{.Image}}\t{{.Status}}"], timeout: 8)
            if r.ok {
                dstatus = "ok"
                for line in r.out.split(separator: "\n") {
                    let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                    guard f.count >= 4 else { continue }
                    if !cfg.docker.containers.isEmpty && !cfg.docker.containers.contains(f[0]) { continue }
                    dItems.append(Svc(id: "docker:\(f[0])", name: f[0], kind: "docker", running: f[1] == "running", detail: "\(f[2]) · \(f[3])"))
                }
            } else {
                dstatus = "notRunning"
            }
        } else if !cfg.docker.enabled {
            dstatus = "disabled"
        }
        lock.withLock { containers = dItems; dockerStatus = dstatus }
        items += dItems
        hub.publish("dev.services", SvcState(items: items, docker: dstatus))
    }
}
