import CoreGraphics

/// The geometry a swipe is decoded against: where the centre of each character key sits.
///
/// A layout is a plain value. Build it from the frames of your real key views so the
/// decoder sees exactly what the user sees, and rebuild it whenever the keyboard is
/// resized or rotated (creating a layout is cheap).
public struct SwipeKeyboardLayout: Sendable, Equatable {
    /// Centre of every swipeable key, in any consistent coordinate space.
    public let keyCenters: [Character: CGPoint]

    /// Typical key pitch (centre-to-centre distance of horizontal neighbours).
    /// All decoder tolerances are expressed as multiples of this value, so the
    /// decoder behaves identically on a phone, a tablet, or in unit-less test space.
    public let keyWidth: CGFloat

    /// Creates a layout from key centres.
    ///
    /// Characters are matched case-insensitively: both the layout and the lexicon are
    /// folded to lowercase.
    public init(keyCenters: [Character: CGPoint], keyWidth: CGFloat) {
        var folded: [Character: CGPoint] = [:]
        folded.reserveCapacity(keyCenters.count)
        for (character, center) in keyCenters {
            folded[SwipeKeyboardLayout.fold(character)] = center
        }
        self.keyCenters = folded
        self.keyWidth = max(keyWidth, .leastNonzeroMagnitude)
    }

    /// Creates a layout from the frames of the key views.
    ///
    /// `keyWidth` is taken as the median frame width, which is robust against a few
    /// wide keys sharing the layout.
    public init(keyFrames: [Character: CGRect]) {
        let widths = keyFrames.values.map(\.width).sorted()
        let median = widths.isEmpty ? 1 : widths[widths.count / 2]
        self.init(
            keyCenters: keyFrames.mapValues { CGPoint(x: $0.midX, y: $0.midY) },
            keyWidth: median
        )
    }

    /// A conventional three-row staggered layout filling `size`.
    ///
    /// Useful for tests, demos and prototypes. Production keyboards should prefer
    /// ``init(keyFrames:)`` with their real key frames.
    public static func staggered(rows: [String], size: CGSize) -> SwipeKeyboardLayout {
        let longest = CGFloat(rows.map(\.count).max() ?? 1)
        let keyWidth = size.width / max(longest, 1)
        let rowHeight = size.height / CGFloat(max(rows.count, 1))
        var centers: [Character: CGPoint] = [:]
        for (rowIndex, row) in rows.enumerated() {
            let inset = (size.width - CGFloat(row.count) * keyWidth) / 2
            for (column, character) in row.enumerated() {
                centers[character] = CGPoint(
                    x: inset + (CGFloat(column) + 0.5) * keyWidth,
                    y: (CGFloat(rowIndex) + 0.5) * rowHeight
                )
            }
        }
        return SwipeKeyboardLayout(keyCenters: centers, keyWidth: keyWidth)
    }

    /// The standard QWERTY letter block filling `size`.
    public static func qwerty(size: CGSize = CGSize(width: 10, height: 3)) -> SwipeKeyboardLayout {
        staggered(rows: ["qwertyuiop", "asdfghjkl", "zxcvbnm"], size: size)
    }

    /// The key whose centre is closest to `point`, if the layout has any keys.
    public func nearestKey(to point: CGPoint) -> Character? {
        var best: Character?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (character, center) in keyCenters {
            let dx = center.x - point.x
            let dy = center.y - point.y
            let distance = dx * dx + dy * dy
            if distance < bestDistance {
                bestDistance = distance
                best = character
            }
        }
        return best
    }

    static func fold(_ character: Character) -> Character {
        let lowered = character.lowercased()
        return lowered.count == 1 ? lowered.first! : character
    }
}
