import Foundation

/// The vocabulary a swipe can resolve to: words with a relative weight.
///
/// SwipeTypeKit is language-agnostic. A "word" is any string whose characters appear
/// on the keyboard: English words, pinyin or Jyutping syllables, Cangjie codes, and so on.
/// Characters that are not on the layout (apostrophes, hyphens, tone marks) are simply
/// skipped when the ideal path is drawn, so `don't` is swiped as `d-o-n-t`.
public struct SwipeLexicon: Sendable {
    public struct Entry: Sendable, Equatable {
        /// The text returned to the caller when this entry wins.
        public var word: String
        /// Relative frequency. Any positive scale works (raw counts, per-million, 1...N);
        /// only ratios between entries matter.
        public var weight: Double

        public init(_ word: String, weight: Double = 1) {
            self.word = word
            self.weight = weight
        }
    }

    public private(set) var entries: [Entry]

    public init(_ entries: [Entry]) {
        self.entries = entries.filter { !$0.word.isEmpty && $0.weight > 0 && $0.weight.isFinite }
    }

    /// Creates an unweighted lexicon.
    public init(words: some Sequence<String>) {
        self.init(words.map { Entry($0) })
    }

    /// Parses `word<TAB>weight` lines.
    ///
    /// Blank lines and lines starting with `#` are ignored. A missing or unparsable
    /// weight defaults to `1`.
    public init(tsv text: String) {
        var parsed: [Entry] = []
        text.enumerateLines { line, _ in
            guard let first = line.utf8.first, first != UInt8(ascii: "#") else { return }
            let fields = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard let word = fields.first, !word.isEmpty else { return }
            let weight = fields.count > 1 ? Double(fields[1]) ?? 1 : 1
            parsed.append(Entry(String(word), weight: weight))
        }
        self.init(parsed)
    }

    /// Loads a `word<TAB>weight` file. See ``init(tsv:)``.
    public init(contentsOf url: URL) throws {
        try self.init(tsv: String(contentsOf: url, encoding: .utf8))
    }

    public var count: Int {
        entries.count
    }

    public var isEmpty: Bool {
        entries.isEmpty
    }
}
