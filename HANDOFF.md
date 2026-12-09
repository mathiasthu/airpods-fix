# AirPods Fix HANDOFF

## State (2026-12-09, v1.0.0)
Menu bar agent (LSUIElement, `com.mathiass.airpodsfix`) for the AirPods Max "connected but silent" problem on the Mac. install.sh installs to `~/Applications/AirPods Fix.app`. On the owner's Mac a second copy also sits in `/Applications/AirPods Fix.app`, and that one is the copy running (checked 2026-12-09). Start at login on (SMAppService).

Features:
- Reconnect AirPods: menu item or hotkey Control-Option-Command-A. IOBluetooth `closeConnection`, wait 3 s, `openConnection` (up to 3 tries), then put the default output back on the AirPods if it was there before.
- "Sound's broken": logs a snapshot of the audio state, then reconnects.
- Mic lock: pick a mic in the menu; CoreAudio listener sets the default input back whenever anything else changes it. Stored by device UID in UserDefaults (`lockedMicUID`). If the locked mic is absent it waits. Locked to `BuiltInMicrophoneDevice` (MacBook mic) on 2026-12-09.
- Auto-fix: on wake, unlock and AirPods connect, it runs a health check and reconnects only if something looks broken (no AirPods output device while Bluetooth is connected, output not alive, or output below 44.1 kHz with no mic in use). Otherwise it logs "looks healthy" and does nothing. 30 s cooldown.
- Log: `~/Library/Logs/AirPodsFix.log` (wake/sleep/unlock, Bluetooth connect and disconnect, default output changes, sample rate, running and alive changes on Bluetooth audio devices).

Files: `Sources/AirPodsFix/{main,AppDelegate,Audio,MicLock,Reconnector,Triggers,HotKey,Log}.swift`, `scripts/{build-app,install}.sh`, `scripts/Info.plist`. Build: `./scripts/build-app.sh && ./scripts/install.sh`. install.sh moves the old app to `~/.config-backups/<date>-airpods-fix/` (no deletes).

Audio defaults before first run: `~/.config-backups/2026-12-09-airpods-fix/audio-defaults-before.txt` (input, output and system were all AirPods Max).

## Verified (2026-12-09)
- Mic lock: forcing the input to the AirPods with SwitchAudioSource got reverted to the MacBook mic within milliseconds (log shows it).
- Reconnect via hotkey: about 6.5 s, AirPods came back, output and system output restored to the AirPods, input stayed on the MacBook mic.
- Confirmed by ear that sound works after the test reconnects (2026-12-09).
- Health check: the connect event after a reconnect logged "looks healthy, leaving AirPods alone".

## NOT verified
- The real fault has not been captured yet. Not known: which signature (if any) the health check sees when the sound actually drops, or whether a reconnect fixes that state. Next time it happens: click "Sound's broken" and read the `=== USER: sound is broken ===` snapshot in the log.
- Whether the mic lock alone prevents the drop.


## Gotchas
- macOS 27 shows the AirPods Max as two CoreAudio devices (input at 24 kHz, output at 48 kHz) with the same name.
- `openConnection` right after `closeConnection` gets undone by a late disconnect (~2 s later). That's why there's a 3 s wait.
- IOBluetooth connect registration replays already-connected devices at launch (twice). Connect triggers in the first 5 s are ignored.
- Ad-hoc signing changes the code identity each build, so macOS may ask for Bluetooth permission again after a rebuild.
- install.sh moves old builds into a dated backup folder instead of deleting them.

## Repo (2026-12-09)
- GitHub `mathiasthu/airpods-fix`, still PRIVATE. Going public waits for the owner's OK.
- README.md with animated SVGs in `assets/` (banner, how-it-works, menu). They are CSS-animated, with no JS, and honour prefers-reduced-motion. Checked in headless Chromium at several frames. LICENSE is MIT.
- Working copy: `~/Projects/airpods-fix`. The first build was done in a Claude Account 2 scratch folder that is now behind `origin`; pull there before building from it.

## Next
- Capture one real sound drop and tighten `Reconnector.problem()` to match it.
