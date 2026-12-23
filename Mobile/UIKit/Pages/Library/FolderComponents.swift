import UIKit

// MARK: - 收藏夹多选操作栏

/// 收藏夹选择模式底部条：已选数量 + 移动（品牌胶囊）+ 取消收藏（chip 胶囊）。
final class FolderSelectionBarView: UIView {
    private let countLabel = UILabel(
        text: "已选 0 个",
        font: .systemFont(ofSize: 13, weight: .medium),
        color: AppThemeUI.secondary
    )
    private let moveButton: LibraryCapsuleButton
    private let removeButton: LibraryCapsuleButton

    init(onMove: @escaping () -> Void, onRemove: @escaping () -> Void) {
        moveButton = LibraryCapsuleButton(title: "移动", style: .brand, onTap: onMove)
        removeButton = LibraryCapsuleButton(title: "取消收藏", style: .chip, onTap: onRemove)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.surface

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [countLabel, spacer, moveButton, removeButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            moveButton.heightAnchor.constraint(equalToConstant: 34),
            removeButton.heightAnchor.constraint(equalToConstant: 34),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(count: Int, enabled: Bool) {
        countLabel.text = "已选 \(count) 个"
        moveButton.isEnabled = enabled
        removeButton.isEnabled = enabled
    }
}

// MARK: - 收藏夹列表行（收藏与播放列表页）

/// 收藏夹行：封面 116×70 圆角 9 + 标题 2 行 + 视频数 + 私密标记 + 右侧 chevron；支持长按菜单。
final class LibraryFolderRowView: LibraryRowControl {
    private let menuProvider: () -> UIMenu?

    init(
        folder: FavFolder,
        menuProvider: @escaping () -> UIMenu?,
        onTap: @escaping () -> Void
    ) {
        self.menuProvider = menuProvider
        super.init(pressScale: nil, haptic: false, onTap: onTap)

        let cover = RemoteImageView()
        cover.setImage(url: folder.coverURL)
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 9
        cover.layer.cornerCurve = .continuous
        cover.backgroundColor = BiliUI.canvasAlt
        cover.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel(
            text: folder.title,
            font: .systemFont(ofSize: 14, weight: .semibold),
            color: AppThemeUI.text,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail

        let countLabel = UILabel(
            text: "\(folder.count) 个视频",
            font: .systemFont(ofSize: 11.5),
            color: AppThemeUI.secondary
        )
        let metaRow = UIStackView(arrangedSubviews: [countLabel])
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 6
        if folder.isPrivate {
            let lock = UIImageView(image: UIImage(
                systemName: "lock.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 10.5, weight: .regular)
            ))
            lock.tintColor = AppThemeUI.secondary
            lock.contentMode = .scaleAspectFit
            let privateLabel = UILabel(text: "私密", font: .systemFont(ofSize: 10.5), color: AppThemeUI.secondary)
            let privateRow = UIStackView(arrangedSubviews: [lock, privateLabel])
            privateRow.axis = .horizontal
            privateRow.alignment = .center
            privateRow.spacing = 2
            metaRow.addArrangedSubview(privateRow)
        }

        let textStack = UIStackView(arrangedSubviews: [titleLabel, metaRow])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 5
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        ))
        chevron.tintColor = AppThemeUI.tertiary
        chevron.contentMode = .scaleAspectFit
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [cover, textStack, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            cover.widthAnchor.constraint(equalToConstant: 116),
            cover.heightAnchor.constraint(equalToConstant: 70),
        ])

        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let menu = menuProvider() else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: { _ in menu })
    }
}
