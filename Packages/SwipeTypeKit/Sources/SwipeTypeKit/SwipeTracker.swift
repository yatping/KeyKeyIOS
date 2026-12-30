import CoreGraphics
import Foundation

/// Decides, while a finger is down, whether it is tapping a key or swiping a word.
///
/// Feed it the touch as it happens. It stays ``Phase/undecided`` while the finger
/// is still inside the tolerance of an ordinary (slightly sloppy) tap, and commits
/// to ``Phase/swiping`` once the finger has clearly travelled. Your keyboard keeps
/// its normal tap behaviour until then, so swipe support never slows down tapping.
///
/// ```swift
/// var tracker = SwipeTracker(keyWidth: layout.keyWidth)
/// tracker.begin(at: point)                    // touchesBegan
/// if tracker.move(to: point) == .swiping {    // touchesMoved
///     hideKeyPopup(); trail.extend(to: point)
/// }
/// switch tracker.end() {                      // touchesEnded
/// case .tap(let point): commitKey(at: point)
/// case .swipe(let path): show(decoder.decode(path))
/// }
/// ```
public struct SwipeTracker: Sendable {
    public struct Configuration: Sendable, Equatable {
        /// Distance from the touch-down point, in key widths, after which the touch
        /// is a swipe.
        public var activationDistance = 0.75
        /// New points closer than this to the previous one, in key widths, are
        /// dropped. Keeps paths small without losing shape.
        public var minimumPointSpacing = 0.06
        /// A finger that rests this long before moving is treated as a deliberate
        /// press (for long-press menus, cursor dragging) and never becomes a swipe.
        public var holdDuration: TimeInterval = 0.35

        public init() {}
    }

    public enum Phase: Sendable, Equatable {
        /// No touch is being tracked.
        case idle
        /// Finger is down but has not moved enough to tell a tap from a swipe.
        case undecided
        /// The touch is a swipe.
        case swiping
        /// The finger rested before moving; the touch will end as a tap.
        case holding
    }

    public enum Outcome: Sendable, Equatable {
        /// The touch was a tap; the point is where the finger went down.
        case tap(CGPoint)
        /// The touch was a swipe; the full path is ready for ``SwipeDecoder``.
        case swipe([CGPoint])
    }

    public let keyWidth: CGFloat
    public let configuration: Configuration
    public private(set) var phase: Phase = .idle
    /// The recorded path of the current touch.
    public private(set) var path: [CGPoint] = []

    private var startTime: TimeInterval = 0

    public init(keyWidth: CGFloat, configuration: Configuration = Configuration()) {
        self.keyWidth = max(keyWidth, .leastNonzeroMagnitude)
        self.configuration = configuration
    }

    /// Starts tracking a touch. `time` is any monotonic clock, such as `UITouch.timestamp`.
    public mutating func begin(at point: CGPoint, time: TimeInterval = 0) {
        path = [point]
        startTime = time
        phase = .undecided
    }

    /// Records a movement and returns the phase after it.
    @discardableResult
    public mutating func move(to point: CGPoint, time: TimeInterval = 0) -> Phase {
        guard let origin = path.first, let last = path.last else { return phase }
        switch phase {
        case .idle, .holding:
            return phase
        case .undecided:
            let travelled = hypot(point.x - origin.x, point.y - origin.y)
            if travelled >= CGFloat(configuration.activationDistance) * keyWidth {
                phase = .swiping
            } else if time - startTime >= configuration.holdDuration {
                phase = .holding
                return phase
            }
        case .swiping:
            break
        }
        let spacing = hypot(point.x - last.x, point.y - last.y)
        if spacing >= CGFloat(configuration.minimumPointSpacing) * keyWidth {
            path.append(point)
        }
        return phase
    }

    /// Finishes the touch and reports what it was.
    public mutating func end(at point: CGPoint? = nil) -> Outcome {
        defer { cancel() }
        let origin = path.first ?? point ?? .zero
        guard phase == .swiping else { return .tap(origin) }
        if let point, point != path.last {
            path.append(point)
        }
        return .swipe(path)
    }

    /// Abandons the touch (for example on `touchesCancelled`).
    public mutating func cancel() {
        phase = .idle
        path = []
    }
}
