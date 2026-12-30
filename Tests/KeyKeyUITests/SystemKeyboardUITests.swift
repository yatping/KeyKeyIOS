import XCTest

/// Exercises the real keyboard extension inside Safari, which the in-app practice
/// screen cannot do. It needs setting up by hand, so it is skipped otherwise:
///
///     xcrun simctl spawn booted defaults write -g AppleKeyboards -array \
///         "<bundle id>.Keyboard" "en_GB@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji"
///     (restart the simulator, install the app, then serve and open a page holding
///     `<textarea aria-label="box">`)
///
/// Set `KEYKEY_WALKTHROUGH_DIR` to keep the screenshots and log.
final class SystemKeyboardUITests: XCTestCase {
    private let output = ProcessInfo.processInfo.environment["KEYKEY_WALKTHROUGH_DIR"] ?? NSTemporaryDirectory()

    private func shot(_ app: XCUIApplication, _ name: String) {
        try? app.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: output).appendingPathComponent("sys-\(name).png"))
    }

    /// Picks KeyKey from the globe key's menu unless it is already showing
    /// (only KeyKey has a "Switch to …" key). The first launch after a restart takes
    /// several seconds in the simulator, and picking the keyboard again while it is
    /// still coming up leaves a blank placeholder, so this waits before it picks.
    private func showKeyKey(in safari: XCUIApplication, ownKeys: NSPredicate) {
        let own = safari.keys.matching(ownKeys).firstMatch
        for attempt in 0 ..< 3 where !own.waitForExistence(timeout: attempt == 0 ? 20 : 2) {
            if attempt > 0 {
                pickKeyboard("English", in: safari)
            }
            pickKeyboard("KeyKey", in: safari)
            _ = own.waitForExistence(timeout: 12)
        }
    }

    private func pickKeyboard(_ name: String, in safari: XCUIApplication) {
        safari.buttons["Next keyboard"].firstMatch.press(forDuration: 1.2)
        sleep(1)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let wanted = NSPredicate(format: "label CONTAINS[c] %@", name)
        for app in [safari, springboard] {
            let item = app.descendants(matching: .any).matching(wanted).firstMatch
            if item.exists {
                item.tap()
                break
            }
        }
        sleep(2)
    }

    /// Types into a web page's text box with the real extension.
    func testTypingInAnotherApp() throws {
        continueAfterFailure = false
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.activate()
        let box = safari.textViews["box"].firstMatch
        try XCTSkipUnless(box.waitForExistence(timeout: 8), "needs the test page open in Safari")
        box.tap()
        sleep(3)
        for name in ["Continue"] where safari.buttons[name].firstMatch.exists {
            safari.buttons[name].firstMatch.tap()
            sleep(2)
        }
        var log: [String] = []
        let ownKeys = NSPredicate(format: "label BEGINSWITH 'Switch to '")
        showKeyKey(in: safari, ownKeys: ownKeys)
        func key(_ name: String) -> XCUIElement {
            safari.keys[name].firstMatch
        }
        func type(_ letters: String) {
            letters.forEach { key(String($0)).tap() }
        }
        func swipe(_ from: String, _ to: String) {
            key(from).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
                forDuration: 0.05,
                thenDragTo: key(to).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
                withVelocity: .slow, thenHoldForDuration: 0.05
            )
        }
        func text() -> String {
            (box.value as? String) ?? ""
        }
        func record(_ name: String) {
            shot(safari, name)
            log.append("\(name)\ttext=\(text())")
            try? log.joined(separator: "\n").write(toFile: output + "/sys-log.txt", atomically: true, encoding: .utf8)
        }
        XCTAssertTrue(
            safari.keys.matching(ownKeys).firstMatch.waitForExistence(timeout: 10),
            "the KeyKey extension should be showing"
        )
        if key("Switch to Chinese").exists {
            key("Switch to Chinese").tap() // left in English by an earlier run
        }
        record("01-keykey-up")
        let before = text() // whatever an earlier run left in the box
        type("neihou")
        record("02-neihou")
        XCTAssertEqual(text(), before + "你好")
        key("Delete").tap()
        record("03-backspace")
        XCTAssertEqual(text(), before + "你")
        type("hou")
        record("04-retyped")
        XCTAssertEqual(text(), before + "你好")
        key("Space").tap()
        record("05-committed-with-suggestions")
        safari.cells.firstMatch.tap()
        record("06-picked-suggestion")
        swipe("h", "o")
        record("07-swipe")
        swipe("g", "o")
        record("08-second-swipe")
        key("Delete").tap()
        record("09-swipe-backspace")
        key("Delete").tap()
        record("10-swipe-backspace-2")
        key("Delete").tap()
        record("11-delete-committed")
        XCTAssertEqual(text(), before + "你好")
        type("ngogoneuisingkeiyathonangdouwuihaam")
        record("12-sentence")
        key("Space").tap()
        record("13-sentence-committed")
        key("Switch to English").tap()
        record("14-english")
        type("ok")
        record("15-english-typed")
        XCTAssertTrue(text().hasSuffix("ok"))
    }
}
