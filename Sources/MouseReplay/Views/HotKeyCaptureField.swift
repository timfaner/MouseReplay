import AppKit
import Carbon
import SwiftUI

struct HotKeyCaptureField: NSViewRepresentable {
    @Binding var descriptor: HotKeyDescriptor

    func makeNSView(context: Context) -> HotKeyCaptureNSView {
        let view = HotKeyCaptureNSView()
        view.onChange = { descriptor = $0 }
        view.descriptor = descriptor
        return view
    }

    func updateNSView(_ nsView: HotKeyCaptureNSView, context: Context) {
        nsView.onChange = { descriptor = $0 }
        nsView.descriptor = descriptor
    }
}

final class HotKeyCaptureNSView: NSView {
    var descriptor: HotKeyDescriptor = .toggleRecordingDefault {
        didSet {
            updateAppearance()
            setAccessibilityValue(descriptor.displayText)
        }
    }

    var onChange: ((HotKeyDescriptor) -> Void)?
    private var isCapturing = false {
        didSet {
            updateAppearance()
        }
    }
    private let label = NSTextField(labelWithString: "")

    override var acceptsFirstResponder: Bool {
        true
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 150, height: 32)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.borderWidth = 1
        layer?.masksToBounds = true

        label.translatesAutoresizingMaskIntoConstraints = false
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateAppearance()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        setAccessibilityRole(.button)
        setAccessibilityLabel("快捷键")
        setAccessibilityValue(descriptor.displayText)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isCapturing = true
    }

    override func keyDown(with event: NSEvent) {
        guard let captured = HotKeyEventMapper.descriptor(from: event) else {
            NSSound.beep()
            isCapturing = false
            return
        }
        descriptor = captured
        onChange?(captured)
        isCapturing = false
        window?.makeFirstResponder(nil)
    }

    override func cancelOperation(_ sender: Any?) {
        isCapturing = false
        window?.makeFirstResponder(nil)
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        updateAppearance()
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        isCapturing = false
        updateAppearance()
        return true
    }

    private func updateAppearance() {
        let isFirstResponder = window?.firstResponder === self
        let fillColor = isFirstResponder
            ? NSColor.controlAccentColor.withAlphaComponent(0.14)
            : NSColor.controlBackgroundColor
        layer?.backgroundColor = fillColor.cgColor
        layer?.borderColor = (isFirstResponder ? NSColor.controlAccentColor : NSColor.separatorColor).cgColor
        layer?.borderWidth = isFirstResponder ? 2 : 1

        label.stringValue = isCapturing ? "按快捷键" : descriptor.displayText
        label.textColor = isCapturing ? .secondaryLabelColor : .labelColor
    }
}

enum HotKeyEventMapper {
    static func descriptor(from event: NSEvent) -> HotKeyDescriptor? {
        var modifiers: UInt32 = 0
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }

        let keyCode = UInt32(event.keyCode)
        guard keyCode != 0 || event.charactersIgnoringModifiers?.isEmpty == false else {
            return nil
        }
        guard modifiers != 0 else {
            return nil
        }
        return HotKeyDescriptor(keyCode: keyCode, modifiers: modifiers)
    }
}
