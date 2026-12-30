#if canImport(UIKit)
    import UIKit

    /// Colours and metrics, chosen to sit naturally next to the system keyboard.
    enum KeyboardTheme {
        static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
            UIColor { $0.userInterfaceStyle == .dark ? dark : light }
        }

        /// The KeyKey plum, as in the app icon. Marks the current mode and the primary key.
        static let accent = dynamic(
            light: UIColor(red: 0.447, green: 0.149, blue: 0.722, alpha: 1),
            dark: UIColor(red: 0.608, green: 0.365, blue: 0.898, alpha: 1)
        )
        static let keyBackground = dynamic(light: .white, dark: UIColor(white: 1, alpha: 0.30))
        static let functionBackground = dynamic(
            light: UIColor(red: 0.67, green: 0.70, blue: 0.75, alpha: 1), dark: UIColor(white: 1, alpha: 0.14)
        )
        static let pressedBackground = dynamic(
            light: UIColor(red: 0.72, green: 0.75, blue: 0.79, alpha: 1), dark: UIColor(white: 1, alpha: 0.42)
        )
        static let popupBackground = dynamic(light: .white, dark: UIColor(white: 0.42, alpha: 1))
        static let keyShadow = UIColor(white: 0, alpha: 0.32)
        static let label = UIColor.label
        static let secondaryLabel = UIColor.secondaryLabel
        static let chipBackground = dynamic(light: UIColor(white: 0, alpha: 0.07), dark: UIColor(white: 1, alpha: 0.14))

        static let keyCornerRadius: CGFloat = 5.5
        static let keyInsets = UIEdgeInsets(top: 5, left: 3, bottom: 5, right: 3)

        struct Metrics {
            var barHeight: CGFloat
            var rowHeight: CGFloat
        }

        /// Row and bar heights for the space available.
        static func metrics(width: CGFloat, isCompactHeight: Bool, rows: Int) -> Metrics {
            if isCompactHeight { // phone in landscape
                return Metrics(barHeight: 36, rowHeight: rows > 4 ? 31 : 38)
            }
            if width >= 700 { // tablet
                return Metrics(barHeight: 50, rowHeight: rows > 4 ? 56 : 68)
            }
            return Metrics(barHeight: 44, rowHeight: rows > 4 ? 45 : 54)
        }
    }
#endif
