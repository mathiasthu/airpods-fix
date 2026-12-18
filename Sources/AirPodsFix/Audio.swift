import CoreAudio
import Foundation

struct AudioDevice {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let hasInput: Bool
    let hasOutput: Bool
    let isBluetooth: Bool
}

enum DefaultKind {
    case input, output, systemOutput

    var selector: AudioObjectPropertySelector {
        switch self {
        case .input: return kAudioHardwarePropertyDefaultInputDevice
        case .output: return kAudioHardwarePropertyDefaultOutputDevice
        case .systemOutput: return kAudioHardwarePropertyDefaultSystemOutputDevice
        }
    }
}

/// Thin wrappers over the CoreAudio HAL.
enum Audio {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func deviceIDs() -> [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func uint32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    static func sampleRate(_ id: AudioDeviceID) -> Double? {
        var addr = address(kAudioDevicePropertyNominalSampleRate)
        var value: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    static func hasStreams(_ id: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = address(kAudioDevicePropertyStreams, scope)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
    }

    static func device(_ id: AudioDeviceID) -> AudioDevice? {
        guard let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
        let name = string(id, kAudioObjectPropertyName) ?? uid
        let transport = uint32(id, kAudioDevicePropertyTransportType) ?? 0
        return AudioDevice(
            id: id, uid: uid, name: name,
            hasInput: hasStreams(id, scope: kAudioObjectPropertyScopeInput),
            hasOutput: hasStreams(id, scope: kAudioObjectPropertyScopeOutput),
            isBluetooth: transport == kAudioDeviceTransportTypeBluetooth
                || transport == kAudioDeviceTransportTypeBluetoothLE
        )
    }

    static func devices() -> [AudioDevice] { deviceIDs().compactMap(device) }

    static func defaultDevice(_ kind: DefaultKind) -> AudioDeviceID? {
        var addr = address(kind.selector)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    @discardableResult
    static func setDefault(_ kind: DefaultKind, _ id: AudioDeviceID) -> Bool {
        var addr = address(kind.selector)
        var value = id
        return AudioObjectSetPropertyData(system, &addr, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &value) == noErr
    }

    /// nil when the device has no mute control.
    static func inputMuted(_ id: AudioDeviceID) -> Bool? {
        var addr = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value != 0
    }

    static func setInputMuted(_ id: AudioDeviceID, _ muted: Bool) {
        var addr = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    static func name(_ id: AudioDeviceID?) -> String {
        guard let id else { return "none" }
        return string(id, kAudioObjectPropertyName) ?? "id \(id)"
    }

    /// Calls `block` on the main queue whenever the property changes. Returns a token for removal.
    @discardableResult
    static func listen(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                       scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                       _ block: @escaping () -> Void) -> AudioObjectPropertyListenerBlock {
        var addr = address(selector, scope)
        let listener: AudioObjectPropertyListenerBlock = { _, _ in block() }
        AudioObjectAddPropertyListenerBlock(object, &addr, DispatchQueue.main, listener)
        return listener
    }

    /// One-line description of the current audio routing, for the log.
    static func snapshot() -> String {
        var parts = [
            "input=\(name(defaultDevice(.input)))",
            "output=\(name(defaultDevice(.output)))",
            "system=\(name(defaultDevice(.systemOutput)))",
        ]
        for d in devices() where d.isBluetooth {
            let rate = sampleRate(d.id).map { String(format: "%.0f", $0) } ?? "?"
            let running = uint32(d.id, kAudioDevicePropertyDeviceIsRunningSomewhere) ?? 0
            let alive = uint32(d.id, kAudioDevicePropertyDeviceIsAlive) ?? 0
            let dir = d.hasOutput && d.hasInput ? "in+out" : (d.hasOutput ? "out" : "in")
            parts.append("[\(d.name) \(dir) rate=\(rate)Hz running=\(running) alive=\(alive)]")
        }
        return parts.joined(separator: " ")
    }
}
