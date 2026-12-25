import AppKit
import Carbon.HIToolbox
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let openLoginItems: () -> Void

    private var windowHeight: Binding<Double> {
        Binding(
            get: { Double(settings.windowHeight) },
            set: { settings.windowHeight = Int($0.rounded()) }
        )
    }

    var body: some View {
        Form {
            Section("通用") {
                Toggle("登录时启动", isOn: $settings.launchAtLogin)
                if let message = settings.loginStatusMessage {
                    HStack {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Button("打开登录项设置", action: openLoginItems)
                            .controlSize(.small)
                    }
                }

                Toggle("剪贴板监听", isOn: $settings.monitoringEnabled)
                Toggle("显示菜单栏图标", isOn: $settings.menuBarIconVisible)
                Text("隐藏图标后，可从历史窗口右上角的齿轮按钮重新打开设置。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("历史记录") {
                Picker("历史上限", selection: $settings.historyLimit) {
                    ForEach(AppSettings.historyLimitOptions, id: \.self) { limit in
                        Text("\(limit) 条").tag(limit)
                    }
                }
                Text("达到上限时自动删除最旧的未固定记录；固定记录会保留。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("记录文本", isOn: $settings.captureText)
                Toggle("记录图片", isOn: $settings.captureImages)
                Toggle("记录文件", isOn: $settings.captureFiles)

                VStack(alignment: .leading, spacing: 6) {
                    Text("排除应用")
                    Text("每行填写一个应用 Bundle ID，例如 com.apple.Safari。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $settings.excludedAppsText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(height: 72)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(.quaternary, lineWidth: 1)
                        }
                }
            }

            Section("快捷键") {
                HStack(spacing: 10) {
                    Text("显示历史")
                    Spacer()
                    ShortcutRecorderField(
                        value: settings.hotKeyDisplayString,
                        isRecording: settings.recordingHotKey,
                        onRecord: { keyCode, modifiers in
                            settings.hotKeyCode = keyCode
                            settings.hotKeyModifiers = modifiers
                            settings.recordingHotKey = false
                        },
                        onCancel: { settings.recordingHotKey = false }
                    )
                    .frame(width: 150, height: 28)

                    Button(settings.recordingHotKey ? "按下组合键…" : "更改") {
                        settings.recordingHotKey = true
                    }
                    .controlSize(.small)
                }

                if let message = settings.hotKeyStatusMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Text("快捷键至少需要包含 ⌘、⌥ 或 ⌃ 之一。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("外观") {
                Picker("列表密度", selection: $settings.compactRows) {
                    Text("紧凑").tag(true)
                    Text("标准").tag(false)
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("窗口高度")
                    Slider(value: windowHeight, in: 420...800, step: 10)
                    Text("\(settings.windowHeight) pt")
                        .monospacedDigit()
                        .frame(width: 66, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 8)
        .frame(width: 560, height: 700)
        .background(.regularMaterial)
        .overlay(alignment: .bottom) {
            Text("设置立即生效")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
                .allowsHitTesting(false)
        }
    }
}

private struct ShortcutRecorderField: NSViewRepresentable {
    let value: String
    let isRecording: Bool
    let onRecord: (UInt32, UInt32) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> ShortcutRecorderTextField {
        let field = ShortcutRecorderTextField()
        field.isEditable = false
        field.isSelectable = false
        field.isBordered = true
        field.drawsBackground = true
        field.alignment = .center
        field.font = .systemFont(ofSize: 12)
        field.focusRingType = .default
        return field
    }

    func updateNSView(_ field: ShortcutRecorderTextField, context: Context) {
        field.onRecord = onRecord
        field.onCancel = onCancel
        field.isRecording = isRecording
        field.stringValue = isRecording ? "按下快捷键，Esc 取消" : value
        field.textColor = isRecording ? .controlAccentColor : .labelColor

        if isRecording {
            DispatchQueue.main.async {
                guard let window = field.window, window.firstResponder !== field else { return }
                window.makeFirstResponder(field)
            }
        }
    }
}

private final class ShortcutRecorderTextField: NSTextField {
    var isRecording = false
    var onRecord: ((UInt32, UInt32) -> Void)?
    var onCancel: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        capture(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { return super.keyDown(with: event) }
        capture(event)
    }

    private func capture(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == UInt16(kVK_Escape), flags.isEmpty {
            onCancel?()
            return
        }

        guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else {
            NSSound.beep()
            return
        }

        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        onRecord?(UInt32(event.keyCode), modifiers)
    }
}
