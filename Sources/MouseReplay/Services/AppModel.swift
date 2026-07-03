import AppKit
import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published var state: MouseReplayState = .idle
    @Published var isTrusted: Bool = AccessibilityService.isTrusted()
    @Published var scripts: [ScriptSummary] = []
    @Published var selectedScriptID: UUID?
    @Published var recordingEventCount = 0
    @Published var recordingStartedAt: Date?
    @Published var pendingRecordingName = ""
    @Published var pendingRecordingEvents: [RecordedMouseEvent] = []
    @Published var playbackSettings: PlaybackSettings
    @Published var playbackProgress: PlaybackProgress?
    @Published var hotKeys: HotKeySet
    @Published var lastMessage: String?
    @Published var layoutWarning: String?

    private let recorder = RecorderService()
    private let playback = PlaybackService()
    private let store = ScriptStore()
    private let hotKeyService = HotKeyService()
    private var trustTimer: Timer?
    private var playbackTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard
    private let notificationCenter = DistributedNotificationCenter.default()

    init() {
        var loadedSettings: PlaybackSettings = Self.loadCodable(key: "playbackSettings") ?? .default
        loadedSettings.clamp()
        playbackSettings = loadedSettings
        hotKeys = Self.loadCodable(key: "hotKeys") ?? .default
        refreshScripts()
        installHotKeys()
        installTestingNotificationsIfNeeded()
        startPermissionPolling()
        AppLogger.write("app.init trusted=\(isTrusted) autosave=\(defaults.bool(forKey: "autoSaveRecordingsForTesting"))")
    }

    deinit {
        hotKeyService.unregister()
        notificationCenter.removeObserver(self)
        trustTimer?.invalidate()
    }

    var statusIconName: String {
        switch state {
        case .idle:
            return "cursorarrow.motionlines"
        case .recording:
            return "record.circle.fill"
        case .playing:
            return "play.circle.fill"
        }
    }

    var canRecordOrPlay: Bool {
        isTrusted
    }

    var selectedScript: ScriptSummary? {
        scripts.first(where: { $0.id == selectedScriptID && !$0.isCorrupt })
    }

    var latestPlayableScript: ScriptSummary? {
        scripts.first(where: { !$0.isCorrupt })
    }

    var recordingDurationText: String {
        guard let recordingStartedAt else {
            return "0.0s"
        }
        let milliseconds = Int(Date().timeIntervalSince(recordingStartedAt) * 1000)
        return DisplayFormat.duration(milliseconds: milliseconds)
    }

    func refreshTrust(prompt: Bool = false) {
        isTrusted = AccessibilityService.isTrusted(prompt: prompt)
    }

    func openAccessibilitySettings() {
        AccessibilityService.openSystemSettings()
        refreshTrust(prompt: true)
    }

    func refreshScripts() {
        scripts = store.loadSummaries()
        if selectedScriptID == nil || scripts.allSatisfy({ $0.id != selectedScriptID }) {
            selectedScriptID = latestPlayableScript?.id
        }
    }

    func toggleRecording() {
        AppLogger.write("action.toggleRecording state=\(state.rawValue)")
        switch state {
        case .idle:
            startRecording()
        case .recording:
            stopRecording()
        case .playing:
            reject("回放中不能开始录制")
        }
    }

    func startPlayback() {
        AppLogger.write("action.startPlayback state=\(state.rawValue)")
        guard canRecordOrPlay else {
            reject("需要先授予辅助功能权限")
            return
        }
        guard state == .idle else {
            reject(state == .recording ? "录制中不能开始回放" : "回放已经在运行")
            return
        }
        guard let summary = selectedScript ?? latestPlayableScript else {
            reject("没有可回放的脚本")
            return
        }

        let script: MouseScript
        do {
            script = try store.load(id: summary.id)
            AppLogger.write("playback.loaded script=\(script.name) events=\(script.events.count) duration=\(script.durationMilliseconds)")
        } catch {
            reject("脚本读取失败：\(error.localizedDescription)")
            refreshScripts()
            return
        }

        let currentLayout = ScreenLayoutSnapshot.current()
        if !script.screenLayout.isCompatible(with: currentLayout) {
            layoutWarning = "录制时的屏幕布局与当前不同，继续回放可能偏移。"
        } else {
            layoutWarning = nil
        }

        state = .playing
        playbackProgress = PlaybackProgress(currentLoop: 1, totalLoops: playbackSettings.isInfiniteLoop ? nil : playbackSettings.loopCount)
        persistSettings()

        playbackTask?.cancel()
        playbackTask = Task { [weak self] in
            guard let self else { return }
            let reason = await playback.play(script: script, settings: playbackSettings) { [weak self] progress in
                Task { @MainActor in
                    self?.playbackProgress = progress
                }
            }
            await MainActor.run {
                AppLogger.write("playback.finished reason=\(reason)")
                self.state = .idle
                self.playbackProgress = nil
                switch reason {
                case .completed:
                    self.lastMessage = "回放完成"
                case .userStopped:
                    self.lastMessage = "回放已停止"
                case .manualMouseMove:
                    self.lastMessage = "检测到用户移动鼠标，已停止"
                }
            }
        }
    }

    func stopPlayback() {
        AppLogger.write("action.stopPlayback state=\(state.rawValue)")
        guard state == .playing else {
            reject("当前没有回放任务")
            return
        }
        playback.stop()
        playbackTask?.cancel()
        state = .idle
        playbackProgress = nil
        lastMessage = "回放已停止"
    }

    func savePendingRecording() {
        guard !pendingRecordingEvents.isEmpty else {
            discardPendingRecording()
            return
        }
        let name = pendingRecordingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Recording \(DisplayFormat.shortDate.string(from: Date()))"
            : pendingRecordingName
        let script = MouseScript(name: name, screenLayout: .current(), events: pendingRecordingEvents)
        do {
            try store.save(script)
            pendingRecordingEvents = []
            pendingRecordingName = ""
            refreshScripts()
            selectedScriptID = script.id
            lastMessage = "已保存 \(script.events.count) 个事件"
        } catch {
            reject("保存失败：\(error.localizedDescription)")
        }
    }

    func discardPendingRecording() {
        pendingRecordingEvents = []
        pendingRecordingName = ""
        lastMessage = "已放弃本次录制"
    }

    func delete(summary: ScriptSummary) {
        do {
            try store.delete(summary: summary)
            refreshScripts()
        } catch {
            reject("删除失败：\(error.localizedDescription)")
        }
    }

    func rename(summary: ScriptSummary, to newName: String) {
        do {
            try store.rename(id: summary.id, to: newName)
            refreshScripts()
        } catch {
            reject("重命名失败：\(error.localizedDescription)")
        }
    }

    func updatePlaybackSettings(_ settings: PlaybackSettings) {
        playbackSettings = settings
        playbackSettings.clamp()
        persistSettings()
    }

    func updateHotKeys(_ hotKeys: HotKeySet) {
        self.hotKeys = hotKeys
        persistHotKeys()
        installHotKeys()
    }

    private func startRecording() {
        AppLogger.write("recording.start requested trusted=\(canRecordOrPlay)")
        guard canRecordOrPlay else {
            reject("需要先授予辅助功能权限")
            return
        }

        do {
            try recorder.start { [weak self] _, count in
                DispatchQueue.main.async {
                    self?.recordingEventCount = count
                }
            }
            recordingEventCount = 0
            recordingStartedAt = Date()
            pendingRecordingEvents = []
            pendingRecordingName = ""
            state = .recording
            lastMessage = nil
            AppLogger.write("recording.started")
        } catch {
            AppLogger.write("recording.startFailed \(error.localizedDescription)")
            reject(error.localizedDescription)
        }
    }

    private func stopRecording() {
        let events = recorder.stop()
        AppLogger.write("recording.stopped events=\(events.count) autosave=\(defaults.bool(forKey: "autoSaveRecordingsForTesting"))")
        pendingRecordingEvents = events
        pendingRecordingName = "Recording \(DisplayFormat.shortDate.string(from: Date()))"
        recordingStartedAt = nil
        recordingEventCount = events.count
        state = .idle
        if defaults.bool(forKey: "autoSaveRecordingsForTesting") {
            savePendingRecording()
        } else {
            lastMessage = "录制已停止，等待保存"
        }
    }

    private func reject(_ message: String) {
        NSSound.beep()
        lastMessage = message
    }

    private func installHotKeys() {
        hotKeyService.register(hotKeys) { [weak self] action in
            guard let self else { return }
            AppLogger.write("hotkey.action \(action.rawValue)")
            switch action {
            case .toggleRecording:
                self.toggleRecording()
            case .startPlayback:
                self.startPlayback()
            case .stopPlayback:
                if self.state == .playing {
                    self.stopPlayback()
                } else {
                    self.reject("当前没有回放任务")
                }
            }
        }
    }

    private func installTestingNotificationsIfNeeded() {
        guard defaults.bool(forKey: "enableTestingNotifications") else {
            return
        }
        AppLogger.write("testingNotifications.enabled")
        notificationCenter.addObserver(
            self,
            selector: #selector(handleTestingToggleRecording),
            name: .mouseReplayTestingToggleRecording,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(handleTestingStartPlayback),
            name: .mouseReplayTestingStartPlayback,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(handleTestingStopPlayback),
            name: .mouseReplayTestingStopPlayback,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(handleTestingOpenSettings),
            name: .mouseReplayTestingOpenSettings,
            object: nil
        )
    }

    @objc private func handleTestingToggleRecording() {
        toggleRecording()
    }

    @objc private func handleTestingStartPlayback() {
        startPlayback()
    }

    @objc private func handleTestingStopPlayback() {
        stopPlayback()
    }

    @objc private func handleTestingOpenSettings() {
        SettingsWindowPresenter.shared.show(model: self)
    }

    private func startPermissionPolling() {
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                self?.refreshTrust()
            }
        }
    }

    private func persistSettings() {
        Self.saveCodable(playbackSettings, key: "playbackSettings")
    }

    private func persistHotKeys() {
        Self.saveCodable(hotKeys, key: "hotKeys")
    }

    private static func loadCodable<T: Decodable>(key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func saveCodable<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else {
            return
        }
        UserDefaults.standard.set(data, forKey: key)
    }
}
