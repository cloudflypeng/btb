import UIKit

/// 直播间信息栏（`MobileLiveRoomView.infoBar` 的 UIKit 版）：
/// 标题 + 分区 / 人气 / 看过 + 分享；第二行头像 + 主播名 + 关注。
final class LiveRoomInfoBarView: UIView {
    var onShare: ((URL) -> Void)?
    var onFollow: (() -> Void)?

    private let titleLabel = UILabel()
    private let areaLabel = UILabel()
    private let onlineLabel = UILabel()
    private let watchedLabel = UILabel()
    private let avatarHost = UIView()
    private let anchorLabel = UILabel()
    private let followButton: LiveTextButton
    private let shareButton: LiveIconButton

    private var currentAvatarURL: URL?
    private var avatarLoaded = false
    private var shareURL: URL

    init(room: LiveRoom) {
        shareURL = room.pageURL
        followButton = LiveTextButton(
            title: "关注",
            font: .systemFont(ofSize: 11.5, weight: .semibold),
            titleColor: AppleUI.Role.onBrand,
            background: AppleUI.Role.brand,
            visualHeight: 28,
            horizontalPadding: 14,
            accessibilityLabel: "关注"
        )
        shareButton = LiveIconButton(
            symbol: "square.and.arrow.up",
            pointSize: 13,
            weight: .semibold,
            visualSize: 30,
            background: AppThemeUI.chip,
            tint: AppThemeUI.secondary,
            accessibilityLabel: "分享"
        )
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.background
        build()
        followButton.onTap = { [weak self] in self?.onFollow?() }
        shareButton.onTap = { [weak self] in
            guard let self else { return }
            self.onShare?(self.shareURL)
        }
        update(
            title: room.title.isEmpty ? "直播间" : room.title,
            areaText: room.areaName,
            online: 0,
            watched: 0,
            anchorName: room.anchorName.isEmpty ? "未知主播" : room.anchorName,
            avatarURL: room.avatarURL,
            isFollowing: room.isFollowed,
            shareURL: room.pageURL
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build() {
        titleLabel.font = .systemFont(ofSize: 15.5, weight: .bold)
        titleLabel.textColor = AppThemeUI.text
        titleLabel.numberOfLines = 2
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let metaFont = UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        areaLabel.font = .systemFont(ofSize: 10.5)
        areaLabel.textColor = AppThemeUI.tertiary
        onlineLabel.font = metaFont
        onlineLabel.textColor = AppThemeUI.tertiary
        watchedLabel.font = metaFont
        watchedLabel.textColor = AppThemeUI.tertiary

        let metaRow = UIStackView(arrangedSubviews: [areaLabel, onlineLabel, watchedLabel])
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 8

        let titleColumn = UIStackView(arrangedSubviews: [titleLabel, metaRow])
        titleColumn.axis = .vertical
        titleColumn.alignment = .fill
        titleColumn.spacing = 3

        let topRow = UIStackView(arrangedSubviews: [titleColumn, shareButton])
        topRow.axis = .horizontal
        topRow.alignment = .top
        topRow.spacing = 8

        avatarHost.translatesAutoresizingMaskIntoConstraints = false
        avatarHost.isUserInteractionEnabled = false
        NSLayoutConstraint.activate([
            avatarHost.widthAnchor.constraint(equalToConstant: 30),
            avatarHost.heightAnchor.constraint(equalToConstant: 30),
        ])

        anchorLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        anchorLabel.textColor = AppThemeUI.text
        anchorLabel.numberOfLines = 1
        anchorLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let anchorRow = UIStackView(arrangedSubviews: [avatarHost, anchorLabel, UIView(), followButton])
        anchorRow.axis = .horizontal
        anchorRow.alignment = .center
        anchorRow.spacing = 9

        let stack = UIStackView(arrangedSubviews: [topRow, anchorRow])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -11),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
        ])
    }

    func update(
        title: String,
        areaText: String,
        online: Int,
        watched: Int,
        anchorName: String,
        avatarURL: URL?,
        isFollowing: Bool,
        shareURL: URL
    ) {
        self.shareURL = shareURL
        titleLabel.text = title
        areaLabel.text = areaText
        areaLabel.isHidden = areaText.isEmpty
        onlineLabel.text = online > 0 ? "\(MobileFormat.count(online)) 人气" : nil
        onlineLabel.isHidden = online <= 0
        watchedLabel.text = watched > 0 ? "\(MobileFormat.count(watched)) 看过" : nil
        watchedLabel.isHidden = watched <= 0
        anchorLabel.text = anchorName

        if !avatarLoaded || avatarURL != currentAvatarURL {
            avatarLoaded = true
            currentAvatarURL = avatarURL
            avatarHost.subviews.forEach { $0.removeFromSuperview() }
            let avatar = AvatarImageView(url: avatarURL, size: 30)
            avatarHost.addSubview(avatar)
            NSLayoutConstraint.activate([
                avatar.centerXAnchor.constraint(equalTo: avatarHost.centerXAnchor),
                avatar.centerYAnchor.constraint(equalTo: avatarHost.centerYAnchor),
            ])
        }

        followButton.update(
            title: isFollowing ? "已关注" : "关注",
            titleColor: isFollowing ? AppThemeUI.text : AppleUI.Role.onBrand,
            background: isFollowing ? AppThemeUI.chip : AppleUI.Role.brand
        )
    }
}
