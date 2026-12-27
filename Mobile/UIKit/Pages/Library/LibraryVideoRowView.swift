import UIKit

// MARK: - 封面（含时长角标与继续观看进度条）

/// 视频封面：远程图 + 右下角时长角标 + 底部继续观看进度条（已看过时）。
/// 行内缩略图 132×74、圆角 6、时长角标 inset 8；网格卡 16:9、圆角 9、时长角标 inset 4。
final class LibraryThumbnailView: UIView {
    enum BadgeStyle {
        case row
        case grid
    }

    init(
        video: VideoItem,
        durationText: String,
        cornerRadius: CGFloat,
        badge: BadgeStyle,
        fixedWidth: CGFloat? = nil,
        fixedHeight: CGFloat? = nil
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        backgroundColor = BiliUI.canvasAlt

        let cover = RemoteImageView()
        cover.setImage(url: video.coverURL)
        addFilling(cover)

        let fraction = MobileUIShell.shared.model.playbackProgress.fraction(for: video.bvid)
        updateProgress(fraction)

        if !durationText.isEmpty {
            let badgeView: UIView
            let inset: CGFloat
            switch badge {
            case .row:
                badgeView = HomeDurationBadgeView(text: durationText)
                inset = 8
            case .grid:
                badgeView = LibraryGridDurationBadge(text: durationText)
                inset = 4
            }
            badgeView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(badgeView)
            NSLayoutConstraint.activate([
                badgeView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
                badgeView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            ])
        }

        if let fixedWidth, let fixedHeight {
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: fixedWidth),
                heightAnchor.constraint(equalToConstant: fixedHeight),
            ])
        } else {
            heightAnchor.constraint(equalTo: widthAnchor, multiplier: 9.0 / 16.0).isActive = true
        }
    }

    private var progressBar: ResumeProgressBarView?

    func updateProgress(_ fraction: Double) {
        progressBar?.removeFromSuperview()
        progressBar = nil
        if fraction > 0 {
            let bar = ResumeProgressBarView(fraction: fraction)
            progressBar = bar
            insertSubview(bar, at: 1)
            NSLayoutConstraint.activate([
                bar.leadingAnchor.constraint(equalTo: leadingAnchor),
                bar.trailingAnchor.constraint(equalTo: trailingAnchor),
                bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 网格卡时长角标：右下角，内缩 4，黑 75%、白字 9.5 semibold 等宽、圆角 3、高 15、内距 4。
final class LibraryGridDurationBadge: UIView {
    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.75)
        layer.cornerRadius = 3
        layer.cornerCurve = .continuous

        let label = UILabel(
            text: text,
            font: UIFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold),
            color: .white
        )
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 15),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "时长 \(text)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 列表行内容（MobileVideoRow 的 UIKit 版）

/// 视频行内容：缩略图 132×74 圆角 6 + 时长角标 + 继续观看进度条 + 标题 2 行 + UP 名 + 统计行 + 右侧省略号。
final class LibraryVideoRowContent: UIView {
    private(set) weak var thumbnail: LibraryThumbnailView?

    init(video: VideoItem, showsEllipsis: Bool = true) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let thumbnail = LibraryThumbnailView(
            video: video,
            durationText: MobileFormat.durationText(video.durationText),
            cornerRadius: 6,
            badge: .row,
            fixedWidth: 132,
            fixedHeight: 74
        )

        self.thumbnail = thumbnail

        let titleLabel = UILabel(
            text: video.title,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        let person = UIImageView(image: UIImage(
            systemName: "person",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        ))
        person.tintColor = AppleUI.label3
        person.contentMode = .scaleAspectFit
        person.translatesAutoresizingMaskIntoConstraints = false
        person.setContentHuggingPriority(.required, for: .horizontal)
        person.setContentCompressionResistancePriority(.required, for: .horizontal)

        let ownerLabel = UILabel(
            text: video.ownerName,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label3
        )
        ownerLabel.lineBreakMode = .byTruncatingTail
        ownerLabel.bindProfile(mid: video.ownerMid, name: video.ownerName, avatarURL: video.ownerFaceURL, bvid: video.bvid)
        ownerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let ownerRow = UIStackView(arrangedSubviews: [person, ownerLabel])
        ownerRow.axis = .horizontal
        ownerRow.alignment = .center
        ownerRow.spacing = AppleUI.Metric.Grid.xs

        let statsRow = LibraryVideoStatsRow(video: video)
        statsRow.setContentCompressionResistancePriority(.required, for: .vertical)

        let textStack = UIStackView(arrangedSubviews: [titleLabel, ownerRow, statsRow])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 5
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var arranged: [UIView] = [thumbnail, textStack]
        if showsEllipsis {
            arranged.append(Self.makeEllipsis())
        }
        let row = UIStackView(arrangedSubviews: arranged)
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func makeEllipsis() -> UIView {
        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        host.isUserInteractionEnabled = false
        let imageView = UIImageView(image: UIImage(
            systemName: "ellipsis",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        ))
        imageView.tintColor = AppleUI.label3
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(imageView)
        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalToConstant: 20),
            imageView.topAnchor.constraint(equalTo: host.topAnchor, constant: 32),
            imageView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
        imageView.setContentHuggingPriority(.required, for: .horizontal)
        return host
    }
}

/// 视频行统计：播放量（play.fill 10）+ 弹幕数（自绘弹幕图标 12），12 meta 等宽 label3。
final class LibraryVideoStatsRow: UIView {
    init(video: VideoItem) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let font = AppleUI.font(AppleUI.Typeface.meta, numeric: true)
        if video.viewCount > 0 {
            stack.addArrangedSubview(Self.stat(
                icon: UIImageView(image: UIImage(
                    systemName: "play.fill",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .regular)
                )),
                text: MobileFormat.count(video.viewCount),
                font: font
            ))
        }
        if video.danmakuCount > 0 {
            stack.addArrangedSubview(Self.stat(
                icon: PlayerGlyphView(kind: .danmaku, color: AppleUI.label3, size: 12),
                text: MobileFormat.count(video.danmakuCount),
                font: font
            ))
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func stat(icon: UIView, text: String, font: UIFont) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 3

        if let imageView = icon as? UIImageView {
            imageView.tintColor = AppleUI.label3
            imageView.contentMode = .scaleAspectFit
            imageView.setContentHuggingPriority(.required, for: .horizontal)
            imageView.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        row.addArrangedSubview(icon)
        let label = UILabel(text: text, font: font, color: AppleUI.label3)
        label.setContentHuggingPriority(.required, for: .horizontal)
        row.addArrangedSubview(label)
        return row
    }
}

// MARK: - 可点视频行（MobileVideoLink + MobileVideoRow 的 UIKit 版）

/// 整行可点的视频行：按下降至 0.97 并发 light 触感，按下即预取播放；长按可带菜单与封面预览。
final class LibraryVideoCell: LibraryRowControl {
    private(set) weak var content: LibraryVideoRowContent?
    private let video: VideoItem
    private let menuProvider: (() -> UIMenu?)?

    init(
        video: VideoItem,
        menuProvider: (() -> UIMenu?)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.video = video
        self.menuProvider = menuProvider
        super.init(pressScale: 0.97, haptic: true, onTap: onTap)

        let content = LibraryVideoRowContent(video: video)
        self.content = content
        content.isUserInteractionEnabled = false
        addFilling(content)

        addAction(UIAction { [weak self] _ in
            guard let self else { return }
            MobileUIShell.shared.model.prefetchPlayback(self.video)
        }, for: .touchDown)

        if menuProvider != nil {
            addInteraction(UIContextMenuInteraction(delegate: self))
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let menu = menuProvider?() else { return nil }
        let video = self.video
        return UIContextMenuConfiguration(
            identifier: nil,
            previewProvider: { LibraryVideoPreviewViewController(video: video) },
            actionProvider: { _ in menu }
        )
    }
}

// MARK: - 网格卡（MobileGridCard 的 UIKit 版）

/// UP 空间投稿网格卡：16:9 封面 + 时长角标 + 进度条 + 标题 2 行 + 「N次观看」。
final class LibraryGridCardView: LibraryRowControl {
    private let video: VideoItem
    private let menuProvider: (() -> UIMenu?)?

    init(
        video: VideoItem,
        menuProvider: (() -> UIMenu?)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.video = video
        self.menuProvider = menuProvider
        super.init(pressScale: 0.97, haptic: true, onTap: onTap)

        let cover = LibraryThumbnailView(
            video: video,
            durationText: video.durationText,
            cornerRadius: 9,
            badge: .grid
        )

        let title = UILabel(
            text: video.title,
            font: .systemFont(ofSize: 12.5, weight: .medium),
            color: AppThemeUI.text,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail

        let stack = UIStackView(arrangedSubviews: [cover, title])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        if video.viewCount > 0 {
            let viewsLabel = UILabel(
                text: "\(video.viewText)次观看",
                font: .systemFont(ofSize: 10.5),
                color: AppThemeUI.tertiary
            )
            stack.addArrangedSubview(viewsLabel)
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        addAction(UIAction { [weak self] _ in
            guard let self else { return }
            MobileUIShell.shared.model.prefetchPlayback(self.video)
        }, for: .touchDown)

        if menuProvider != nil {
            addInteraction(UIContextMenuInteraction(delegate: self))
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let menu = menuProvider?() else { return nil }
        let video = self.video
        return UIContextMenuConfiguration(
            identifier: nil,
            previewProvider: { LibraryVideoPreviewViewController(video: video) },
            actionProvider: { _ in menu }
        )
    }
}

/// 两列网格（列距 12、行距 18、左对齐）。
@MainActor
enum LibraryGridBuilder {
    static func makeRows(
        videos: [VideoItem],
        presenter: UIViewController?,
        onOpen: @escaping (VideoItem) -> Void
    ) -> UIView {
        let grid = UIStackView()
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 18
        grid.translatesAutoresizingMaskIntoConstraints = false

        var index = 0
        while index < videos.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .top
            row.spacing = 12
            row.distribution = .fillEqually
            for offset in 0..<2 {
                let position = index + offset
                if position < videos.count {
                    let video = videos[position]
                    let card = LibraryGridCardView(
                        video: video,
                        menuProvider: {
                            LibraryVideoMenus.quickActions(video: video, presenter: presenter)
                        },
                        onTap: { onOpen(video) }
                    )
                    row.addArrangedSubview(card)
                } else {
                    row.addArrangedSubview(UIView())
                }
            }
            grid.addArrangedSubview(row)
            index += 2
        }
        return grid
    }
}

// MARK: - 长按菜单与预览

/// 视频长按快速操作（稍后再看 / 分享 / 缓存到本地）；各页面的专属菜单会覆盖它。
@MainActor
enum LibraryVideoMenus {
    static func quickActions(video: VideoItem, presenter: UIViewController?) -> UIMenu {
        let later = UIAction(
            title: "稍后再看",
            image: UIImage(systemName: "clock")
        ) { _ in
            Task { await MobileUIShell.shared.model.addToWatchLater(video) }
        }

        let share = UIAction(
            title: "分享",
            image: UIImage(systemName: "square.and.arrow.up")
        ) { [weak presenter] _ in
            guard let presenter else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                let activity = UIActivityViewController(activityItems: [video.pageURL], applicationActivities: nil)
                presenter.present(activity, animated: true)
            }
        }

        let download = UIAction(
            title: "缓存到本地",
            image: UIImage(systemName: "arrow.down.circle")
        ) { _ in
            Task { await MobileUIShell.shared.model.startDownload(for: video, detail: nil) }
        }

        return UIMenu(children: [later, share, download])
    }
}

/// 视频长按预览（封面 + 播放图标 + 标题条；与 MobileVideoPreview 的静帧一致）。
final class LibraryVideoPreviewViewController: UIViewController {
    init(video: VideoItem) {
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = CGSize(width: 320, height: 180)
        view.backgroundColor = .black

        let cover = RemoteImageView()
        cover.setImage(url: video.coverURL, pixels: 640)
        view.addFilling(cover)

        let play = UIImageView(image: UIImage(
            systemName: "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 34, weight: .semibold)
        ))
        play.tintColor = UIColor.white.withAlphaComponent(0.9)
        play.translatesAutoresizingMaskIntoConstraints = false
        play.layer.shadowColor = UIColor.black.cgColor
        play.layer.shadowOpacity = 0.35
        play.layer.shadowRadius = 8
        play.layer.shadowOffset = CGSize(width: 0, height: 2)
        view.addSubview(play)
        NSLayoutConstraint.activate([
            play.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            play.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        let overlay = UIView()
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        view.addSubview(overlay)

        let titleLabel = UILabel(
            text: video.title,
            font: .systemFont(ofSize: 12, weight: .semibold),
            color: .white,
            lines: 2
        )
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -10),
            titleLabel.topAnchor.constraint(equalTo: overlay.topAnchor, constant: 10),
            titleLabel.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -10),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
