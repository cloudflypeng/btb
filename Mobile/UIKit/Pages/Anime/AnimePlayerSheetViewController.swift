import AVKit
import UIKit

/// 番剧播放弹层（UIKit 版，对应 `MobileAnimePlayerSheet`）：大 detent sheet，
/// 头部关闭 / 标题 / 分享 → 16:9 播放器 → 标题与信息 → 上一集/下一集 → 选集条 → 简介；
/// 横屏全屏通过 `LandscapePlayerHostController(content:)`。
final class AnimePlayerSheetViewController: UIViewController {

    private let model = MobileUIShell.shared.model
    private let player: AVPlayer
    private let pane: AnimePlayerPaneView
    private var episode: AnimeEpisode

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let headerView = UIView()
    private let seasonLabel = AnimeStyle.label("番剧", 12, .semibold, color: AppThemeUI.text)
    private let episodeLineLabel = AnimeStyle.label("剧集", 10.5, color: AppThemeUI.tertiary)
    private let shareButton = ActionControl(pressScale: 0.96, haptic: false)

    private let titleLabel = UILabel(text: nil, font: AnimeStyle.font(15.5, .bold), color: AppThemeUI.text, lines: 0)
    private let metaRow = UIStackView()
    private let prevButton = ActionControl(pressScale: 0.96, haptic: false)
    private let nextButton = ActionControl(pressScale: 0.96, haptic: false)
    private let stripStack = UIStackView()
    private let evaluateLabel = UILabel(text: nil, font: AnimeStyle.font(12), color: AppThemeUI.secondary, lines: 4)

    private var metaKey = "\u{0}"
    private var stripKey = "\u{0}"
    private var lastObservedSelectedEPID: Int64?
    private var hasObservedSelected = false
    private var fullscreenHost: LandscapePlayerHostController?

