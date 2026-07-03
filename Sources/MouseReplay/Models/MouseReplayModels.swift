import CoreGraphics
import Foundation

enum MouseReplayState: String {
    case idle
    case recording
    case playing
}

enum MouseEventKind: String, Codable, CaseIterable {
    case leftMouseDown
    case leftMouseUp
    case rightMouseDown
    case rightMouseUp
    case otherMouseDown
    case otherMouseUp
    case scrollWheel

    var isMouseButtonEvent: Bool {
        switch self {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            return true
        case .scrollWheel:
            return false
        }
    }

    var isMouseDown: Bool {
        switch self {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            return true
        default:
            return false
        }
    }
}

struct MousePoint: Codable, Equatable {
    var x: Double
    var y: Double

    var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }

    init(_ point: CGPoint) {
        x = point.x
        y = point.y
    }

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

struct RecordedMouseEvent: Codable, Identifiable, Equatable {
    var id: UUID
    var kind: MouseEventKind
    var location: MousePoint
    var offsetMilliseconds: Int
    var clickCount: Int
    var buttonNumber: Int
    var scrollDeltaX: Int
    var scrollDeltaY: Int

    init(
        id: UUID = UUID(),
        kind: MouseEventKind,
        location: MousePoint,
        offsetMilliseconds: Int,
        clickCount: Int = 1,
        buttonNumber: Int = 0,
        scrollDeltaX: Int = 0,
        scrollDeltaY: Int = 0
    ) {
        self.id = id
        self.kind = kind
        self.location = location
        self.offsetMilliseconds = offsetMilliseconds
        self.clickCount = clickCount
        self.buttonNumber = buttonNumber
        self.scrollDeltaX = scrollDeltaX
        self.scrollDeltaY = scrollDeltaY
    }
}

struct DisplaySnapshot: Codable, Equatable, Identifiable {
    var id: UInt32
    var frameX: Double
    var frameY: Double
    var frameWidth: Double
    var frameHeight: Double
    var scale: Double

    var frameDescription: String {
        "\(Int(frameX)),\(Int(frameY)) \(Int(frameWidth))x\(Int(frameHeight)) @\(scale)x"
    }
}

struct ScreenLayoutSnapshot: Codable, Equatable {
    var displays: [DisplaySnapshot]

    static func current() -> ScreenLayoutSnapshot {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var displayIDs = Array(repeating: CGDirectDisplayID(), count: Int(count))
        CGGetActiveDisplayList(count, &displayIDs, &count)

        let displays = displayIDs.prefix(Int(count)).map { id in
            let frame = CGDisplayBounds(id)
            let pixelWidth = Double(CGDisplayPixelsWide(id))
            let scale = frame.width > 0 ? pixelWidth / frame.width : 1
            return DisplaySnapshot(
                id: id,
                frameX: frame.origin.x,
                frameY: frame.origin.y,
                frameWidth: frame.width,
                frameHeight: frame.height,
                scale: scale
            )
        }
        return ScreenLayoutSnapshot(displays: displays)
    }

    func isCompatible(with other: ScreenLayoutSnapshot) -> Bool {
        displays == other.displays
    }
}

struct MouseScript: Codable, Identifiable, Equatable {
    var version: Int
    var id: UUID
    var name: String
    var createdAt: Date
    var screenLayout: ScreenLayoutSnapshot
    var events: [RecordedMouseEvent]

    var durationMilliseconds: Int {
        events.map(\.offsetMilliseconds).max() ?? 0
    }

    init(
        version: Int = 1,
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        screenLayout: ScreenLayoutSnapshot = .current(),
        events: [RecordedMouseEvent]
    ) {
        self.version = version
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.screenLayout = screenLayout
        self.events = events
    }
}

struct ScriptSummary: Identifiable, Equatable {
    var id: UUID
    var name: String
    var eventCount: Int
    var durationMilliseconds: Int
    var createdAt: Date
    var fileURL: URL
    var isCorrupt: Bool
    var corruptReason: String?

    static func corrupt(fileURL: URL, reason: String) -> ScriptSummary {
        ScriptSummary(
            id: UUID(),
            name: fileURL.deletingPathExtension().lastPathComponent,
            eventCount: 0,
            durationMilliseconds: 0,
            createdAt: .distantPast,
            fileURL: fileURL,
            isCorrupt: true,
            corruptReason: reason
        )
    }
}

struct PlaybackSettings: Codable, Equatable {
    var speed: Double
    var loopCount: Int
    var isInfiniteLoop: Bool
    var loopIntervalSeconds: Double

    static let `default` = PlaybackSettings(
        speed: 1,
        loopCount: 1,
        isInfiniteLoop: false,
        loopIntervalSeconds: 0
    )

    mutating func clamp() {
        speed = min(max(speed, 0.1), 10)
        loopCount = min(max(loopCount, 1), 9999)
        loopIntervalSeconds = min(max(loopIntervalSeconds, 0), 3600)
    }
}

struct PlaybackProgress: Equatable {
    var currentLoop: Int
    var totalLoops: Int?
}
