import Foundation
import Testing
@testable import EzpodCore

@Suite struct ProcessFilterTests {
    let me: UInt32 = 501
    var filter: ProcessFilter { ProcessFilter(currentUID: me, protectedPIDs: [4242]) }

    @Test func parsesPSOutputWithSpacesInPaths() {
        let out = """
          1     0   0.0  12345 /sbin/launchd
        812   501  12.5 204800 /Applications/Visual Studio Code.app/Contents/MacOS/Electron
        900   501   0,3   1024 node
        bad line
        """
        let rows = PSParser.parse(out)
        #expect(rows.count == 3)
        #expect(rows[1].path == "/Applications/Visual Studio Code.app/Contents/MacOS/Electron")
        #expect(rows[1].name == "Electron")
        #expect(rows[2].cpu == 0.3)
    }

    @Test func hidesRootAndOtherUsers() {
        #expect(!filter.isVisible(PSRow(pid: 50, uid: 0, cpu: 1, rssKB: 1, path: "/opt/homebrew/bin/redis-server")))
        #expect(!filter.isVisible(PSRow(pid: 51, uid: 502, cpu: 1, rssKB: 1, path: "/opt/homebrew/bin/node")))
        #expect(!filter.isVisible(PSRow(pid: 52, uid: 88, cpu: 1, rssKB: 1, path: "/usr/sbin/whatever")))
    }

    @Test func hidesSystemPathsAndProtectedProcesses() {
        #expect(!filter.isVisible(PSRow(pid: 60, uid: me, cpu: 1, rssKB: 1, path: "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock")))
        #expect(!filter.isVisible(PSRow(pid: 61, uid: me, cpu: 1, rssKB: 1, path: "/usr/libexec/trustd")))
        #expect(!filter.isVisible(PSRow(pid: 62, uid: me, cpu: 1, rssKB: 1, path: "/Applications/Foo.app/Contents/MacOS/loginwindow")))
        #expect(!filter.isVisible(PSRow(pid: 4242, uid: me, cpu: 1, rssKB: 1, path: "/Users/me/ezpod.app/Contents/MacOS/ezpod")))
        #expect(!filter.isVisible(PSRow(pid: 1, uid: me, cpu: 1, rssKB: 1, path: "/sbin/launchd")))
    }

    @Test func hidesExitedProcesses() {
        #expect(!filter.isVisible(PSRow(pid: 80, uid: me, cpu: 5, rssKB: 0, path: "(adb)")))
    }

    @Test func showsUserProcesses() {
        #expect(filter.isVisible(PSRow(pid: 70, uid: me, cpu: 1, rssKB: 1, path: "/opt/homebrew/bin/node")))
        #expect(filter.isVisible(PSRow(pid: 71, uid: me, cpu: 1, rssKB: 1, path: "node")))
        #expect(filter.mayKill(pid: 70, uid: me, path: "/opt/homebrew/bin/node"))
        #expect(!filter.mayKill(pid: 70, uid: 0, path: "/opt/homebrew/bin/node"))
    }

    @Test func backgroundListExcludesAppsAndSortsByCPU() {
        let rows = [
            PSRow(pid: 10, uid: me, cpu: 1, rssKB: 10, path: "/opt/homebrew/bin/node"),
            PSRow(pid: 11, uid: me, cpu: 50, rssKB: 10, path: "/Applications/Spotify.app/Contents/MacOS/Spotify"),
            PSRow(pid: 12, uid: me, cpu: 9, rssKB: 10, path: "/usr/local/bin/python3"),
            PSRow(pid: 13, uid: me, cpu: 9, rssKB: 99, path: "/Users/me/bin/tool"),
            PSRow(pid: 14, uid: 0, cpu: 99, rssKB: 10, path: "/opt/homebrew/bin/root-thing"),
            PSRow(pid: 15, uid: me, cpu: 3, rssKB: 10, path: "/Applications/Helper.app/Contents/MacOS/Helper"),
        ]
        let bg = filter.background(rows, excludingAppPIDs: [11], limit: 10)
        #expect(bg.map(\.pid) == [13, 10])
    }

    @Test func timerCountsDownAndPauses() {
        var t = TimerModel(mode: .timer, duration: 60)
        let t0 = Date(timeIntervalSince1970: 1000)
        t.start(at: t0)
        #expect(t.displaySeconds(at: t0.addingTimeInterval(15)) == 45)
        t.pause(at: t0.addingTimeInterval(20))
        #expect(!t.isRunning)
        #expect(t.displaySeconds(at: t0.addingTimeInterval(500)) == 40)
        t.start(at: t0.addingTimeInterval(100))
        #expect(t.progress(at: t0.addingTimeInterval(110)) == 0.5)
        let first = t.settle(at: t0.addingTimeInterval(200))
        let second = t.settle(at: t0.addingTimeInterval(201))
        #expect(first)
        #expect(!second)
        #expect(t.displaySeconds(at: t0.addingTimeInterval(300)) == 0)
        // Starting a finished countdown restarts it.
        t.start(at: t0.addingTimeInterval(400))
        #expect(t.displaySeconds(at: t0.addingTimeInterval(400)) == 60)
    }

    @Test func stopwatchCountsUp() {
        var t = TimerModel(); t.setMode(.stopwatch)
        let t0 = Date(timeIntervalSince1970: 0)
        t.start(at: t0)
        #expect(t.displaySeconds(at: t0.addingTimeInterval(90)) == 90)
        #expect(t.progress(at: t0.addingTimeInterval(90)) == 0.5)
        #expect(!t.isFinished(at: t0.addingTimeInterval(1e6)))
        t.reset()
        #expect(t.displaySeconds(at: t0.addingTimeInterval(90)) == 0)
    }
}
