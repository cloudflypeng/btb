import UIKit

// MARK: - 进度条（MobileProgressBar 的 UIKit 版）

/// 高 3 的胶囊进度条：`AppThemeUI.chip` 底 + 指定 tint（失败时橙、否则品牌红）。
final class DownloadProgressBarView: UIView {
    private let fill = UIView()
    private let fraction: CGFloat

    init(progress: Double, tint: UIColor = AppThemeUI.brand) {
        self.fraction = CGFloat(min(max(progress, 0), 1))
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.chip
        layer.cornerRadius = 1.5
        clipsToBounds = true

        fill.backgroundColor = tint
        addSubview(fill)
        heightAnchor.constraint(equalToConstant: 3).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = min(bounds.width, max(3, bounds.width * fraction))
        fill.frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
    }
}

// MARK: - 行内动作按钮（播放 / 存相册 / 暂停 / 继续 / 删除）

/// 视觉高 26 的胶囊小按钮，左右 10、图标 10 + 文案 11.5；热区竖向扩到 44。
final class DownloadActionButton: ActionControl {
    init(title: String, systemImage: String, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)

        let capsule = UIView()
        capsule.translatesAutoresizingMaskIntoConstraints = false
        capsule.isUserInteractionEnabled = false
        capsule.backgroundColor = AppThemeUI.chip
        capsule.layer.cornerRadius = 13
        capsule.layer.cornerCurve = .continuous
        addSubview(capsule)

        let icon = UIImageView(image: UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = AppThemeUI.text
        icon.contentMode = .scaleAspectFit
        icon.setContentHuggingPriority(.required, for: .horizontal)

        let label = UILabel(text: title, font: .systemFont(ofSize: 11.5, weight: .medium), color: AppThemeUI.text)
        label.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(stack)

        NSLayoutConstraint.activate([
            capsule.topAnchor.constraint(equalTo: topAnchor),
            capsule.bottomAnchor.constraint(equalTo: bottomAnchor),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.heightAnchor.constraint(equalToConstant: 26),
            icon.widthAnchor.constraint(equalToConstant: 12),
            icon.heightAnchor.constraint(equalToConstant: 12),
            stack.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: capsule.centerYAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -4, dy: -9).contains(point)
    }
}

// MARK: - 封面按钮（132×74）

final class DownloadCoverControl: ActionControl {
    init(job: DownloadJob, onPlay: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onPlay)
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let image = RemoteImageView()
        image.setImage(url: job.coverURL)
        addFilling(image)

        if job.isCompleted {
            let glyph = UIImageView(image: UIImage(
                systemName: "play.circle.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 30, weight: .regular)
            ))
            glyph.translatesAutoresizingMaskIntoConstraints = false
            glyph.tintColor = UIColor.white.withAlphaComponent(0.92)
            glyph.contentMode = .scaleAspectFit
            glyph.layer.shadowColor = UIColor.black.cgColor
            glyph.layer.shadowOpacity = 0.35
            glyph.layer.shadowRadius = 3
            glyph.layer.shadowOffset = CGSize(width: 0, height: 1)
            addSubview(glyph)
            NSLayoutConstraint.activate([
                glyph.centerXAnchor.constraint(equalTo: centerXAnchor),
                glyph.centerYAnchor.constraint(equalTo: centerYAnchor),
                glyph.widthAnchor.constraint(equalToConstant: 30),
                glyph.heightAnchor.constraint(equalToConstant: 30),
            ])
        }

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 132),
            heightAnchor.constraint(equalToConstant: 74),
        ])

        isEnabled = job.isCompleted
        isAccessibilityElement = true
        accessibilityLabel = "播放 \(job.title)"
        accessibilityTraits = job.isCompleted ? .button : []
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 小转圈

final class DownloadSmallSpinner: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.transform = CGAffineTransform(scaleX: 0.65, y: 0.65)
        spinner.startAnimating()
        addSubview(spinner)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 22),
            heightAnchor.constraint(equalToConstant: 26),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 下载任务行

/// 下载任务行：132×74 封面 + 标题 / 副标题 / 进度条 / 字节 / 动作按钮；长按弹出同样的操作菜单。
final class DownloadJobRowView: UIStackView, UIContextMenuInteractionDelegate {
    private let job: DownloadJob
    private let isSaved: Bool
    private let onPlay: () -> Void
    private let onRemove: () -> Void
    private let onSave: () -> Void
    private let onPause: () -> Void
    private let onResume: () -> Void

