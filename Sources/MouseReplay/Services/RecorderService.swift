import AppKit
import CoreGraphics
import Foundation

final class RecorderService {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var startNanos: UInt64 = 0
    private var events: [RecordedMouseEvent] = []
    private var onEvent: ((RecordedMouseEvent, Int) -> Void)?

    var isRecording: Bool {
        eventTap != nil
    }

    func start(onEvent: @escaping (RecordedMouseEvent, Int) -> Void) throws {
        stop()
        events = []
        self.onEvent = onEvent
        startNanos = DispatchTime.now().uptimeNanoseconds

        let mask = RecorderService.eventMask([
            .leftMouseDown, .leftMouseUp,
            .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp,
            .scrollWheel
        ])

        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: RecorderService.callback,
            userInfo: refcon
        ) else {
            throw NSError(
                domain: "MouseReplay.Recorder",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not create CGEventTap. Check Accessibility permission."]
            )
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    @discardableResult
    func stop() -> [RecordedMouseEvent] {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        onEvent = nil
        return events
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == PlaybackService.syntheticEventMarker {
            return
        }

        if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            return
        }

        guard let kind = MouseEventMapper.kind(for: type) else {
            return
        }

        let now = DispatchTime.now().uptimeNanoseconds
        let offset = Int((now - startNanos) / 1_000_000)
        let recorded = RecordedMouseEvent(
            kind: kind,
            location: MousePoint(event.location),
            offsetMilliseconds: offset,
            clickCount: Int(event.getIntegerValueField(.mouseEventClickState)),
            buttonNumber: Int(event.getIntegerValueField(.mouseEventButtonNumber)),
            scrollDeltaX: Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis2)),
            scrollDeltaY: Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
        )
        events.append(recorded)
        onEvent?(recorded, events.count)
    }

    private static let callback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else {
            return Unmanaged.passUnretained(event)
        }
        let recorder = Unmanaged<RecorderService>.fromOpaque(refcon).takeUnretainedValue()
        recorder.handle(type: type, event: event)
        return Unmanaged.passUnretained(event)
    }

    private static func eventMask(_ types: [CGEventType]) -> CGEventMask {
        types.reduce(CGEventMask(0)) { mask, type in
            mask | (CGEventMask(1) << CGEventMask(type.rawValue))
        }
    }
}

enum MouseEventMapper {
    static func kind(for type: CGEventType) -> MouseEventKind? {
        switch type {
        case .leftMouseDown:
            return .leftMouseDown
        case .leftMouseUp:
            return .leftMouseUp
        case .rightMouseDown:
            return .rightMouseDown
        case .rightMouseUp:
            return .rightMouseUp
        case .otherMouseDown:
            return .otherMouseDown
        case .otherMouseUp:
            return .otherMouseUp
        case .scrollWheel:
            return .scrollWheel
        default:
            return nil
        }
    }
}
