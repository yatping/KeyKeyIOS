@testable import KeyKeyCore
import XCTest

/// Runs the real engine against the pinned upstream data in `Vendor/KeyKeyMac`.
final class KeyKeyEngineTests: XCTestCase {
    static let dataDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Vendor/KeyKeyMac")

    private var userDirectory: URL!
    private var engine: KeyKeyEngine!

    override func setUpWithError() throws {
        userDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyKeyCoreTests-\(UUID().uuidString)")
        engine = try KeyKeyEngine(dataDirectory: Self.dataDirectory, userDirectory: userDirectory)
    }

    override func tearDown() {
        engine = nil
        try? FileManager.default.removeItem(at: userDirectory)
    }

    func testBootsWithMemoryMappedLexicon() {
        XCTAssertTrue(engine.isLexiconMemoryMapped)
        XCTAssertFalse(engine.databaseVersion.isEmpty)
        XCTAssertEqual(engine.inputMethod, "SmartCantonese")
    }

    func testEveryCataloguedModeExistsInTheEngine() {
        let ids = Set(engine.availableInputMethods().map(\.id))
        for mode in InputMode.chinese {
            XCTAssertTrue(ids.contains(mode.id), "\(mode.id) is not offered by the engine")
        }
    }

    func testSmartCantoneseTypesNeiHou() {
        let typed = engine.type("neihou")
        XCTAssertEqual(typed.composingText, "你好")
        XCTAssertTrue(typed.candidatesVisible)
        XCTAssertEqual(typed.candidates.first, "你好")
        XCTAssertTrue(engine.isComposing)

        let committed = engine.handle(.space)
        XCTAssertEqual(committed.committedText, "你好")
        XCTAssertEqual(committed.composingText, "")
        XCTAssertFalse(engine.isComposing)
    }

    func testSelectingACandidateBeyondTheFirstPage() {
        let typed = engine.type("nei")
        XCTAssertGreaterThan(typed.candidates.count, typed.candidatesPerPage)
        let index = typed.candidatesPerPage + 2
        let wanted = typed.candidates[index]
        let picked = engine.selectCandidate(at: index)
        let result = picked.committedText + picked.composingText
        XCTAssertTrue(result.contains(wanted), "picked \(wanted), got \(result)")
    }

    func testBackspaceEditsTheComposition() {
        _ = engine.type("neihou")
        var snapshot = EngineSnapshot()
        for _ in 0 ..< 6 {
            snapshot = engine.handle(.backspace)
        }
        XCTAssertEqual(snapshot.composingText, "")
        XCTAssertFalse(engine.isComposing)
        // With nothing left to delete the engine hands the key back to the host.
        XCTAssertFalse(engine.handle(.backspace).handled)
    }

    func testCommitFlushesCompositionBeforePunctuation() {
        _ = engine.type("neihou")
        let snapshot = engine.commit("！")
        XCTAssertEqual(snapshot.committedText, "你好！")
        XCTAssertFalse(engine.isComposing)
    }

    func testSwitchingInputMethodPersistsAndRestarts() throws {
        try engine.switchInputMethod(to: "Generic-cj5-hk-cin")
        XCTAssertEqual(engine.inputMethod, "Generic-cj5-hk-cin")
        // 人弓火 (o n f) is 你 in Cangjie. Candidates follow every key on touch.
        let typed = engine.type("onf")
        XCTAssertEqual(typed.composingText, "人弓火")
        XCTAssertTrue(typed.candidatesVisible)
        XCTAssertEqual(typed.candidates.first, "你")
        XCTAssertEqual(engine.selectCandidate(at: 0).committedText, "你")

        engine = nil
        engine = try KeyKeyEngine(dataDirectory: Self.dataDirectory, userDirectory: userDirectory)
        XCTAssertEqual(engine.inputMethod, "Generic-cj5-hk-cin")
    }

    func testSimplifiedOutput() {
        engine.isSimplifiedOutput = true
        _ = engine.type("gwok")
        let committed = engine.handle(.space)
        XCTAssertEqual(committed.committedText, "国")
        engine.isSimplifiedOutput = false
    }

    func testMissingDataIsReported() {
        XCTAssertThrowsError(try KeyKeyEngine(
            dataDirectory: URL(fileURLWithPath: "/nonexistent"), userDirectory: userDirectory
        ))
    }
}

final class KeyboardSettingsTests: XCTestCase {
    func testRoundTripAndUnknownModesAreDropped() throws {
        let suite = "KeyKeyCoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(KeyboardSettings.load(from: defaults), KeyboardSettings())

        var settings = KeyboardSettings()
        settings.enabledModeIDs = ["HanyuPinyin", "SmartCantonese"]
        settings.swipeEnabled = false
        settings.simplifiedOutput = true
        settings.save(to: defaults)
        XCTAssertEqual(KeyboardSettings.load(from: defaults), settings)

        defaults.set(["NoSuchMode", InputMode.englishID], forKey: "enabledModeIDs")
        XCTAssertEqual(KeyboardSettings.load(from: defaults).enabledModeIDs, InputMode.defaultEnabledIDs)
    }
}