    init(
        job: DownloadJob,
        isSaved: Bool,
        isSaving: Bool,
        isBusy: Bool,
        onPlay: @escaping () -> Void,
        onRemove: @escaping () -> Void,
        onSave: @escaping () -> Void,
        onPause: @escaping () -> Void,
        onResume: @escaping () -> Void
    ) {
        self.job = job
        self.isSaved = isSaved
        self.onPlay = onPlay
        self.onRemove = onRemove
        self.onSave = onSave
        self.onPause = onPause
        self.onResume = onResume
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .horizontal
        alignment = .top
        spacing = 12
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0)

        let cover = DownloadCoverControl(job: job, onPlay: onPlay)
        cover.setContentHuggingPriority(.required, for: .horizontal)
        cover.setContentCompressionResistancePriority(.required, for: .horizontal)

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .fill
        info.spacing = 5
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let titleLabel = UILabel(
            text: job.title,
            font: .systemFont(ofSize: 13.5, weight: .medium),
            color: AppThemeUI.text,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(titleLabel)

        let subtitleLabel = UILabel(
            text: jobSubtitle(job),
            font: .systemFont(ofSize: 11),
            color: AppThemeUI.secondary
        )
        subtitleLabel.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(subtitleLabel)

        let hasProgress = job.isDownloading || job.isPaused || job.isFailed
        if hasProgress {
            info.setCustomSpacing(7, after: subtitleLabel)
            let bar = DownloadProgressBarView(
                progress: job.progress,
                tint: job.isFailed ? .systemOrange : AppThemeUI.brand
            )
            info.addArrangedSubview(bar)
            let downloaded = UILabel(
                text: job.downloadedText,
                font: UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
                color: AppThemeUI.tertiary
            )
            downloaded.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(downloaded)
            info.setCustomSpacing(7, after: downloaded)
        } else {
            info.setCustomSpacing(7, after: subtitleLabel)
        }

        let actionRow = UIStackView()
        actionRow.axis = .horizontal
        actionRow.alignment = .center
        actionRow.spacing = 8

        let enabled = !isBusy
        if job.isCompleted {
            let play = DownloadActionButton(title: "播放", systemImage: "play.fill", onTap: onPlay)
            play.isEnabled = enabled
            actionRow.addArrangedSubview(play)
            if isSaving {
                actionRow.addArrangedSubview(DownloadSmallSpinner())
            } else if isSaved {
                let saved = DownloadActionButton(title: "已在相册", systemImage: "checkmark", onTap: onSave)
                saved.isEnabled = enabled
                actionRow.addArrangedSubview(saved)
            } else {
                let save = DownloadActionButton(title: "存相册", systemImage: "photo.badge.arrow.down", onTap: onSave)
                save.isEnabled = enabled
                actionRow.addArrangedSubview(save)
            }
        } else if job.isPaused || job.isFailed {
            let resume = DownloadActionButton(title: "继续", systemImage: "play.fill", onTap: onResume)
            resume.isEnabled = enabled
            actionRow.addArrangedSubview(resume)
        } else if job.isDownloading {
            let pause = DownloadActionButton(title: "暂停", systemImage: "pause.fill", onTap: onPause)
            pause.isEnabled = enabled
            actionRow.addArrangedSubview(pause)
        }

        let remove = DownloadActionButton(title: "删除", systemImage: "trash", onTap: onRemove)
        remove.isEnabled = enabled
        actionRow.addArrangedSubview(remove)

        if isBusy {
            actionRow.addArrangedSubview(DownloadSmallSpinner())
        }

        let actionSpacer = UIView()
        actionSpacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        actionSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        actionRow.addArrangedSubview(actionSpacer)

        info.addArrangedSubview(actionRow)

        addArrangedSubview(cover)
        addArrangedSubview(info)

        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func jobSubtitle(_ job: DownloadJob) -> String {
        var parts: [String] = [job.statusText, job.qualityText]
        if job.isCompleted {
            parts.append(job.sizeText)
        }
        if let owner = job.owner, !owner.isEmpty {
            parts.append(owner)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: 长按菜单

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            var actions: [UIMenuElement] = []
            if self.job.isCompleted {
                actions.append(UIAction(title: "播放", image: UIImage(systemName: "play.fill")) { _ in
                    self.onPlay()
                })
                if !self.isSaved {
                    actions.append(UIAction(title: "保存到相册", image: UIImage(systemName: "photo.badge.arrow.down")) { _ in
                        self.onSave()
                    })
                }
            } else if self.job.isPaused || self.job.isFailed {
                actions.append(UIAction(title: "继续下载", image: UIImage(systemName: "play.fill")) { _ in
                    self.onResume()
                })
            } else if self.job.isDownloading {
                actions.append(UIAction(title: "暂停下载", image: UIImage(systemName: "pause.fill")) { _ in
                    self.onPause()
                })
            }
            actions.append(UIAction(
                title: "删除下载",
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { _ in
                self.onRemove()
            })
            return UIMenu(children: actions)
        }
    }
}

// MARK: - 任务分组（标题 + 数量胶囊 + 行 + 分隔线）

final class DownloadCountBadgeView: UIView {
    init(count: Int) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.chip
        layer.cornerRadius = 9
        layer.cornerCurve = .continuous
        let label = UILabel(
            text: "\(count)",
            font: .systemFont(ofSize: 11, weight: .semibold),
            color: AppThemeUI.secondary
        )
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 18),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class DownloadDividerView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let line = UIView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.backgroundColor = AppThemeUI.divider
        line.alpha = 0.4
        addSubview(line)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 0.5),
            line.topAnchor.constraint(equalTo: topAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 144),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class DownloadJobSectionView: UIStackView {
    init(title: String, jobs: [DownloadJob], rowBuilder: (DownloadJob) -> UIView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .vertical
        alignment = .fill
        spacing = 4

        let header = UIStackView()
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8
        header.isLayoutMarginsRelativeArrangement = true
        header.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0)
        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 16, weight: .semibold), color: AppThemeUI.text)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        header.addArrangedSubview(titleLabel)
        header.addArrangedSubview(DownloadCountBadgeView(count: jobs.count))
        let headerSpacer = UIView()
        headerSpacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        header.addArrangedSubview(headerSpacer)
        addArrangedSubview(header)

        let rows = UIStackView()
        rows.axis = .vertical
        rows.alignment = .fill
        rows.spacing = 0
        for (index, job) in jobs.enumerated() {
            if index > 0 {
                rows.addArrangedSubview(DownloadDividerView())
            }
            rows.addArrangedSubview(rowBuilder(job))
        }
        addArrangedSubview(rows)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 顶部概要 + 刷新

