import AppKit
import Carbon
import Foundation

enum HotKeyAction: UInt32 {
    case toggleRecording = 1
    case startPlayback = 2
    case stopPlayback = 3
}

final class HotKeyService {
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var eventHandler: EventHandlerRef?
    private var actionHandler: ((HotKeyAction) -> Void)?

    func register(_ hotKeys: HotKeySet, handler: @escaping (HotKeyAction) -> Void) {
        unregister()
        actionHandler = handler

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        let selfPointer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        InstallEventHandler(
            GetApplicationEventTarget(),
            HotKeyService.eventCallback,
            1,
            &eventType,
            selfPointer,
            &eventHandler
        )

        register(action: .toggleRecording, descriptor: hotKeys.toggleRecording)
        register(action: .startPlayback, descriptor: hotKeys.startPlayback)
        register(action: .stopPlayback, descriptor: hotKeys.stopPlayback)
    }

    func unregister() {
        for ref in hotKeyRefs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs = []
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
        eventHandler = nil
    }

    private func register(action: HotKeyAction, descriptor: HotKeyDescriptor) {
        let hotKeyID = EventHotKeyID(signature: OSType(fourCharCode("MRPL")), id: action.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            descriptor.keyCode,
            descriptor.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRefs.append(ref)
            AppLogger.write("hotkey.registered action=\(action.rawValue) keyCode=\(descriptor.keyCode) modifiers=\(descriptor.modifiers)")
        } else {
            AppLogger.write("hotkey.registerFailed action=\(action.rawValue) status=\(status)")
            NSSound.beep()
        }
    }

    private func handle(event: EventRef?) -> OSStatus {
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr, let action = HotKeyAction(rawValue: hotKeyID.id) else {
            return status
        }

        DispatchQueue.main.async { [actionHandler] in
            actionHandler?(action)
        }
        return noErr
    }

    private static let eventCallback: EventHandlerUPP = { _, event, userData in
        guard let userData else {
            return noErr
        }
        let service = Unmanaged<HotKeyService>.fromOpaque(userData).takeUnretainedValue()
        return service.handle(event: event)
    }
}

private func fourCharCode(_ value: String) -> FourCharCode {
    value.utf8.reduce(0) { result, character in
        (result << 8) + FourCharCode(character)
    }
}
