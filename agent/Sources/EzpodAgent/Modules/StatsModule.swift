import Foundation
import Darwin
import IOKit.ps
import EzpodCore

/// CPU, memory, battery and network throughput with 60-sample histories.
/// No temperature: Apple silicon only exposes it through private SMC/HID sensors.
final class StatsModule: @unchecked Sendable {
    struct Battery: Codable, Equatable {
        var present: Bool; var percent: Int; var charging: Bool; var pluggedIn: Bool; var minutesLeft: Int?
    }
    struct State: Codable, Equatable {
        var cpu: Double; var cpuHistory: [Double]
        var memUsed: Int64; var memTotal: Int64; var memHistory: [Double]
        var netDown: Double; var netUp: Double; var downHistory: [Double]; var upHistory: [Double]
        var cores: Int
    }

    let hub: Hub
    private var prevTicks: [UInt32]?
    private var prevNet: (rx: UInt64, tx: UInt64, at: Date)?
    private var cpuH: [Double] = [], memH: [Double] = [], downH: [Double] = [], upH: [Double] = []

    init(hub: Hub) { self.hub = hub }

    func start() {
        let q = DispatchQueue(label: "ezpod.stats")
        @Sendable func tick() {
            q.async { [self] in
                hub.publish("stats", sample())
                hub.publish("battery", battery())
            }
        }
        tick()
        every(1) { tick() }
    }

    private func push(_ arr: inout [Double], _ v: Double) {
        arr.append(v); if arr.count > 60 { arr.removeFirst(arr.count - 60) }
    }

    func cpuUsage() -> Double {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return 0 }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        var ticks: [UInt32] = []
        for i in 0..<Int(infoCount) { ticks.append(UInt32(bitPattern: info[i])) }
        defer { prevTicks = ticks }
        guard let prev = prevTicks, prev.count == ticks.count else { return 0 }
        var busy: UInt64 = 0, total: UInt64 = 0
        let n = Int(CPU_STATE_MAX)
        for c in 0..<Int(count) {
            for s in 0..<n {
                let d = UInt64(ticks[c * n + s] &- prev[c * n + s])
                total += d
                if s != Int(CPU_STATE_IDLE) { busy += d }
            }
        }
        return total == 0 ? 0 : Double(busy) / Double(total) * 100
    }

    func memory() -> (used: Int64, total: Int64) {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        guard r == KERN_SUCCESS else { return (0, total) }
        let page = Int64(vm_kernel_page_size)
        // Same as Activity Monitor's "Memory Used": app memory + wired + compressed.
        let app = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
        let used = (app + Int64(stats.wire_count) + Int64(stats.compressor_page_count)) * page
        return (max(0, used), total)
    }

    func network() -> (rx: UInt64, tx: UInt64) {
        var rx: UInt64 = 0, tx: UInt64 = 0
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return (0, 0) }
        defer { freeifaddrs(ifap) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = p {
            let ifa = cur.pointee
            let name = String(cString: ifa.ifa_name)
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK), name.hasPrefix("en"),
               let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self) {
                rx += UInt64(data.pointee.ifi_ibytes)
                tx += UInt64(data.pointee.ifi_obytes)
            }
            p = ifa.ifa_next
        }
        return (rx, tx)
    }

    func sample() -> State {
        let cpu = (cpuUsage() * 10).rounded() / 10
        let mem = memory()
        let net = network()
        let now = Date()
        var down = 0.0, up = 0.0
        if let prev = prevNet {
            let dt = max(0.1, now.timeIntervalSince(prev.at))
            // if_data counters are 32-bit per interface and wrap; treat a drop as a wrap.
            let drx = net.rx >= prev.rx ? net.rx - prev.rx : 0
            let dtx = net.tx >= prev.tx ? net.tx - prev.tx : 0
            down = Double(drx) / dt; up = Double(dtx) / dt
        }
        prevNet = (net.rx, net.tx, now)
        push(&cpuH, cpu)
        push(&memH, mem.total > 0 ? Double(mem.used) / Double(mem.total) * 100 : 0)
        push(&downH, down); push(&upH, up)
        return State(cpu: cpu, cpuHistory: cpuH, memUsed: mem.used, memTotal: mem.total, memHistory: memH.map { ($0 * 10).rounded() / 10 },
                     netDown: down.rounded(), netUp: up.rounded(), downHistory: downH.map { $0.rounded() }, upHistory: upH.map { $0.rounded() },
                     cores: ProcessInfo.processInfo.activeProcessorCount)
    }

    func battery() -> Battery {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return Battery(present: false, percent: 100, charging: false, pluggedIn: true, minutesLeft: nil)
        }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let tte = d[kIOPSTimeToEmptyKey] as? Int
            return Battery(present: true, percent: max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : cur,
                           charging: charging, pluggedIn: plugged, minutesLeft: (tte ?? -1) > 0 ? tte : nil)
        }
        return Battery(present: false, percent: 100, charging: false, pluggedIn: true, minutesLeft: nil)
    }
}
