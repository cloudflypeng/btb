import UIKit

// MARK: - 落地页占位数据（PlaceholderData 同类内容，UIKit 侧独立一份）

enum SearchHotBadgeKind: String {
    case hot
    case new
    case rising

    var symbol: String {
        switch self {
        case .hot: return "flame.fill"
        case .new: return "sparkles"
        case .rising: return "arrow.up"
        }
    }

    var color: UIColor {
        switch self {
        case .hot: return .dynamic(light: 0xFF5C5C, dark: 0xFF7A7A)
        case .new: return .dynamic(light: 0x3EA6FF, dark: 0x5BB8FF)
        case .rising: return BiliUI.ink3
        }
    }
}

struct SearchHotKeywordItem {
    let id: Int
    let title: String
    let badge: SearchHotBadgeKind?
}

struct SearchDiscoverItem {
    let id: Int
    let title: String
    let subtitle: String
}

enum SearchPlaceholderData {
    static let hotKeywords: [SearchHotKeywordItem] = [
        SearchHotKeywordItem(id: 1, title: "国创动画新番", badge: .hot),
        SearchHotKeywordItem(id: 2, title: "夏日番剧推荐", badge: .new),
        SearchHotKeywordItem(id: 3, title: "纪录片榜单", badge: .rising),
        SearchHotKeywordItem(id: 4, title: "城市漫游", badge: nil),
        SearchHotKeywordItem(id: 5, title: "家常菜教程", badge: nil),
        SearchHotKeywordItem(id: 6, title: "独立游戏推荐", badge: nil),
        SearchHotKeywordItem(id: 7, title: "露营装备清单", badge: nil),
        SearchHotKeywordItem(id: 8, title: "考研经验分享", badge: nil),
        SearchHotKeywordItem(id: 9, title: "摄影技巧", badge: nil),
        SearchHotKeywordItem(id: 10, title: "钢琴入门", badge: nil),
    ]

    static let discoverItems: [SearchDiscoverItem] = [
        SearchDiscoverItem(id: 1, title: "每周必看", subtitle: "每周五更新的精选合集"),
        SearchDiscoverItem(id: 2, title: "入站必刷", subtitle: "根据你的口味推荐"),
        SearchDiscoverItem(id: 3, title: "排行榜", subtitle: "全站热门视频"),
    ]
}

// MARK: - 时长角标

/// 封面右下角时长角标：黑 55%、白字 12 semibold 等宽、圆角 4、内距 4/1。
final class SearchDurationBadgeView: UIView {
    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.55)
        layer.cornerRadius = 4
        layer.cornerCurve = .continuous
        let label = UILabel(
            text: text,
            font: UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            color: .white
        )
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "时长 \(text)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 视频结果行（132×74 封面 + 时长 + 标题 + UP + 图标数字统计）

/// 单列视频结果行：132×74 圆角 6 封面、右下时长角标；右侧标题 17 medium 两行、
/// 「person + UP 名」、播放 / 弹幕图标 + 等宽数字，最右 13pt 省略号。
final class SearchVideoRowView: ActionControl {
    init(video: VideoItem, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)

        let cover = UIView()
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.layer.cornerRadius = 6
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.isUserInteractionEnabled = false
        let image = RemoteImageView()
        image.setImage(url: video.coverURL)
        cover.addFilling(image)

