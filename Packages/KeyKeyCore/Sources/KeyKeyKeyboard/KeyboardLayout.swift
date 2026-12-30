import CoreGraphics
import Foundation
import KeyKeyCore

public enum KeyboardPage: Equatable, Sendable {
    case letters, numbers, symbols
}

public enum ShiftState: Equatable, Sendable {
    case off, on, locked
    public var isActive: Bool {
        self != .off
    }
}

/// What pressing a key does.
public enum KeyAction: Equatable, Sendable {
    /// A typing key. In a Chinese mode its ASCII value is sent to the engine; in
    /// English it is inserted as text.
    case input(String)
    /// Text inserted as is, after finishing any composition (digits, punctuation).
    case commit(String)
    case backspace, space, enter, shift
    case page(KeyboardPage)
    /// The system globe: switch to the next keyboard.
    case nextKeyboard
    /// Flip between English and the last Chinese mode.
    case toggleLanguage
}

public struct Key: Equatable, Sendable {
    public enum Role: Equatable, Sendable {
        case character, function, primary, spacer
    }

    public var action: KeyAction
    public var label: String
    /// Small secondary legend (the Latin letter under a Cangjie radical).
    public var hint: String?
    /// SF Symbol drawn instead of `label`.
    public var symbol: String?
    /// Width in key units; a letter key is `1`.
    public var width: Double
    public var role: Role
    /// The character this key contributes to swipe typing, if any.
    public var swipeCharacter: Character?

    public init(
        _ action: KeyAction, label: String = "", hint: String? = nil, symbol: String? = nil,
        width: Double = 1, role: Role = .character, swipeCharacter: Character? = nil
    ) {
        self.action = action
        self.label = label
        self.hint = hint
        self.symbol = symbol
        self.width = width
        self.role = role
        self.swipeCharacter = swipeCharacter
    }

    static func spacer(_ width: Double) -> Key {
        Key(.space, width: width, role: .spacer)
    }
}

/// Rows of keys, measured in key units, independent of screen size.
public struct KeyboardLayout: Equatable, Sendable {
    public var rows: [[Key]]
    /// Width of the keyboard in key units (`10` for QWERTY, `11` for Zhuyin).
    public var units: Double

    public var keys: [Key] {
        rows.flatMap { $0 }
    }

    /// Frames for ``keys`` (spacers included, in the same order) inside `size`.
    /// Rows narrower than ``units`` are centred.
    public func frames(in size: CGSize) -> [CGRect] {
        guard !rows.isEmpty, units > 0 else { return [] }
        let unit = size.width / CGFloat(units)
        let rowHeight = size.height / CGFloat(rows.count)
        var frames: [CGRect] = []
        for (rowIndex, row) in rows.enumerated() {
            let total = row.reduce(0) { $0 + $1.width }
            var x = (size.width - CGFloat(total) * unit) / 2
            for key in row {
                let width = CGFloat(key.width) * unit
                frames.append(CGRect(x: x, y: CGFloat(rowIndex) * rowHeight, width: width, height: rowHeight))
                x += width
            }
        }
        return frames
    }
}

/// Everything that decides which keys are on screen.
public struct LayoutContext: Equatable, Sendable {
    public var mode: InputMode
    public var page: KeyboardPage = .letters
    public var shift: ShiftState = .off
    /// Whether the system expects the keyboard to draw its own globe key.
    public var showsGlobe = false
    public var returnLabel = "return"
    public var returnIsPrimary = false

    public init(mode: InputMode) {
        self.mode = mode
    }
}

public enum KeyboardLayouts {
    public static func make(_ context: LayoutContext) -> KeyboardLayout {
        switch context.page {
        case .numbers: return numbers(context)
        case .symbols: return symbols(context)
        case .letters:
            switch context.mode.layout {
            case .qwerty: return qwerty(context)
            case .cangjie: return cangjie(context)
            case .stroke: return stroke(context)
            case .zhuyin: return zhuyin(context)
            }
        }
    }

    // MARK: Letters

