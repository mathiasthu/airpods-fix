import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var micLock: MicLock!
    private var micMute: MicMute!
    private let reconnector = Reconnector()
    private var triggers: Triggers!
    private var hotKey: HotKey!

    private let autoKey = "autoReconnect"
    private var autoReconnect: Bool {
        get { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: autoKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("AirPods Fix started. \(Audio.snapshot())")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setIcon(working: false)
        menu.delegate = self
        statusItem.menu = menu

        micLock = MicLock()
        micMute = MicMute { [weak self] in self?.refreshIcon() }
        refreshIcon()
        triggers = Triggers { [weak self] reason in
            guard let self, self.autoReconnect else { return }
            self.runReconnect { self.reconnector.autoReconnect(reason: reason) }
        }
        hotKey = HotKey { [weak self] in self?.reconnectNow(reason: "hotkey") }

        // Start at login on first launch; afterwards the menu toggle decides.
        if !UserDefaults.standard.bool(forKey: "didSetupLogin") {
            UserDefaults.standard.set(true, forKey: "didSetupLogin")
            setLaunchAtLogin(true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) { micMute.releaseForQuit() }

    // MARK: Actions

    private func refreshIcon() { setIcon(working: reconnector.busy) }

    private func setIcon(working: Bool) {
        let muted = micMute?.isOn == true
        let stuck = micMute?.failed.isEmpty == false
        let symbol = working ? "arrow.triangle.2.circlepath"
            : stuck ? "exclamationmark.triangle.fill"
            : muted ? "mic.slash.fill" : "airpodsmax"
        let label = stuck ? "AirPods Fix: a microphone did not follow the mute setting"
            : muted ? "AirPods Fix: microphone muted" : "AirPods Fix"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: "AirPods Fix")
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    private func runReconnect(_ start: () -> Void) {
        start()
        if reconnector.busy {
            setIcon(working: true)
            waitUntilIdle()
        }
    }

    private func waitUntilIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            if self.reconnector.busy { self.waitUntilIdle() } else { self.setIcon(working: false) }
        }
    }

    private func reconnectNow(reason: String) {
        runReconnect { reconnector.reconnect(reason: reason) }
    }

    @objc private func reconnectClicked() { reconnectNow(reason: "menu") }

    @objc private func soundBrokenClicked() {
        Log.write("=== USER: sound is broken === \(Audio.snapshot())")
        reconnectNow(reason: "sound broken")
    }

    @objc private func lockMic(_ sender: NSMenuItem) {
        micLock.lockedUID = sender.representedObject as? String
    }

    @objc private func toggleMute() { micMute.set(!micMute.isOn) }

    @objc private func toggleAuto() { autoReconnect.toggle() }

    @objc private func toggleLogin() {
        setLaunchAtLogin(SMAppService.mainApp.status != .enabled)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            Log.write("Start at login: \(on)")
        } catch {
            Log.write("Start at login change failed: \(error.localizedDescription)")
        }
    }

    @objc private func openLog() { NSWorkspace.shared.open(Log.url) }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let name = reconnector.headphones()?.name ?? "No AirPods paired"
        let state = reconnector.isConnected ? "connected" : "not connected"
        let header = NSMenuItem(title: "\(name): \(state)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let reconnect = NSMenuItem(title: reconnector.busy ? "Reconnecting…" : "Reconnect AirPods",
                                   action: reconnector.busy ? nil : #selector(reconnectClicked), keyEquivalent: "a")
        reconnect.keyEquivalentModifierMask = [.control, .option, .command]
        reconnect.target = self
        menu.addItem(reconnect)

        let broken = NSMenuItem(title: "Sound's broken: log it and reconnect",
                                action: reconnector.busy ? nil : #selector(soundBrokenClicked), keyEquivalent: "")
        broken.target = self
        menu.addItem(broken)
        menu.addItem(.separator())

        let mute = NSMenuItem(title: "Mute microphone for all apps", action: #selector(toggleMute), keyEquivalent: "")
        mute.target = self
        mute.state = micMute.isOn ? .on : .off
        menu.addItem(mute)
        for name in micMute.failed {
            let title = micMute.isOn ? "Still live, can't be muted: \(name)" : "Still muted, couldn't unmute: \(name)"
            let warning = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            warning.isEnabled = false
            warning.indentationLevel = 1
            menu.addItem(warning)
        }
        menu.addItem(.separator())

        let micHeader = NSMenuItem(title: "Lock microphone to", action: nil, keyEquivalent: "")
        micHeader.isEnabled = false
        menu.addItem(micHeader)

        let off = NSMenuItem(title: "Off (macOS decides)", action: #selector(lockMic(_:)), keyEquivalent: "")
        off.target = self
        off.representedObject = nil
        off.state = micLock.lockedUID == nil ? .on : .off
        off.indentationLevel = 1
        menu.addItem(off)

        let inputs = Audio.devices().filter(\.hasInput)
        for d in inputs {
            let item = NSMenuItem(title: d.name, action: #selector(lockMic(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = d.uid
            item.state = micLock.lockedUID == d.uid ? .on : .off
            item.indentationLevel = 1
            menu.addItem(item)
        }
        if let uid = micLock.lockedUID, !inputs.contains(where: { $0.uid == uid }) {
            let missing = NSMenuItem(title: "Locked mic not connected (waiting)", action: nil, keyEquivalent: "")
            missing.state = .on
            missing.isEnabled = false
            missing.indentationLevel = 1
            menu.addItem(missing)
        }
        menu.addItem(.separator())

        let auto = NSMenuItem(title: "Auto-fix if sound looks broken (wake, unlock, connect)",
                              action: #selector(toggleAuto), keyEquivalent: "")
        auto.target = self
        auto.state = autoReconnect ? .on : .off
        menu.addItem(auto)

        let login = NSMenuItem(title: "Start at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        let log = NSMenuItem(title: "Open log", action: #selector(openLog), keyEquivalent: "")
        log.target = self
        menu.addItem(log)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit AirPods Fix", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }
}
