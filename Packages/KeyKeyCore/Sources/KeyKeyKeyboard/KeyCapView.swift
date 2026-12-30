#if canImport(UIKit)
    import UIKit

    /// Draws one key. It never handles touches itself: ``KeysView`` owns them all so a
    /// finger can roll between keys and swipe across them.
    final class KeyCapView: UIView {
        let key: Key
        private let title = UILabel()
        private let hint = UILabel()
        private let icon = UIImageView()

        var isPressed = false {
            didSet {
                if isPressed != oldValue {
                    applyColors()
                }
            }
        }

        init(key: Key) {
            self.key = key
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            layer.cornerRadius = KeyboardTheme.keyCornerRadius
            layer.cornerCurve = .continuous
            layer.shadowColor = KeyboardTheme.keyShadow.cgColor
            layer.shadowOffset = CGSize(width: 0, height: 1)
            layer.shadowRadius = 0
            layer.shadowOpacity = 1

            title.textAlignment = .center
            title.adjustsFontSizeToFitWidth = true
            title.minimumScaleFactor = 0.6
            title.text = key.label
            addSubview(title)

            if let symbol = key.symbol {
                icon.image = UIImage(
                    systemName: symbol,
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .regular)
                )
                icon.contentMode = .center
                addSubview(icon)
            }
            if let text = key.hint {
                hint.text = text
                hint.font = .systemFont(ofSize: 9, weight: .medium)
                hint.textColor = KeyboardTheme.secondaryLabel
                hint.textAlignment = .right
                addSubview(hint)
            }
            title.font = KeyCapView.font(for: key)
            applyColors()

            isAccessibilityElement = true
            accessibilityTraits = .keyboardKey
            accessibilityLabel = KeyCapView.accessibilityLabel(for: key)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        static func font(for key: Key) -> UIFont {
            switch key.action {
            case .input, .commit:
                let isLatin = key.label.unicodeScalars.allSatisfy(\.isASCII)
                let isLowercase = isLatin && key.label == key.label.lowercased() && key.label != key.label.uppercased()
                return .systemFont(ofSize: isLowercase ? 25 : (isLatin ? 22 : 21), weight: isLatin ? .light : .regular)
            case .space:
                return .systemFont(ofSize: 15)
            default:
                return .systemFont(ofSize: 16)
            }
        }

        static func accessibilityLabel(for key: Key) -> String {
            switch key.action {
            case .backspace: "Delete"
            case .space: "Space"
            case .enter: key.label
            case .shift: "Shift"
            case .nextKeyboard: "Next keyboard"
            case .toggleLanguage: key.label == "英" ? "Switch to English" : "Switch to Chinese"
            case .page(.numbers): "Numbers"
            case .page(.symbols): "Symbols"
            case .page(.letters): "Letters"
            case .input, .commit: key.hint.map { "\(key.label), \($0)" } ?? key.label
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            title.frame = bounds.insetBy(dx: 2, dy: 0)
            icon.frame = bounds
            hint.frame = CGRect(x: 0, y: 2, width: bounds.width - 4, height: 11)
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath
        }

        override func tintColorDidChange() {
            super.tintColorDidChange()
            applyColors()
        }

        private func applyColors() {
            let background: UIColor
            var foreground = KeyboardTheme.label
            switch key.role {
            case .character:
                background = isPressed ? KeyboardTheme.pressedBackground : KeyboardTheme.keyBackground
            case .function:
                background = isPressed ? KeyboardTheme.keyBackground : KeyboardTheme.functionBackground
            case .primary:
                background = isPressed ? tintColor.withAlphaComponent(0.7) : tintColor
                foreground = .white
            case .spacer:
                background = .clear
            }
            backgroundColor = background
            title.textColor = foreground
            icon.tintColor = foreground
        }
    }

    /// The enlarged preview shown above a key while it is held.
    final class KeyPopupView: UIView {
        private let title = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = KeyboardTheme.popupBackground
            layer.cornerRadius = 8
            layer.cornerCurve = .continuous
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.25
            layer.shadowRadius = 4
            layer.shadowOffset = CGSize(width: 0, height: 2)
            title.textAlignment = .center
            title.font = .systemFont(ofSize: 34, weight: .light)
            title.textColor = KeyboardTheme.label
            title.adjustsFontSizeToFitWidth = true
            addSubview(title)
            isHidden = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            title.frame = bounds.insetBy(dx: 4, dy: 2)
        }

        func show(_ text: String, above keyFrame: CGRect, in bounds: CGRect) {
            title.text = text
            let width = max(keyFrame.width + 18, 46)
            let height = keyFrame.height + 8
            var x = keyFrame.midX - width / 2
            x = min(max(x, 2), bounds.width - width - 2)
            frame = CGRect(x: x, y: keyFrame.minY - height - 2, width: width, height: height)
            isHidden = false
        }
    }
#endif