    static let qwertyRows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    static let cangjieRadicals: [Character: String] = [
        "q": "手", "w": "田", "e": "水", "r": "口", "t": "廿", "y": "卜", "u": "山", "i": "戈", "o": "人", "p": "心",
        "a": "日", "s": "尸", "d": "木", "f": "火", "g": "土", "h": "竹", "j": "十", "k": "大", "l": "中",
        "z": "重", "x": "難", "c": "金", "v": "女", "b": "月", "n": "弓", "m": "一",
    ]

    /// Standard (大千) Zhuyin: the ASCII key the engine expects and the symbol on the cap.
    static let zhuyinRows: [[(Character, String)]] = [
        [
            ("1", "ㄅ"),
            ("2", "ㄉ"),
            ("3", "ˇ"),
            ("4", "ˋ"),
            ("5", "ㄓ"),
            ("6", "ˊ"),
            ("7", "˙"),
            ("8", "ㄚ"),
            ("9", "ㄞ"),
            ("0", "ㄢ"),
            ("-", "ㄦ")
        ],
        [
            ("q", "ㄆ"),
            ("w", "ㄊ"),
            ("e", "ㄍ"),
            ("r", "ㄐ"),
            ("t", "ㄔ"),
            ("y", "ㄗ"),
            ("u", "ㄧ"),
            ("i", "ㄛ"),
            ("o", "ㄟ"),
            ("p", "ㄣ")
        ],
        [
            ("a", "ㄇ"),
            ("s", "ㄋ"),
            ("d", "ㄎ"),
            ("f", "ㄑ"),
            ("g", "ㄕ"),
            ("h", "ㄘ"),
            ("j", "ㄨ"),
            ("k", "ㄜ"),
            ("l", "ㄠ"),
            (";", "ㄤ")
        ],
        [
            ("z", "ㄈ"),
            ("x", "ㄌ"),
            ("c", "ㄏ"),
            ("v", "ㄒ"),
            ("b", "ㄖ"),
            ("n", "ㄙ"),
            ("m", "ㄩ"),
            (",", "ㄝ"),
            (".", "ㄡ"),
            ("/", "ㄥ")
        ],
    ]

    /// 5-Stroke: `h s p n z` are the five strokes and `o` is the wildcard.
    static let strokes: [(Character, String)] = [("h", "一"), ("s", "丨"), ("p", "丿"), ("n", "丶"), ("z", "乛"), ("o", "＊")]

    static func qwerty(_ context: LayoutContext) -> KeyboardLayout {
        letterBlock(context) { character in
            let upper = context.shift.isActive
            let text = upper ? String(character).uppercased() : String(character)
            return Key(.input(text), label: text, swipeCharacter: character)
        }
    }

    static func cangjie(_ context: LayoutContext) -> KeyboardLayout {
        letterBlock(context) { character in
            Key(
                .input(String(character)),
                label: cangjieRadicals[character] ?? String(character),
                hint: String(character).uppercased()
            )
        }
    }

    private static func letterBlock(_ context: LayoutContext, key: (Character) -> Key) -> KeyboardLayout {
        let shiftSymbol = switch context.shift {
        case .off: "shift"
        case .on: "shift.fill"
        case .locked: "capslock.fill"
        }
        return KeyboardLayout(rows: [
            qwertyRows[0].map(key),
            qwertyRows[1].map(key),
            [
                Key(.shift, symbol: shiftSymbol, width: 1.3, role: context.shift.isActive ? .character : .function),
                .spacer(0.2)
            ]
                + qwertyRows[2].map(key)
                + [.spacer(0.2), backspace(width: 1.3)],
            bottomRow(context, units: 10),
        ], units: 10)
    }

    static func stroke(_ context: LayoutContext) -> KeyboardLayout {
        func strokeKey(_ item: (Character, String)) -> Key {
            Key(.input(String(item.0)), label: item.1, width: 10.0 / 3)
        }
        let punctuation = ["，", "。", "？", "！"].map { Key(.commit($0), label: $0, width: 2) }
        return KeyboardLayout(rows: [
            strokes[0 ..< 3].map(strokeKey),
            strokes[3 ..< 6].map(strokeKey),
            punctuation + [backspace(width: 2)],
            bottomRow(context, units: 10),
        ], units: 10)
    }

