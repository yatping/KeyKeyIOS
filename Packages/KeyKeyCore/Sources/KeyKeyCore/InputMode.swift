import Foundation

/// A typing mode offered by the iOS keyboard: one engine input method plus the
/// on-screen layout that drives it, or the built-in English mode.
public struct InputMode: Identifiable, Equatable, Sendable {
    /// Which key arrangement the mode is typed on.
    public enum Layout: String, Sendable {
        /// QWERTY letters (romanisation and English).
        case qwerty
        /// QWERTY positions labelled with Cangjie radicals.
        case cangjie
        /// The five basic strokes plus a wildcard.
        case stroke
        /// Standard (大千) Zhuyin.
        case zhuyin
    }

    /// What a swipe across the letters resolves to.
    public enum SwipeVocabulary: String, Sendable {
        case none
        /// Cantonese romanisation syllables (NewYale table codes).
        case cantonese
        case english
    }

    /// Engine input-method identifier, or ``english`` for the pass-through mode.
    public let id: String
    /// One-character badge shown on the mode switcher (`粵`, `倉`, `英`, …).
    public let badge: String
    public let traditionalName: String
    public let englishName: String
    public let layout: Layout
    public let swipe: SwipeVocabulary
    /// Approximate peak memory the engine needs for this mode, in MB (measured with
    /// `Scripts/measure-memory.sh`). Shown in Settings so people can avoid heavy modes
    /// on older devices.
    public let memoryMB: Int

    public var isEnglish: Bool {
        id == InputMode.englishID
    }

    public func name(preferEnglish: Bool) -> String {
        preferEnglish ? englishName : traditionalName
    }

    public static let englishID = "English"

    public static let english = InputMode(
        id: englishID, badge: "英", traditionalName: "英文", englishName: "English",
        layout: .qwerty, swipe: .english, memoryMB: 0
    )

    /// Every Chinese mode the iOS keyboard supports, in default order.
    ///
    /// Upstream's `BlendedMixed` mode is deliberately absent: it loads three tables at
    /// once (about 77 MB), which is over the memory budget of a keyboard extension.
    public static let chinese: [InputMode] = [
        InputMode(
            id: "SmartCantonese",
            badge: "粵",
            traditionalName: "智慧粵語",
            englishName: "Smart Cantonese",
            layout: .qwerty,
            swipe: .cantonese,
            memoryMB: 26
        ),
        InputMode(
            id: "Generic-simplex5-hk-cin",
            badge: "速",
            traditionalName: "速成五代（香港）",
            englishName: "Quick 5 (HK)",
            layout: .cangjie,
            swipe: .none,
            memoryMB: 36
        ),
        InputMode(
            id: "Generic-cj5-hk-cin",
            badge: "倉",
            traditionalName: "倉頡五代（香港）",
            englishName: "Cangjie 5 (HK)",
            layout: .cangjie,
            swipe: .none,
            memoryMB: 49
        ),
        InputMode(
            id: "Generic-simplex-cin",
            badge: "速",
            traditionalName: "速成三代",
            englishName: "Quick 3",
            layout: .cangjie,
            swipe: .none,
            memoryMB: 28
        ),
        InputMode(
            id: "Generic-cj-cin",
            badge: "倉",
            traditionalName: "倉頡三代",
            englishName: "Cangjie 3",
            layout: .cangjie,
            swipe: .none,
            memoryMB: 35
        ),
        InputMode(
            id: "Generic-stroke5-cin",
            badge: "筆",
            traditionalName: "五筆畫",
            englishName: "5-Stroke",
            layout: .stroke,
            swipe: .none,
            memoryMB: 45
        ),
        InputMode(
            id: "Generic-NewYale-cin",
            badge: "耶",
            traditionalName: "新耶魯",
            englishName: "NewYale",
            layout: .qwerty,
            swipe: .cantonese,
            memoryMB: 24
        ),
        InputMode(
            id: "Generic-Relaxhk-cin",
            badge: "鬆",
            traditionalName: "鬆弛耶魯",
            englishName: "RelaxHK",
            layout: .qwerty,
            swipe: .none,
            memoryMB: 6
        ),
        InputMode(
            id: "HanyuPinyin",
            badge: "拼",
            traditionalName: "漢語拼音",
            englishName: "Hanyu Pinyin",
            layout: .qwerty,
            swipe: .none,
            memoryMB: 3
        ),
        InputMode(
            id: "SmartMandarin",
            badge: "注",
            traditionalName: "好打注音",
            englishName: "Smart Phonetic",
            layout: .zhuyin,
            swipe: .none,
            memoryMB: 3
        ),
        InputMode(
            id: "TraditionalMandarin",
            badge: "注",
            traditionalName: "傳統注音",
            englishName: "Traditional Phonetic",
            layout: .zhuyin,
            swipe: .none,
            memoryMB: 3
        ),
    ]

    public static func mode(id: String) -> InputMode? {
        id == englishID ? english : chinese.first { $0.id == id }
    }

    /// Modes switched on for a new install.
    public static let defaultEnabledIDs = ["SmartCantonese", "Generic-simplex5-hk-cin"]
}
