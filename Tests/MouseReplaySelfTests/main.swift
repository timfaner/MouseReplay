import Carbon
import Foundation

@discardableResult
func expect(_ condition: @autoclosure () -> Bool, _ message: String) -> Bool {
    if !condition() {
        FileHandle.standardError.write("FAIL: \(message)\n".data(using: .utf8)!)
        exit(1)
    }
    return true
}

func expectEqual<T: Equatable>(_ left: T, _ right: T, _ message: String) {
    expect(left == right, "\(message). left=\(left) right=\(right)")
}

func sampleLayout() -> ScreenLayoutSnapshot {
    ScreenLayoutSnapshot(displays: [
        DisplaySnapshot(id: 1, frameX: 0, frameY: 0, frameWidth: 1440, frameHeight: 900, scale: 2)
    ])
}

func testScriptStoreRoundTripAndCorruptFileTolerance() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("MouseReplayTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = ScriptStore(scriptsDirectory: directory)
    let script = MouseScript(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
        name: "Sample / Script",
        createdAt: Date(timeIntervalSince1970: 1000),
        screenLayout: sampleLayout(),
        events: [
            RecordedMouseEvent(kind: .leftMouseDown, location: MousePoint(x: 10, y: 20), offsetMilliseconds: 0),
            RecordedMouseEvent(kind: .leftMouseUp, location: MousePoint(x: 10, y: 20), offsetMilliseconds: 120)
        ]
    )

    let savedURL = try store.save(script)
    expect(FileManager.default.fileExists(atPath: savedURL.path), "saved script should exist")

    let corruptURL = directory.appendingPathComponent("broken.json")
    try "{ not json".data(using: .utf8)!.write(to: corruptURL)

    let summaries = store.loadSummaries()
    expectEqual(summaries.count, 2, "summary count")
    expectEqual(summaries.filter(\.isCorrupt).count, 1, "corrupt summary count")

    let loaded = try store.load(id: script.id)
    expectEqual(loaded.name, script.name, "script name round trip")
    expectEqual(loaded.version, 1, "script version")
    expectEqual(loaded.events.count, 2, "event count")
    expectEqual(loaded.durationMilliseconds, 120, "duration")
    expectEqual(loaded.screenLayout, sampleLayout(), "screen layout")
}

func testPlaybackPlannerAppliesSpeedToIntervals() {
    let events = [
        RecordedMouseEvent(kind: .leftMouseDown, location: MousePoint(x: 0, y: 0), offsetMilliseconds: 100),
        RecordedMouseEvent(kind: .leftMouseUp, location: MousePoint(x: 0, y: 0), offsetMilliseconds: 300),
        RecordedMouseEvent(kind: .scrollWheel, location: MousePoint(x: 0, y: 0), offsetMilliseconds: 800, scrollDeltaY: -3)
    ]

    expectEqual(PlaybackPlanner.waits(for: events, speed: 1), [0.1, 0.2, 0.5], "1x waits")
    expectEqual(PlaybackPlanner.waits(for: events, speed: 2), [0.05, 0.1, 0.25], "2x waits")
    expectEqual(PlaybackPlanner.waits(for: events, speed: 0.5), [0.2, 0.4, 1.0], "0.5x waits")
}

func testHotKeyDefaultsAndWarnings() {
    expectEqual(HotKeyDescriptor.toggleRecordingDefault.displayText, "⌥⌘R", "recording default hotkey")
    expectEqual(HotKeyDescriptor.startPlaybackDefault.displayText, "⌥⌘P", "playback default hotkey")
    expectEqual(HotKeyDescriptor.stopPlaybackDefault.displayText, "⌥⌘.", "stop default hotkey")

    let conflict = HotKeyDescriptor(keyCode: KeyCode.space, modifiers: UInt32(cmdKey))
    expect(conflict.isLikelySystemConflict, "command-space should be a likely conflict")

    let duplicates = HotKeySet(
        toggleRecording: .toggleRecordingDefault,
        startPlayback: .toggleRecordingDefault,
        stopPlayback: .stopPlaybackDefault
    )
    expectEqual(duplicates.duplicateWarnings().count, 1, "duplicate warning count")
}

func testPlaybackSettingsClamp() {
    var settings = PlaybackSettings(speed: 42, loopCount: -10, isInfiniteLoop: false, loopIntervalSeconds: 4000)
    settings.clamp()
    expectEqual(settings.speed, 10, "speed upper clamp")
    expectEqual(settings.loopCount, 1, "loop lower clamp")
    expectEqual(settings.loopIntervalSeconds, 3600, "interval upper clamp")
}

do {
    try testScriptStoreRoundTripAndCorruptFileTolerance()
    testPlaybackPlannerAppliesSpeedToIntervals()
    testHotKeyDefaultsAndWarnings()
    testPlaybackSettingsClamp()
    print("MouseReplay self-tests passed")
} catch {
    FileHandle.standardError.write("FAIL: \(error)\n".data(using: .utf8)!)
    exit(1)
}
