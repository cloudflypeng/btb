import UIKit

/// 动态图片网格（规格 3.3）。
///
/// - 单张：撑满宽度、16:9、圆角 8；
/// - 多张：最多 9 张、3 列、间距 4、1:1、圆角 8；
/// - 点按单张 / 单格 → `onSelect(pictures, index)`（全屏查看器）。
final class DynamicImageGridView: UIView {
    private let pictures: [DynamicPicture]
    private let onSelect: (([DynamicPicture], Int) -> Void)?

    /// 最多显示 9 张。
    private var visiblePictures: [DynamicPicture] {
        Array(pictures.prefix(9))
    }

    init(pictures: [DynamicPicture], onSelect: (([DynamicPicture], Int) -> Void)? = nil) {
        self.pictures = pictures
        self.onSelect = onSelect
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build() {
        let pics = visiblePictures
        guard !pics.isEmpty else { return }
        if pics.count == 1 {
            buildSingle(pics[0])
        } else {
            buildGrid(pics)
        }
    }

    // MARK: 单张（撑满宽度、16:9、圆角 8）

    private func buildSingle(_ picture: DynamicPicture) {
        let image = makeImage(url: picture.url)
        image.layer.cornerRadius = 8
        image.layer.cornerCurve = .continuous
        image.clipsToBounds = true
        addSubview(image)

        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: topAnchor),
            image.bottomAnchor.constraint(equalTo: bottomAnchor),
            image.leadingAnchor.constraint(equalTo: leadingAnchor),
            image.trailingAnchor.constraint(equalTo: trailingAnchor),
            image.heightAnchor.constraint(equalTo: image.widthAnchor, multiplier: 9.0 / 16.0),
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

    // MARK: 多张（3 列、间距 4、1:1、圆角 8）

    private func buildGrid(_ pics: [DynamicPicture]) {
        let rows = UIStackView()
        rows.axis = .vertical
        rows.alignment = .fill
        rows.spacing = 4
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)

        var index = 0
        while index < pics.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.distribution = .fillEqually
            row.spacing = 4
            row.translatesAutoresizingMaskIntoConstraints = false

            for _ in 0..<3 {
                let cell = UIView()
                cell.translatesAutoresizingMaskIntoConstraints = false
                if index < pics.count {
                    cell.addFilling(makeTile(pics[index], index: index))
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
        tile.layer.cornerRadius = 8
        tile.layer.cornerCurve = .continuous
        tile.clipsToBounds = true
        tile.backgroundColor = AppleUI.Role.surface3

        let image = makeImage(url: picture.url)
        image.backgroundColor = .clear
        tile.addFilling(image)
        return tile
    }

    private func makeImage(url: URL?) -> RemoteImageView {
        let image = RemoteImageView()
        image.placeholderIcon = "photo"
        image.setImage(url: url)
        return image
    }
}
