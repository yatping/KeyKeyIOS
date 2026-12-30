#if canImport(UIKit)
    import KeyKeyCore
    import UIKit

    /// The complete keyboard: candidate bar on top, keys below.
    ///
    /// Use it as the `inputView` of a `UIInputViewController` (the keyboard extension) or
    /// of any `UITextView` / `UITextField` (the in-app practice field): it sizes itself.
    public final class KeyKeyInputView: UIInputView, UIInputViewAudioFeedback {
        public let controller: KeyboardController

        private let bar: BarItemsView
        private let grid: BarItemsView
        private let keys = KeysView()
        private let accessory = UIButton(type: .system)
        private let separator = UIView()
        private let feedback = KeyboardFeedback()
        private var heightConstraint: NSLayoutConstraint?
        private var isExpanded = false

        /// Called by the trailing bar button when there is nothing to expand: hide the keyboard.
        public var onDismiss: (() -> Void)?

        public init(controller: KeyboardController) {
            self.controller = controller
            bar = BarItemsView(scrollDirection: .horizontal, rowHeight: 44)
            grid = BarItemsView(scrollDirection: .vertical, rowHeight: 44)
            super.init(frame: CGRect(x: 0, y: 0, width: 390, height: 260), inputViewStyle: .keyboard)
            allowsSelfSizing = true
            translatesAutoresizingMaskIntoConstraints = false

            tintColor = KeyboardTheme.accent
            separator.backgroundColor = UIColor.separator.withAlphaComponent(0.25)
            accessory.tintColor = KeyboardTheme.secondaryLabel
            accessory.addTarget(self, action: #selector(accessoryTapped), for: .touchUpInside)
            grid.isHidden = true

            // Keys are added before the bar's siblings so key popups can overlap the bar.
            [bar, accessory, separator, grid, keys].forEach(addSubview)

            bar.onSelect = { [weak self] in self?.select($0) }
            grid.onSelect = { [weak self] in self?.select($0) }
            keys.onPress = { [weak controller] in controller?.press($0) }
            keys.onSwipe = { [weak controller] in controller?.swipe(path: $0, layout: $1) }
            keys.onSwipeLayoutChange = { [weak controller] in controller?.prepareSwipe(layout: $0) }

            controller.onChange = { [weak self] in self?.render($0) }
            controller.onFeedback = { [weak self] in
                guard let self else { return }
                feedback.play($0, settings: self.controller.settings)
            }
            render([.layout, .bar])
        }

        @available(*, unavailable)
        public required init(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        public var enableInputClicksWhenVisible: Bool {
            true
        }

        // MARK: Rendering

        private func render(_ change: KeyboardController.Change) {
            if change.contains(.layout) {
                keys.swipeEnabled = controller.acceptsSwipes
                keys.popupsEnabled = controller.settings.keyPopupsEnabled
                keys.layoutModel = controller.layout
                updateHeight()
            }
            if change.contains(.bar) {
                keys.swipeEnabled = controller.acceptsSwipes
                bar.show(controller.barItems)
                if isExpanded {
                    if hasCandidates {
                        grid.show(controller.barItems)
                    } else {
                        setExpanded(false)
                    }
                }
                updateAccessory()
            }
        }

        private var hasCandidates: Bool {
            controller.barItems.contains {
                if case .candidate = $0 {
                    true
                } else {
                    false
                }
            }
        }

        private func select(_ item: BarItem) {
            controller.select(item)
        }

        private func updateAccessory() {
            let name = hasCandidates ? (isExpanded ? "chevron.up" : "chevron.down") : "keyboard.chevron.compact.down"
            accessory.setImage(UIImage(systemName: name), for: .normal)
            accessory.accessibilityLabel = hasCandidates
                ? (isExpanded ? "Show keys" : "Show all candidates") : "Hide keyboard"
        }

        @objc private func accessoryTapped() {
            if hasCandidates {
                setExpanded(!isExpanded)
            } else {
                onDismiss?()
            }
        }

        private func setExpanded(_ expanded: Bool) {
            isExpanded = expanded
            grid.isHidden = !expanded
            keys.isHidden = expanded
            bar.isHidden = expanded
            if expanded {
                grid.show(controller.barItems)
            }
            updateAccessory()
            setNeedsLayout()
        }

        // MARK: Layout

        private var metrics: KeyboardTheme.Metrics {
            KeyboardTheme.metrics(
                width: bounds.width,
                isCompactHeight: traitCollection.verticalSizeClass == .compact,
                rows: controller.layout.rows.count
            )
        }

        private func updateHeight() {
            let metrics = metrics
            // Inside an app the keyboard reaches the bottom of the screen and must clear the
            // home indicator; in the extension the system keeps that area for itself (inset 0).
            let height = metrics.barHeight + metrics.rowHeight * CGFloat(max(controller.layout.rows.count, 4))
                + safeAreaInsets.bottom
            if let heightConstraint {
                // Only touch layout when the height really changes: this runs from
                // layoutSubviews, and invalidating unconditionally would loop forever.
                guard heightConstraint.constant != height else { return }
                heightConstraint.constant = height
            } else {
                let constraint = heightAnchor.constraint(equalToConstant: height)
                constraint.priority = UILayoutPriority(999)
                constraint.isActive = true
                heightConstraint = constraint
            }
            invalidateIntrinsicContentSize()
        }

        override public var intrinsicContentSize: CGSize {
            CGSize(width: UIView.noIntrinsicMetric, height: heightConstraint?.constant ?? 260)
        }

        override public func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            updateHeight()
            setNeedsLayout()
        }

        override public func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            updateHeight()
        }

        override public func layoutSubviews() {
            super.layoutSubviews()
            updateHeight()
            let barHeight = metrics.barHeight
            let side = safeAreaInsets
            let content = CGRect(
                x: side.left,
                y: 0,
                width: bounds.width - side.left - side.right,
                height: bounds.height
            )
            let accessoryWidth: CGFloat = 44
            accessory.frame = CGRect(x: content.maxX - accessoryWidth, y: 0, width: accessoryWidth, height: barHeight)
            bar.frame = CGRect(x: content.minX, y: 0, width: content.width - accessoryWidth, height: barHeight)
            separator.frame = CGRect(
                x: accessory.frame.minX,
                y: 10,
                width: 1 / max(traitCollection.displayScale, 1),
                height: barHeight - 20
            )
            let usableHeight = bounds.height - side.bottom
            keys.frame = CGRect(x: content.minX, y: barHeight, width: content.width, height: usableHeight - barHeight)
            grid.frame = CGRect(x: content.minX, y: 0, width: content.width - accessoryWidth, height: usableHeight)
        }
    }

    /// Key clicks and haptics.
    final class KeyboardFeedback {
        private let impact = UIImpactFeedbackGenerator(style: .light)
        private let notification = UINotificationFeedbackGenerator()

        func play(_ feedback: KeyboardController.Feedback, settings: KeyboardSettings) {
            if settings.clicksEnabled, feedback != .rejected {
                UIDevice.current.playInputClick()
            }
            // Haptics from a keyboard extension need Full Access; without it these are no-ops.
            guard settings.hapticsEnabled else { return }
            switch feedback {
            case .key: impact.impactOccurred(intensity: 0.6)
            case .function: impact.impactOccurred(intensity: 0.8)
            case .rejected: notification.notificationOccurred(.warning)
            }
        }
    }
#endif
