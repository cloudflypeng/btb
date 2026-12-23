import UIKit

/// 动态图片网格（`MobileDynamicImageGrid` 的 UIKit 版）。
///
/// - 单张：按原图比例自适应（无比例时 16:9），高 ≤ 320、圆角 8、左对齐；
/// - 多张：最多 3 列（列数 = min(数量, 3)）、间距 4、方形、圆角 6。
final class DynamicImageGridView: UIView {
    private let pictures: [DynamicPicture]
    private let onSelect: (([DynamicPicture], Int) -> Void)?

    init(pictures: [DynamicPicture], onSelect: (([DynamicPicture], Int) -> Void)? = nil) {
        self.pictures = pictures
        self.onSelect = onSelect
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build() {
        guard !pictures.isEmpty else { return }
        if pictures.count == 1, let picture = pictures.first {
            buildSingle(picture)
        } else {
            buildGrid()
        }
    }

    // MARK: 单张

    private func buildSingle(_ picture: DynamicPicture) {
        let image = makeImage(url: picture.url)
        image.layer.cornerRadius = 8
        image.layer.cornerCurve = .continuous
        image.clipsToBounds = true
        addSubview(image)

        let ratio = aspectRatio(picture)
        let fillWidth = image.widthAnchor.constraint(equalTo: widthAnchor)
        fillWidth.priority = UILayoutPriority(750)
        let capHeight = image.heightAnchor.constraint(equalToConstant: 320)
        capHeight.priority = UILayoutPriority(749)

        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: topAnchor),
            image.bottomAnchor.constraint(equalTo: bottomAnchor),
            image.leadingAnchor.constraint(equalTo: leadingAnchor),
            image.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            image.heightAnchor.constraint(lessThanOrEqualToConstant: 320),
            image.widthAnchor.constraint(equalTo: image.heightAnchor, multiplier: ratio),
            fillWidth,
            capHeight,
        ])

        if let onSelect {
            let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
                guard let self else { return }
                onSelect(self.pictures, 0)
            })
            control.backgroundColor = .clear
            addSubview(control)
            NSLayoutConstraint.activate([
                control.topAnchor.constraint(equalTo: image.topAnchor),
                control.bottomAnchor.constraint(equalTo: image.bottomAnchor),
                control.leadingAnchor.constraint(equalTo: image.leadingAnchor),
                control.trailingAnchor.constraint(equalTo: image.trailingAnchor),
            ])
            control.isAccessibilityElement = true
            control.accessibilityLabel = "动态图片"
            control.accessibilityTraits = .button
        }
    }

    // MARK: 多张

    private func buildGrid() {
        let columns = min(pictures.count, 3)
        let rows = UIStackView()
        rows.axis = .vertical
        rows.alignment = .fill
        rows.spacing = 4
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)

        var index = 0
        while index < pictures.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.distribution = .fillEqually
            row.spacing = 4
            row.translatesAutoresizingMaskIntoConstraints = false

            for _ in 0..<columns {
                let cell = UIView()
                cell.translatesAutoresizingMaskIntoConstraints = false
                if index < pictures.count {
                    let picture = pictures[index]
                    let tile = makeTile(picture, index: index)
                    cell.addFilling(tile)
                    index += 1
                }
                cell.heightAnchor.constraint(equalTo: cell.widthAnchor).isActive = true
                row.addArrangedSubview(cell)
            }
            rows.addArrangedSubview(row)
        }

        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: topAnchor),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    private func makeTile(_ picture: DynamicPicture, index: Int) -> UIView {
        let tile: UIView
        if let onSelect {
            let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
                guard let self else { return }
                onSelect(self.pictures, index)
            })
            control.isAccessibilityElement = true
            control.accessibilityLabel = "动态图片"
            control.accessibilityTraits = .button
            tile = control
        } else {
            tile = UIView()
            tile.translatesAutoresizingMaskIntoConstraints = false
        }
        tile.layer.cornerRadius = 6
        tile.layer.cornerCurve = .continuous
        tile.clipsToBounds = true
        tile.backgroundColor = BiliUI.canvasAlt

        let image = makeImage(url: picture.url)
        tile.addFilling(image)
        return tile
    }

    private func makeImage(url: URL?) -> RemoteImageView {
        let image = RemoteImageView()
        image.placeholderIcon = "photo"
        image.setImage(url: url)
        return image
    }

    private func aspectRatio(_ picture: DynamicPicture) -> CGFloat {
        guard picture.width > 0, picture.height > 0 else { return 16.0 / 9.0 }
        return CGFloat(picture.width) / CGFloat(picture.height)
    }
}
