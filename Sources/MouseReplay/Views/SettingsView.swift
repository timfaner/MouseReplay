import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("全局热键") {
                ShortcutRow(
                    title: "开始/停止录制",
                    descriptor: Binding(
                        get: { model.hotKeys.toggleRecording },
                        set: { descriptor in
                            var hotKeys = model.hotKeys
                            hotKeys.toggleRecording = descriptor
                            model.updateHotKeys(hotKeys)
                        }
                    )
                )

                ShortcutRow(
                    title: "开始回放",
                    descriptor: Binding(
                        get: { model.hotKeys.startPlayback },
                        set: { descriptor in
                            var hotKeys = model.hotKeys
                            hotKeys.startPlayback = descriptor
                            model.updateHotKeys(hotKeys)
                        }
                    )
                )

                ShortcutRow(
                    title: "停止回放",
                    descriptor: Binding(
                        get: { model.hotKeys.stopPlayback },
                        set: { descriptor in
                            var hotKeys = model.hotKeys
                            hotKeys.stopPlayback = descriptor
                            model.updateHotKeys(hotKeys)
                        }
                    )
                )

                ForEach(warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            Section("默认值") {
                Text("录制：⌥⌘R")
                Text("回放：⌥⌘P")
                Text("停止：⌥⌘.")
            }

            Section("脚本目录") {
                Text(ScriptStore().scriptsDirectory.path)
                    .font(.caption)
                    .textSelection(.enabled)
                Button("在 Finder 中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([ScriptStore().scriptsDirectory])
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var warnings: [String] {
        var output = model.hotKeys.duplicateWarnings()
        let hotKeys = [
            ("录制", model.hotKeys.toggleRecording),
            ("回放", model.hotKeys.startPlayback),
            ("停止", model.hotKeys.stopPlayback)
        ]
        for (name, descriptor) in hotKeys where descriptor.isLikelySystemConflict {
            output.append("\(name) 快捷键可能与系统常用快捷键冲突")
        }
        return output
    }
}

private struct ShortcutRow: View {
    let title: String
    @Binding var descriptor: HotKeyDescriptor

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer()
            HotKeyCaptureField(descriptor: $descriptor)
                .frame(width: 150, height: 32)
            if descriptor.isLikelySystemConflict {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("可能与系统常用快捷键冲突")
            }
        }
    }
}
