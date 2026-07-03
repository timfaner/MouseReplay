import SwiftUI

struct MenuPanelView: View {
    @ObservedObject var model: AppModel
    @State private var renameTarget: ScriptSummary?
    @State private var renameText = ""
    @State private var deleteTarget: ScriptSummary?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if !model.isTrusted {
                permissionPanel
            } else {
                controlPanel
                playbackPanel
                pendingRecordingPanel
                scriptsPanel
            }

            if let message = model.lastMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .sheet(item: $renameTarget) { summary in
            RenameScriptView(
                originalName: summary.name,
                name: $renameText,
                onCancel: { renameTarget = nil },
                onSave: {
                    model.rename(summary: summary, to: renameText)
                    renameTarget = nil
                }
            )
            .frame(width: 360)
            .padding(20)
        }
        .confirmationDialog(
            "删除脚本？",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                if let deleteTarget {
                    model.delete(summary: deleteTarget)
                }
                deleteTarget = nil
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将从磁盘移除 \(deleteTarget?.name ?? "该脚本")。")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: model.statusIconName)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(statusColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("MouseReplay")
                    .font(.headline)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                SettingsWindowPresenter.shared.show(model: model)
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("设置热键")

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
        }
    }

    private var permissionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("需要辅助功能权限")
                .font(.headline)
            Text("录制和注入鼠标事件都依赖 Accessibility。授权后如果仍不可用，请从系统设置中移除本 App 后重新添加。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("打开系统设置") {
                    model.openAccessibilitySettings()
                }
                Button("重新检测") {
                    model.refreshTrust()
                }
            }
        }
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var controlPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button {
                    model.toggleRecording()
                } label: {
                    Label(model.state == .recording ? "停止录制" : "开始录制", systemImage: model.state == .recording ? "stop.circle" : "record.circle")
                }
                .disabled(model.state == .playing)

                Button {
                    model.startPlayback()
                } label: {
                    Label("开始回放", systemImage: "play.circle")
                }
                .disabled(model.state != .idle || model.latestPlayableScript == nil)

                Button {
                    model.stopPlayback()
                } label: {
                    Label("停止", systemImage: "escape")
                }
                .disabled(model.state != .playing)
            }

            HStack(spacing: 16) {
                Label("\(model.recordingEventCount) 事件", systemImage: "list.number")
                Label(model.recordingDurationText, systemImage: "timer")
                if let progress = model.playbackProgress {
                    Label(progressText(progress), systemImage: "repeat")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var playbackPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("回放")
                .font(.headline)

            HStack {
                Text("速度")
                    .frame(width: 48, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { model.playbackSettings.speed },
                        set: { value in
                            var settings = model.playbackSettings
                            settings.speed = value
                            model.updatePlaybackSettings(settings)
                        }
                    ),
                    in: 0.1...10
                )
                Text(DisplayFormat.speed(model.playbackSettings.speed))
                    .font(.caption.monospacedDigit())
                    .frame(width: 44, alignment: .trailing)
            }

            HStack {
                ForEach([0.5, 1, 2, 5], id: \.self) { speed in
                    Button(DisplayFormat.speed(speed)) {
                        var settings = model.playbackSettings
                        settings.speed = speed
                        model.updatePlaybackSettings(settings)
                    }
                }
            }

            Toggle("无限循环", isOn: Binding(
                get: { model.playbackSettings.isInfiniteLoop },
                set: { value in
                    var settings = model.playbackSettings
                    settings.isInfiniteLoop = value
                    model.updatePlaybackSettings(settings)
                }
            ))

            Stepper(value: Binding(
                get: { model.playbackSettings.loopCount },
                set: { value in
                    var settings = model.playbackSettings
                    settings.loopCount = value
                    model.updatePlaybackSettings(settings)
                }
            ), in: 1...9999) {
                Text("循环次数：\(model.playbackSettings.loopCount)")
            }
            .disabled(model.playbackSettings.isInfiniteLoop)

            Stepper(value: Binding(
                get: { model.playbackSettings.loopIntervalSeconds },
                set: { value in
                    var settings = model.playbackSettings
                    settings.loopIntervalSeconds = value
                    model.updatePlaybackSettings(settings)
                }
            ), in: 0...3600, step: 0.1) {
                Text("循环间隔：\(String(format: "%.1f", model.playbackSettings.loopIntervalSeconds))s")
            }

            if let warning = model.layoutWarning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var pendingRecordingPanel: some View {
        if !model.pendingRecordingEvents.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("保存录制")
                    .font(.headline)
                TextField("脚本名称", text: $model.pendingRecordingName)
                HStack {
                    Button("保存") {
                        model.savePendingRecording()
                    }
                    Button("放弃", role: .destructive) {
                        model.discardPendingRecording()
                    }
                }
            }
            .padding(12)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private var scriptsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("脚本")
                    .font(.headline)
                Spacer()
                Button {
                    model.refreshScripts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
            }

            if model.scripts.isEmpty {
                Text("暂无脚本")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                List(selection: $model.selectedScriptID) {
                    ForEach(model.scripts) { summary in
                        ScriptRow(summary: summary)
                            .tag(Optional(summary.id))
                            .contextMenu {
                                if !summary.isCorrupt {
                                    Button("重命名") {
                                        renameTarget = summary
                                        renameText = summary.name
                                    }
                                }
                                Button("删除", role: .destructive) {
                                    deleteTarget = summary
                                }
                            }
                    }
                }
                .frame(height: 150)
            }
        }
    }

    private var statusText: String {
        switch model.state {
        case .idle:
            return "空闲"
        case .recording:
            return "正在录制"
        case .playing:
            return "正在回放"
        }
    }

    private var statusColor: Color {
        switch model.state {
        case .idle:
            return .secondary
        case .recording:
            return .red
        case .playing:
            return .green
        }
    }

    private func progressText(_ progress: PlaybackProgress) -> String {
        if let total = progress.totalLoops {
            return "\(progress.currentLoop)/\(total)"
        }
        return "\(progress.currentLoop)/∞"
    }
}

private struct ScriptRow: View {
    let summary: ScriptSummary

    var body: some View {
        HStack {
            Image(systemName: summary.isCorrupt ? "exclamationmark.triangle" : "doc.text")
                .foregroundStyle(summary.isCorrupt ? .orange : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.name)
                    .font(.callout)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .help(summary.corruptReason ?? summary.name)
    }

    private var detail: String {
        if summary.isCorrupt {
            return "损坏或无法解析"
        }
        return "\(summary.eventCount) 事件 · \(DisplayFormat.duration(milliseconds: summary.durationMilliseconds)) · \(DisplayFormat.shortDate.string(from: summary.createdAt))"
    }
}

private struct RenameScriptView: View {
    let originalName: String
    @Binding var name: String
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("重命名脚本")
                .font(.headline)
            TextField(originalName, text: $name)
            HStack {
                Spacer()
                Button("取消", action: onCancel)
                Button("保存", action: onSave)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
