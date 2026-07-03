import Carbon
import Foundation

struct HotKeyDescriptor: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32

    var displayText: String {
        var parts: [String] = []
        if modifiers & UInt32(controlKey) != 0 { parts.append("^") }
        if modifiers & UInt32(optionKey) != 0 { parts.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { parts.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { parts.append("⌘") }
        parts.append(KeyCodeName.name(for: keyCode))
        return parts.joined()
    }

    var isLikelySystemConflict: Bool {
        HotKeyDescriptor.knownSystemConflicts.contains(self)
    }

    static let toggleRecordingDefault = HotKeyDescriptor(keyCode: KeyCode.r, modifiers: UInt32(optionKey | cmdKey))
    static let startPlaybackDefault = HotKeyDescriptor(keyCode: KeyCode.p, modifiers: UInt32(optionKey | cmdKey))
    static let stopPlaybackDefault = HotKeyDescriptor(keyCode: KeyCode.period, modifiers: UInt32(optionKey | cmdKey))

    static let knownSystemConflicts: Set<HotKeyDescriptor> = [
        HotKeyDescriptor(keyCode: KeyCode.space, modifiers: UInt32(cmdKey)),
        HotKeyDescriptor(keyCode: KeyCode.tab, modifiers: UInt32(cmdKey)),
        HotKeyDescriptor(keyCode: KeyCode.comma, modifiers: UInt32(cmdKey)),
        HotKeyDescriptor(keyCode: KeyCode.q, modifiers: UInt32(cmdKey)),
        HotKeyDescriptor(keyCode: KeyCode.w, modifiers: UInt32(cmdKey)),
        HotKeyDescriptor(keyCode: KeyCode.h, modifiers: UInt32(cmdKey)),
        HotKeyDescriptor(keyCode: KeyCode.m, modifiers: UInt32(cmdKey))
    ]
}

struct HotKeySet: Codable, Equatable {
    var toggleRecording: HotKeyDescriptor
    var startPlayback: HotKeyDescriptor
    var stopPlayback: HotKeyDescriptor

    static let `default` = HotKeySet(
        toggleRecording: .toggleRecordingDefault,
        startPlayback: .startPlaybackDefault,
        stopPlayback: .stopPlaybackDefault
    )

    func duplicateWarnings() -> [String] {
        var warnings: [String] = []
        let pairs: [(String, HotKeyDescriptor)] = [
            ("录制", toggleRecording),
            ("回放", startPlayback),
            ("停止", stopPlayback)
        ]

        for index in pairs.indices {
            for next in pairs.indices where next > index {
                if pairs[index].1 == pairs[next].1 {
                    warnings.append("\(pairs[index].0) 与 \(pairs[next].0) 使用了同一个快捷键")
                }
            }
        }
        return warnings
    }
}

enum KeyCode {
    static let a: UInt32 = 0
    static let s: UInt32 = 1
    static let d: UInt32 = 2
    static let f: UInt32 = 3
    static let h: UInt32 = 4
    static let g: UInt32 = 5
    static let z: UInt32 = 6
    static let x: UInt32 = 7
    static let c: UInt32 = 8
    static let v: UInt32 = 9
    static let b: UInt32 = 11
    static let q: UInt32 = 12
    static let w: UInt32 = 13
    static let e: UInt32 = 14
    static let r: UInt32 = 15
    static let y: UInt32 = 16
    static let t: UInt32 = 17
    static let one: UInt32 = 18
    static let two: UInt32 = 19
    static let three: UInt32 = 20
    static let four: UInt32 = 21
    static let six: UInt32 = 22
    static let five: UInt32 = 23
    static let equal: UInt32 = 24
    static let nine: UInt32 = 25
    static let seven: UInt32 = 26
    static let minus: UInt32 = 27
    static let eight: UInt32 = 28
    static let zero: UInt32 = 29
    static let rightBracket: UInt32 = 30
    static let o: UInt32 = 31
    static let u: UInt32 = 32
    static let leftBracket: UInt32 = 33
    static let i: UInt32 = 34
    static let p: UInt32 = 35
    static let l: UInt32 = 37
    static let j: UInt32 = 38
    static let quote: UInt32 = 39
    static let k: UInt32 = 40
    static let semicolon: UInt32 = 41
    static let backslash: UInt32 = 42
    static let comma: UInt32 = 43
    static let slash: UInt32 = 44
    static let n: UInt32 = 45
    static let m: UInt32 = 46
    static let period: UInt32 = 47
    static let tab: UInt32 = 48
    static let space: UInt32 = 49
    static let escape: UInt32 = 53
    static let f8: UInt32 = 100
    static let f9: UInt32 = 101
    static let f10: UInt32 = 109
    static let f11: UInt32 = 103
    static let f12: UInt32 = 111
}

enum KeyCodeName {
    static let editableKeys: [(String, UInt32)] = [
        ("R", KeyCode.r), ("P", KeyCode.p), (".", KeyCode.period), ("Esc", KeyCode.escape),
        ("F8", KeyCode.f8), ("F9", KeyCode.f9), ("F10", KeyCode.f10), ("F11", KeyCode.f11), ("F12", KeyCode.f12),
        ("A", KeyCode.a), ("S", KeyCode.s), ("D", KeyCode.d), ("F", KeyCode.f), ("Q", KeyCode.q), ("W", KeyCode.w),
        ("E", KeyCode.e), ("1", KeyCode.one), ("2", KeyCode.two), ("3", KeyCode.three), ("Space", KeyCode.space)
    ]

    static func name(for keyCode: UInt32) -> String {
        editableKeys.first(where: { $0.1 == keyCode })?.0 ?? "Key \(keyCode)"
    }
}