final class DownloadSummaryView: UIView {
    init(summaryText: String, isLoading: Bool, onRefresh: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "internaldrive",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = AppThemeUI.secondary
        icon.contentMode = .scaleAspectFit
        icon.setContentHuggingPriority(.required, for: .horizontal)

        let label = UILabel(text: summaryText, font: .systemFont(ofSize: 12), color: AppThemeUI.secondary)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let refresh = ActionControl(pressScale: 0.96, haptic: false, onTap: onRefresh)
        let circle = UIView()
        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.isUserInteractionEnabled = false
        circle.backgroundColor = AppThemeUI.chip
        circle.layer.cornerRadius = 15
        refresh.addSubview(circle)
        let glyph = UIImageView(image: UIImage(
            systemName: "arrow.clockwise",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        ))
        glyph.translatesAutoresizingMaskIntoConstraints = false
        glyph.tintColor = AppThemeUI.text
        glyph.contentMode = .scaleAspectFit
        circle.addSubview(glyph)
        NSLayoutConstraint.activate([
            refresh.widthAnchor.constraint(equalToConstant: 44),
            refresh.heightAnchor.constraint(equalToConstant: 44),
            circle.centerXAnchor.constraint(equalTo: refresh.centerXAnchor),
            circle.centerYAnchor.constraint(equalTo: refresh.centerYAnchor),
            circle.widthAnchor.constraint(equalToConstant: 30),
            circle.heightAnchor.constraint(equalToConstant: 30),
            glyph.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            glyph.widthAnchor.constraint(equalToConstant: 14),
            glyph.heightAnchor.constraint(equalToConstant: 14),
        ])
        refresh.isEnabled = !isLoading
        refresh.isAccessibilityElement = true
        refresh.accessibilityLabel = "刷新"
        refresh.accessibilityTraits = .button

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [icon, label, spacer, refresh])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 空态

final class DownloadEmptyStateView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "arrow.down.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 46, weight: .light)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = AppThemeUI.tertiary
        icon.contentMode = .scaleAspectFit
        icon.setContentHuggingPriority(.required, for: .horizontal)

        let title = UILabel(
            text: "还没有下载",
            font: .systemFont(ofSize: 17, weight: .semibold),
            color: AppThemeUI.text,
            alignment: .center
        )
        let message = UILabel(
            text: "在视频详情页点击「下载」，保存到本机后断网也能继续观看。",
            font: .systemFont(ofSize: 12.5),
            color: AppThemeUI.secondary,
            lines: 0,
            alignment: .center
        )

        let stack = UIStackView(arrangedSubviews: [icon, title, message])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 50),
            icon.heightAnchor.constraint(equalToConstant: 50),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 80),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
