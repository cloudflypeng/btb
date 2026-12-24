import UIKit

/// UP 主空间头部（MobileUPView header 的 UIKit 版）：
/// 头像 66 + 名字 + 「已拉黑」标 + 粉丝 / 投稿数 + 签名；下方关注按钮（已关注 / 关注）与 ⋯ 菜单。
final class UPHeaderView: UIView {

    init(
        route: MobileUPRoute,
        up: UPProfile?,
        isBusy: Bool,
        onFollow: @escaping () -> Void,
        onUnblock: @escaping () -> Void,
        onRequestBlock: @escaping () -> Void
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: up?.avatarURL ?? route.avatarURL, size: 66)

        let nameLabel = UILabel(
            text: up?.name ?? route.name,
            font: .systemFont(ofSize: 19, weight: .bold),
            color: AppThemeUI.text
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)
        nameLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        let nameRow = UIStackView(arrangedSubviews: [nameLabel])
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 6

        if up?.isBlocked == true {
            nameRow.addArrangedSubview(LibraryBadgeView(
                text: "已拉黑",
                font: .systemFont(ofSize: 10, weight: .semibold),
                textColor: .systemRed,
                background: UIColor.systemRed.withAlphaComponent(0.12),
                height: 18,
                horizontalPadding: 7
            ))
        }
        let nameSpacer = UIView()
        nameSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        nameSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameRow.addArrangedSubview(nameSpacer)

        let statsRow = UIStackView()
        statsRow.axis = .horizontal
        statsRow.alignment = .center
        statsRow.spacing = 10
        if let follower = up?.follower, follower > 0 {
            statsRow.addArrangedSubview(UILabel(
                text: "\(MobileFormat.count(follower))粉丝",
                font: .systemFont(ofSize: 11.5),
                color: AppThemeUI.secondary
            ))
        }
        if let count = up?.archiveCount, count > 0 {
            statsRow.addArrangedSubview(UILabel(
                text: "\(MobileFormat.count(count))投稿",
                font: .systemFont(ofSize: 11.5),
                color: AppThemeUI.secondary
            ))
        }
        let statsSpacer = UIView()
        statsSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        statsSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statsRow.addArrangedSubview(statsSpacer)

        let infoStack = UIStackView(arrangedSubviews: [nameRow, statsRow])
        infoStack.axis = .vertical
        infoStack.alignment = .fill
        infoStack.spacing = 4
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        infoStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        if let sign = up?.sign, !sign.isEmpty {
            let signLabel = UILabel(
                text: sign,
                font: .systemFont(ofSize: 11.5),
                color: AppThemeUI.secondary,
                lines: 2
            )
            signLabel.lineBreakMode = .byTruncatingTail
            infoStack.addArrangedSubview(signLabel)
        }

        let topRow = UIStackView(arrangedSubviews: [avatar, infoStack])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 14
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let outer = UIStackView(arrangedSubviews: [topRow])
        outer.axis = .vertical
        outer.alignment = .fill
        outer.spacing = 11
        outer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(outer)

        if let up {
            let followControl = ActionControl(pressScale: nil, haptic: false, onTap: onFollow)
            followControl.backgroundColor = up.isFollowed ? AppThemeUI.chip : AppleUI.Role.brand
            followControl.layer.cornerRadius = 18
            followControl.layer.cornerCurve = .continuous
            followControl.isEnabled = !isBusy
            followControl.setContentHuggingPriority(.defaultLow, for: .horizontal)
            followControl.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            followControl.heightAnchor.constraint(equalToConstant: 36).isActive = true

            let followLabel = UILabel(
                text: up.isFollowed ? "已关注" : "关注",
                font: .systemFont(ofSize: 13, weight: .semibold),
                color: up.isFollowed ? AppThemeUI.text : AppleUI.Role.onBrand,
                alignment: .center
            )
            followLabel.isUserInteractionEnabled = false
            followControl.addSubview(followLabel)
            NSLayoutConstraint.activate([
                followLabel.centerXAnchor.constraint(equalTo: followControl.centerXAnchor),
                followLabel.centerYAnchor.constraint(equalTo: followControl.centerYAnchor),
            ])

            let menuButton = UIButton(type: .custom)
            menuButton.translatesAutoresizingMaskIntoConstraints = false
            menuButton.setImage(UIImage(
                systemName: "ellipsis",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            ), for: .normal)
            menuButton.tintColor = AppThemeUI.secondary
            menuButton.backgroundColor = AppThemeUI.chip
            menuButton.layer.cornerRadius = 18
            menuButton.layer.cornerCurve = .continuous
            menuButton.showsMenuAsPrimaryAction = true
            menuButton.isEnabled = !isBusy
            menuButton.alpha = isBusy ? 0.4 : 1
            NSLayoutConstraint.activate([
                menuButton.widthAnchor.constraint(equalToConstant: 36),
                menuButton.heightAnchor.constraint(equalToConstant: 36),
            ])

            if up.isBlocked {
                menuButton.menu = UIMenu(children: [
                    UIAction(title: "解除拉黑") { _ in onUnblock() },
                ])
            } else {
                menuButton.menu = UIMenu(children: [
                    UIAction(title: "拉黑该 UP 主", attributes: .destructive) { _ in onRequestBlock() },
                ])
            }

            let actionRow = UIStackView(arrangedSubviews: [followControl, menuButton])
            actionRow.axis = .horizontal
            actionRow.alignment = .center
            actionRow.spacing = 8
            actionRow.translatesAutoresizingMaskIntoConstraints = false
            outer.addArrangedSubview(actionRow)
        }

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: topAnchor),
            outer.leadingAnchor.constraint(equalTo: leadingAnchor),
            outer.trailingAnchor.constraint(equalTo: trailingAnchor),
            outer.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
