import Foundation
import CoreAudio
import AudioToolbox

/// Thin wrappers over the CoreAudio property API.
enum CA {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func has(_ obj: AudioObjectID, _ addr: AudioObjectPropertyAddress) -> Bool {
        var a = addr
        return AudioObjectHasProperty(obj, &a)
    }

    static func settable(_ obj: AudioObjectID, _ addr: AudioObjectPropertyAddress) -> Bool {
        var a = addr
        var s: DarwinBoolean = false
        return AudioObjectIsPropertySettable(obj, &a, &s) == noErr && s.boolValue
    }

    static func get<T>(_ obj: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var a = addr
        var v = initial
        var size = UInt32(MemoryLayout<T>.size)
        let st = AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &v)
        return st == noErr ? v : nil
    }

    @discardableResult
    static func set<T>(_ obj: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ value: T) -> Bool {
        var a = addr
        var v = value
        return AudioObjectSetPropertyData(obj, &a, 0, nil, UInt32(MemoryLayout<T>.size), &v) == noErr
    }

    static func array(_ obj: AudioObjectID, _ addr: AudioObjectPropertyAddress) -> [AudioObjectID] {
        var a = addr
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(obj, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func string(_ obj: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var a = address(selector)
        var cf: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &cf) == noErr, let s = cf?.takeRetainedValue() else { return nil }
        return s as String
    }

    static var devices: [AudioObjectID] { array(system, address(kAudioHardwarePropertyDevices)) }

    static func defaultDevice(input: Bool) -> AudioObjectID? {
        let sel = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        let id = get(system, address(sel), AudioObjectID(0))
        return (id ?? 0) == 0 ? nil : id
    }

    static func streamCount(_ dev: AudioObjectID, input: Bool) -> Int {
        array(dev, address(kAudioDevicePropertyStreams, input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput)).count
    }

    static func transport(_ dev: AudioObjectID) -> UInt32 {
        get(dev, address(kAudioDevicePropertyTransportType), UInt32(0)) ?? 0
    }

    static func isRunningSomewhere(_ dev: AudioObjectID) -> Bool {
        (get(dev, address(kAudioDevicePropertyDeviceIsRunningSomewhere), UInt32(0)) ?? 0) != 0
    }

    // Volume: prefer the virtual main volume, else the main element, else channels 1+2.
    static func volume(_ dev: AudioObjectID, input: Bool) -> Float? {
        let scope = input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        let virt = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope)
        if has(dev, virt), let v = get(dev, virt, Float32(0)) { return v }
        let main = address(kAudioDevicePropertyVolumeScalar, scope, 0)
        if has(dev, main), let v = get(dev, main, Float32(0)) { return v }
        let chans = [UInt32(1), 2].compactMap { ch -> Float32? in
            let a = address(kAudioDevicePropertyVolumeScalar, scope, ch)
            return has(dev, a) ? get(dev, a, Float32(0)) : nil
        }
        return chans.isEmpty ? nil : chans.reduce(0, +) / Float(chans.count)
    }

    @discardableResult
    static func setVolume(_ dev: AudioObjectID, input: Bool, _ value: Float) -> Bool {
        let v = max(0, min(1, value))
        let scope = input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        let virt = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope)
        if settable(dev, virt) { return set(dev, virt, Float32(v)) }
        let main = address(kAudioDevicePropertyVolumeScalar, scope, 0)
        if settable(dev, main) { return set(dev, main, Float32(v)) }
        var ok = false
        for ch in [UInt32(1), 2] {
            let a = address(kAudioDevicePropertyVolumeScalar, scope, ch)
            if settable(dev, a) { ok = set(dev, a, Float32(v)) || ok }
        }
        return ok
    }

    static func muteAddress(input: Bool) -> AudioObjectPropertyAddress {
        address(kAudioDevicePropertyMute, input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput)
    }
}
