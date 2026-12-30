#if canImport(UIKit) && !os(watchOS)
    import UIKit

    /// A lightweight overlay that draws the finger trail of a swipe and fades it out.
    ///
    /// Add it above your keys with user interaction disabled (the default) and forward
    /// the touch points you already receive:
    ///
    /// ```swift
    /// trail.begin(at: point)
    /// trail.extend(to: point)
    /// trail.end()
    /// ```
    ///
    /// Only the most recent ``maximumPointCount`` points are kept, so the trail has a
    /// constant drawing cost no matter how long the swipe is.
    public final class SwipeTrailView: UIView {
        /// Colour of the trail. Defaults to the view's tint colour.
        public var trailColor: UIColor? {
            didSet { applyColor() }
        }

        /// Stroke width at the finger, in points.
        public var lineWidth: CGFloat = 7 {
            didSet { shape.lineWidth = lineWidth }
        }

        /// Number of recent points drawn.
        public var maximumPointCount = 36
        /// Seconds the trail takes to fade after ``end()``.
        public var fadeDuration: TimeInterval = 0.25

        private let shape = CAShapeLayer()
        private var points: [CGPoint] = []

        override public init(frame: CGRect) {
            super.init(frame: frame)
            configure()
        }

        public required init?(coder: NSCoder) {
            super.init(coder: coder)
            configure()
        }

        private func configure() {
            isUserInteractionEnabled = false
            isOpaque = false
            backgroundColor = .clear
            shape.fillColor = nil
            shape.lineCap = .round
            shape.lineJoin = .round
            shape.lineWidth = lineWidth
            shape.actions = ["path": NSNull(), "opacity": NSNull(), "strokeColor": NSNull()]
            layer.addSublayer(shape)
            applyColor()
        }

        override public func layoutSubviews() {
            super.layoutSubviews()
            shape.frame = bounds
        }

        override public func tintColorDidChange() {
            super.tintColorDidChange()
            applyColor()
        }

        private func applyColor() {
            shape.strokeColor = (trailColor ?? tintColor).withAlphaComponent(0.55).cgColor
        }

        /// Starts a new trail.
        public func begin(at point: CGPoint) {
            shape.removeAllAnimations()
            shape.opacity = 1
            points = [point]
            redraw()
        }

        /// Adds a point to the trail.
        public func extend(to point: CGPoint) {
            points.append(point)
            if points.count > maximumPointCount {
                points.removeFirst(points.count - maximumPointCount)
            }
            redraw()
        }

        /// Fades the trail out.
        public func end() {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = shape.presentation()?.opacity ?? 1
            fade.toValue = 0
            fade.duration = fadeDuration
            shape.opacity = 0
            shape.add(fade, forKey: "fade")
            points.removeAll(keepingCapacity: true)
        }

        private func redraw() {
            guard let first = points.first else {
                shape.path = nil
                return
            }
            let path = UIBezierPath()
            path.move(to: first)
            if points.count == 1 {
                path.addLine(to: first)
            } else {
                // Quadratic smoothing through midpoints keeps the trail round at corners.
                for index in 1 ..< points.count {
                    let previous = points[index - 1]
                    let current = points[index]
                    let middle = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
                    path.addQuadCurve(to: middle, controlPoint: previous)
                }
                path.addLine(to: points[points.count - 1])
            }
            shape.path = path.cgPath
        }
    }
#endif
