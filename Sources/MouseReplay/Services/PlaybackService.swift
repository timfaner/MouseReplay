import AppKit
import CoreGraphics
import Foundation

enum PlaybackStopReason: Equatable {
    case completed
    case userStopped
    case manualMouseMove
}

enum PlaybackPlanner {
    static func waits(for events: [RecordedMouseEvent], speed: Double) -> [TimeInterval] {
        var previous = 0
        let clampedSpeed = min(max(speed, 0.1), 10)
        return events.sorted { $0.offsetMilliseconds < $1.offsetMilliseconds }.map { event in
            let delta = max(0, event.offsetMilliseconds - previous)
            previous = event.offsetMilliseconds
            return (Double(delta) / 1000) / clampedSpeed
        }
    }
}

@MainActor
final class PlaybackService {
    nonisolated static let syntheticEventMarker: Int64 = 0x4D_52_50_4C_41_59

    private var stopRequested = false
    private var manualAbortRequested = false
    private var abortMonitor: ManualMouseAbortMonitor?
    private let source: CGEventSource

    init(source: CGEventSource = CGEventSource(stateID: .hidSystemState) ?? CGEventSource(stateID: .combinedSessionState)!) {
        self.source = source
        self.source.localEventsSuppressionInterval = 0
    }

    func stop() {
        stopRequested = true
        releaseAllButtons()
    }

    func play(
        script: MouseScript,
        settings rawSettings: PlaybackSettings,
        progress: @escaping (PlaybackProgress) -> Void
    ) async -> PlaybackStopReason {
        var settings = rawSettings
        settings.clamp()
        stopRequested = false
        manualAbortRequested = false

        abortMonitor = ManualMouseAbortMonitor { [weak self] in
            Task { @MainActor in
                self?.stopRequested = true
                self?.manualAbortRequested = true
                self?.releaseAllButtons()
            }
        }
        abortMonitor?.start()
        defer {
            abortMonitor?.stop()
            abortMonitor = nil
            releaseAllButtons()
        }

        let totalLoops = settings.isInfiniteLoop ? nil : settings.loopCount
        var loop = 1

        while !stopRequested && (settings.isInfiniteLoop || loop <= settings.loopCount) {
            progress(PlaybackProgress(currentLoop: loop, totalLoops: totalLoops))

            let reason = await playOnce(events: script.events, speed: settings.speed)
            if reason != .completed {
                return reason
            }

            if stopRequested {
                return .userStopped
            }

            loop += 1
            if settings.isInfiniteLoop || loop <= settings.loopCount {
                let intervalNanos = UInt64(settings.loopIntervalSeconds * 1_000_000_000)
                if intervalNanos > 0 {
                    do {
                        try await Task.sleep(nanoseconds: intervalNanos)
                    } catch {
                        return .userStopped
                    }
                }
            }
        }

        if manualAbortRequested {
            return .manualMouseMove
        }
        return stopRequested ? .userStopped : .completed
    }

    private func playOnce(events: [RecordedMouseEvent], speed: Double) async -> PlaybackStopReason {
        let ordered = events.sorted { $0.offsetMilliseconds < $1.offsetMilliseconds }
        let waits = PlaybackPlanner.waits(for: ordered, speed: speed)

        for (index, event) in ordered.enumerated() {
        if stopRequested || Task.isCancelled {
                return manualAbortRequested ? .manualMouseMove : .userStopped
            }

            let wait = waits[index]
            if wait > 0 {
                do {
                    try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                } catch {
                    return .userStopped
                }
            }

            if stopRequested {
                return manualAbortRequested ? .manualMouseMove : .userStopped
            }
            post(event)
        }

        return .completed
    }

