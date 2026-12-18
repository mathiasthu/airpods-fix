# AirPods Fix HANDOFF

## State (2026-12-18, v1.1.0)
Menu bar agent (LSUIElement, `com.mathiass.airpodsfix`) for the AirPods Max "connected but silent" problem on the Mac. install.sh installs to `~/Applications/AirPods Fix.app`. That is the only copy on the owner's Mac and the one running (checked 2026-12-18). Start at login on (SMAppService).

Features:
- Reconnect AirPods: menu item or hotkey Control-Option-Command-A. IOBluetooth `closeConnection`, wait 3 s, `openConnection` (up to 3 tries), then put the default output back on the AirPods if it was there before.
- "Sound's broken": logs a snapshot of the audio state, then reconnects.
- Mic lock: pick a mic in the menu; CoreAudio listener sets the default input back whenever anything else changes it. Stored by device UID in UserDefaults (`lockedMicUID`). If the locked mic is absent it waits. Locked to `BuiltInMicrophoneDevice` (MacBook mic) on 2026-12-09.
- Mic mute (1.1.0): "Mute microphone for all apps" sets CoreAudio's input mute on every input device and mutes again on new devices or outside unmutes. Saved in UserDefaults (`micMuted`); `micsMutedByApp` lists the mics to unmute later. Quit unmutes but keeps the setting. Icon: `mic.slash.fill` while muted, warning triangle if a mic doesn't follow.
- Auto-fix: on wake, unlock and AirPods connect, it runs a health check and reconnects only if something looks broken (no AirPods output device while Bluetooth is connected, output not alive, or output below 44.1 kHz with no mic in use). Otherwise it logs "looks healthy" and does nothing. 30 s cooldown.
- Log: `~/Library/Logs/AirPodsFix.log` (wake/sleep/unlock, Bluetooth connect and disconnect, default output changes, sample rate, running and alive changes on Bluetooth audio devices).

Files: `Sources/AirPodsFix/{main,AppDelegate,Audio,MicLock,MicMute,Reconnector,Triggers,HotKey,Log}.swift`, `scripts/{build-app,install}.sh`, `scripts/Info.plist`. Build: `./scripts/build-app.sh && ./scripts/install.sh`. install.sh moves the old app to `~/.config-backups/<date>-airpods-fix/` (no deletes).

Audio defaults before first run: `~/.config-backups/2026-12-09-airpods-fix/audio-defaults-before.txt` (input, output and system were all AirPods Max).

## Verified (2026-12-09)
- Mic lock: forcing the input to the AirPods with SwitchAudioSource got reverted to the MacBook mic within milliseconds (log shows it).
- Reconnect via hotkey: about 6.5 s, AirPods came back, output and system output restored to the AirPods, input stayed on the MacBook mic.
- Confirmed by ear that sound works after the test reconnects (2026-12-09).
- Health check: the connect event after a reconnect logged "looks healthy, leaving AirPods alone".

## Verified (2026-12-18, mic mute)
Tested by changing `micMuted` with `defaults write` and relaunching, then reading the mute state of both mics from a separate process:
- Mute on and off work for the MacBook mic and the AirPods Max mic, also while another app is recording.
- Unmuting from outside is reverted, including 15 times in quick succession.
- After the app is killed the mics stay muted, and the next launch can still unmute them.
- A mic that was already muted before the app muted the rest stays muted afterwards.

## NOT verified
- Mic mute: clicking the menu item and the icon change (the test shell has no Accessibility access), actual silence in a recording (no microphone permission), and the AirPods mic being muted again after a reconnect.
- The real fault has not been captured yet. Not known: which signature (if any) the health check sees when the sound actually drops, or whether a reconnect fixes that state. Next time it happens: click "Sound's broken" and read the `=== USER: sound is broken ===` snapshot in the log.
- Whether the mic lock alone prevents the drop.


## Gotchas
- macOS 27 shows the AirPods Max as two CoreAudio devices (input at 24 kHz, output at 48 kHz) with the same name.
- `openConnection` right after `closeConnection` gets undone by a late disconnect (~2 s later). That's why there's a 3 s wait.
- IOBluetooth connect registration replays already-connected devices at launch (twice). Connect triggers in the first 5 s are ignored.
- Ad-hoc signing changes the code identity each build, so macOS may ask for Bluetooth permission again after a rebuild.
- install.sh moves old builds into a dated backup folder instead of deleting them.

## Repo (2026-12-09)
- GitHub `mathiasthu/airpods-fix`, PUBLIC since 2026-12-09 (owner approved).
- README.md with animated SVGs in `assets/` (banner, how-it-works, menu). They are CSS-animated, with no JS, and honour prefers-reduced-motion. Checked in headless Chromium at several frames. LICENSE is MIT.
- Working copy: `~/Projects/airpods-fix`. The first build was done in a Claude Account 2 scratch folder that is now behind `origin`; pull there before building from it.

## Next
- Capture one real sound drop and tighten `Reconnector.problem()` to match it.
