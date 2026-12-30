import XCTest

/// Drives the practice field with real touches: the same key and swipe handling the
/// keyboard extension uses.
final class TypingUITests: XCUITestCase {
    func testTappingKeysComposesAndCommitsCantonese() {
        for letter in ["n", "e", "i", "h", "o", "u"] {
            key(letter).tap()
        }
        XCTAssertEqual(text, "你好")
        key("Space").tap()
        XCTAssertEqual(text, "你好")
        key("Delete").tap()
        XCTAssertEqual(text, "你")
    }

    func testSwipingAcrossKeysTypesASyllable() {
        // h → o is the NewYale syllable "ho".
        let start = key("h").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = key("o").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.05)
        XCTAssertFalse(text.isEmpty, "a swipe should produce a composition")
        XCTAssertTrue(app.staticTexts.count > 0)
    }

    func testSwitchingToEnglishTypesLatinLetters() {
        key("Switch to English").tap()
        for letter in ["H", "i"] {
            key(letter).tap()
        }
        XCTAssertEqual(text, "Hi")
        attachScreenshot(named: "english")
    }

    func testCandidateCanBePickedFromTheBar() {
        for letter in ["n", "e", "i"] {
            key(letter).tap()
        }
        attachScreenshot(named: "candidates")
        let candidate = app.cells["呢"].firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 3))
        candidate.tap()
        XCTAssertEqual(text, "呢")
    }
}

class XCUITestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-initialTab", "practice", "-AppleLanguages", "(zh-Hant)"]
        app.launch()
        XCTAssertTrue(key("Space").waitForExistence(timeout: 15), "the KeyKey keyboard should appear")
        // Start every test from the default mode and an empty field.
        let cantonese = app.cells["粵  智慧粵語"].firstMatch
        if cantonese.exists {
            cantonese.tap()
        }
    }

    func key(_ label: String) -> XCUIElement {
        app.keys[label].firstMatch
    }

    var text: String {
        app.textViews["practice.text"].value as? String ?? ""
    }

    func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
