import CoreAudio
import Foundation

/// Mutes every microphone at the CoreAudio device level, so every app and website gets silence.
/// While on, it mutes newly connected mics too and reverts anything that unmutes one.
/// Only mics this app muted are unmuted again; one the user had already muted stays muted.
final class MicMute {
    private let mutedKey = "micMuted"
    private let oursKey = "micsMutedByApp"
    private var watched = Set<AudioDeviceID>()
    private let onChange: () -> Void
    private var retriesLeft = 0
    private var retryPending = false
    private var recent: [Date] = []

    private(set) var isOn: Bool
    /// Names of mics that didn't follow: still live while mute is on, or still muted after unmuting.
    private(set) var failed: [String] = []

    /// UIDs this app muted. Kept on disk so a mic that was unplugged while muted
    /// still gets unmuted when it comes back.
    private var ours: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: oursKey) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: oursKey) }
    }

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        isOn = UserDefaults.standard.bool(forKey: mutedKey)
        Audio.listen(Audio.system, kAudioHardwarePropertyDevices) { [weak self] in self?.start() }
        start()
    }

    func set(_ on: Bool) {
        isOn = on
        UserDefaults.standard.set(on, forKey: mutedKey)
        Log.write("Mic mute: \(on ? "on" : "off")")
        start()
    }

    /// Quitting removes the muted icon, so don't leave the mics silently dead.
    /// The setting itself is kept and applies again at the next launch.
    func releaseForQuit() {
        isOn = false
        apply()
    }

    /// Applies now, with a few retries: a mic that just connected can refuse the first try.
    private func start() {
        retriesLeft = 5
        apply()
    }

    private func applyLater() {
        guard !retryPending else { return }
        retryPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            self.retryPending = false
            self.apply()
        }
    }

    /// Something unmuted a mic. Mute it right back, but slow to once a second
    /// (never give up) if something keeps fighting us.
    private func revert() {
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0) < 10 } + [now]
        if recent.count <= 10 { apply() } else { applyLater() }
    }

    private func apply() {
        let mics = Audio.devices().filter(\.hasInput)
        watch(mics)
        var stuck: [String] = []
        for mic in mics {
            if isOn {
                if Audio.inputMuted(mic.id) == false {
                    // Record it first and keep it even if the readback says no: Bluetooth mics can
                    // apply the mute late, and it must still be undone when mute is turned off.
                    ours.insert(mic.uid)
                    Audio.setInputMuted(mic.id, true)
                    Log.write("Muted \(mic.name): \(Audio.inputMuted(mic.id) == true ? "ok" : "not yet")")
                }
                if Audio.inputMuted(mic.id) != true, !isAggregate(mic.id) { stuck.append(mic.name) }
            } else if ours.contains(mic.uid) {
                Audio.setInputMuted(mic.id, false)
                let ok = Audio.inputMuted(mic.id) != true
                if ok { ours.remove(mic.uid) } else { stuck.append(mic.name) }
                Log.write("Unmuted \(mic.name): \(ok ? "ok" : "not yet")")
            }
        }
        failed = stuck
        onChange()
        if !stuck.isEmpty, retriesLeft > 0 {
            retriesLeft -= 1
            applyLater()
        }
    }

    private func watch(_ mics: [AudioDevice]) {
        watched.formIntersection(mics.map(\.id))
        for mic in mics where !watched.contains(mic.id) {
            watched.insert(mic.id)
            let id = mic.id
            Audio.listen(id, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput) { [weak self] in
                guard let self, self.isOn, Audio.inputMuted(id) != true else { return }
                self.revert()
            }
        }
    }

    /// A combined device only passes on mics that are muted on their own.
    private func isAggregate(_ id: AudioDeviceID) -> Bool {
        Audio.uint32(id, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeAggregate
    }
}
