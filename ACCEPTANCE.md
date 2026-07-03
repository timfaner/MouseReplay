# MouseReplay Acceptance Record

Date: 2026-07-03

## Automated Verification

- [x] `CLANG_MODULE_CACHE_PATH=.build/ModuleCache swift build`
  - Result: passed in the development workspace.
- [x] `./script/test.sh`
  - Result: passed in the development workspace.
  - Covered: script JSON round trip, corrupt JSON tolerance, playback interval scaling, hotkey defaults/conflict detection, playback settings clamping.
- [x] `./script/build_and_run.sh --verify`
  - Result: passed in the development workspace.
  - Covered: SwiftPM build, `.app` bundle staging, ad-hoc signing, launch, and `pgrep -x MouseReplay` process verification.
- [x] Settings hotkey capture smoke test
  - Result: passed.
  - Covered: opening Settings, clicking a shortcut field, entering capture mode, and recording `⌥⌘P` without crashing.

Note: this machine has Command Line Tools only. `xcodebuild` is unavailable because the active developer directory is `/Library/Developer/CommandLineTools`. The installed CLT also does not expose `XCTest` or Swift `Testing`, so the project includes `script/test.sh` as a framework-free Swift self-test runner.

## Partial End-To-End Validation

- [x] Recording path with synthetic local CGEvents
  - Saved script had 11 events: 4 leftMouseDown, 4 leftMouseUp, 1 rightMouseDown, 1 rightMouseUp, 1 scrollWheel.
  - Double-click events preserved `clickCount = 2`; scroll saved delta `(0, -1)`.
  - Caveat: Computer Use click actions did not appear in `CGEventTap`, so the successful run used a separate CGEvent driver rather than physical mouse hardware.
- [x] Playback completion path
  - Playback completed for the recorded script and logged `playback.finished reason=completed`.
- [x] Stop playback path
  - Test control notification produced `action.stopPlayback state=playing` followed by `playback.finished reason=userStopped`.
- [x] Settings window crash regression
  - Crash report identified the old hotkey capture field custom draw path.
  - Replaced the text drawing path with an AppKit label-backed view.
  - Re-tested shortcut capture without generating a new MouseReplay crash report.

## Manual Acceptance Still Needed

These items require physical mouse input, foreground target apps, or long-running observation:

- [ ] Recording menu bar state is visually distinct and panel shows event count/duration during a real physical recording.
- [ ] Without Accessibility permission, panel shows guidance instead of crashing.
- [ ] 1x replay lands at the same screen positions with <= 2 px visual drift and double click is recognized by a target app.
- [ ] 2x duration is about half of 1x; 0.5x is about double in a physical workflow.
- [ ] Loop 3 times with 5s interval and observe `1/3 -> 2/3 -> 3/3`.
- [ ] Infinite loop runs for 2 minutes; stop hotkey interrupts within 0.5s and no button remains stuck.
- [ ] Manual large mouse movement during playback aborts replay.
- [ ] Replay does not record its own synthetic events after repeated replays.
- [ ] Three hotkeys work while another app is foreground, including one full-screen app.
- [ ] Rebinding playback hotkey takes effect immediately and persists after restart.
- [ ] Recording rejects playback; playback rejects recording, with audible/status feedback.
- [ ] Save 3 scripts, restart, verify list and replay any one.
- [ ] Rename and delete with confirmation; deletion removes disk file.
- [ ] 24h hang test with several record/replay cycles and no visible memory growth.
- [ ] Dual-display cross-screen coordinates are correct.

## Release Hygiene

- [x] Project root promoted to contain `Package.swift`, `Sources/`, `Tests/`, scripts, and docs directly.
- [x] Build outputs are ignored by `.gitignore`.
- [x] Generated `.app` bundles are not intended for GitHub source commits.
- [x] README uses `~/Library/...` examples instead of machine-specific absolute paths.