        let duration = MobileFormat.durationText(video.durationText)
        if !duration.isEmpty {
            let badge = SearchDurationBadgeView(text: duration)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -8),
                badge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -8),
            ])
        }
        addSubview(cover)

        let title = UILabel(
            text: video.title,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail
        title.isUserInteractionEnabled = false

        let upIcon = UIImageView(image: UIImage(
            systemName: "person",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        ))
        upIcon.tintColor = AppleUI.label3
        upIcon.contentMode = .scaleAspectFit
        upIcon.translatesAutoresizingMaskIntoConstraints = false
        upIcon.widthAnchor.constraint(equalToConstant: 14).isActive = true
        upIcon.heightAnchor.constraint(equalToConstant: 14).isActive = true
        let upName = UILabel(
            text: video.ownerName.isEmpty ? "未知 UP 主" : video.ownerName,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label3
        )
        upName.lineBreakMode = .byTruncatingTail
        upName.bindProfile(mid: video.ownerMid, name: video.ownerName, avatarURL: video.ownerFaceURL, bvid: video.bvid)
        let upRow = UIStackView(arrangedSubviews: [upIcon, upName])
        upRow.axis = .horizontal
        upRow.alignment = .center
        upRow.spacing = 4

        let statsRow = UIStackView()
        statsRow.axis = .horizontal
        statsRow.alignment = .center
        statsRow.spacing = 8
        if video.viewCount > 0 {
            statsRow.addArrangedSubview(makeStatItem(
                icon: UIImageView(image: UIImage(
                    systemName: "play.fill",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .regular)
                )),
                text: MobileFormat.count(video.viewCount)
            ))
        }
        if video.danmakuCount > 0 {
            statsRow.addArrangedSubview(makeStatItem(
                icon: PlayerGlyphView(kind: .danmaku, color: AppleUI.label3, size: 12),
                text: MobileFormat.count(video.danmakuCount)
            ))
        }
        statsRow.isHidden = statsRow.arrangedSubviews.isEmpty

        let textStack = UIStackView(arrangedSubviews: [title, upRow, statsRow])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 5
        textStack.isUserInteractionEnabled = false
        textStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textStack)

        let more = UIImageView(image: UIImage(
            systemName: "ellipsis",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        ))
        more.tintColor = AppleUI.label3
        more.contentMode = .center
        more.translatesAutoresizingMaskIntoConstraints = false
        more.isUserInteractionEnabled = false
        addSubview(more)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 74),

            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.widthAnchor.constraint(equalToConstant: 132),
            cover.heightAnchor.constraint(equalToConstant: 74),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),

            textStack.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 10),
            textStack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            textStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            textStack.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -6),

            more.trailingAnchor.constraint(equalTo: trailingAnchor),
            more.topAnchor.constraint(equalTo: topAnchor, constant: 32),
            more.widthAnchor.constraint(equalToConstant: 20),
            more.heightAnchor.constraint(equalToConstant: 20),
        ])

        var parts = [video.title]
        if !video.ownerName.isEmpty { parts.append(video.ownerName) }
        if video.viewCount > 0 { parts.append(MobileFormat.count(video.viewCount)) }
        if !duration.isEmpty { parts.append("时长 \(duration)") }
        isAccessibilityElement = true
        accessibilityLabel = parts.joined(separator: "，")
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func makeStatItem(icon: UIView, text: String) -> UIView {
        icon.isUserInteractionEnabled = false
        if let imageView = icon as? UIImageView {
            imageView.tintColor = AppleUI.label3
            imageView.contentMode = .scaleAspectFit
            imageView.translatesAutoresizingMaskIntoConstraints = false
        }
        let label = UILabel(
            text: text,
            font: AppleUI.font(AppleUI.Typeface.meta, numeric: true),
            color: AppleUI.label3
        )
        let item = UIStackView(arrangedSubviews: [icon, label])
        item.axis = .horizontal
        item.alignment = .center
        item.spacing = 3
        return item
    }
}

// MARK: - 番剧 / 影视结果行

/// 番剧结果行：72×96 圆角 6 封面 + 标题 17 medium 两行 + 副行 13 label2 一行。
final class SearchMediaRowView: UIView {
    init(media: SearchMedia) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let cover = RemoteImageView()
        cover.placeholderIcon = nil
        cover.layer.cornerRadius = 6
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.setImage(url: media.coverURL, pixels: 216)
        addSubview(cover)

        let title = UILabel(
            text: media.title,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail

        var items: [UIView] = [title]
        if !media.infoText.isEmpty {
            let info = UILabel(
                text: media.infoText,
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: AppleUI.label2
            )
            info.lineBreakMode = .byTruncatingTail
            items.append(info)
        }

        let textStack = UIStackView(arrangedSubviews: items)
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 5
        textStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textStack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 96),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.widthAnchor.constraint(equalToConstant: 72),
            cover.heightAnchor.constraint(equalToConstant: 96),

            textStack.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            textStack.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = media.infoText.isEmpty ? media.title : "\(media.title)，\(media.infoText)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 用户结果行

/// 用户结果行：44 头像 + 用户名 17 medium 一行 + 粉丝 / 视频数 13 label2 一行。
final class SearchUserRowView: UIView {
    init(user: SearchUser) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: user.avatarURL, size: 44)

