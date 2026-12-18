<p align="center">
  <img src="assets/banner.svg" alt="AirPods Fix: connected, but no sound? One click brings it back." width="100%">
</p>

<p align="center">
  <img alt="macOS 13 or later" src="https://img.shields.io/badge/macOS-13%2B-1f2937?logo=apple&logoColor=white">
  <img alt="Swift 5.9" src="https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white">
  <img alt="Menu bar app" src="https://img.shields.io/badge/menu%20bar-app-5ac8fa">
  <img alt="No network access" src="https://img.shields.io/badge/network-none-30d158">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-6b7280">
</p>

Your AirPods say they're connected and the volume slider moves, but nothing plays. You open Bluetooth settings, disconnect, connect again, and the sound comes back until the next time it happens.

AirPods Fix is a small menu bar app for the Mac that does that reconnect for you with one keypress. It also checks for the problem on its own after your Mac wakes up.

## Sound familiar?

- Your AirPods (often AirPods Max) show as connected on the Mac, but there's no sound.
- It happens after the Mac wakes from sleep, after you unlock it, or when the AirPods hop over from your iPhone.
- Music suddenly sounds flat and muffled, like a phone call, when you're not on a call.
- macOS keeps moving your microphone to the AirPods, and the sound quality drops every time.
- Turning Bluetooth off and on fixes it, for a while.

## What it does

<p align="center">
  <img src="assets/menu.png" alt="The AirPods Fix panel in light and dark mode: connection status, Reconnect, Mute mic, Lock microphone to, Auto-fix broken sound, Start at login" width="660">
</p>

### Reconnect with one key

Press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>A</kbd> (Control-Option-Command-A) anywhere, or click *Reconnect* in the menu. The app disconnects your AirPods, waits for the link to drop all the way, connects them again (up to 3 tries) and puts your sound output back on them. It takes about 6 seconds.

### Auto-fix when something looks wrong

When the Mac wakes, the screen unlocks or the AirPods connect, the app runs a quick health check. If everything looks fine it does nothing. If it finds a problem, it reconnects. Automatic reconnects are at least 30 seconds apart.

### Mute the mic everywhere

Click *Mute mic* and every microphone on the Mac is muted at the system level, so it covers every app and website at once. The menu bar icon becomes a crossed-out mic while it's on. If you plug in another mic, or an app turns one back on, the app mutes it again.

### Mic lock

Pick a microphone, for example your MacBook's built-in one, and the app switches back to it whenever macOS or another app changes it. That keeps your AirPods in full-quality stereo, because they only drop into call mode when something uses their mic.

### "Sound's broken" button

It writes a snapshot of your audio setup to the log, then reconnects. Use it when you want a record of what the Mac thought was going on.

### A log of everything audio

Sleep, wake, unlock, Bluetooth connects and disconnects, output changes and sample-rate changes all go to `~/Library/Logs/AirPodsFix.log`.

The app has no Dock icon or window, makes no network connections and needs no account.

## How it works

<p align="center">
  <img src="assets/how-it-works.svg" alt="Automatic triggers run a health check. Healthy: leave the AirPods alone. Broken, or hotkey pressed: reconnect, restore the output, sound is back in about 6 seconds." width="100%">
</p>

A Mac can't hear silence, so the health check only looks at what macOS reports. It treats your AirPods as broken when:

1. Bluetooth says they're connected, but macOS has no AirPods sound output.
2. The AirPods output exists, but macOS says it isn't alive.
3. The output runs below 44.1 kHz (that's call mode) while nothing is using the AirPods mic.

If your sound drops in a way none of these catch, press the hotkey. Then please [open an issue](../../issues) with the log snapshot (see [Reporting a problem](#reporting-a-problem)) so the check can learn that case.

<details>
<summary><b>Under the hood</b></summary>

- Reconnecting uses IOBluetooth `closeConnection()` and `openConnection()` on the paired AirPods. macOS finishes tearing the link down about 2 seconds after it already reports "disconnected", and connecting again before that gets undone. So the app waits 3 seconds, then checks the link is still up 2.5 seconds after each try.
- Before reconnecting, the app notes whether your sound was going to the AirPods. Only in that case does it switch the default and system output back once they reappear (it waits up to 8 seconds). If your sound was going somewhere else, it leaves that alone.
- The mic lock is a CoreAudio listener on the default input device. When anything changes it, the app sets it back. If something keeps fighting it (more than 10 switches in 10 seconds) it backs off. If the locked mic isn't plugged in, it waits until it is.
- Muting sets CoreAudio's mute switch on every input device, and listens for new devices and for anything that flips a switch back. Unmuting only touches mics the app muted itself, so one you had already muted stays that way. The setting survives a restart.
- The hotkey is registered with Carbon's `RegisterEventHotKey`, so it needs no Accessibility permission.
- It works with the first paired device named "AirPods Max", otherwise the first with "AirPods" in its name.
- On recent macOS, AirPods Max show up as two CoreAudio devices with the same name: an input at 24 kHz and an output at 48 kHz. Bluetooth connect events also replay for devices that are already connected when the app starts, so connect triggers in the first 5 seconds are ignored.

</details>

## Install

There's no download yet. You build it yourself, which takes about a minute.

You need macOS 13 Ventura or later, and Xcode or the Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/mathiasthu/airpods-fix.git
cd airpods-fix
./scripts/build-app.sh
./scripts/install.sh
```

`install.sh` copies the app to `~/Applications/AirPods Fix.app` and starts it. If an older copy is already there, it's moved to `~/.config-backups/<date>-airpods-fix/` so you can get it back.

The headphones icon appears in your menu bar. The first time, macOS asks whether AirPods Fix may use Bluetooth. Allow it, or the app can't reconnect anything. The app also turns on *Start at login* the first time it runs; turn it off in the menu if you'd rather start it yourself.

The build is signed ad hoc (no Apple developer certificate), so macOS may ask for Bluetooth permission again after you rebuild.

## Using it

- Sound gone? Press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>A</kbd>. The menu bar icon turns into two circling arrows while it works and goes back to headphones when it's done.
- To use the Mac's mic instead of the AirPods mic: menu → *Lock microphone to* → your MacBook microphone. Choose *Off (macOS decides)* to stop.
- To mute the mic: menu → *Mute mic*. Click it again to unmute. Quitting the app also unmutes, but it remembers the setting and mutes again the next time it starts.
- To stop automatic reconnects, turn off *Auto-fix broken sound*. The hotkey still works.

## Without the app

These are the manual fixes the app automates, in case you want to try them first:

1. Reconnect: Control Center → Bluetooth → click your AirPods to disconnect, wait a few seconds, click again.
2. Get out of call mode: System Settings → Sound → Input → pick your MacBook microphone. Sound quality comes back as soon as nothing uses the AirPods mic. (macOS may switch it back later. That's what the mic lock is for.)
3. Restart Bluetooth: run `sudo pkill bluetoothd` in Terminal. macOS restarts it on its own. Every Bluetooth device drops for a few seconds, including your keyboard and mouse if they're Bluetooth.
4. Reset the AirPods as a last resort: search "reset AirPods" on [Apple Support](https://support.apple.com) and follow the steps for your model.

## Reporting a problem

When the sound drops:

1. Click *Sound's broken: log it and reconnect* in the menu.
2. Click *Open log* and copy the lines from `=== USER: sound is broken ===` down to `Reconnect done`.
3. [Open an issue](../../issues) with those lines, your macOS version, your AirPods model and whether the reconnect brought the sound back.

The log contains your AirPods' name (like "Alex's AirPods Max"). Swap it out before posting if you'd rather not share it.

## Known limits

- Tested with AirPods Max on macOS 27, on an Apple silicon MacBook Pro. Other AirPods should work but haven't been tested.
- It handles one pair: the first AirPods Max it finds, otherwise the first AirPods.
- The health check can't hear. A drop that looks normal to macOS won't trigger auto-fix, so use the hotkey.
- The mic mute is done in software and only holds while the app is running. If the app crashes or is force-quit, the mics stay muted until you open it again and unmute. If another app unmutes a mic, there can be a brief moment before it's muted again. A mic without a mute switch can't be muted: the menu bar icon turns into a warning triangle and the menu names the mic.
- No signed or notarized download yet, so you build it from source.

## Uninstall

1. In the menu, turn off *Start at login*, then choose *Quit AirPods Fix*.
2. Move `~/Applications/AirPods Fix.app` to the Bin.
3. If you also want the settings and log gone: run `defaults delete com.mathiass.airpodsfix` and delete `~/Library/Logs/AirPodsFix.log`.

## Project layout

```text
Sources/AirPodsFix/
  main.swift          app entry point
  AppDelegate.swift   menu, menu bar icon, start at login
  PanelView.swift     the panel at the top of the menu (SwiftUI)
  Reconnector.swift   health check, disconnect and reconnect, restore output
  Triggers.swift      wake, unlock and Bluetooth events, audio logging
  MicLock.swift       keeps the default input on the mic you picked
  MicMute.swift       mutes every mic and keeps them muted
  Audio.swift         CoreAudio helpers
  HotKey.swift        global Control-Option-Command-A
  Log.swift           ~/Library/Logs/AirPodsFix.log
scripts/
  build-app.sh        swift build, wraps it in AirPods Fix.app, signs ad hoc
  install.sh          copies the app to ~/Applications and starts it
  Info.plist
```

Issues and pull requests are welcome, especially log snapshots of sound drops the health check missed.

## License

[MIT](LICENSE). AirPods is a trademark of Apple Inc. This project isn't affiliated with or endorsed by Apple.
