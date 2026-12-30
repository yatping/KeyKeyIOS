import CoreGraphics
import KeyKeyCore
@testable import KeyKeyKeyboard
import XCTest

final class KeyboardLayoutTests: XCTestCase {
    func testEveryModeAndPageFillsItsRows() throws {
        for mode in InputMode.chinese + [.english] {
            for page in [KeyboardPage.letters, .numbers, .symbols] {
                for globe in [false, true] {
                    var context = LayoutContext(mode: mode)
                    context.page = page
                    context.showsGlobe = globe
                    let layout = KeyboardLayouts.make(context)
                    for row in layout.rows {
                        let width = row.reduce(0) { $0 + $1.width }
                        XCTAssertLessThanOrEqual(width, layout.units + 1e-9, "\(mode.id) \(page) overflows")
                    }
                    let bottom = try XCTUnwrap(layout.rows.last?.reduce(0) { $0 + $1.width })
                    XCTAssertEqual(bottom, layout.units, accuracy: 1e-9, "\(mode.id) \(page) bottom row")
                    XCTAssertEqual(layout.frames(in: CGSize(width: 390, height: 216)).count, layout.keys.count)
                }
            }
        }
    }

    func testCangjieKeysSendLatinLettersUnderRadicals() throws {
        let layout = try KeyboardLayouts.make(LayoutContext(mode: XCTUnwrap(InputMode.mode(id: "Generic-cj5-hk-cin"))))
        let key = layout.keys.first { $0.label == "日" }
        XCTAssertEqual(key?.action, .input("a"))
        XCTAssertEqual(key?.hint, "A")
        XCTAssertEqual(layout.keys.filter { $0.hint != nil }.count, 26)
    }

    func testQwertyShiftUppercasesAndAllLettersSwipe() {
        var context = LayoutContext(mode: .english)
        XCTAssertEqual(KeyboardLayouts.make(context).keys.compactMap(\.swipeCharacter).count, 26)
        context.shift = .on
        XCTAssertTrue(KeyboardLayouts.make(context).keys.contains { $0.action == .input("Q") })
    }

    func testFramesTileTheKeyboardWithoutOverlap() throws {
        let layout = KeyboardLayouts.make(LayoutContext(mode: .english))
        let frames = layout.frames(in: CGSize(width: 400, height: 200))
        XCTAssertEqual(frames[0], CGRect(x: 0, y: 0, width: 40, height: 50))
        // Second row has nine keys and is centred.
        XCTAssertEqual(frames[10].minX, 20, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(frames.last?.maxX), 400, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(frames.last?.maxY), 200, accuracy: 1e-6)
    }
}
