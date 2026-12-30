import CoreGraphics
@testable import SwipeTypeKit
import XCTest

final class SwipeDecoderTests: XCTestCase {
    static let lexicon: SwipeLexicon = {
        let url = Bundle.module.url(forResource: "en-sample", withExtension: "tsv")!
        return try! SwipeLexicon(contentsOf: url) // swiftlint:disable:this force_try
    }()

    /// Phone-like proportions: 39 pt key pitch, 54 pt rows.
    static let layout = SwipeKeyboardLayout.qwerty(size: CGSize(width: 390, height: 162))
    static let decoder = SwipeDecoder(layout: layout, lexicon: lexicon)

    func testLexiconLoads() {
        XCTAssertEqual(Self.lexicon.count, 3000)
        XCTAssertEqual(Self.lexicon.entries.first?.word, "the")
        XCTAssertGreaterThan(Self.decoder.wordCount, 2900)
    }

    func testPerfectSwipesDecodeToTheirWord() throws {
        for word in ["hello", "world", "keyboard", "people", "because", "through", "something"] {
            guard Self.lexicon.entries.contains(where: { $0.word == word }) else { continue }
            let path = try XCTUnwrap(Self.decoder.idealPath(for: word))
            let result = Self.decoder.decode(path)
            XCTAssertEqual(result.first?.word, word, "ideal path for \(word) decoded as \(result.map(\.word))")
        }
    }

    func testConfidenceSumsToOne() throws {
        let path = try XCTUnwrap(Self.decoder.idealPath(for: "would"))
        let result = Self.decoder.decode(path, limit: 5)
        XCTAssertFalse(result.isEmpty)
        XCTAssertEqual(result.reduce(0) { $0 + $1.confidence }, 1, accuracy: 1e-9)
        XCTAssertEqual(result.map(\.score), result.map(\.score).sorted(by: >))
    }

    func testTapsAndEmptyInputDecodeToNothing() {
        XCTAssertTrue(Self.decoder.decode([]).isEmpty)
        XCTAssertTrue(Self.decoder.decode([CGPoint(x: 50, y: 50)]).isEmpty)
        XCTAssertTrue(Self.decoder.decode([CGPoint(x: 50, y: 50), CGPoint(x: 52, y: 51)]).isEmpty)
    }

    func testCaseAndPunctuationAreFolded() throws {
        let lexicon = SwipeLexicon([.init("Don't", weight: 5), .init("dint", weight: 1)])
        let decoder = SwipeDecoder(layout: Self.layout, lexicon: lexicon)
        let path = try XCTUnwrap(decoder.idealPath(for: "dont"))
        XCTAssertEqual(decoder.decode(path).first?.word, "Don't")
    }

    func testDoubledLettersCollapse() throws {
        let decoder = SwipeDecoder(layout: Self.layout, lexicon: SwipeLexicon(words: ["hello", "helot"]))
        let path = try XCTUnwrap(decoder.idealPath(for: "helo"))
        XCTAssertEqual(decoder.decode(path).first?.word, "hello")
    }

    func testFrequencyBreaksTiesBetweenIdenticalPaths() throws {
        // p-o-t, p-i-t and p-u-t are all the same straight line on QWERTY.
        let lexicon = SwipeLexicon([.init("pit", weight: 10), .init("put", weight: 1000), .init("pot", weight: 50)])
        let decoder = SwipeDecoder(layout: Self.layout, lexicon: lexicon)
        let path = try XCTUnwrap(decoder.idealPath(for: "pt"))
        XCTAssertEqual(decoder.decode(path).map(\.word), ["put", "pot", "pit"])
    }

    func testAccurateSwipeBeatsAMoreFrequentNeighbour() throws {
        // `help` is about 18 times more common than `hello` and ends one key away.
        let lexicon = SwipeLexicon([.init("help", weight: 87_501_643), .init("hello", weight: 4_878_045)])
        let decoder = SwipeDecoder(layout: Self.layout, lexicon: lexicon)
        XCTAssertEqual(try decoder.decode(XCTUnwrap(decoder.idealPath(for: "hello"))).first?.word, "hello")
        XCTAssertEqual(try decoder.decode(XCTUnwrap(decoder.idealPath(for: "help"))).first?.word, "help")
    }

