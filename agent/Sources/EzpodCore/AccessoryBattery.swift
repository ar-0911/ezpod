import Foundation

/// Battery levels of Bluetooth accessories, from IOPowerSources descriptions (what `pmset -g accps` prints).
/// The Sony WH-1000XM5 reports here over HFP even though system_profiler shows no battery for it.
public enum AccessoryBattery {
    /// Maps power-source descriptions to `name -> percent`, skipping the Mac's own battery.
    public static func parse(_ descriptions: [[String: Any]]) -> [String: Int] {
        var out: [String: Int] = [:]
        for d in descriptions {
            guard (d["Type"] as? String) != "InternalBattery",
                  let name = d["Name"] as? String, !name.isEmpty,
                  let cur = d["Current Capacity"] as? Int else { continue }
            let max = d["Max Capacity"] as? Int ?? 100
            let pct = max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : cur
            out[name] = Swift.max(0, Swift.min(100, pct))
        }
        return out
    }
}
