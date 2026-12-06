import Foundation
import Testing
@testable import EzpodCore

@Suite struct ConfigTests {
    @Test func defaultsAreValid() {
        #expect(Config.default.validate().isEmpty)
        #expect(Config.default.launchers.count == 8)
        #expect(Config.default.port == 8765)
        #expect(Config.default.wifi.enabled == false)
    }

    @Test func emptyFileGivesDefaults() throws {
        #expect(try ConfigStore.decode(Data("{}".utf8)) == Config.default)
    }

    @Test func partialFileKeepsOtherDefaults() throws {
        let cfg = try ConfigStore.decode(Data(#"{"port": 9000, "weather": {"latitude": 1, "longitude": 2, "name": "X", "units": "fahrenheit"}}"#.utf8))
        #expect(cfg.port == 9000)
        #expect(cfg.weather.name == "X")
        #expect(cfg.launchers == Config.default.launchers)
        #expect(cfg.github.author == "ar-0911")
    }

    @Test func roundTripsThroughDisk() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ezpod-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("config.json")
        // First load writes the defaults.
        let (first, err) = ConfigStore.load(from: url)
        #expect(err == nil)
        #expect(first == Config.default)
        #expect(FileManager.default.fileExists(atPath: url.path))
        var changed = first
        changed.services = [.init(id: "web", name: "Web dev", command: "npm run dev", cwd: "~/code/site")]
        try ConfigStore.save(changed, to: url)
        #expect(ConfigStore.load(from: url).0 == changed)
    }

    @Test func malformedFileFallsBackWithMessage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ezpod-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("config.json")
        try Data("{ not json".utf8).write(to: url)
        let (cfg, err) = ConfigStore.load(from: url)
        #expect(cfg == Config.default)
        #expect(err != nil)
        // The broken file is left alone for the user to fix.
        #expect(try String(contentsOf: url, encoding: .utf8) == "{ not json")
    }

    @Test func validationCatchesMistakes() {
        var c = Config.default
        c.port = 80
        c.launchers.append(c.launchers[0])
        c.launchers.append(.init(id: "bad", label: "Bad", kind: "teleport", target: ""))
        c.wifi = .init(enabled: true, token: "short")
        c.weather.latitude = 200
        let problems = c.validate()
        #expect(problems.count == 5)
    }

    @Test func partialSectionsKeepTheirOtherDefaults() throws {
        let json = #"{ "port": 8799, "wifi": { "enabled": true }, "pod": { "serial": "none", "launchChrome": false } }"#
        let c = try ConfigStore.decode(Data(json.utf8))
        #expect(c.port == 8799)
        #expect(c.wifi.enabled)
        #expect(c.wifi.token == Config.default.wifi.token)
        #expect(c.pod.serial == "none")
        #expect(!c.pod.launchChrome)
        #expect(c.pod.idleSeconds == Config.default.pod.idleSeconds)
        #expect(c.launchers == Config.default.launchers)
    }
}
