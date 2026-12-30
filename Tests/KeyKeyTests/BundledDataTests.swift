import KeyKeyCore
import KeyKeyKeyboard
import SwipeTypeKit
import UIKit
import XCTest

/// Runs inside the app on a simulator or device: proves the shipped bundle contains
/// working engine data and that the real keyboard view drives a real text view.
final class BundledDataTests: XCTestCase {
    func testEngineDataShipsInsideTheKeyboardExtension() throws {
        let directory = try XCTUnwrap(KeyKeyEnvironment.engineDataDirectory())
        XCTAssertEqual(directory.pathExtension, "appex")
        for file in ["Databases/KeyKeyLexicon.klm", "DataTables/NewYale.cin", "Lexicons/yue.tsv", "Lexicons/en.tsv"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent(file).path), file)
        }
    }

    func testLicencesAreBundled() {
        for (name, ext) in [
            ("LICENSE", nil),
            ("THIRD_PARTY_NOTICES", "md"),
            ("KeyKeyMac-LICENSE", "txt"),
            ("KeyKeyMac-THIRD_PARTY_NOTICES", "md")
        ] as [(String, String?)] {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: ext), name)
        }
    }

    func testEngineTypesCantoneseOnThisPlatform() throws {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: user) }
        let engine = try KeyKeyEngine(
            dataDirectory: XCTUnwrap(KeyKeyEnvironment.engineDataDirectory()), userDirectory: user
        )
        XCTAssertTrue(engine.isLexiconMemoryMapped)
        XCTAssertEqual(engine.type("neihou").composingText, "你好")
        XCTAssertEqual(engine.handle(.space).committedText, "你好")
    }

    @MainActor
    func testKeyboardViewTypesIntoATextView() throws {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "tests-\(UUID().uuidString)"
        let state = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: user)
            state.removePersistentDomain(forName: suite)
        }
        let textView = UITextView(frame: CGRect(x: 0, y: 0, width: 390, height: 200))
        let controller = KeyboardController(
            dataDirectory: KeyKeyEnvironment.engineDataDirectory(), userDirectory: user,
            settings: KeyboardSettings(), state: state
        )
        let document = TextInputDocument(input: textView)
        controller.document = document
        let keyboard = KeyKeyInputView(controller: controller)
        keyboard.frame = CGRect(x: 0, y: 0, width: 390, height: 260)
        keyboard.layoutIfNeeded()
        XCTAssertEqual(keyboard.intrinsicContentSize.height, 260) // 44 pt bar + 4 rows of 54 pt

        for key in "neihou" {
            controller.press(.input(String(key)))
        }
        XCTAssertEqual(textView.text, "你好")
        XCTAssertNotNil(textView.markedTextRange)
        controller.press(.space)
        XCTAssertEqual(textView.text, "你好")
        XCTAssertNil(textView.markedTextRange)
        controller.press(.commit("！"))
        XCTAssertEqual(textView.text, "你好！")
    }
}
