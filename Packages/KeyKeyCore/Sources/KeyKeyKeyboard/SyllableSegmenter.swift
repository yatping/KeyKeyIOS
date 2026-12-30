import Foundation

/// Finds where the last syllable of a run of romanised Cantonese starts, so that
/// Backspace can remove a whole character instead of one letter of its spelling.
struct SyllableSegmenter {
    /// Typed between syllables to keep their letters apart.
    static let separator: Character = "'"

    let syllables: Set<String>
    private let longest: Int

    init(syllables: Set<String>) {
        self.syllables = syllables
        longest = syllables.map(\.count).max() ?? 0
    }

    /// Reads the first column of a `syllable<TAB>weight` vocabulary file.
    init(contentsOf url: URL) {
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        self.init(syllables: Set(text.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            guard !line.hasPrefix("#"), let word = line.split(separator: "\t").first else { return nil }
            return word.lowercased()
        }))
    }

    /// How many keystrokes at the end of `reading` make up its last unit: the last
    /// syllable, or the letters after it that are not a syllable yet. Separators that
    /// would be left dangling are included.
    func lengthOfLastUnit(in reading: String) -> Int {
        var letters = Array(reading.lowercased())
        var count = 0
        while letters.last == Self.separator {
            letters.removeLast()
            count += 1
        }
        let chunk = Array(letters.split(separator: Self.separator, omittingEmptySubsequences: false).last ?? [])
        guard !chunk.isEmpty else { return count }
        var unit = lastUnit(of: chunk)
        if unit == chunk.count, letters.count > chunk.count {
            unit += 1 // the separator in front of a chunk that is going away entirely
        }
        return count + unit
    }

    private func lastUnit(of chunk: [Character]) -> Int {
        let length = chunk.count
        // fewest[i]: the fewest syllables that spell the first i letters exactly.
        var fewest = [Int?](repeating: nil, count: length + 1)
        fewest[0] = 0
        for end in 1 ... length {
            for start in stride(from: end - 1, through: max(0, end - longest), by: -1) {
                guard let before = fewest[start], syllables.contains(String(chunk[start ..< end])) else { continue }
                fewest[end] = min(fewest[end] ?? .max, before + 1)
            }
        }
        if let total = fewest[length] {
            // Among the best splits, take the one with the longest final syllable.
            for start in max(0, length - longest) ..< length
                where fewest[start] == total - 1 && syllables.contains(String(chunk[start ..< length])) {
                return length - start
            }
        }
        // The end is not a syllable yet: it is whatever follows the last complete one.
        let complete = (0 ..< length).last { fewest[$0] != nil } ?? 0
        return length - complete
    }
}
