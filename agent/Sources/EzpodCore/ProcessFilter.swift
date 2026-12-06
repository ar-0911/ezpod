import Foundation

/// One row of `ps -axo pid=,uid=,%cpu=,rss=,comm=` output.
public struct PSRow: Equatable, Sendable {
    public var pid: Int32
    public var uid: UInt32
    public var cpu: Double
    public var rssKB: Int
    public var path: String
    public init(pid: Int32, uid: UInt32, cpu: Double, rssKB: Int, path: String) {
        self.pid = pid; self.uid = uid; self.cpu = cpu; self.rssKB = rssKB; self.path = path
    }
    public var name: String { (path as NSString).lastPathComponent }
}

public enum PSParser {
    /// Parses lines of `ps -axo pid=,uid=,%cpu=,rss=,comm=`. The command may contain spaces.
    public static func parse(_ output: String) -> [PSRow] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard parts.count == 5,
                  let pid = Int32(parts[0]), let uid = UInt32(parts[1]),
                  let cpu = Double(parts[2].replacingOccurrences(of: ",", with: ".")),
                  let rss = Int(parts[3]) else { return nil }
            return PSRow(pid: pid, uid: uid, cpu: cpu, rssKB: rss, path: String(parts[4]).trimmingCharacters(in: .whitespaces))
        }
    }
}

/// Decides which processes the pod may show and kill.
///
/// Rules: only the current user's processes; never root/system (uid < 500); never anything that
/// lives in an OS location (/System, /usr, /sbin, /bin, /Library/Apple, /private/var); never the agent
/// itself, its parent, launchd (pid 1) or the kernel (pid 0).
public struct ProcessFilter: Sendable {
    public var currentUID: UInt32
    public var protectedPIDs: Set<Int32>
    public var protectedNames: Set<String>

    public static let systemPrefixes = ["/System/", "/usr/", "/sbin/", "/bin/", "/Library/Apple/",
                                        "/private/var/", "/Library/PrivilegedHelperTools/",
                                        "/Library/Developer/CommandLineTools/"]
    /// Processes that belong to the user but keep the session alive.
    public static let defaultProtectedNames: Set<String> = [
        "loginwindow", "WindowServer", "Dock", "Finder", "SystemUIServer", "ControlCenter",
        "NotificationCenter", "launchd", "ezpod", "Spotlight", "WindowManager",
    ]

    public init(currentUID: UInt32, protectedPIDs: Set<Int32>, protectedNames: Set<String> = ProcessFilter.defaultProtectedNames) {
        self.currentUID = currentUID
        self.protectedPIDs = protectedPIDs.union([0, 1])
        self.protectedNames = protectedNames
    }

    public func isSystemPath(_ path: String) -> Bool {
        if !path.hasPrefix("/") { return false }
        return Self.systemPrefixes.contains { path.hasPrefix($0) }
    }

    /// Whether the pod may list this process at all.
    public func isVisible(_ row: PSRow) -> Bool {
        guard row.uid == currentUID, row.uid >= 500 else { return false }
        guard !protectedPIDs.contains(row.pid) else { return false }
        guard !protectedNames.contains(row.name) else { return false }
        guard !isSystemPath(row.path) else { return false }
        // ps shows exited-but-unreaped processes as "(name)"; there's nothing to quit.
        if row.path.hasPrefix("(") { return false }
        // Apple's own app-bundle helpers inside /Applications are fine; XPC services of the OS are not.
        if row.path.contains("/System/Library/") { return false }
        return true
    }

    /// Whether a kill of `pid` (owned by `uid`, running `path`) is allowed.
    public func mayKill(pid: Int32, uid: UInt32, path: String) -> Bool {
        isVisible(PSRow(pid: pid, uid: uid, cpu: 0, rssKB: 0, path: path))
    }

    /// Visible background processes, excluding pids that are already shown as apps, highest CPU first.
    public func background(_ rows: [PSRow], excludingAppPIDs apps: Set<Int32>, limit: Int = 40) -> [PSRow] {
        rows.filter { isVisible($0) && !apps.contains($0.pid) && !$0.path.contains(".app/Contents/MacOS/") }
            .sorted { $0.cpu == $1.cpu ? $0.rssKB > $1.rssKB : $0.cpu > $1.cpu }
            .prefix(limit).map { $0 }
    }
}
