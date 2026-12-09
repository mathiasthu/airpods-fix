import CoreAudio
import Foundation
import IOBluetooth

/// Disconnects and reconnects the AirPods over Bluetooth, then puts the
/// audio output back on them if it was there before.
final class Reconnector {
    private(set) var busy = false
    private var lastRun = Date.distantPast
    let cooldown: TimeInterval = 30

    /// First paired device named "AirPods Max", else any "AirPods".
    func headphones() -> IOBluetoothDevice? {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.first { ($0.name ?? "").localizedCaseInsensitiveContains("AirPods Max") }
            ?? paired.first { ($0.name ?? "").localizedCaseInsensitiveContains("AirPods") }
    }

    var isConnected: Bool { headphones()?.isConnected() ?? false }

    /// Returns why the AirPods audio looks broken, or nil if it looks healthy.
    /// Only checks things the Mac can actually see; it cannot hear silence.
    func problem() -> String? {
        guard isConnected else { return nil }
        let airpods = Audio.devices().filter { $0.isBluetooth && $0.name.localizedCaseInsensitiveContains("AirPods") }
        guard let out = airpods.first(where: \.hasOutput) else {
            return "Bluetooth is connected but macOS has no AirPods sound output"
        }
        if Audio.uint32(out.id, kAudioDevicePropertyDeviceIsAlive) == 0 {
            return "AirPods sound output is not alive"
        }
        // Below 44.1 kHz means call mode. Fine during a real call (mic in use), broken otherwise.
        if let rate = Audio.sampleRate(out.id), rate < 44_100 {
            let micInUse = airpods.contains { $0.hasInput && Audio.uint32($0.id, kAudioDevicePropertyDeviceIsRunningSomewhere) == 1 }
            if !micInUse { return String(format: "AirPods stuck in call mode (%.0f Hz) with no call", rate) }
        }
        return nil
    }

    /// Automatic triggers: reconnect only if something looks wrong, and outside the cooldown.
    func autoReconnect(reason: String) {
        guard isConnected else { return }
        guard let problem = problem() else {
            Log.write("Auto-check (\(reason)): looks healthy, leaving AirPods alone")
            return
        }
        guard Date().timeIntervalSince(lastRun) > cooldown else {
            Log.write("Auto-check (\(reason)): \(problem), but skipped: cooldown")
            return
        }
        Log.write("Auto-check (\(reason)): \(problem)")
        reconnect(reason: reason)
    }

    func reconnect(reason: String, done: (() -> Void)? = nil) {
        guard !busy else { return }
        guard let device = headphones() else {
            Log.write("Reconnect (\(reason)): no paired AirPods found")
            done?()
            return
        }
        busy = true
        lastRun = Date()

        // If sound was going to the AirPods, remember it so we can put it back after.
        // If it was going elsewhere, leave macOS's choice alone.
        let output = Audio.defaultDevice(.output).flatMap(Audio.device)
        let outputUID = output?.isBluetooth == true ? output?.uid : nil
        let system = Audio.defaultDevice(.systemOutput).flatMap(Audio.device)
        let systemUID = system?.isBluetooth == true ? system?.uid : nil
        Log.write("Reconnect (\(reason)) start. \(Audio.snapshot())")

        DispatchQueue.global(qos: .userInitiated).async {
            if device.isConnected() {
                let r = device.closeConnection()
                Log.write("closeConnection -> \(r)")
                // Wait for the link to actually drop (max 5s).
                for _ in 0..<50 where device.isConnected() { usleep(100_000) }
            }
            // The baseband link finishes tearing down ~2s after isConnected() turns false.
            // Opening earlier gets undone by that late disconnect, so wait it out.
            usleep(3_000_000)
            for attempt in 1...3 {
                let result = device.openConnection()
                Log.write("openConnection attempt \(attempt) -> \(result)")
                // Confirm the link is still up a moment later, not just at return.
                usleep(2_500_000)
                if device.isConnected() { break }
                Log.write("Link not up after attempt \(attempt)")
                usleep(1_000_000)
            }

            DispatchQueue.main.async {
                self.restoreOutput(outputUID: outputUID, systemUID: systemUID, attempt: 0) {
                    self.busy = false
                    self.lastRun = Date()
                    Log.write("Reconnect done. \(Audio.snapshot())")
                    done?()
                }
            }
        }
    }

    /// Polls up to ~8s for the output device to reappear, then makes it the default again.
    private func restoreOutput(outputUID: String?, systemUID: String?, attempt: Int, done: @escaping () -> Void) {
        let devices = Audio.devices()
        let out = devices.first { $0.uid == outputUID && $0.hasOutput }
        if let out {
            if Audio.defaultDevice(.output) != out.id { Audio.setDefault(.output, out.id) }
            if let sys = devices.first(where: { $0.uid == systemUID && $0.hasOutput }),
               Audio.defaultDevice(.systemOutput) != sys.id {
                Audio.setDefault(.systemOutput, sys.id)
            }
            done()
        } else if outputUID == nil || attempt >= 16 {
            if outputUID != nil { Log.write("Output device did not come back within 8s") }
            done()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.restoreOutput(outputUID: outputUID, systemUID: systemUID, attempt: attempt + 1, done: done)
            }
        }
    }
}