        let name = UILabel(
            text: user.uname,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label
        )
        name.lineBreakMode = .byTruncatingTail

        var items: [UIView] = [name]
        if !user.statsText.isEmpty {
            let stats = UILabel(
                text: user.statsText,
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: AppleUI.label2
            )
            stats.lineBreakMode = .byTruncatingTail
            items.append(stats)
        }

        let textStack = UIStackView(arrangedSubviews: items)
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 3
        textStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(avatar)
        addSubview(textStack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor),
            avatar.topAnchor.constraint(equalTo: topAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 44),
            avatar.heightAnchor.constraint(equalToConstant: 44),

            textStack.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = user.statsText.isEmpty ? user.uname : "\(user.uname)，\(user.statsText)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 搜索骨架行

/// 搜索结果骨架：132×74 封面块 + 三条骨架条，对应视频行布局（不转圈）。
final class SearchSkeletonRowView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true

        let cover = SkeletonBlockView(cornerRadius: 6)
        addSubview(cover)

        let bar1 = SkeletonBarView(height: 14)
        let bar2 = SkeletonBarView(width: 140, height: 11)
        let bar3 = SkeletonBarView(width: 100, height: 11)
        let textStack = UIStackView(arrangedSubviews: [bar1, bar2, bar3])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 8
        textStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textStack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 74),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.widthAnchor.constraint(equalToConstant: 132),
            cover.heightAnchor.constraint(equalToConstant: 74),

            textStack.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 10),
            textStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            textStack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            bar1.widthAnchor.constraint(equalTo: textStack.widthAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 热搜 / 历史胶囊

/// 热搜胶囊：高 28、圆角 14、canvasAlt 底；可选 12pt 徽标图标 + 标题 13 label2。
final class SearchHotChipControl: ActionControl {
    init(item: SearchHotKeywordItem, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        backgroundColor = BiliUI.canvasAlt
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous

        let label = UILabel(
            text: item.title,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label2
        )
        label.lineBreakMode = .byTruncatingTail
        label.isUserInteractionEnabled = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(label)

        var constraints: [NSLayoutConstraint] = [
            heightAnchor.constraint(equalToConstant: 28),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
        ]
        if let badge = item.badge {
            let icon = UIImageView(image: UIImage(
                systemName: badge.symbol,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            ))
            icon.tintColor = badge.color
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.isUserInteractionEnabled = false
            addSubview(icon)
            constraints += [
                icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
                icon.centerYAnchor.constraint(equalTo: centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 12),
                icon.heightAnchor.constraint(equalToConstant: 12),
                label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 5),
            ]
        } else {
            constraints.append(label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12))
        }
        NSLayoutConstraint.activate(constraints)

        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 搜索历史胶囊：高 28、圆角 14、canvasAlt 底、文字 13 label3。
final class SearchHistoryChipControl: ActionControl {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        backgroundColor = BiliUI.canvasAlt
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous

        let label = UILabel(
            text: title,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label3
        )
        label.lineBreakMode = .byTruncatingTail
        label.isUserInteractionEnabled = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            heightAnchor.constraint(equalToConstant: 28),
        ])

        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 搜索发现卡片

/// 搜索发现卡片：高 48、圆角 8、canvas 底 + 0.5 line 描边；标题 17 medium + 副标题 13 label2 + chevron。
final class SearchDiscoverCardControl: ActionControl {
    init(item: SearchDiscoverItem, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        backgroundColor = BiliUI.canvas
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        updateBorder()

        let title = UILabel(
            text: item.title,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label
        )
        title.lineBreakMode = .byTruncatingTail
        let subtitle = UILabel(
            text: item.subtitle,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label2
        )
        subtitle.lineBreakMode = .byTruncatingTail
        let textStack = UIStackView(arrangedSubviews: [title, subtitle])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.isUserInteractionEnabled = false
        addSubview(textStack)

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        ))
        chevron.tintColor = BiliUI.ink3
        chevron.contentMode = .scaleAspectFit
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.isUserInteractionEnabled = false
        addSubview(chevron)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 16),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "\(item.title)，\(item.subtitle)"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateBorder() {
        layer.borderColor = BiliUI.line.resolvedColor(with: traitCollection).cgColor
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateBorder()
    }
}
