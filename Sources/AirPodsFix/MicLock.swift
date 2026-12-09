import CoreAudio
import Foundation

/// Keeps the system default input on one chosen microphone.
/// The lock only changes from the app's menu; any other switch is reverted.
/// If the locked mic is not present, nothing happens until it comes back.
final class MicLock {
    private let key = "lockedMicUID"
    private var recent: [Date] = []

    var lockedUID: String? {
        didSet {
            UserDefaults.standard.set(lockedUID, forKey: key)
            Log.write("Mic lock set to: \(lockedUID ?? "off")")
            enforce(reason: "lock changed")
        }
    }

    init() {
        lockedUID = UserDefaults.standard.string(forKey: key)
        Audio.listen(Audio.system, kAudioHardwarePropertyDefaultInputDevice) { [weak self] in
            self?.enforce(reason: "input changed")
        }
        Audio.listen(Audio.system, kAudioHardwarePropertyDevices) { [weak self] in
            self?.enforce(reason: "devices changed")
        }
        enforce(reason: "startup")
    }

    func enforce(reason: String) {
        guard let uid = lockedUID,
              let target = Audio.devices().first(where: { $0.uid == uid && $0.hasInput }) else { return }
        let current = Audio.defaultDevice(.input)
        guard current != target.id else { return }

        // Back off if something keeps fighting us (more than 10 reverts in 10 seconds).
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0) < 10 } + [now]
        guard recent.count <= 10 else {
            Log.write("Mic lock: too many switches in 10s, skipping this one")
            return
        }

        let ok = Audio.setDefault(.input, target.id)
        Log.write("Mic lock (\(reason)): input was \(Audio.name(current)), set back to \(target.name) \(ok ? "ok" : "FAILED")")
    }
}
