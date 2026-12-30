import XCTest

/// Plays through everyday typing with real touches and records what the user would
/// see after each step. Set `KEYKEY_WALKTHROUGH_DIR` to keep the screenshots and log.
final class WalkthroughUITests: XCUITestCase {
    private var step = 0
    private var log: [String] = []
    private let output = ProcessInfo.processInfo.environment["KEYKEY_WALKTHROUGH_DIR"] ?? NSTemporaryDirectory()

    private func record(_ name: String) {
        step += 1
        let label = String(format: "%02d-%@", step, name)
        let bar = app.cells.allElementsBoundByIndex.prefix(10).map(\.label).joined(separator: " ")
        log.append("\(label)\ttext=\(text.debugDescription)\tbar=\(bar)")
        try? app.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: output).appendingPathComponent(label + ".png"))
    }

    override func tearDown() {
        try? log.joined(separator: "\n").write(
            toFile: output + "/log-\(name.filter(\.isLetter)).txt", atomically: true, encoding: .utf8
        )
    }

    private func tap(_ letters: String) {
        for letter in letters {
            key(String(letter)).tap()
        }
    }

    private func swipe(_ from: String, _ to: String) {
        let start = key(from).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = key(to).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.05)
    }

    func testTappedTypingAndBackspace() {
        tap("neihou"); record("tap-neihou")
        key("Delete").tap(); record("backspace-1")
        key("Delete").tap(); record("backspace-2")
        tap("ngogoneuisingkeiyathonangdouwuihaam"); record("sentence")
        key("Delete").tap(); record("sentence-backspace-1")
        key("Delete").tap(); record("sentence-backspace-2")
        tap("wuihaam"); record("sentence-retyped")
        key("Space").tap(); record("sentence-committed")
        key("Delete").tap(); record("delete-committed-char")
    }

    func testSuggestionsAfterCommit() {
        tap("ngo"); key("Space").tap(); record("after-ngo")
        app.cells.firstMatch.tap(); record("picked-first-suggestion")
        app.cells.firstMatch.tap(); record("picked-second-suggestion")
        tap("hai"); record("typing-over-suggestions")
        key("Space").tap(); record("committed")
        key("Switch to English").tap(); record("english-from-suggestions")
        tap("ok"); record("english-typed")
    }

    func testSwipesAndBackspace() {
        swipe("h", "o"); record("swipe-ho")
        swipe("g", "o"); record("swipe-go")
        key("Delete").tap(); record("backspace-1")
        key("Delete").tap(); record("backspace-2")
        swipe("h", "o"); record("swipe-ho-again")
        app.cells.firstMatch.tap(); record("picked-alternative")
        tap("ma"); record("tapped-after-swipe")
        key("Space").tap(); record("committed")
    }

    func testFirstSwipeAndModes() {
        swipe("h", "o"); record("very-first-swipe")
        XCTAssertFalse(text.isEmpty, "the first swipe after the keyboard appears must not be dropped")
        key("Space").tap(); record("committed-swipe")
        app.buttons["Show all candidates"].firstMatch.tap(); record("expanded-suggestions")
        app.buttons["Show keys"].firstMatch.tap(); record("collapsed")
        key("Switch to English").tap(); record("english")
        swipe("h", "p"); record("english-swipe")
        key("Delete").tap(); record("english-swipe-backspace")
        app.cells["速  速成五代（香港）"].firstMatch.tap(); record("quick-mode")
    }
}