    func testRelayoutSharesLexiconAndStillDecodes() throws {
        let landscape = SwipeKeyboardLayout.qwerty(size: CGSize(width: 844, height: 140))
        let decoder = Self.decoder.with(layout: landscape)
        XCTAssertEqual(decoder.wordCount, Self.decoder.wordCount)
        let path = try XCTUnwrap(decoder.idealPath(for: "people"))
        XCTAssertEqual(decoder.decode(path).first?.word, "people")
    }

    func testWorksWithNonLatinKeys() throws {
        // Any characters work as long as layout and lexicon agree (here: Zhuyin).
        let layout = SwipeKeyboardLayout.staggered(
            rows: ["ㄅㄉㄓㄚㄞㄢ", "ㄆㄊㄍㄐㄔㄗ", "ㄇㄋㄎㄑㄕㄘ"],
            size: CGSize(width: 6, height: 3)
        )
        let decoder = SwipeDecoder(layout: layout, lexicon: SwipeLexicon(words: ["ㄅㄚ", "ㄇㄚ", "ㄉㄚ"]))
        let path = try XCTUnwrap(decoder.idealPath(for: "ㄇㄚ"))
        XCTAssertEqual(decoder.decode(path).first?.word, "ㄇㄚ")
    }

    /// The headline quality bar. Words are drawn in proportion to how often they are
    /// used, and each key is missed by a Gaussian offset before corners are cut.
    func testAccuracyOnNoisySyntheticSwipes() {
        for (noise, minimumTop1, minimumTop4) in [(0.15, 0.90, 0.98), (0.30, 0.82, 0.96)] {
            let (top1, top4, trials) = Self.measureAccuracy(keyNoise: noise, trials: 1500, seed: 7)
            print(String(
                format: "noise %.2f key widths: top-1 %.1f%%  top-4 %.1f%%  (%d swipes)",
                noise,
                top1 * 100,
                top4 * 100,
                trials
            ))
            XCTAssertGreaterThanOrEqual(top1, minimumTop1, "top-1 at noise \(noise)")
            XCTAssertGreaterThanOrEqual(top4, minimumTop4, "top-4 at noise \(noise)")
        }
    }

    func testDecodePerformance() {
        var rng = SplitMix64(seed: 99)
        let words = ["something", "people", "between", "there", "would", "government", "about", "which"]
        let paths = words.compactMap { SyntheticSwipe.make($0, on: Self.decoder, keyNoise: 0.2, rng: &rng) }
        measure {
            for _ in 0 ..< 25 {
                for path in paths {
                    _ = Self.decoder.decode(path)
                }
            }
        }
    }

    static func measureAccuracy(keyNoise: Double, trials: Int, seed: UInt64) -> (Double, Double, Int) {
        var rng = SplitMix64(seed: seed)
        let entries = lexicon.entries.filter { decoder.idealPath(for: $0.word) != nil }
        let total = entries.reduce(0) { $0 + $1.weight }
        var hits1 = 0, hits4 = 0, done = 0
        for _ in 0 ..< trials {
            var pick = Double.random(in: 0 ..< total, using: &rng)
            var chosen = entries[0]
            for entry in entries {
                pick -= entry.weight
                if pick <= 0 {
                    chosen = entry; break
                }
            }
            guard let path = SyntheticSwipe.make(chosen.word, on: decoder, keyNoise: keyNoise, rng: &rng)
            else { continue }
            let result = decoder.decode(path, limit: 4).map { $0.word.lowercased() }
            done += 1
            if result.first == chosen.word.lowercased() {
                hits1 += 1
            }
            if result.contains(chosen.word.lowercased()) {
                hits4 += 1
            }
        }
        return (Double(hits1) / Double(done), Double(hits4) / Double(done), done)
    }
}
