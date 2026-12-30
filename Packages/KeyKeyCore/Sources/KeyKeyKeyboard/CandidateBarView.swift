#if canImport(UIKit)
    import KeyKeyCore
    import UIKit

    /// A scrolling strip (or, expanded, a grid) of ``BarItem``s.
    final class BarItemsView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
        var onSelect: ((BarItem) -> Void)?
        private(set) var items: [BarItem] = []
        private let rowHeight: CGFloat
        private let collection: UICollectionView

        init(scrollDirection: UICollectionView.ScrollDirection, rowHeight: CGFloat) {
            self.rowHeight = rowHeight
            let layout = UICollectionViewFlowLayout()
            layout.scrollDirection = scrollDirection
            layout.minimumInteritemSpacing = 0
            layout.minimumLineSpacing = 0
            collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
            super.init(frame: .zero)
            collection.backgroundColor = .clear
            if #available(iOS 26.0, *) {
                // Under another app's toolbar the system blurs the edges of scrolling
                // content. Here that is the candidates themselves, so switch it off.
                for effect in [
                    collection.topEdgeEffect, collection.bottomEdgeEffect,
                    collection.leftEdgeEffect, collection.rightEdgeEffect,
                ] {
                    effect.isHidden = true
                }
            }
            collection.showsHorizontalScrollIndicator = false
            collection.alwaysBounceHorizontal = scrollDirection == .horizontal
            collection.alwaysBounceVertical = scrollDirection == .vertical
            collection.dataSource = self
            collection.delegate = self
            collection.register(BarCell.self, forCellWithReuseIdentifier: "cell")
            collection.contentInset = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
            addSubview(collection)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            collection.frame = bounds
        }

        func show(_ newItems: [BarItem]) {
            guard newItems != items else { return }
            items = newItems
            collection.reloadData()
            collection.setContentOffset(CGPoint(x: -collection.contentInset.left, y: 0), animated: false)
        }

        func collectionView(_: UICollectionView, numberOfItemsInSection _: Int) -> Int {
            items.count
        }

        func collectionView(
            _ collectionView: UICollectionView,
            cellForItemAt indexPath: IndexPath
        ) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
            (cell as? BarCell)?.show(items[indexPath.item], tint: tintColor)
            return cell
        }

        func collectionView(
            _: UICollectionView,
            layout _: UICollectionViewLayout,
            sizeForItemAt indexPath: IndexPath
        ) -> CGSize {
            CGSize(width: BarCell.width(for: items[indexPath.item]), height: rowHeight)
        }

        func collectionView(_: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
            switch items[indexPath.item] {
            case .reading, .message: false
            default: true
            }
        }

        func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
            collectionView.deselectItem(at: indexPath, animated: false)
            onSelect?(items[indexPath.item])
        }
    }

    private final class BarCell: UICollectionViewCell {
        private let label = UILabel()
        private let chip = UIView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            chip.layer.cornerRadius = 8
            chip.layer.cornerCurve = .continuous
            contentView.addSubview(chip)
            label.textAlignment = .center
            contentView.addSubview(label)
            isAccessibilityElement = true
            accessibilityTraits = .button
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override var isHighlighted: Bool {
            didSet { contentView.alpha = isHighlighted ? 0.45 : 1 }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = contentView.bounds
            chip.frame = contentView.bounds.insetBy(dx: 4, dy: 7)
        }

        static func text(for item: BarItem) -> String {
            switch item {
            case let .reading(text), let .swipeAlternative(text), let .candidate(text, _), let .message(text): text
            case let .mode(mode, _): mode.isEnglish ? "英文" : "\(mode.badge)  \(mode.traditionalName)"
            }
        }

        static func font(for item: BarItem) -> UIFont {
            switch item {
            case .candidate: .systemFont(ofSize: 20)
            case .swipeAlternative: .systemFont(ofSize: 17)
            case .reading: .systemFont(ofSize: 17)
            case .mode: .systemFont(ofSize: 15, weight: .medium)
            case .message: .systemFont(ofSize: 13)
            }
        }

        private static var widths: [String: CGFloat] = [:]

        static func width(for item: BarItem) -> CGFloat {
            let text = text(for: item)
            let font = font(for: item)
            let cacheKey = "\(font.pointSize)|\(text)"
            let textWidth: CGFloat
            if let cached = widths[cacheKey] {
                textWidth = cached
            } else {
                textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
                if widths.count > 2000 {
                    widths.removeAll(keepingCapacity: true)
                }
                widths[cacheKey] = textWidth
            }
            let padding: CGFloat = switch item {
            case .candidate: 22
            case .mode, .swipeAlternative: 30
            case .reading, .message: 18
            }
            return max(textWidth + padding, 40)
        }

        func show(_ item: BarItem, tint: UIColor) {
            label.text = BarCell.text(for: item)
            label.font = BarCell.font(for: item)
            accessibilityLabel = label.text
            chip.layer.borderWidth = 0
            switch item {
            case .candidate:
                label.textColor = KeyboardTheme.label
                chip.backgroundColor = .clear
            case .swipeAlternative:
                label.textColor = tint
                chip.backgroundColor = .clear
                chip.layer.borderWidth = 1
                chip.layer.borderColor = tint.withAlphaComponent(0.5).cgColor
            case .reading, .message:
                label.textColor = KeyboardTheme.secondaryLabel
                chip.backgroundColor = .clear
            case let .mode(_, isCurrent):
                label.textColor = isCurrent ? .white : KeyboardTheme.label
                chip.backgroundColor = isCurrent ? tint : KeyboardTheme.chipBackground
            }
        }
    }
#endif