    init(episode: AnimeEpisode) {
        let player = AVPlayer()
        self.player = player
        self.pane = AnimePlayerPaneView(player: player)
        self.episode = episode
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background

        buildContent()
        wirePanes()
        armObservation()
        apply()

        Task { [weak self] in
            guard let self else { return }
            await self.model.playAnime(self.episode)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true || isMovingFromParent {
            if fullscreenHost == nil {
                pane.teardown()
            }
        }
    }

    // MARK: - 构建

    private func buildContent() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])

        contentStack.addArrangedSubview(buildHeader())

        pane.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(pane)
        pane.heightAnchor.constraint(equalTo: pane.widthAnchor, multiplier: 9.0 / 16.0).isActive = true

        contentStack.addArrangedSubview(buildInfo())
    }

    private func buildHeader() -> UIView {
        headerView.translatesAutoresizingMaskIntoConstraints = false

        let close = makeChipButton(symbol: "xmark", pointSize: 13, accessibility: "关闭") { [weak self] in
            self?.dismiss(animated: true)
        }
        seasonLabel.isUserInteractionEnabled = false
        episodeLineLabel.isUserInteractionEnabled = false
        let textStack = UIStackView(arrangedSubviews: [seasonLabel, episodeLineLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 1
        textStack.isUserInteractionEnabled = false

        shareButton.backgroundColor = AppThemeUI.chip
        shareButton.layer.cornerRadius = 16
        shareButton.layer.cornerCurve = .continuous
        shareButton.isAccessibilityElement = true
        shareButton.accessibilityLabel = "分享"
        shareButton.accessibilityTraits = .button
        let shareGlyph = UIImageView(image: AnimeStyle.symbol("square.and.arrow.up", size: 12.5, weight: .semibold))
        shareGlyph.tintColor = AppThemeUI.secondary
        shareGlyph.contentMode = .scaleAspectFit
        shareGlyph.isUserInteractionEnabled = false
        shareGlyph.translatesAutoresizingMaskIntoConstraints = false
        shareButton.addSubview(shareGlyph)
        NSLayoutConstraint.activate([
            shareButton.widthAnchor.constraint(equalToConstant: 32),
            shareButton.heightAnchor.constraint(equalToConstant: 32),
            shareGlyph.centerXAnchor.constraint(equalTo: shareButton.centerXAnchor),
            shareGlyph.centerYAnchor.constraint(equalTo: shareButton.centerYAnchor),
        ])
        shareButton.onTap = { [weak self] in self?.shareEpisode() }

        let row = UIStackView(arrangedSubviews: [close, textStack, UIView(), shareButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 6),
            row.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -14),
            row.bottomAnchor.constraint(equalTo: headerView.bottomAnchor, constant: -8),
        ])
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return headerView
    }

    private func makeChipButton(
        symbol: String,
        pointSize: CGFloat,
        accessibility: String,
        onTap: @escaping () -> Void
    ) -> ActionControl {
        let button = ActionControl(pressScale: 0.96, haptic: false, onTap: onTap)
        button.backgroundColor = AppThemeUI.chip
        button.layer.cornerRadius = 16
        button.layer.cornerCurve = .continuous
        button.isAccessibilityElement = true
        button.accessibilityLabel = accessibility
        button.accessibilityTraits = .button
        let glyph = UIImageView(image: AnimeStyle.symbol(symbol, size: pointSize, weight: .bold))
        glyph.tintColor = AppThemeUI.secondary
        glyph.contentMode = .scaleAspectFit
        glyph.isUserInteractionEnabled = false
        glyph.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(glyph)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 32),
            button.heightAnchor.constraint(equalToConstant: 32),
            glyph.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        return button
    }

    private func buildInfo() -> UIView {
        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .fill
        info.spacing = 14
        info.translatesAutoresizingMaskIntoConstraints = false

        // 标题 + 信息行
        titleLabel.lineBreakMode = .byWordWrapping
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 8
        metaRow.isUserInteractionEnabled = false
        let titleBlock = UIStackView(arrangedSubviews: [titleLabel, metaRow])
        titleBlock.axis = .vertical
        titleBlock.alignment = .fill
        titleBlock.spacing = 4
        info.addArrangedSubview(titleBlock)

        // 上一集 / 下一集
        configureTransport(prevButton, title: "上一集", symbol: "backward.end.fill")
        configureTransport(nextButton, title: "下一集", symbol: "forward.end.fill")
        prevButton.onTap = { [weak self] in self?.stepEpisode(-1) }
        nextButton.onTap = { [weak self] in self?.stepEpisode(1) }
        let transportRow = UIStackView(arrangedSubviews: [prevButton, nextButton])
        transportRow.axis = .horizontal
        transportRow.alignment = .fill
        transportRow.distribution = .fillEqually
        transportRow.spacing = 9
        info.addArrangedSubview(transportRow)

        // 选集条
        let stripTitle = AnimeStyle.label("选集", 13, .bold, color: AppThemeUI.text)
        let stripScroll = UIScrollView()
        stripScroll.translatesAutoresizingMaskIntoConstraints = false
        stripScroll.showsHorizontalScrollIndicator = false
        stripScroll.showsVerticalScrollIndicator = false
        stripScroll.alwaysBounceHorizontal = true
        stripStack.axis = .horizontal
        stripStack.alignment = .center
        stripStack.spacing = 7
        stripStack.translatesAutoresizingMaskIntoConstraints = false
        stripScroll.addSubview(stripStack)
        NSLayoutConstraint.activate([
            stripScroll.heightAnchor.constraint(equalToConstant: 34),
            stripStack.topAnchor.constraint(equalTo: stripScroll.contentLayoutGuide.topAnchor, constant: 2),
            stripStack.bottomAnchor.constraint(equalTo: stripScroll.contentLayoutGuide.bottomAnchor, constant: -2),
            stripStack.leadingAnchor.constraint(equalTo: stripScroll.contentLayoutGuide.leadingAnchor),
            stripStack.trailingAnchor.constraint(equalTo: stripScroll.contentLayoutGuide.trailingAnchor),
            stripStack.centerYAnchor.constraint(equalTo: stripScroll.frameLayoutGuide.centerYAnchor),
        ])
        let stripBlock = UIStackView(arrangedSubviews: [stripTitle, stripScroll])
        stripBlock.axis = .vertical
        stripBlock.alignment = .fill
        stripBlock.spacing = 7
        info.addArrangedSubview(stripBlock)

        // 简介
        evaluateLabel.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(evaluateLabel)

        let padded = AnimeInsetView(
            content: info,
            insets: UIEdgeInsets(top: 14, left: 16, bottom: 30, right: 16)
        )
        return padded
    }

    private func configureTransport(_ button: ActionControl, title: String, symbol: String) {
        button.backgroundColor = AppThemeUI.chip
        button.layer.cornerRadius = 9
        button.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        button.isAccessibilityElement = true
        button.accessibilityLabel = title
        button.accessibilityTraits = .button

        let icon = UIImageView(image: AnimeStyle.symbol(symbol, size: 11, weight: .semibold))
        icon.tintColor = AppThemeUI.text
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.isUserInteractionEnabled = false
        let label = AnimeStyle.label(title, 12, .semibold, color: AppThemeUI.text)
        label.isUserInteractionEnabled = false
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isUserInteractionEnabled = false
        button.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
    }

    private func wirePanes() {
        pane.onRetry = { [weak self] in
            guard let self else { return }
            Task { await self.model.playAnime(self.episode) }
        }
        pane.onEpisodeEnded = { [weak self] in
            self?.stepEpisode(1)
        }
        pane.onRecoverCore = { [weak self] in
            guard let self else { return }
            Task {
                guard await self.model.recoverCore(reason: "anime") else { return }
                await self.model.playAnime(self.episode)
            }
        }
        pane.onServiceRecovered = { [weak self] in
            guard let self else { return }
            Task { await self.model.playAnime(self.episode) }
        }
        pane.onOpenFullscreen = { [weak self] in
            self?.enterFullscreen()
        }
        pane.onSelectQuality = { [weak self] qn in
            guard let self else { return }
            Task { await self.model.selectAnimeQuality(qn) }
        }
    }

    // MARK: - 观察

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.animePlayback?.playable
            _ = self.model.animePlayback?.playbackURLString
            _ = self.model.animePlayback?.sessionID
            _ = self.model.animePlayback?.isPreview
            _ = self.model.animePlayback?.episode?.coverURL
            _ = self.model.animePlayback?.qualities
            _ = self.model.animePlayError
            _ = self.model.isLoadingAnimePlay
            _ = self.model.animeSelectedEpisode?.epID
            _ = self.model.animeSelectedQN
            _ = self.model.animeSeason?.seasonID
            _ = self.model.animeSeason?.title
            _ = self.model.animeSeason?.seasonTitle
            _ = self.model.animeSeason?.rating
            _ = self.model.animeSeason?.areas
            _ = self.model.animeSeason?.newEp
            _ = self.model.animeSeason?.evaluate
            _ = self.model.animeSeason?.episodes
        }, onChange: { [weak self] in
            self?.armObservation()
            self?.apply()
        })
    }

    private func apply() {
        let season = model.animeSeason
        let selectedEPID = model.animeSelectedEpisode?.epID
        if !hasObservedSelected {
            hasObservedSelected = true
            lastObservedSelectedEPID = selectedEPID
        } else if selectedEPID != lastObservedSelectedEPID {
            lastObservedSelectedEPID = selectedEPID
            if let selected = model.animeSelectedEpisode,
               selected.epID != episode.epID,
               let match = season?.episodes?.first(where: { $0.epID == selected.epID }) {
                episode = match
                updateEpisodeUI(season: season)
            }
        }

        pane.update(
            playbackURL: model.animePlayback?.playable == true ? model.animePlayback?.playbackURL : nil,
            isLoading: model.isLoadingAnimePlay,
            errorText: model.animePlayError ?? model.animePlayback?.unavailableText,
            episodeCoverURL: model.animePlayback?.episode?.coverURL ?? episode.coverURL,
            qualities: model.animePlayback?.qualities ?? [],
            selectedQN: model.animeSelectedQN
        )
        updateEpisodeUI(season: season)
    }

    private func updateEpisodeUI(season: AnimeSeason?) {
        seasonLabel.text = season?.title ?? "番剧"
        shareButton.isHidden = season == nil
        let line = episodeLine(season: season)
        episodeLineLabel.text = line
        titleLabel.text = line
        updateMeta(season: season)
        updateTransport(season: season)
        updateStrip(season: season)
        if let evaluate = season?.evaluate, !evaluate.isEmpty {
            evaluateLabel.isHidden = false
            evaluateLabel.attributedText = Self.paragraphText(evaluate, lineSpacing: 2)
        } else {
            evaluateLabel.isHidden = true
            evaluateLabel.attributedText = nil
        }
    }

    private func episodeLine(season: AnimeSeason?) -> String {
        var parts: [String] = []
        if !episode.title.isEmpty {
            parts.append("第\(episode.title)话")
        }
        if let long = episode.longTitle, !long.isEmpty {
            parts.append(long)
        }
        if let tag = season?.seasonTitle, !tag.isEmpty, tag != season?.title {
            parts.append(tag)
        }
        return parts.isEmpty ? "剧集" : parts.joined(separator: " · ")
    }

    private func updateMeta(season: AnimeSeason?) {
        let isPreview = model.animePlayback?.isPreview == true
        let key = [
            season?.rating?.score.map { "\($0)" } ?? "",
            season?.rating?.text ?? "",
            season?.areaText ?? "",
            season?.newEp?.desc ?? "",
            isPreview ? "preview" : "",
        ].joined(separator: "|")
        guard key != metaKey else { return }
        metaKey = key
        metaRow.arrangedSubviews.forEach { $0.removeFromSuperview() }

        if let season, (season.rating?.score ?? 0) > 0 {
            let ratingLabel = AnimeStyle.label("\(season.rating?.text ?? "") 分", 11, color: .orange)
            ratingLabel.setContentHuggingPriority(.required, for: .horizontal)
            metaRow.addArrangedSubview(ratingLabel)
        }
        if let season, !season.areaText.isEmpty {
            let areaLabel = AnimeStyle.label(season.areaText, 11, color: AppThemeUI.secondary)
            areaLabel.setContentHuggingPriority(.required, for: .horizontal)
            metaRow.addArrangedSubview(areaLabel)
        }
        if let desc = season?.newEp?.desc, !desc.isEmpty {
            let descLabel = AnimeStyle.label(desc, 11, color: AppThemeUI.secondary)
            descLabel.lineBreakMode = .byTruncatingTail
            metaRow.addArrangedSubview(descLabel)
        }
        if isPreview {
            let pillLabel = AnimeStyle.label("试看", 10, .bold, color: AppThemeUI.brand)
            let pill = UIView()
            pill.translatesAutoresizingMaskIntoConstraints = false
            pill.backgroundColor = AppThemeUI.brand.withAlphaComponent(0.12)
            pill.layer.cornerRadius = 8
            pill.layer.cornerCurve = .continuous
            pill.isUserInteractionEnabled = false
            pill.addSubview(pillLabel)
            NSLayoutConstraint.activate([
                pill.heightAnchor.constraint(equalToConstant: 16),
                pillLabel.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 5),
                pillLabel.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -5),
                pillLabel.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            ])
            pill.setContentHuggingPriority(.required, for: .horizontal)
            metaRow.addArrangedSubview(pill)
        }
        metaRow.isHidden = metaRow.arrangedSubviews.isEmpty
        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        metaRow.addArrangedSubview(spacer)
    }

    private func updateTransport(season: AnimeSeason?) {
        let episodes = season?.episodes ?? []
        guard let index = episodes.firstIndex(where: { $0.epID == episode.epID }) else {
            prevButton.isEnabled = false
            nextButton.isEnabled = false
            return
        }
        prevButton.isEnabled = index > 0
        nextButton.isEnabled = index + 1 < episodes.count
    }

    private func updateStrip(season: AnimeSeason?) {
        let episodes = season?.episodes ?? []
        let key = "\(episode.epID)|" + episodes.map { "\($0.epID):\($0.title)" }.joined(separator: ",")
        guard key != stripKey else { return }
        stripKey = key
        stripStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in episodes {
            let selected = item.epID == episode.epID
            let button = ActionControl(pressScale: 0.96, haptic: true) { [weak self] in
                guard let self, item.epID != self.episode.epID else { return }
                self.changeEpisode(item, play: true)
            }
            button.backgroundColor = selected ? AppThemeUI.selected : AppThemeUI.chip
            button.layer.cornerRadius = 15
            button.layer.cornerCurve = .continuous
            button.isAccessibilityElement = true
            button.accessibilityLabel = item.title.isEmpty ? "正片" : item.title
            button.accessibilityTraits = selected ? [.button, .selected] : .button
            let label = AnimeStyle.label(
                item.title.isEmpty ? "正片" : item.title,
                11.5,
                .semibold,
                color: selected ? AppThemeUI.selectedText : AppThemeUI.text
            )
            label.isUserInteractionEnabled = false
            button.addFilling(label, insets: UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12))
            button.heightAnchor.constraint(equalToConstant: 30).isActive = true
            stripStack.addArrangedSubview(button)
        }
    }

    private static func paragraphText(_ text: String, lineSpacing: CGFloat) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        return NSAttributedString(string: text, attributes: [
            .paragraphStyle: style,
            .font: AnimeStyle.font(12),
            .foregroundColor: AppThemeUI.secondary,
        ])
    }

    // MARK: - 剧集切换

    private func stepEpisode(_ offset: Int) {
        guard let episodes = model.animeSeason?.episodes,
              let index = episodes.firstIndex(where: { $0.epID == episode.epID }) else { return }
        let target = index + offset
        guard episodes.indices.contains(target) else { return }
        changeEpisode(episodes[target], play: true)
    }

    private func changeEpisode(_ next: AnimeEpisode, play: Bool) {
        guard next.epID != episode.epID else { return }
        episode = next
        let season = model.animeSeason
        updateEpisodeUI(season: season)
        if play {
            Task { [weak self] in
                guard let self else { return }
                await self.model.playAnime(self.episode)
            }
        }
    }

    // MARK: - 分享 / 全屏

    private func shareEpisode() {
        guard let url = URL(string: "https://www.bilibili.com/bangumi/play/ep\(episode.epID)") else { return }
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        present(activity, animated: true)
    }

    private func enterFullscreen() {
        guard fullscreenHost == nil else { return }
        guard let top = UIApplication.shared.topViewController() else { return }
        let canvas = AnimePlayerFullscreenCanvasView(pane: pane) { [weak self] in
            self?.exitFullscreen()
        }
        let host = LandscapePlayerHostController(content: canvas)
        host.modalPresentationStyle = .fullScreen
        host.modalTransitionStyle = .crossDissolve
        fullscreenHost = host
        top.present(host, animated: false) {
            requestVideoOrientation(.landscapeRight)
        }
    }

    private func exitFullscreen() {
        guard let host = fullscreenHost else { return }
        fullscreenHost = nil
        pane.attachFullscreenControls(nil)
        pane.attachFullscreenSurface(nil)
        host.dismiss(animated: false) {
            requestVideoOrientation(.portrait)
        }
    }
}
