import UIKit

/// 关注列表行（MobileFollowingRow 的 UIKit 版）：头像 46 + 名字 + 特别关注 / 互关 / 认证胶囊 +
/// 签名（或「UP 主 · UID N」）+ 右侧 chevron；高 68、surface 底、圆角 12。
final class LibraryFollowingRowView: LibraryRowControl {

    init(up: FollowingUP, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous

        let avatar = AvatarImageView(url: up.avatarURL, size: 46)
        avatar.bindProfile(mid: up.mid, name: up.name, avatarURL: up.avatarURL)

        let nameLabel = UILabel(
            text: up.name,
            font: .systemFont(ofSize: 14, weight: .semibold),
            color: AppThemeUI.text
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.bindProfile(mid: up.mid, name: up.name, avatarURL: up.avatarURL)
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let nameRow = UIStackView(arrangedSubviews: [nameLabel])
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 6

        if up.isSpecial {
            nameRow.addArrangedSubview(LibraryBadgeView(
                text: "特别关注",
                font: .systemFont(ofSize: 9.5, weight: .semibold),
                textColor: AppThemeUI.brand,
                background: AppThemeUI.brand.withAlphaComponent(0.12)
            ))
        }
        if up.isMutual {
            nameRow.addArrangedSubview(LibraryBadgeView(
                text: "互关",
                font: .systemFont(ofSize: 9.5, weight: .semibold),
                textColor: AppThemeUI.secondary,
                background: AppThemeUI.chip
            ))
        }
        if !up.officialDesc.isEmpty {
            nameRow.addArrangedSubview(LibraryBadgeView(
                text: up.officialDesc,
                font: .systemFont(ofSize: 9.5, weight: .medium),
                textColor: AppThemeUI.secondary,
                background: AppThemeUI.chip
            ))
        }

        let signLabel = UILabel(
            text: up.sign.isEmpty ? "UP 主 · UID \(up.mid)" : up.sign,
            font: .systemFont(ofSize: 11.5),
            color: AppThemeUI.secondary
        )
        signLabel.lineBreakMode = .byTruncatingTail

        let textStack = UIStackView(arrangedSubviews: [nameRow, signLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 3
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

        let row = UIStackView(arrangedSubviews: [avatar, textStack, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 68),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
