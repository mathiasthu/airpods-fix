import AppKit
import CoreAudio
import IOBluetooth

/// Watches for wake, unlock and Bluetooth connect events, and logs audio
/// changes on Bluetooth devices so a sound drop can be diagnosed later.
final class Triggers: NSObject {
    private let onTrigger: (String) -> Void
    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [IOBluetoothUserNotification] = []
    private var watched = Set<AudioDeviceID>()
    private let started = Date()

    init(onTrigger: @escaping (String) -> Void) {
        self.onTrigger = onTrigger
        super.init()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(didUnlock), name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)

        connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(btConnected(_:device:)))

        Audio.listen(Audio.system, kAudioHardwarePropertyDefaultOutputDevice) {
            Log.write("Default output changed: \(Audio.snapshot())")
        }
        Audio.listen(Audio.system, kAudioHardwarePropertyDevices) { [weak self] in
            self?.watchBluetoothDevices()
        }
        watchBluetoothDevices()
    }

    @objc private func willSleep() { Log.write("Mac going to sleep") }

    @objc private func didWake() {
        Log.write("Mac woke. \(Audio.snapshot())")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.onTrigger("wake") }
    }

    @objc private func didUnlock() {
        Log.write("Screen unlocked. \(Audio.snapshot())")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.onTrigger("unlock") }
    }

    @objc private func btConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let name = device.name ?? device.addressString ?? "?"
        Log.write("Bluetooth connected: \(name)")
        if let n = device.register(forDisconnectNotification: self, selector: #selector(btDisconnected(_:device:))) {
            disconnectNotes.append(n)
        }
        // Registration replays already-connected devices at launch; don't reconnect for those.
        if name.localizedCaseInsensitiveContains("AirPods"), Date().timeIntervalSince(started) > 5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.onTrigger("connect") }
        }
    }

    @objc private func btDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        Log.write("Bluetooth disconnected: \(device.name ?? device.addressString ?? "?")")
        note.unregister()
        disconnectNotes.removeAll { $0 === note }
    }

    /// Log sample-rate, running and alive changes on Bluetooth audio devices.
    private func watchBluetoothDevices() {
        let present = Audio.devices().filter(\.isBluetooth)
        watched = watched.intersection(present.map(\.id))
        for d in present where !watched.contains(d.id) {
            watched.insert(d.id)
            let id = d.id, name = d.name
            Audio.listen(id, kAudioDevicePropertyNominalSampleRate) {
                Log.write("\(name) sample rate -> \(Audio.sampleRate(id).map { String(format: "%.0f", $0) } ?? "?") Hz")
            }
            Audio.listen(id, kAudioDevicePropertyDeviceIsRunningSomewhere) {
                Log.write("\(name) running -> \(Audio.uint32(id, kAudioDevicePropertyDeviceIsRunningSomewhere) ?? 0)")
            }
            Audio.listen(id, kAudioDevicePropertyDeviceIsAlive) {
                Log.write("\(name) alive -> \(Audio.uint32(id, kAudioDevicePropertyDeviceIsAlive) ?? 0)")
            }
            Log.write("Watching \(name)")
        }
    }
}
