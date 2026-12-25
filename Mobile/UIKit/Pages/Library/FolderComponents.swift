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
