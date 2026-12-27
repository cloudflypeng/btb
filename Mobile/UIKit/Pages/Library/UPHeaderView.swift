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
        statsRow.distribution = .fillEqually
        statsRow.spacing = 8
        func statColumn(_ value: Int?, _ title: String) -> UIView {
            let number = UILabel(
                text: value.map { MobileFormat.count($0) } ?? "—",
                font: .systemFont(ofSize: 16, weight: .bold),
                color: AppThemeUI.text,
                alignment: .center
            )
            let caption = UILabel(
                text: title,
                font: .systemFont(ofSize: 11.5),
                color: AppThemeUI.secondary,
                alignment: .center
            )
            let column = UIStackView(arrangedSubviews: [number, caption])
            column.axis = .vertical
            column.spacing = 2
            return column
        }
        statsRow.addArrangedSubview(statColumn(up?.follower, "粉丝"))
        statsRow.addArrangedSubview(statColumn(up?.following, "关注"))
        statsRow.addArrangedSubview(statColumn((up?.archiveCount ?? 0) > 0 ? up?.archiveCount : nil, "投稿"))

        let infoStack = UIStackView(arrangedSubviews: [nameRow])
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

        let bannerView = RemoteImageView()
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.clipsToBounds = true
        bannerView.contentMode = .scaleAspectFill
        bannerView.layer.cornerRadius = 14
        bannerView.layer.cornerCurve = .continuous
        bannerView.isHidden = true
        bannerView.heightAnchor.constraint(equalToConstant: 150).isActive = true

        let outer = UIStackView(arrangedSubviews: [bannerView, topRow, statsRow])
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

        // 头图版：横幅够宽才显示；比例不合适（裁掉一半以上）就留在头像版。
        if let url = up?.topPhotoURL {
            Task { @MainActor [weak bannerView] in
                guard let image = await BtbImageCache.shared.load(url, pixels: 1200),
                      image.size.height > 0,
                      image.size.width / image.size.height >= 1.6 else { return }
                bannerView?.setImage(url: url)
                bannerView?.isHidden = false
            }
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