    private func post(_ event: RecordedMouseEvent) {
        let location = event.location.cgPoint

        if event.kind.isMouseButtonEvent {
            postMove(to: location)
        }

        switch event.kind {
        case .leftMouseDown:
            postMouse(type: .leftMouseDown, location: location, button: .left, clickCount: event.clickCount, buttonNumber: event.buttonNumber)
        case .leftMouseUp:
            postMouse(type: .leftMouseUp, location: location, button: .left, clickCount: event.clickCount, buttonNumber: event.buttonNumber)
        case .rightMouseDown:
            postMouse(type: .rightMouseDown, location: location, button: .right, clickCount: event.clickCount, buttonNumber: event.buttonNumber)
        case .rightMouseUp:
            postMouse(type: .rightMouseUp, location: location, button: .right, clickCount: event.clickCount, buttonNumber: event.buttonNumber)
        case .otherMouseDown:
            postMouse(type: .otherMouseDown, location: location, button: mouseButton(number: event.buttonNumber), clickCount: event.clickCount, buttonNumber: event.buttonNumber)
        case .otherMouseUp:
            postMouse(type: .otherMouseUp, location: location, button: mouseButton(number: event.buttonNumber), clickCount: event.clickCount, buttonNumber: event.buttonNumber)
        case .scrollWheel:
            postScroll(deltaX: event.scrollDeltaX, deltaY: event.scrollDeltaY)
        }
    }

    private func postMove(to location: CGPoint) {
        guard let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: location, mouseButton: .left) else {
            return
        }
        mark(move)
        move.post(tap: .cghidEventTap)
    }

    private func postMouse(type: CGEventType, location: CGPoint, button: CGMouseButton, clickCount: Int, buttonNumber: Int) {
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: button) else {
            return
        }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(max(clickCount, 1)))
        event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(buttonNumber))
        mark(event)
        event.post(tap: .cghidEventTap)
    }

    private func postScroll(deltaX: Int, deltaY: Int) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: source,
            units: .pixel,
            wheelCount: 2,
            wheel1: Int32(deltaY),
            wheel2: Int32(deltaX),
            wheel3: 0
        ) else {
            return
        }
        mark(event)
        event.post(tap: .cghidEventTap)
    }

    private func releaseAllButtons() {
        let current = NSEvent.mouseLocation
        postMouse(type: .leftMouseUp, location: current, button: .left, clickCount: 1, buttonNumber: 0)
        postMouse(type: .rightMouseUp, location: current, button: .right, clickCount: 1, buttonNumber: 1)
        postMouse(type: .otherMouseUp, location: current, button: .center, clickCount: 1, buttonNumber: 2)
    }

    private func mark(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: PlaybackService.syntheticEventMarker)
    }

    private func mouseButton(number: Int) -> CGMouseButton {
        CGMouseButton(rawValue: UInt32(max(0, number))) ?? .center
    }
}

final class ManualMouseAbortMonitor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var lastPoint: CGPoint?
    private var lastNanos: UInt64?
    private let onAbort: () -> Void

    private let distanceThreshold: CGFloat = 180
    private let timeWindowNanos: UInt64 = 500_000_000

    init(onAbort: @escaping () -> Void) {
        self.onAbort = onAbort
    }

    func start() {
        stop()
        let mask = ManualMouseAbortMonitor.eventMask([.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged])
        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: ManualMouseAbortMonitor.callback,
            userInfo: refcon
        ) else {
            return
        }
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        lastPoint = nil
        lastNanos = nil
    }

    private func handle(event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == PlaybackService.syntheticEventMarker {
            return
        }

        let now = DispatchTime.now().uptimeNanoseconds
        let point = event.location
        defer {
            lastPoint = point
            lastNanos = now
        }

        guard let lastPoint, let lastNanos else {
            return
        }

        let dx = point.x - lastPoint.x
        let dy = point.y - lastPoint.y
        let distance = sqrt(dx * dx + dy * dy)
        if now - lastNanos <= timeWindowNanos && distance >= distanceThreshold {
            onAbort()
        }
    }

    private static let callback: CGEventTapCallBack = { _, _, event, refcon in
        guard let refcon else {
            return Unmanaged.passUnretained(event)
        }
        let monitor = Unmanaged<ManualMouseAbortMonitor>.fromOpaque(refcon).takeUnretainedValue()
        monitor.handle(event: event)
        return Unmanaged.passUnretained(event)
    }

    private static func eventMask(_ types: [CGEventType]) -> CGEventMask {
        types.reduce(CGEventMask(0)) { mask, type in
            mask | (CGEventMask(1) << CGEventMask(type.rawValue))
        }
    }
}
