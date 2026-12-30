#if canImport(UIKit)
    import SwipeTypeKit
    import SwipeTypeUI
    import UIKit

    /// The key area: draws the current layout and owns every touch on it.
    ///
    /// One view handles all touches (instead of a control per key) so that
    /// - a second finger can land before the first lifts, as fast typists do,
    /// - a finger can slide to a neighbouring key before lifting, and
    /// - a finger can swipe across keys to write a whole word.
    final class KeysView: UIView {
        var onPress: ((KeyAction) -> Void)?
        var onSwipe: (([CGPoint], SwipeKeyboardLayout) -> Void)?
        /// Called when the swipeable key geometry changes (new layout, rotation).
        var onSwipeLayoutChange: ((SwipeKeyboardLayout) -> Void)?

        var swipeEnabled = false
        var popupsEnabled = true

        var layoutModel = KeyboardLayout(rows: [], units: 10) {
            didSet {
                if layoutModel != oldValue {
                    rebuild()
                }
            }
        }

        private var caps: [KeyCapView] = []
        /// Touch target of each cap: its full grid cell, so there are no dead gaps.
        private var cells: [CGRect] = []
        private var swipeLayout: SwipeKeyboardLayout?
        private var laidOutSize = CGSize.zero

        private let popup = KeyPopupView()
        private let trail = SwipeTrailView()

        private struct Tracked {
            var capIndex: Int
            var tracker: SwipeTracker?
            var isSwiping = false
        }

        private var tracked: [ObjectIdentifier: Tracked] = [:]
        private var repeatTimer: Timer?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            addSubview(trail)
            addSubview(popup)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        deinit { repeatTimer?.invalidate() }

        // MARK: Layout

        private func rebuild() {
            cancelAllTouches()
            caps.forEach { $0.removeFromSuperview() }
            caps = layoutModel.keys.filter { $0.role != .spacer }.map(KeyCapView.init)
            caps.forEach { insertSubview($0, belowSubview: trail) }
            laidOutSize = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            trail.frame = bounds
            guard bounds.size != laidOutSize else { return }
            laidOutSize = bounds.size

            let frames = layoutModel.frames(in: bounds.size)
            cells = zip(layoutModel.keys, frames).filter { $0.0.role != .spacer }.map(\.1)
            var swipeFrames: [Character: CGRect] = [:]
            for (cap, cell) in zip(caps, cells) {
                cap.frame = cell.inset(by: KeyboardTheme.keyInsets)
                if let character = cap.key.swipeCharacter {
                    swipeFrames[character] = cell
                }
            }
            let newLayout = swipeFrames.isEmpty ? nil : SwipeKeyboardLayout(keyFrames: swipeFrames)
            if newLayout != swipeLayout {
                swipeLayout = newLayout
                if let newLayout {
                    onSwipeLayoutChange?(newLayout)
                }
            }
        }

        /// The key under `point`: the cell containing it, or failing that the nearest one.
        private func capIndex(at point: CGPoint) -> Int? {
            if let index = cells.firstIndex(where: { $0.contains(point) }) {
                return index
            }
            var best: Int?
            var bestDistance = CGFloat.greatestFiniteMagnitude
            for (index, cell) in cells.enumerated() {
                let dx = max(cell.minX - point.x, 0, point.x - cell.maxX)
                let dy = max(cell.minY - point.y, 0, point.y - cell.maxY)
                let distance = dx * dx + dy * dy
                if distance < bestDistance {
                    bestDistance = distance
                    best = index
                }
            }
            return best
        }

        // MARK: Touches

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                // A new finger commits whatever the other fingers were resting on.
                for (id, other) in tracked where !other.isSwiping {
                    release(other, fire: true)
                    tracked[id] = nil
                }
                let point = touch.location(in: self)
                guard let index = capIndex(at: point) else { continue }
                let key = caps[index].key
                var state = Tracked(capIndex: index)
                if swipeEnabled, key.swipeCharacter != nil, tracked.isEmpty, let swipeLayout {
                    var tracker = SwipeTracker(keyWidth: swipeLayout.keyWidth)
                    tracker.begin(at: point, time: touch.timestamp)
                    state.tracker = tracker
                }
                tracked[ObjectIdentifier(touch)] = state
                press(index)
                if key.action == .backspace {
                    onPress?(.backspace)
                    startRepeatingBackspace()
                }
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                let id = ObjectIdentifier(touch)
                guard var state = tracked[id] else { continue }
                let point = touch.location(in: self)

                if var tracker = state.tracker {
                    let phase = tracker.move(to: point, time: touch.timestamp)
                    state.tracker = tracker
                    if phase == .swiping {
                        if !state.isSwiping {
                            state.isSwiping = true
                            unpress(state.capIndex)
                            trail.begin(at: tracker.path[0])
                            tracker.path.dropFirst().forEach(trail.extend)
                        } else {
                            trail.extend(to: point)
                        }
                        tracked[id] = state
                        continue
                    }
                    if phase == .undecided {
                        tracked[id] = state
                        continue
                    }
                }
                // Not a swipe: let the finger slide to a neighbouring key before lifting.
                if caps[state.capIndex].key.action != .backspace,
                   let index = capIndex(at: point), index != state.capIndex,
                   caps[index].key.action != .backspace {
                    unpress(state.capIndex)
                    state.capIndex = index
                    press(index)
                }
                tracked[id] = state
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                let id = ObjectIdentifier(touch)
                guard var state = tracked.removeValue(forKey: id) else { continue }
                if state.isSwiping, var tracker = state.tracker {
                    trail.end()
                    if case let .swipe(path) = tracker.end(at: touch.location(in: self)), let swipeLayout {
                        onSwipe?(path, swipeLayout)
                    }
                    state.tracker = nil
                } else {
                    release(state, fire: true)
                }
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                guard let state = tracked.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
                if state.isSwiping {
                    trail.end()
                }
                release(state, fire: false)
            }
        }

        private func cancelAllTouches() {
            for state in tracked.values {
                if state.isSwiping {
                    trail.end()
                }
                release(state, fire: false)
            }
            tracked.removeAll()
        }

        private func press(_ index: Int) {
            let cap = caps[index]
            cap.isPressed = true
            switch cap.key.action {
            case .input, .commit:
                if popupsEnabled, cap.key.role == .character {
                    bringSubviewToFront(popup)
                    popup.show(cap.key.label, above: cap.frame, in: bounds)
                }
            default:
                popup.isHidden = true
            }
        }

        private func unpress(_ index: Int) {
            guard caps.indices.contains(index) else { return }
            caps[index].isPressed = false
            popup.isHidden = true
        }

        private func release(_ state: Tracked, fire: Bool) {
            guard caps.indices.contains(state.capIndex) else { return }
            let action = caps[state.capIndex].key.action
            unpress(state.capIndex)
            if action == .backspace {
                stopRepeatingBackspace()
            } else if fire {
                onPress?(action)
            }
        }

        // MARK: Backspace repeat

        private func startRepeatingBackspace() {
            stopRepeatingBackspace()
            let timer = Timer(fire: Date().addingTimeInterval(0.45), interval: 0.085, repeats: true) { [weak self] _ in
                self?.onPress?(.backspace)
            }
            RunLoop.main.add(timer, forMode: .common)
            repeatTimer = timer
        }

        private func stopRepeatingBackspace() {
            repeatTimer?.invalidate()
            repeatTimer = nil
        }
    }
#endif
