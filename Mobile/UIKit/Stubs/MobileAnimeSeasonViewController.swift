import AVKit
import UIKit

/// 番剧详情页（UIKit 版，对应 `MobileAnimeSeasonView`）：
/// 自绘返回圆钮（源里隐藏了导航栏）+ 头图 + 播放/追番/分享 + 选集格 + 简介（展开/收起）+
/// 短评（无限加载）；点播放 / 选集弹出播放弹层。
final class MobileAnimeSeasonViewController: UIViewController, UIScrollViewDelegate {

    private let seasonID: Int64
    private let model = MobileUIShell.shared.model

    private let scrollView = UIScrollView()
    private let contentHost = UIView()
    private let backButton = ActionControl(pressScale: 0.96, haptic: true)

    private var showsFullDescription = false
    private var bodySignature = "\u{0}"

    init(seasonID: Int64) {
        self.seasonID = seasonID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never

        buildScroll()
        buildBackButton()
        armObservation()
        if model.activeAnimeSeasonID != seasonID {
            model.openAnimeSeason(seasonID)
        }
        apply()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || navigationController?.isBeingDismissed == true {
            if model.activeAnimeSeasonID == seasonID, presentedViewController == nil {
                model.closeAnimeSeason()
            }
        }
    }

    // MARK: - 构建

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        scrollView.delegate = self
        view.addSubview(scrollView)

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentHost)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentHost.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentHost.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentHost.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    private func buildBackButton() {
        backButton.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        backButton.layer.cornerRadius = 17
        backButton.layer.cornerCurve = .continuous
        backButton.isAccessibilityElement = true
        backButton.accessibilityLabel = "返回"
        backButton.accessibilityTraits = .button
        backButton.onTap = { [weak self] in
            guard let self else { return }
            if let nav = self.navigationController {
                nav.popViewController(animated: true)
            } else {
                self.dismiss(animated: true)
            }
        }
        let glyph = UIImageView(image: AnimeStyle.symbol("chevron.left", size: 14, weight: .bold))
        glyph.tintColor = .white
        glyph.contentMode = .scaleAspectFit
        glyph.isUserInteractionEnabled = false
        glyph.translatesAutoresizingMaskIntoConstraints = false
        backButton.addSubview(glyph)
        view.addSubview(backButton)
        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            backButton.widthAnchor.constraint(equalToConstant: 34),
            backButton.heightAnchor.constraint(equalToConstant: 34),
            glyph.centerXAnchor.constraint(equalTo: backButton.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
        ])
    }

    // MARK: - 观察

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.animeSeason
            _ = self.model.animeSeasonError
            _ = self.model.isLoadingAnimeSeason
            _ = self.model.animeSelectedEpisode?.epID
            _ = self.model.isTogglingAnimeFollow
            _ = self.model.animeReviews
            _ = self.model.animeReviewTotal
            _ = self.model.isLoadingAnimeReviews
            _ = self.model.animeReviewsError
            _ = self.model.animeReviewCursor
        }, onChange: { [weak self] in
            self?.armObservation()
            self?.apply()
        })
    }

    private func apply() {
        let season = model.animeSeason?.seasonID == seasonID ? model.animeSeason : nil
        let seasonKey: String
        if let season {
            let episodesKey = (season.episodes ?? []).map {
                "\($0.epID):\($0.title):\($0.badge ?? "")"
            }.joined(separator: ",")
            seasonKey = [
                "\(season.seasonID)",
                season.title,
                "\(season.isFollowing)",
                "\(season.episodeCount)",
                season.rating?.text ?? "",
                season.newEp?.desc ?? "",
                season.stat?.followText ?? "",
                season.evaluate ?? "",
                season.areaText,
                "\(model.animeSelectedEpisode?.epID ?? 0)",
                episodesKey,
            ].joined(separator: "|")
        } else {
            seasonKey = "nil|\(model.animeSeasonError ?? "")"
        }
        let reviewsKey = [
            "\(model.animeReviews.count)",
            "\(model.animeReviewTotal)",
            "\(model.isLoadingAnimeReviews)",
            "\(model.animeReviewsHasMore)",
            "\(model.animeReviewsError != nil ? 1 : 0)",
            model.animeReviews.map { "\($0.reviewID):\($0.stat?.likes ?? 0):\($0.content.prefix(16))" }.joined(separator: ","),
        ].joined(separator: "|")
        let signature = "\(showsFullDescription)|\(model.isTogglingAnimeFollow)|\(seasonKey)|\(reviewsKey)"
        guard signature != bodySignature else { return }
        bodySignature = signature
        rebuild()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollView.layoutIfNeeded()
            self.loadMoreReviewsIfNeeded()
        }
    }

    private func rebuild() {
        let body = UIStackView()
        body.axis = .vertical
        body.alignment = .fill
        body.spacing = 14
        body.translatesAutoresizingMaskIntoConstraints = false

        if let season = model.animeSeason, season.seasonID == seasonID {
            body.addArrangedSubview(AnimeSeasonHeroView(season: season))
            body.addArrangedSubview(makeActionRow(season))
            body.addArrangedSubview(makeEpisodesSection(season))
            body.addArrangedSubview(makeInfoSection(season))
            body.addArrangedSubview(makeReviewsSection())
        } else if let error = model.animeSeasonError {
            let banner = ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                self.model.openAnimeSeason(self.seasonID)
            }
            body.addArrangedSubview(AnimeInsetView(
                content: banner,
                insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
            ))
        } else {
            body.addArrangedSubview(makeLoadingPlaceholder())
        }

        contentHost.subviews.forEach { $0.removeFromSuperview() }
        contentHost.addFilling(body, insets: UIEdgeInsets(top: 0, left: 0, bottom: 28, right: 0))
    }

    private func makeLoadingPlaceholder() -> UIView {
        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = AppThemeUI.brand
        spinner.startAnimating()
        let label = AnimeStyle.label("正在加载番剧信息…", 12.5, color: AppThemeUI.secondary, alignment: .center)
        let stack = UIStackView(arrangedSubviews: [spinner, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            stack.topAnchor.constraint(equalTo: host.topAnchor, constant: 90),
            stack.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
        return host
    }

    // MARK: - 操作行（播放 / 追番 / 分享）

    private func makeActionRow(_ season: AnimeSeason) -> UIView {
        let playButton = ActionControl(pressScale: 0.96, haptic: true) { [weak self] in
            guard let self else { return }
            if let episode = self.model.animeSelectedEpisode ?? season.episodes?.first {
                self.presentPlayer(episode)
            }
        }
        playButton.backgroundColor = AppThemeUI.brand
        playButton.layer.cornerRadius = 19
        playButton.layer.cornerCurve = .continuous
        playButton.heightAnchor.constraint(equalToConstant: 38).isActive = true
        playButton.isEnabled = !(season.episodes?.isEmpty ?? true)
        playButton.isAccessibilityElement = true
        playButton.accessibilityLabel = playLabel(season)
        playButton.accessibilityTraits = .button
        let playIcon = UIImageView(image: AnimeStyle.symbol("play.fill", size: 11, weight: .semibold))
        playIcon.tintColor = .white
        playIcon.contentMode = .scaleAspectFit
        let playLabelView = AnimeStyle.label(playLabel(season), 13, .semibold, color: .white)
        let playStack = UIStackView(arrangedSubviews: [playIcon, playLabelView])
        playStack.axis = .horizontal
        playStack.alignment = .center
        playStack.spacing = 5
        playStack.translatesAutoresizingMaskIntoConstraints = false
        playStack.isUserInteractionEnabled = false
        playButton.addSubview(playStack)
        NSLayoutConstraint.activate([
            playStack.centerXAnchor.constraint(equalTo: playButton.centerXAnchor),
            playStack.centerYAnchor.constraint(equalTo: playButton.centerYAnchor),
        ])

        let followButton = ActionControl(pressScale: 0.96, haptic: true) { [weak self] in
            guard let self else { return }
            Task { await self.model.toggleAnimeFollow() }
        }
        followButton.backgroundColor = AppThemeUI.chip
        followButton.layer.cornerRadius = 19
        followButton.layer.cornerCurve = .continuous
        followButton.heightAnchor.constraint(equalToConstant: 38).isActive = true
        followButton.isEnabled = !model.isTogglingAnimeFollow
        followButton.isAccessibilityElement = true
        followButton.accessibilityLabel = season.isFollowing ? "已追番" : "追番"
        followButton.accessibilityTraits = .button
        let followIcon = UIImageView(image: AnimeStyle.symbol(season.isFollowing ? "checkmark" : "plus", size: 11, weight: .semibold))
        followIcon.tintColor = AppThemeUI.text
        followIcon.contentMode = .scaleAspectFit
        let followLabel = AnimeStyle.label(season.isFollowing ? "已追番" : "追番", 12.5, .semibold, color: AppThemeUI.text)
        let followStack = UIStackView(arrangedSubviews: [followIcon, followLabel])
        followStack.axis = .horizontal
        followStack.alignment = .center
        followStack.spacing = 5
        followStack.translatesAutoresizingMaskIntoConstraints = false
        followStack.isUserInteractionEnabled = false
        followButton.addSubview(followStack)
        NSLayoutConstraint.activate([
            followStack.centerYAnchor.constraint(equalTo: followButton.centerYAnchor),
            followStack.leadingAnchor.constraint(equalTo: followButton.leadingAnchor, constant: 14),
            followStack.trailingAnchor.constraint(equalTo: followButton.trailingAnchor, constant: -14),
        ])

        let shareButton = ActionControl(pressScale: 0.96, haptic: true) { [weak self] in
            self?.shareSeason(season)
        }
        shareButton.backgroundColor = AppThemeUI.chip
        shareButton.layer.cornerRadius = 19
        shareButton.layer.cornerCurve = .continuous
        shareButton.isAccessibilityElement = true
        shareButton.accessibilityLabel = "分享"
        shareButton.accessibilityTraits = .button
        let shareIcon = UIImageView(image: AnimeStyle.symbol("square.and.arrow.up", size: 13, weight: .semibold))
        shareIcon.tintColor = AppThemeUI.secondary
        shareIcon.contentMode = .scaleAspectFit
        shareIcon.isUserInteractionEnabled = false
        shareIcon.translatesAutoresizingMaskIntoConstraints = false
        shareButton.addSubview(shareIcon)
        NSLayoutConstraint.activate([
            shareButton.widthAnchor.constraint(equalToConstant: 38),
            shareButton.heightAnchor.constraint(equalToConstant: 38),
            shareIcon.centerXAnchor.constraint(equalTo: shareButton.centerXAnchor),
            shareIcon.centerYAnchor.constraint(equalTo: shareButton.centerYAnchor),
        ])

        playButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        playButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        followButton.setContentHuggingPriority(.required, for: .horizontal)
        followButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        shareButton.setContentHuggingPriority(.required, for: .horizontal)
        shareButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [playButton, followButton, shareButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 9
        row.translatesAutoresizingMaskIntoConstraints = false
        return AnimeInsetView(content: row, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
    }

    private func playLabel(_ season: AnimeSeason) -> String {
        if let episode = model.animeSelectedEpisode ?? season.episodes?.first {
            return episode.title.isEmpty ? "播放" : "播放 第\(episode.title)话"
        }
        return "播放"
    }

    // MARK: - 选集

    private func makeEpisodesSection(_ season: AnimeSeason) -> UIView {
        let card = AnimeCardView()
        let titleLabel = AnimeStyle.label("选集", 14.5, .bold, color: AppThemeUI.text)
        let countLabel = AnimeStyle.label("共 \(season.episodeCount) 集", 11.5, color: AppThemeUI.secondary)
        let headerRow = UIStackView(arrangedSubviews: [titleLabel, countLabel, UIView()])
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 8

        let grid = AnimeEpisodeGridView(
            episodes: season.episodes ?? [],
            selectedEPID: model.animeSelectedEpisode?.epID
        ) { [weak self] episode in
            self?.presentPlayer(episode)
        }

        let stack = UIStackView(arrangedSubviews: [headerRow, grid])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addFilling(stack, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        return AnimeInsetView(content: card, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
    }

    // MARK: - 简介

    private func makeInfoSection(_ season: AnimeSeason) -> UIView {
        let card = AnimeCardView()
        let titleLabel = AnimeStyle.label("简介", 14.5, .bold, color: AppThemeUI.text)
        let headerRow = UIStackView(arrangedSubviews: [titleLabel, UIView()])
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 8

        if let evaluate = season.evaluate, evaluate.count > 120 {
            let toggle = ActionControl(pressScale: 0.96, haptic: true) { [weak self] in
                guard let self else { return }
                self.showsFullDescription.toggle()
                self.apply()
            }
            let toggleLabel = AnimeStyle.label(
                showsFullDescription ? "收起" : "展开",
                11.5,
                .semibold,
                color: AppThemeUI.brand
            )
            toggleLabel.isUserInteractionEnabled = false
            toggle.addFilling(toggleLabel, insets: UIEdgeInsets(top: 4, left: 4, bottom: 4, right: 0))
            toggle.isAccessibilityElement = true
            toggle.accessibilityLabel = showsFullDescription ? "收起" : "展开"
            toggle.accessibilityTraits = .button
            toggle.setContentHuggingPriority(.required, for: .horizontal)
            toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
            headerRow.addArrangedSubview(toggle)
        }

        let text = season.evaluate?.isEmpty == false ? season.evaluate! : "暂无简介"
        let body = UILabel(text: text, font: AnimeStyle.font(12.5), color: AppThemeUI.secondary, lines: showsFullDescription ? 0 : 5)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        body.attributedText = NSAttributedString(string: text, attributes: [
            .paragraphStyle: style,
            .font: AnimeStyle.font(12.5),
            .foregroundColor: AppThemeUI.secondary,
        ])

        let stack = UIStackView(arrangedSubviews: [headerRow, body])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addFilling(stack, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        return AnimeInsetView(content: card, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
    }

    // MARK: - 短评

    private func makeReviewsSection() -> UIView {
        let card = AnimeCardView()
        let titleLabel = AnimeStyle.label("短评", 14.5, .bold, color: AppThemeUI.text)
        let headerRow = UIStackView(arrangedSubviews: [titleLabel])
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 8
        if model.animeReviewTotal > 0 {
            headerRow.addArrangedSubview(
                AnimeStyle.label("共 \(model.animeReviewTotal) 条", 11.5, color: AppThemeUI.secondary)
            )
        }
        headerRow.addArrangedSubview(UIView())

        let body = UIStackView()
        body.axis = .vertical
        body.alignment = .fill
        body.spacing = 10

        if let error = model.animeReviewsError, model.animeReviews.isEmpty {
            body.addArrangedSubview(AnimeStyle.label(error, 11.5, color: AppThemeUI.secondary, lines: 0))
        } else if model.animeReviews.isEmpty {
            if model.isLoadingAnimeReviews {
                let host = UIView()
                host.translatesAutoresizingMaskIntoConstraints = false
                let spinner = UIActivityIndicatorView(style: .medium)
                spinner.translatesAutoresizingMaskIntoConstraints = false
                spinner.hidesWhenStopped = true
                spinner.startAnimating()
                host.addSubview(spinner)
                NSLayoutConstraint.activate([
                    spinner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                    spinner.topAnchor.constraint(equalTo: host.topAnchor, constant: 12),
                    spinner.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -12),
                ])
                body.addArrangedSubview(host)
            } else {
                let emptyLabel = AnimeStyle.label("暂无短评", 11.5, color: AppThemeUI.tertiary)
                body.addArrangedSubview(AnimeInsetView(
                    content: emptyLabel,
                    insets: UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
                ))
            }
        } else {
            let rows = UIStackView()
            rows.axis = .vertical
            rows.alignment = .fill
            rows.spacing = 12
            for review in model.animeReviews {
                rows.addArrangedSubview(AnimeReviewRowView(review: review))
            }
            body.addArrangedSubview(rows)

            let footer = InfiniteFooterView { [weak self] in
                guard let self else { return }
                Task { await self.model.loadAnimeReviews() }
            }
            footer.update(
                isLoading: model.isLoadingAnimeReviews,
                hasMore: model.animeReviewsHasMore,
                failed: model.animeReviewsError != nil,
                endText: "没有更多短评了"
            )
            body.addArrangedSubview(footer)
        }

        let stack = UIStackView(arrangedSubviews: [headerRow, body])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addFilling(stack, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        return AnimeInsetView(content: card, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
    }

    // MARK: - 滚动无限加载

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === self.scrollView else { return }
        loadMoreReviewsIfNeeded()
    }

    private func loadMoreReviewsIfNeeded() {
        guard model.animeReviewsHasMore,
              !model.isLoadingAnimeReviews,
              model.animeReviewsError == nil,
              !model.animeReviews.isEmpty,
              model.animeSeason?.seasonID == seasonID else { return }
        let remaining = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if remaining < 240 {
            Task { await model.loadAnimeReviews() }
        }
    }

    // MARK: - 播放 / 分享

    private func presentPlayer(_ episode: AnimeEpisode) {
        let sheet = AnimePlayerSheetViewController(episode: episode)
        if let presentation = sheet.sheetPresentationController {
            presentation.detents = [.large()]
            presentation.prefersGrabberVisible = true
            presentation.preferredCornerRadius = 16
        }
        present(sheet, animated: true)
    }

    private func shareSeason(_ season: AnimeSeason) {
        guard let url = URL(string: "https://www.bilibili.com/bangumi/play/ss\(season.seasonID)") else { return }
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        present(activity, animated: true)
    }
}
