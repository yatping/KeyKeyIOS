import CoreGraphics
import KeyKeyCore
@testable import KeyKeyKeyboard
import SwipeTypeKit
import XCTest

/// A text field in memory, with the same marked-text semantics as UIKit.
final class FakeDocument: TextDocument {
    var text = ""
    var marked = ""
    var capitalizesSentences = true

    var contextBeforeInput: String? {
        text + marked
    }

    var visible: String {
        text + marked
    }

    func insert(_ string: String) {
        marked = ""
        text += string
    }

    func deleteBackward() {
        if !marked.isEmpty {
            marked.removeLast()
        } else if !text.isEmpty {
            text.removeLast()
        }
    }

    func setMarkedText(_ string: String) {
        marked = string
    }
}

final class KeyboardControllerTests: XCTestCase {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    private var document: FakeDocument!
    private var controller: KeyboardController!
    private var userDirectory: URL!
    private var suite: String!
    private var state: UserDefaults!

    override func setUp() {
        suite = "KeyKeyKeyboardTests-\(UUID().uuidString)"
        state = UserDefaults(suiteName: suite)
        userDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        document = FakeDocument()
        controller = makeController()
    }

    override func tearDown() {
        controller = nil
        state.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: userDirectory)
    }

    private func makeController(_ settings: KeyboardSettings = KeyboardSettings()) -> KeyboardController {
        let controller = KeyboardController(
            dataDirectory: Self.root.appendingPathComponent("Vendor/KeyKeyMac"),
            lexiconDirectory: Self.root.appendingPathComponent("Keyboard/Resources/Lexicons"),
            userDirectory: userDirectory, settings: settings, state: state
        )
        controller.document = document
        return controller
    }

    private func type(_ text: String) {
        for character in text {
            controller.press(.input(String(character)))
        }
    }

    private var candidates: [String] {
        controller.barItems.compactMap {
            if case let .candidate(text, _) = $0 {
                text
            } else {
                nil
            }
        }
    }

    /// Swipes the ideal path of `word` across a phone-sized letter block.
    private func swipe(_ word: String) {
        let size = CGSize(width: 390, height: 216)
        let frames = controller.layout.frames(in: size)
        var keyFrames: [Character: CGRect] = [:]
        for (key, frame) in zip(controller.layout.keys, frames) {
            if let character = key.swipeCharacter {
                keyFrames[character] = frame
            }
        }
        let layout = SwipeKeyboardLayout(keyFrames: keyFrames)
        controller.prepareSwipeSynchronously(layout: layout)
        var path: [CGPoint] = []
        var previous: Character?
        for character in word.lowercased() where character != previous {
            path.append(layout.keyCenters[character]!)
            previous = character
        }
        controller.swipe(path: path, layout: layout)
    }

    // MARK: Chinese

    func testStartsInSmartCantoneseWithModeChips() throws {
        XCTAssertNil(controller.engineError)
        XCTAssertEqual(controller.mode.id, "SmartCantonese")
        XCTAssertEqual(controller.barItems, try [
            .mode(XCTUnwrap(InputMode.mode(id: "SmartCantonese")), isCurrent: true),
            .mode(XCTUnwrap(InputMode.mode(id: "Generic-simplex5-hk-cin")), isCurrent: false),
            .mode(.english, isCurrent: false),
        ])
    }

    func testTypingShowsInlineCompositionThenCommitsOnSpace() {
        type("neihou")
        XCTAssertEqual(document.marked, "你好")
        XCTAssertEqual(document.text, "")
        XCTAssertEqual(candidates.first, "你好")
        controller.press(.space)
        XCTAssertEqual(document.text, "你好")
        XCTAssertEqual(document.marked, "")
    }

    func testPickingACandidate() throws {
        type("nei")
        let index = try XCTUnwrap(try controller.barItems.firstIndex(of: .candidate(
            "呢",
            index: XCTUnwrap(candidates.firstIndex(of: "呢"))
        )))
        controller.select(controller.barItems[index])
        XCTAssertEqual(document.visible, "呢")
    }

    func testBackspaceEditsCompositionThenDeletesDocumentText() {
        document.text = "係"
        type("ne")
        controller.press(.backspace)
        controller.press(.backspace)
        XCTAssertEqual(document.visible, "係")
        controller.press(.backspace)
        XCTAssertEqual(document.visible, "")
    }

    func testPunctuationCommitsTheCompositionFirst() {
        type("neihou")
        controller.press(.commit("！"))
        XCTAssertEqual(document.text, "你好！")
        XCTAssertEqual(document.marked, "")
    }

    func testCompositionCanStayOutOfTheTextField() {
        var settings = KeyboardSettings()
        settings.inlineComposition = false
        controller = makeController(settings)
        type("neihou")
        XCTAssertEqual(document.visible, "")
        XCTAssertEqual(controller.barItems.first, .reading("你好"))
        controller.press(.space)
        XCTAssertEqual(document.text, "你好")
    }

    func testFinishCompositionKeepsWhatWasTyped() {
        type("neihou")
        controller.finishComposition()
        XCTAssertEqual(document.text, "你好")
        XCTAssertEqual(document.marked, "")
    }

    func testExternalEditAbandonsComposition() {
        type("nei")
        document.marked = ""
        controller.documentDidChange()
        XCTAssertTrue(candidates.isEmpty)
        type("hou")
        XCTAssertEqual(document.marked, "好")
    }

    func testSwitchingToQuickChangesLayoutAndEngine() throws {
        try controller.select(.mode(XCTUnwrap(InputMode.mode(id: "Generic-simplex5-hk-cin")), isCurrent: false))
        XCTAssertEqual(controller.layoutContext.mode.layout, .cangjie)
        type("of") // 人火: first and last radical of 你
        XCTAssertTrue(candidates.contains("你"), "\(candidates.prefix(12))")
    }

    func testModeIsRememberedAcrossLaunches() throws {
        try controller.select(mode: XCTUnwrap(InputMode.mode(id: "Generic-simplex5-hk-cin")))
        controller.toggleLanguage()
        controller = makeController()
        XCTAssertTrue(controller.mode.isEnglish)
        controller.toggleLanguage()
        XCTAssertEqual(controller.mode.id, "Generic-simplex5-hk-cin")
    }

    func testCantoneseSwipeFeedsTheEngine() {
        swipe("nei")
        XCTAssertEqual(document.marked, "你")
        swipe("hou")
        XCTAssertEqual(document.marked, "你好")
        XCTAssertTrue(controller.barItems.contains {
            if case .swipeAlternative = $0 {
                true
            } else {
                false
            }
        })
        controller.press(.space)
        XCTAssertEqual(document.text, "你好")
    }

    func testSecondCantoneseSwipeLeavesTheFirstSyllableAlone() {
        swipe("ngo")
        XCTAssertEqual(document.marked, "我")
        // "ngo" + "ng" must not be re-read as "ngong".
        swipe("ng")
        XCTAssertEqual(document.marked.first, "我")
        XCTAssertEqual(document.marked.count, 2)
    }

    func testBackspaceAfterCantoneseSwipeRemovesTheWholeSyllable() {
        swipe("nei")
        swipe("hou")
        XCTAssertEqual(document.marked, "你好")
        controller.press(.backspace)
        XCTAssertEqual(document.marked, "你")
        swipe("hou")
        XCTAssertEqual(document.marked, "你好")

        controller.press(.enter)
        swipe("ngo")
        controller.press(.backspace)
        XCTAssertEqual(document.marked, "")
        XCTAssertEqual(document.text, "你好")
    }

    func testTappingAfterACantoneseSwipeStartsANewSyllable() {
        swipe("ngo")
        for key in ["n", "g"] {
            controller.press(.input(key))
        }
        XCTAssertEqual(document.marked.first, "我")
        XCTAssertEqual(document.marked.count, 2)
    }

    func testCantoneseSwipeAlternativeReplacesTheSyllable() throws {
        swipe("hou")
        let alternative = try XCTUnwrap(controller.barItems.compactMap { item -> String? in
            if case let .swipeAlternative(text) = item {
                text
            } else {
                nil
            }
        }.first)
        let before = document.marked
        controller.select(.swipeAlternative(alternative))
        XCTAssertFalse(document.marked.isEmpty)
        XCTAssertTrue(controller.barItems.contains(.swipeAlternative("hou")))
        controller.select(.swipeAlternative("hou"))
        XCTAssertEqual(document.marked, before)
    }

    // MARK: English

    func testEnglishTypingCapitalisesSentences() {
        controller.toggleLanguage()
        XCTAssertEqual(controller.layoutContext.shift, .on)
        for key in ["H", "i"] {
            controller.press(.input(key))
        }
        XCTAssertEqual(controller.layoutContext.shift, .off)
        controller.press(.space)
        controller.press(.space)
        XCTAssertEqual(document.text, "Hi. ")
        XCTAssertEqual(controller.layoutContext.shift, .on)
    }

    func testEnglishSwipeSpacesWordsAndOffersAlternatives() {
        controller.toggleLanguage()
        swipe("people")
        XCTAssertEqual(document.text, "People")
        swipe("world")
        XCTAssertEqual(document.text, "People world")
        XCTAssertTrue(controller.barItems.contains {
            if case .swipeAlternative = $0 {
                true
            } else {
                false
            }
        })
        controller.press(.commit("."))
        XCTAssertEqual(document.text, "People world.")
    }

    func testTappingAfterASwipeStartsANewWord() {
        controller.toggleLanguage()
        swipe("people")
        type("go")
        XCTAssertEqual(document.text, "People go")
    }

    func testBackspaceAfterSwipeRemovesTheWord() {
        controller.toggleLanguage()
        document.text = "Say "
        controller.documentDidChange()
        swipe("something")
        XCTAssertEqual(document.text, "Say something")
        controller.press(.backspace)
        XCTAssertEqual(document.text, "Say ")
    }

    func testShiftDoubleTapLocks() {
        document.capitalizesSentences = false
        controller.toggleLanguage()
        controller.press(.shift)
        XCTAssertEqual(controller.layoutContext.shift, .on)
        controller.press(.shift)
        XCTAssertEqual(controller.layoutContext.shift, .locked)
        type("ab")
        XCTAssertEqual(controller.layoutContext.shift, .locked)
        controller.press(.shift)
        XCTAssertEqual(controller.layoutContext.shift, .off)
    }

    func testWorksInEnglishWithoutEngineData() {
        controller = KeyboardController(
            dataDirectory: nil,
            userDirectory: userDirectory,
            settings: KeyboardSettings(),
            state: state
        )
        controller.document = document
        XCTAssertNotNil(controller.engineError)
        type("ok")
        XCTAssertEqual(document.text, "ok")
    }
}
