import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var micLock: MicLock!
    private var micMute: MicMute!
    private let reconnector = Reconnector()
    private var triggers: Triggers!
    private var hotKey: HotKey!
    private let panel = PanelModel()
    private var panelView: NSHostingView<PanelView>!
    private var brokenItem: NSMenuItem!

    private let autoKey = "autoReconnect"
    private var autoReconnect: Bool {
        get { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: autoKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("AirPods Fix started. \(Audio.snapshot())")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setIcon(working: false)
        micLock = MicLock()
        micMute = MicMute { [weak self] in self?.refresh() }
        buildMenu()
        refresh()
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

    private func refresh() {
        setIcon(working: reconnector.busy)
        updatePanel()
    }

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
            refresh()
            waitUntilIdle()
        }
    }

    private func waitUntilIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.refresh()
            if self.reconnector.busy { self.waitUntilIdle() }
        }
    }

    private func reconnectNow(reason: String) {
        runReconnect { reconnector.reconnect(reason: reason) }
    }

    @objc private func soundBrokenClicked() {
        Log.write("=== USER: sound is broken === \(Audio.snapshot())")
        reconnectNow(reason: "sound broken")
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

    /// A native menu whose first item is the SwiftUI panel, so macOS still handles
    /// the background, the position and closing.
    private func buildMenu() {
        panel.onReconnect = { [weak self] in self?.reconnectNow(reason: "menu") }
        panel.onToggleMute = { [weak self] in
            guard let self else { return }
            self.micMute.set(!self.micMute.isOn)
        }
        panel.onLockMic = { [weak self] uid in
            self?.micLock.lockedUID = uid
            self?.updatePanel()
        }
        panel.onToggleAutoFix = { [weak self] in
            self?.autoReconnect.toggle()
            self?.updatePanel()
        }
        panel.onToggleLogin = { [weak self] in
            self?.setLaunchAtLogin(SMAppService.mainApp.status != .enabled)
            self?.updatePanel()
        }

        panelView = NSHostingView(rootView: PanelView(model: panel))
        let panelItem = NSMenuItem()
        panelItem.view = panelView
        menu.addItem(panelItem)
        menu.addItem(.separator())

        brokenItem = NSMenuItem(title: "Sound's broken: log it and reconnect",
                                action: #selector(soundBrokenClicked), keyEquivalent: "")
        brokenItem.target = self
        menu.addItem(brokenItem)

        let log = NSMenuItem(title: "Open log", action: #selector(openLog), keyEquivalent: "")
        log.target = self
        menu.addItem(log)

        let quitItem = NSMenuItem(title: "Quit AirPods Fix", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updatePanel() }

    private func updatePanel() {
        // MicMute can report a change before the menu exists.
        guard panelView != nil else { return }
        let inputs = Audio.devices().filter(\.hasInput)
        let muted = micMute.isOn

        panel.deviceName = reconnector.headphones()?.name ?? "No AirPods paired"
        panel.connected = reconnector.isConnected
        panel.reconnecting = reconnector.busy
        panel.muted = muted
        panel.warnings = micMute.failed.map {
            muted ? "Still live, can't be muted: \($0)" : "Still muted, couldn't unmute: \($0)"
        }
        panel.mics = inputs.map {
            .init(id: $0.uid, name: $0.name,
                  symbol: $0.isBluetooth ? "headphones" : $0.uid.hasPrefix("BuiltIn") ? "laptopcomputer" : "mic.fill")
        }
        panel.lockedMic = micLock.lockedUID
        panel.lockedMicMissing = micLock.lockedUID.map { uid in !inputs.contains { $0.uid == uid } } ?? false
        panel.autoFix = autoReconnect
        panel.startAtLogin = SMAppService.mainApp.status == .enabled

        brokenItem.action = reconnector.busy ? nil : #selector(soundBrokenClicked)
        panelView.layoutSubtreeIfNeeded()
        panelView.setFrameSize(panelView.fittingSize)
    }
}
