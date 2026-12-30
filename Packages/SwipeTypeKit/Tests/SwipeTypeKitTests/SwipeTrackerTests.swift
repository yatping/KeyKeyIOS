import CoreGraphics
@testable import SwipeTypeKit
import XCTest

final class SwipeTrackerTests: XCTestCase {
    func testSmallMovementStaysATap() {
        var tracker = SwipeTracker(keyWidth: 40)
        tracker.begin(at: CGPoint(x: 100, y: 100))
        XCTAssertEqual(tracker.move(to: CGPoint(x: 108, y: 103)), .undecided)
        XCTAssertEqual(tracker.end(), .tap(CGPoint(x: 100, y: 100)))
        XCTAssertEqual(tracker.phase, .idle)
    }

    func testTravelBecomesASwipe() {
        var tracker = SwipeTracker(keyWidth: 40)
        tracker.begin(at: CGPoint(x: 100, y: 100))
        XCTAssertEqual(tracker.move(to: CGPoint(x: 120, y: 100)), .undecided)
        XCTAssertEqual(tracker.move(to: CGPoint(x: 140, y: 100)), .swiping)
        tracker.move(to: CGPoint(x: 200, y: 110))
        guard case let .swipe(path) = tracker.end(at: CGPoint(x: 240, y: 120)) else {
            return XCTFail("expected a swipe")
        }
        XCTAssertEqual(path.first, CGPoint(x: 100, y: 100))
        XCTAssertEqual(path.last, CGPoint(x: 240, y: 120))
        XCTAssertGreaterThanOrEqual(path.count, 4)
    }

    func testRestingFingerNeverBecomesASwipe() {
        var tracker = SwipeTracker(keyWidth: 40)
        tracker.begin(at: CGPoint(x: 100, y: 100), time: 10)
        XCTAssertEqual(tracker.move(to: CGPoint(x: 101, y: 100), time: 10.5), .holding)
        XCTAssertEqual(tracker.move(to: CGPoint(x: 300, y: 100), time: 10.6), .holding)
        XCTAssertEqual(tracker.end(), .tap(CGPoint(x: 100, y: 100)))
    }

    func testJitterIsThinned() {
        var tracker = SwipeTracker(keyWidth: 40)
        tracker.begin(at: .zero)
        tracker.move(to: CGPoint(x: 60, y: 0))
        let before = tracker.path.count
        for _ in 0 ..< 20 {
            tracker.move(to: CGPoint(x: 60.5, y: 0.2))
        }
        XCTAssertEqual(tracker.path.count, before)
    }
}
