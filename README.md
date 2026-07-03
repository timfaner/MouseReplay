# MouseReplay

MouseReplay is a local-only macOS menu bar app for recording and replaying mouse clicks, scrolls, and simple drag-style mouse down/up sequences. It is built with SwiftUI, AppKit interop, `CGEventTap` recording, `CGEventPost` playback, Carbon global hotkeys, and JSON script storage.

The app is intended for personal desktop automation and testing workflows. It does not send recorded data anywhere.

## Requirements

- macOS 13 Ventura or later
- Swift toolchain from Xcode or Command Line Tools
- Accessibility permission for recording and replaying mouse events

MouseReplay is not sandboxed. Do not enable App Sandbox for local builds, because event taps and HID event injection will not work.

## Build And Run

Build the SwiftPM target:

```bash
swift build
```

Run as a real `.app` bundle:

```bash
./script/build_and_run.sh
```

Verify build and launch:

```bash
./script/build_and_run.sh --verify
```

After granting Accessibility permission to a generated bundle, relaunch the same bundle without rebuilding:

```bash
./script/build_and_run.sh --launch-only
```

Run the framework-free self-tests:

```bash
./script/test.sh
```

## Permissions

MouseReplay requires Accessibility permission.

1. Launch the app.
2. Open the menu bar panel.
3. Click `打开系统设置`.
4. Enable MouseReplay in System Settings -> Privacy & Security -> Accessibility.

For this SwiftPM bundle workflow, `./script/build_and_run.sh` ad-hoc signs the generated app. Rebuilding changes the code hash, so macOS may show MouseReplay as enabled while `AXIsProcessTrusted` is still false. If recording or replay does not work after rebuilding, reset and grant permission again:

```bash
tccutil reset Accessibility local.timfan.MouseReplay
./script/build_and_run.sh
```

Then enable MouseReplay again in System Settings. For later launches of the same generated bundle, prefer `./script/build_and_run.sh --launch-only`.

## Usage

- Start or stop recording from the menu bar panel or the global hotkey.
- Save or discard the captured script after recording stops.
- Select a saved script and start playback from the menu bar panel or global hotkey.
- Stop playback from the panel or global hotkey.
- Open Settings to record new hotkeys by clicking a shortcut field and pressing the desired key combination.

Default hotkeys:

| Action | Default |
| --- | --- |
| Start/stop recording | `⌥⌘R` |
| Start playback | `⌥⌘P` |
| Stop playback | `⌥⌘.` |

Settings warns about duplicate shortcuts and a small set of common system shortcut conflicts.

## Script Storage

Scripts are stored locally as pretty-printed JSON under:

```text
~/Library/Application Support/MouseReplay/scripts/
```

Diagnostics are appended locally under:

```text
~/Library/Application Support/MouseReplay/mousereplay.log
```

Recorded scripts include display layout metadata and event timing. Example:

```json
{
  "version": 1,
  "id": "UUID",
  "name": "Example",
  "createdAt": "2026-07-02T12:00:00Z",
  "screenLayout": {
    "displays": [
      {
        "id": 1,
        "frameX": 0,
        "frameY": 0,
        "frameWidth": 1440,
        "frameHeight": 900,
        "scale": 2
      }
    ]
  },
  "events": [
    {
      "id": "UUID",
      "kind": "leftMouseDown",
      "location": { "x": 100, "y": 100 },
      "offsetMilliseconds": 0,
      "clickCount": 1,
      "buttonNumber": 0,
      "scrollDeltaX": 0,
      "scrollDeltaY": 0
    }
  ]
}
```

## Local Testing Hooks

For end-to-end validation without using the menu bar popover, enable the hidden test switches before launch:

```bash
defaults write local.timfan.MouseReplay autoSaveRecordingsForTesting -bool true
defaults write local.timfan.MouseReplay enableTestingNotifications -bool true
```

With those flags enabled, local test drivers can control the app through `DistributedNotificationCenter` notifications named:

- `local.timfan.MouseReplay.testing.toggleRecording`
- `local.timfan.MouseReplay.testing.startPlayback`
- `local.timfan.MouseReplay.testing.stopPlayback`
- `local.timfan.MouseReplay.testing.openSettings`

Disable them when finished:

```bash
defaults delete local.timfan.MouseReplay autoSaveRecordingsForTesting
defaults delete local.timfan.MouseReplay enableTestingNotifications
```

## Privacy

MouseReplay is local-only:

- No network client is used by the app.
- Scripts are saved only on disk under Application Support.
- Recording uses a listen-only event tap for mouse events.
- Playback marks synthetic events so the recorder can ignore MouseReplay's own replay output.

Review script files before sharing them. Coordinates and timing can reveal details about screen layout and interaction patterns.

## Limitations

- Mouse movement is not recorded continuously.
- Rough drag replay is represented by recorded mouse down/up coordinates.
- Pixel-perfect replay depends on display layout, app window positions, scaling, and target app state.
- Physical end-to-end validation is still needed for workflows that depend on another app recognizing double-clicks or drag gestures.
- A large manual mouse movement during playback aborts replay.

## Troubleshooting

- If recording or replay does nothing, re-check Accessibility permission and the TCC reset note above.
- If the menu bar app appears to launch but no permission prompt appears, open System Settings manually and add the generated MouseReplay app under Accessibility.
- If hotkeys do not fire, pick a less common shortcut in Settings and avoid known system shortcuts.
- If playback leaves a button pressed in another app, use the stop hotkey; MouseReplay releases left, right, and center buttons when playback stops.

## License

MIT. See [LICENSE](LICENSE).
