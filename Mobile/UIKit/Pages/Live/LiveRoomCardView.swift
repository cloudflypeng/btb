import UIKit

/// 直播列表卡片（`MobileLiveRoomCard` 的 UIKit 版）：
/// 16:9 封面（直播中角标、人气）→ 两行标题（固定 34 高）→ 头像 + 主播名（+ 分区）。
final class LiveRoomCardView: ActionControl {

    init(room: LiveRoom, onOpen: @escaping () -> Void) {
        super.init(pressScale: 0.98, haptic: true, onTap: onOpen)

        // 封面
        let cover = UIView()
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 9
        cover.layer.cornerCurve = .continuous
        cover.backgroundColor = BiliUI.canvasAlt

        let image = RemoteImageView()
        image.placeholderIcon = "dot.radiowaves.left.and.right"
        cover.addFilling(image)
        image.setImage(url: room.coverURL)

        let shade = LiveGradientView(
            colors: [.clear, UIColor.black.withAlphaComponent(0.5)],
            start: CGPoint(x: 0.5, y: 0.5),
            end: CGPoint(x: 0.5, y: 1)
        )
        cover.addFilling(shade)

        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.backgroundColor = room.isLive ? UIColor(hex: 0xFF3B5C) : UIColor.black.withAlphaComponent(0.55)
        badge.layer.cornerRadius = 9.5
        let badgeLabel = UILabel(
            text: room.isLive ? "直播中" : "未开播",
            font: .systemFont(ofSize: 9.5, weight: .semibold),
            color: .white
        )
        badge.addSubview(badgeLabel)
        NSLayoutConstraint.activate([
            badgeLabel.leadingAnchor.constraint(equalTo: badge.leadingAnchor, constant: 6),
            badgeLabel.trailingAnchor.constraint(equalTo: badge.trailingAnchor, constant: -6),
            badgeLabel.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            badge.heightAnchor.constraint(equalToConstant: 19),
        ])
        cover.addSubview(badge)

        if room.isLive, !room.popularText.isEmpty {
            let flame = UIImageView(image: UIImage(
                systemName: "flame.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 8.5, weight: .semibold)
            ))
            flame.tintColor = UIColor.white.withAlphaComponent(0.9)
            flame.contentMode = .scaleAspectFit
            let popular = UILabel(
                text: room.popularText,
                font: .monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
                color: UIColor.white.withAlphaComponent(0.9)
            )
            let row = UIStackView(arrangedSubviews: [flame, popular])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 3
            row.translatesAutoresizingMaskIntoConstraints = false
            cover.addSubview(row)
            NSLayoutConstraint.activate([
                flame.widthAnchor.constraint(equalToConstant: 9),
                flame.heightAnchor.constraint(equalToConstant: 10),
                row.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 6),
                row.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -5),
            ])
        }

        NSLayoutConstraint.activate([
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 9.0 / 16.0),
            badge.topAnchor.constraint(equalTo: cover.topAnchor, constant: 7),
            badge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 7),
        ])

        // 标题（固定两行高度，顶对齐）
        let titleHost = UIView()
        titleHost.translatesAutoresizingMaskIntoConstraints = false
        let titleLabel = UILabel(
            text: room.title.isEmpty ? "直播间" : room.title,
            font: .systemFont(ofSize: 12.5, weight: .semibold),
            color: AppThemeUI.text,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        titleHost.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleHost.heightAnchor.constraint(equalToConstant: 34),
            titleLabel.topAnchor.constraint(equalTo: titleHost.topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: titleHost.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: titleHost.trailingAnchor),
        ])

        // 主播 + 分区
        let anchorRow = UIStackView()
        anchorRow.axis = .horizontal
        anchorRow.alignment = .center
        anchorRow.spacing = 5
        anchorRow.translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: room.avatarURL, size: 16)
        anchorRow.addArrangedSubview(avatar)

        let anchorLabel = UILabel(
            text: room.anchorName.isEmpty ? "未知主播" : room.anchorName,
            font: .systemFont(ofSize: 10.5),
            color: AppThemeUI.secondary
        )
        anchorLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        anchorRow.addArrangedSubview(anchorLabel)

        if !room.areaName.isEmpty {
            let areaLabel = UILabel(
                text: "· \(room.areaName)",
                font: .systemFont(ofSize: 10),
                color: AppThemeUI.tertiary
            )
            areaLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            areaLabel.setContentHuggingPriority(.required, for: .horizontal)
            anchorRow.addArrangedSubview(areaLabel)
        }
        anchorRow.addArrangedSubview(UIView())

        let stack = UIStackView(arrangedSubviews: [cover, titleHost, anchorRow])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.isUserInteractionEnabled = false
        addFilling(stack)

        isAccessibilityElement = true
        accessibilityLabel = "\(room.title.isEmpty ? "直播间" : room.title)，\(room.anchorName.isEmpty ? "未知主播" : room.anchorName)"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 直播列表加载骨架卡片。
final class LiveSkeletonCardView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false

        let cover = SkeletonBlockView(cornerRadius: 9)
        addSubview(cover)

        let titleLine1 = SkeletonBarView(width: nil, height: 12)
        let titleLine2 = SkeletonBarView(width: nil, height: 12)
        addSubview(titleLine1)
        addSubview(titleLine2)

        let avatar = SkeletonBlockView(cornerRadius: 8)
        addSubview(avatar)
        let nameBar = SkeletonBarView(width: nil, height: 10)
        addSubview(nameBar)

        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 9.0 / 16.0),

            titleLine1.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 10),
            titleLine1.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLine1.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.82),
            titleLine1.heightAnchor.constraint(equalToConstant: 12),

            titleLine2.topAnchor.constraint(equalTo: titleLine1.bottomAnchor, constant: 8),
            titleLine2.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLine2.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.55),
            titleLine2.heightAnchor.constraint(equalToConstant: 12),

            avatar.topAnchor.constraint(equalTo: titleLine2.bottomAnchor, constant: 12),
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 16),
            avatar.heightAnchor.constraint(equalToConstant: 16),
            avatar.bottomAnchor.constraint(equalTo: bottomAnchor),

            nameBar.centerYAnchor.constraint(equalTo: avatar.centerYAnchor),
            nameBar.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 5),
            nameBar.widthAnchor.constraint(equalToConstant: 64),
            nameBar.heightAnchor.constraint(equalToConstant: 10),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