    static func zhuyin(_ context: LayoutContext) -> KeyboardLayout {
        var rows = zhuyinRows.map { row in
            row.map { Key(.input(String($0.0)), label: $0.1) }
        }
        rows.append(bottomRow(context, units: 11, punctuation: false, trailingBackspace: true))
        return KeyboardLayout(rows: rows, units: 11)
    }

    // MARK: Numbers and symbols

    static func numbers(_ context: LayoutContext) -> KeyboardLayout {
        let chinese = !context.mode.isEnglish
        let second = chinese
            ? ["－", "／", "：", "；", "（", "）", "＄", "＠", "「", "」"]
            : ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
        let third = chinese ? ["。", "，", "、", "？", "！"] : [".", ",", "?", "!", "'"]
        return symbolBlock(
            context,
            first: "1234567890".map(String.init),
            second: second,
            third: third,
            switchLabel: "#+=",
            switchTo: .symbols
        )
    }

    static func symbols(_ context: LayoutContext) -> KeyboardLayout {
        let chinese = !context.mode.isEnglish
        let first = chinese
            ? ["【", "】", "｛", "｝", "＃", "％", "＾", "＊", "＋", "＝"]
            : ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]
        let second = chinese
            ? ["＿", "—", "＼", "｜", "～", "《", "》", "＆", "·", "…"]
            : ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"]
        let third = chinese ? ["『", "』", "〈", "〉", "．"] : [".", ",", "?", "!", "'"]
        return symbolBlock(
            context,
            first: first,
            second: second,
            third: third,
            switchLabel: "123",
            switchTo: .numbers
        )
    }

    private static func symbolBlock(
        _ context: LayoutContext, first: [String], second: [String], third: [String],
        switchLabel: String, switchTo: KeyboardPage
    ) -> KeyboardLayout {
        func commit(_ text: String, width: Double = 1) -> Key {
            Key(.commit(text), label: text, width: width)
        }
        return KeyboardLayout(rows: [
            first.map { commit($0) },
            second.map { commit($0) },
            [Key(.page(switchTo), label: switchLabel, width: 1.3, role: .function), .spacer(0.2)]
                + third.map { commit($0, width: 1.4) }
                + [.spacer(0.2), backspace(width: 1.3)],
            bottomRow(context, units: 10),
        ], units: 10)
    }

    // MARK: Shared pieces

    static func backspace(width: Double) -> Key {
        Key(.backspace, symbol: "delete.left", width: width, role: .function)
    }

    static func bottomRow(
        _ context: LayoutContext, units: Double, punctuation: Bool = true, trailingBackspace: Bool = false
    ) -> [Key] {
        let chinese = !context.mode.isEnglish
        var leading: [Key] = []
        if context.page == .letters {
            leading.append(Key(.page(.numbers), label: "123", width: 1.4, role: .function))
        } else {
            leading.append(Key(
                .page(.letters),
                label: chinese ? context.mode.badge : "ABC",
                width: 1.4,
                role: .function
            ))
        }
        if context.showsGlobe {
            leading.append(Key(.nextKeyboard, symbol: "globe", width: 1.1, role: .function))
        }
        leading.append(Key(.toggleLanguage, label: chinese ? "英" : "中", width: 1.1, role: .function))

        var trailing: [Key] = []
        if punctuation {
            trailing.append(Key(.commit(chinese ? "，" : ","), label: chinese ? "，" : ",", width: 0.9))
            trailing.append(Key(.commit(chinese ? "。" : "."), label: chinese ? "。" : ".", width: 0.9))
        }
        if trailingBackspace {
            trailing.append(backspace(width: 1.5))
        }
        trailing.append(Key(
            .enter,
            label: context.returnLabel,
            width: 1.7,
            role: context.returnIsPrimary ? .primary : .function
        ))

        let used = (leading + trailing).reduce(0) { $0 + $1.width }
        let space = Key(
            .space,
            label: chinese ? context.mode.traditionalName : context.mode.englishName,
            width: max(units - used, 2)
        )
        return leading + [space] + trailing
    }
}
