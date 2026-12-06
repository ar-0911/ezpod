import Testing
@testable import EzpodCore

@Suite struct AccessoryBatteryTests {
    @Test func parsesAccessoriesAndSkipsInternalBattery() {
        // Shapes taken from IOPSGetPowerSourceDescription on a MacBook Air with an XM5, keyboard and mouse attached.
        let descs: [[String: Any]] = [
            ["Type": "InternalBattery", "Name": "InternalBattery-0", "Current Capacity": 80, "Max Capacity": 100],
            ["Type": "Accessory Source", "Name": "WH-1000XM5", "Current Capacity": 50, "Max Capacity": 100, "Is Present": true],
            ["Type": "Accessory Source", "Name": "Aditya’s Magic Keyboard", "Current Capacity": 94, "Max Capacity": 100],
            ["Type": "Accessory Source", "Name": "Odd scale", "Current Capacity": 3, "Max Capacity": 4],
            ["Type": "Accessory Source", "Name": "No level"],
            ["Type": "Accessory Source", "Current Capacity": 10],
        ]
        let out = AccessoryBattery.parse(descs)
        #expect(out == ["WH-1000XM5": 50, "Aditya’s Magic Keyboard": 94, "Odd scale": 75])
    }

    @Test func emptyInputGivesNothing() {
        #expect(AccessoryBattery.parse([]).isEmpty)
    }
}
