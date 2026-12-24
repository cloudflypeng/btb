import UIKit

/// 搜索页（`MobileSearchView` 的 UIKit 版）：页头（返回 + 内联系统搜索框 + 搜索）→
/// 落地页（热搜榜 / 搜索历史 / 搜索发现）→ 结果页（综合 / 视频 / 番剧 / 用户）。
/// 搜索请求走 `AppModel` 的 search 系列，等待态由 `MobileWaitMachine` 驱动（骨架，不转圈）。
final class MobileSearchViewController: UIViewController {

    private enum Segment: String, CaseIterable {
        case all
        case video
        case media
        case user

        var title: String {
            switch self {
            case .all: return "综合"
            case .video: return "视频"
            case .media: return "番剧"
            case .user: return "用户"
            }
        }

        var modelTab: SearchTab {
            switch self {
            case .all: return .all
            case .video: return .video
            case .media: return .media
            case .user: return .user
            }
        }

        static func from(_ tab: SearchTab) -> Segment {
            switch tab {
            case .video: return .video
            case .media: return .media
            case .user: return .user
            default: return .all
            }
        }
    }

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }
    private let wait = MobileWaitMachine()
    private var segment: Segment = .all

    // 页头
    private let offlineBanner = OfflineBannerView()
    private let searchBar = UISearchBar()
    private let searchFieldHost = UIView()
    private var headerView: LandingHeaderView!
    private let searchAction = ActionControl(pressScale: nil, haptic: false)
    private let searchActionLabel = UILabel(
        text: "搜索",
        font: AppleUI.font(AppleUI.Typeface.body),
        color: AppleUI.label3
    )

    // 内容
    private let modeHost = UIView()
    private var landingScroll: UIScrollView?
    private var landingSignature = "\u{0}"
    private var showingResult = false
    private var resultContainer: UIView?
    private var categoryRow: LandingCategoryRow?
    private var resultBodyHost: UIView?
    private var resultBodySignature = "\u{0}"

    // 等待状态机对表
    private var lastWaitKey: MobileWaitKey?
    private var lastWaitPhase: MobileWaitPhase?
    private var didRequestHotWords = false

    // MARK: 生命周期

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas
        segment = Segment.from(model.searchTab)

        configureSearchBar()
        buildHeader()
        buildLayout()
        armModel()
        apply()

        if !didRequestHotWords {
            didRequestHotWords = true
            Task { [weak self] in
                await self?.model.loadSearchHotWords()
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: 构建页头

    private func configureSearchBar() {
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "搜索视频、番剧或up主"
        searchBar.delegate = self
        searchBar.searchTextField.backgroundColor = .clear
        searchBar.searchTextField.borderStyle = .none
        searchBar.searchTextField.textColor = .label
        searchBar.searchTextField.leftView?.tintColor = .secondaryLabel
        searchBar.searchTextField.returnKeyType = .search
        searchBar.searchTextField.clearButtonMode = .whileEditing
        searchBar.searchTextField.autocapitalizationType = .none
        searchBar.searchTextField.autocorrectionType = .no
        searchBar.backgroundImage = UIImage()
        searchBar.setPositionAdjustment(UIOffset(horizontal: -12, vertical: 0), for: .search)
        searchBar.searchTextPositionAdjustment = UIOffset(horizontal: 6, vertical: 0)
    }

    private func buildHeader() {
        searchFieldHost.translatesAutoresizingMaskIntoConstraints = false
        searchFieldHost.addSubview(searchBar)
        NSLayoutConstraint.activate([
            searchBar.leadingAnchor.constraint(equalTo: searchFieldHost.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: searchFieldHost.trailingAnchor),
            searchBar.centerYAnchor.constraint(equalTo: searchFieldHost.centerYAnchor),
            searchBar.heightAnchor.constraint(equalToConstant: 36),
        ])

        searchActionLabel.translatesAutoresizingMaskIntoConstraints = false
        searchActionLabel.isUserInteractionEnabled = false
        searchAction.addSubview(searchActionLabel)
        NSLayoutConstraint.activate([
            searchActionLabel.centerXAnchor.constraint(equalTo: searchAction.centerXAnchor),
            searchActionLabel.centerYAnchor.constraint(equalTo: searchAction.centerYAnchor),
        ])
        searchAction.onTap = { [weak self] in self?.submit() }
        searchAction.isAccessibilityElement = true
        searchAction.accessibilityLabel = "搜索"
        searchAction.accessibilityTraits = .button

        headerView = LandingHeaderView(
            title: "",
            onBack: { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            },
            middle: searchFieldHost,
            trailing: searchAction
        )
    }

    private func buildLayout() {
        view.addSubview(offlineBanner)
        view.addSubview(headerView)
        modeHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(modeHost)

        NSLayoutConstraint.activate([
            offlineBanner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            offlineBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            offlineBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            headerView.topAnchor.constraint(equalTo: offlineBanner.bottomAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            modeHost.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            modeHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            modeHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            modeHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: 搜索交互

    private var canSubmit: Bool {
        !model.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submit() {
        guard canSubmit else { return }
        searchBar.resignFirstResponder()
        segment = .all
        if model.searchTab != .all { model.searchTab = .all }
        categoryRow?.setSelected(Segment.all.rawValue)
        apply()
        Task { [weak self] in
            await self?.model.submitSearch()
        }
    }

    private func selectSegment(_ id: String) {
        guard let newSegment = Segment(rawValue: id) else { return }
        segment = newSegment
        categoryRow?.setSelected(newSegment.rawValue)
        apply()
        if model.searchTab != newSegment.modelTab {
            Task { [weak self] in
                await self?.model.selectSearchTab(newSegment.modelTab)
            }
        }
    }

    private func retrySearch() {
        wait.retry()
        apply()
        Task { [weak self] in
            await self?.model.search()
        }
    }

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }

    private func showClearHistoryConfirm() {
        let alert = UIAlertController(
            title: LandingCopy.clearHistoryConfirm,
            message: nil,
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: LandingCopy.clearHistoryCancel, style: .cancel))
        alert.addAction(UIAlertAction(title: LandingCopy.clearHistoryConfirmAction, style: .destructive) { [weak self] _ in
            self?.model.clearSearchHistory()
        })
        if let pop = alert.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(alert, animated: true)
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.searchTerm
            _ = self.model.searchTab
            _ = self.model.searchAttempted
            _ = self.model.activeSearchKeyword
            _ = self.model.isSearching
            _ = self.model.searchError
            _ = self.model.searchAllVideos
            _ = self.model.searchMedia
            _ = self.model.searchUsers
            _ = self.model.searchResults
            _ = self.model.searchHistory
            _ = self.model.searchHotWords
            _ = self.model.hasAccount
            _ = self.wait.phase
        }, onChange: { [weak self] in
            self?.armModel()
            self?.apply()
        })
    }

    private func apply() {
        applyHeader()

        let hasSearched = model.searchAttempted && !model.activeSearchKeyword.isEmpty
        syncWait()

        if hasSearched {
            if !showingResult || resultContainer == nil {
                installResultContainer()
            }
            categoryRow?.setSelected(segment.rawValue)
            applyResultBody()
        } else {
            let signature = landingSignatureValue()
            if showingResult || landingScroll == nil || signature != landingSignature {
                installLanding()
            }
        }
    }

    private func applyHeader() {
        if searchBar.text != model.searchTerm {
            searchBar.text = model.searchTerm
        }
        let enabled = canSubmit
        searchActionLabel.textColor = enabled ? AppleUI.accent : AppleUI.label3
        searchAction.isUserInteractionEnabled = enabled
        searchAction.accessibilityTraits = enabled ? .button : [.button, .notEnabled]
    }

    private func syncWait() {
        let pending = model.isSearching && currentResultsEmpty
        let failed = model.searchError != nil
        let key = MobileWaitKey(pending: pending, failed: failed)
        if key != lastWaitKey {
            lastWaitKey = key
            wait.update(pending: pending, failed: failed)
        }
        let phase = wait.phase
        if phase != lastWaitPhase {
            if phase == .failed {
                MobileHaptics.error()
            }
            lastWaitPhase = phase
        }
    }

    // MARK: 落地页

    private func currentHotKeywords() -> [SearchHotKeywordItem] {
        if !model.searchHotWords.isEmpty {
            return model.searchHotWords.prefix(10).enumerated().map { index, word in
                let badge: SearchHotBadgeKind?
                switch index {
                case 0: badge = .hot
                case 1: badge = .new
                case 2: badge = .rising
                default: badge = nil
                }
                return SearchHotKeywordItem(id: index, title: word.display, badge: badge)
            }
        }
        return SearchPlaceholderData.hotKeywords
    }

    private func landingSignatureValue() -> String {
        let hot = currentHotKeywords().map { "\($0.id)#\($0.title)#\($0.badge?.rawValue ?? "")" }.joined(separator: ",")
        let history = model.searchHistory.joined(separator: "\u{1}")
        return "\(model.hasAccount)|\(hot)|\(history)"
    }

    private func installLanding() {
        showingResult = false
        resultContainer = nil
        categoryRow = nil
        resultBodyHost = nil
        resultBodySignature = "\u{0}"
        modeHost.subviews.forEach { $0.removeFromSuperview() }

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag
        modeHost.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: modeHost.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: modeHost.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: modeHost.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: modeHost.bottomAnchor),
        ])

        let content = UIStackView()
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = AppleUI.Metric.Grid.lg
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)

        content.addArrangedSubview(makeHotSection())
        if model.hasAccount {
            content.addArrangedSubview(makeHistorySection())
        }
        content.addArrangedSubview(makeDiscoverSection())

        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: AppleUI.Metric.Grid.md),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -AppleUI.Metric.Grid.xl),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),
        ])

        landingScroll = scroll
        landingSignature = landingSignatureValue()
    }

    private func makeSectionHeader(title: String, trailing: UIView?) -> UIView {
        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        let titleLabel = UILabel(
            text: title,
            font: AppleUI.font(AppleUI.Typeface.sectionTitle),
            color: AppleUI.label
        )
        header.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            header.heightAnchor.constraint(equalToConstant: 44),
            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
        ])
        if let trailing {
            trailing.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(trailing)
            NSLayoutConstraint.activate([
                trailing.trailingAnchor.constraint(equalTo: header.trailingAnchor),
                trailing.centerYAnchor.constraint(equalTo: header.centerYAnchor),
                titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -8),
            ])
        } else {
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: header.trailingAnchor).isActive = true
        }
        return header
    }

    private func makeHotSection() -> UIView {
        let fullRank = ActionControl(pressScale: nil, haptic: false) { [weak self] in
            self?.model.showToast("完整榜单即将上线")
        }
        let fullLabel = UILabel(
            text: LandingCopy.hotSearchFullTitle,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label3
        )
        fullLabel.isUserInteractionEnabled = false
        fullRank.addSubview(fullLabel)
        NSLayoutConstraint.activate([
            fullLabel.centerYAnchor.constraint(equalTo: fullRank.centerYAnchor),
            fullLabel.trailingAnchor.constraint(equalTo: fullRank.trailingAnchor),
            fullLabel.leadingAnchor.constraint(greaterThanOrEqualTo: fullRank.leadingAnchor),
            fullRank.widthAnchor.constraint(equalToConstant: 60),
            fullRank.heightAnchor.constraint(equalToConstant: 44),
        ])
        fullRank.isAccessibilityElement = true
        fullRank.accessibilityLabel = LandingCopy.hotSearchFullTitle
        fullRank.accessibilityTraits = .button

        let header = makeSectionHeader(title: LandingCopy.hotSearchGroupTitle, trailing: fullRank)

        let grid = UIStackView()
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 8

        let items = Array(currentHotKeywords().prefix(10))
        var index = 0
        while index < items.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 8
            row.distribution = .fillEqually
            for offset in 0..<2 {
                if index + offset < items.count {
                    let item = items[index + offset]
                    let chip = SearchHotChipControl(item: item) { [weak self] in
                        self?.model.searchTerm = item.title
                        self?.submit()
                    }
                    row.addArrangedSubview(chip)
                } else {
                    let spacer = UIView()
                    spacer.translatesAutoresizingMaskIntoConstraints = false
                    row.addArrangedSubview(spacer)
                }
            }
            grid.addArrangedSubview(row)
            index += 2
        }

        let section = UIStackView(arrangedSubviews: [header, grid])
        section.axis = .vertical
        section.alignment = .fill
        section.spacing = 10
        return section
    }

    private func makeHistorySection() -> UIView {
        let trash = ActionControl(pressScale: nil, haptic: false) { [weak self] in
            self?.showClearHistoryConfirm()
        }
        let trashIcon = UIImageView(image: UIImage(
            systemName: "trash",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        ))
        trashIcon.tintColor = BiliUI.ink3
        trashIcon.contentMode = .scaleAspectFit
        trashIcon.isUserInteractionEnabled = false
        trash.addSubview(trashIcon)
        NSLayoutConstraint.activate([
            trashIcon.centerXAnchor.constraint(equalTo: trash.centerXAnchor),
            trashIcon.centerYAnchor.constraint(equalTo: trash.centerYAnchor),
            trashIcon.widthAnchor.constraint(equalToConstant: 24),
            trashIcon.heightAnchor.constraint(equalToConstant: 24),
            trash.widthAnchor.constraint(equalToConstant: 44),
            trash.heightAnchor.constraint(equalToConstant: 44),
        ])
        trash.isAccessibilityElement = true
        trash.accessibilityLabel = "清空搜索历史"
        trash.accessibilityTraits = .button

        let header = makeSectionHeader(title: LandingCopy.searchHistoryGroupTitle, trailing: trash)

        let body: UIView
        if model.searchHistory.isEmpty {
            body = UILabel.bili("还没有搜索记录", .caption, color: BiliUI.ink3)
        } else {
            let rows = UIStackView()
            rows.axis = .vertical
            rows.alignment = .fill
            rows.spacing = 8
            let items = model.searchHistory
            var index = 0
            while index < items.count {
                let row = UIStackView()
                row.axis = .horizontal
                row.alignment = .center
                row.spacing = 8
                for offset in 0..<3 where index + offset < items.count {
                    let keyword = items[index + offset]
                    let chip = SearchHistoryChipControl(title: keyword) { [weak self] in
                        self?.model.searchTerm = keyword
                        self?.submit()
                    }
                    row.addArrangedSubview(chip)
                }
                row.addArrangedSubview(UIView())
                rows.addArrangedSubview(row)
                index += 3
            }
            body = rows
        }

        let section = UIStackView(arrangedSubviews: [header, body])
        section.axis = .vertical
        section.alignment = .fill
        section.spacing = 10
        return section
    }

    private func makeDiscoverSection() -> UIView {
        let title = UILabel(
            text: LandingCopy.searchDiscoverGroupTitle,
            font: AppleUI.font(AppleUI.Typeface.sectionTitle),
            color: AppleUI.label
        )
        let cards = UIStackView()
        cards.axis = .vertical
        cards.alignment = .fill
        cards.spacing = 8
        for item in SearchPlaceholderData.discoverItems {
            let card = SearchDiscoverCardControl(item: item) { [weak self] in
                self?.model.showToast("敬请期待")
            }
            cards.addArrangedSubview(card)
        }
        let section = UIStackView(arrangedSubviews: [title, cards])
        section.axis = .vertical
        section.alignment = .fill
        section.spacing = 10
        return section
    }

    // MARK: 结果页

    private func installResultContainer() {
        showingResult = true
        landingScroll = nil
        landingSignature = "\u{0}"
        modeHost.subviews.forEach { $0.removeFromSuperview() }

        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        modeHost.addSubview(container)
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: modeHost.topAnchor),
            container.leadingAnchor.constraint(equalTo: modeHost.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: modeHost.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: modeHost.bottomAnchor),
        ])

        let row = LandingCategoryRow(
            items: Segment.allCases.map { LandingCategoryRow.Item(id: $0.rawValue, title: $0.title) },
            selectedID: segment.rawValue,
            onSelect: { [weak self] id in self?.selectSegment(id) }
        )
        let body = UIView()
        body.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        container.addSubview(body)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: container.topAnchor),
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            body.topAnchor.constraint(equalTo: row.bottomAnchor),
            body.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        resultContainer = container
        categoryRow = row
        resultBodyHost = body
        resultBodySignature = "\u{0}"
    }

    private var currentResultsEmpty: Bool {
        switch segment {
        case .all:
            return model.searchAllVideos.isEmpty && model.searchMedia.isEmpty && model.searchUsers.isEmpty
        case .video:
            return model.searchResults.isEmpty
        case .media:
            return model.searchMedia.isEmpty
        case .user:
            return model.searchUsers.isEmpty
        }
    }

    private func resultBodySignatureValue() -> String {
        let phaseKey: String
        switch wait.phase {
        case .idle: phaseKey = "idle"
        case .waiting: phaseKey = "waiting"
        case .skeleton: phaseKey = "skeleton"
        case .failed: phaseKey = "failed"
        }
        let videos: [VideoItem]
        let media: [SearchMedia]
        let users: [SearchUser]
        switch segment {
        case .all:
            videos = model.searchAllVideos
            media = model.searchMedia
            users = model.searchUsers
        case .video:
            videos = model.searchResults
            media = []
            users = []
        case .media:
            videos = []
            media = model.searchMedia
            users = []
        case .user:
            videos = []
            media = []
            users = model.searchUsers
        }
        let videoKey = videos.map {
            "\($0.bvid)#\($0.title)#\($0.ownerName)#\($0.viewCount)#\($0.danmakuCount)#\($0.durationText)#\($0.coverURL?.absoluteString ?? "")"
        }.joined(separator: "~")
        let mediaKey = media.map {
            "\($0.id)#\($0.title)#\($0.infoText)#\($0.coverURL?.absoluteString ?? "")"
        }.joined(separator: "~")
        let userKey = users.map {
            "\($0.mid)#\($0.uname)#\($0.statsText)#\($0.avatarURL?.absoluteString ?? "")"
        }.joined(separator: "~")
        return "\(segment.rawValue)|\(phaseKey)|\(currentResultsEmpty)|\(model.activeSearchKeyword)|\(LandingDebug.forceError)|\(LandingDebug.forceEmpty)|\(videoKey)|\(mediaKey)|\(userKey)"
    }

    private func applyResultBody() {
        guard let host = resultBodyHost else { return }
        let signature = resultBodySignatureValue()
        guard signature != resultBodySignature else { return }
        resultBodySignature = signature
        host.subviews.forEach { $0.removeFromSuperview() }

        if LandingDebug.forceError {
            let error = LandingErrorView(message: LandingCopy.errorTitle) { [weak self] in
                guard let self else { return }
                Task { await self.model.search() }
            }
            pinTop(error, in: host)
            return
        }

        if LandingDebug.forceEmpty {
            let keyword = model.activeSearchKeyword.isEmpty ? "关键词" : model.activeSearchKeyword
            let state = LandingStateView(
                icon: "magnifyingglass",
                title: LandingCopy.searchEmptyTitle(keyword: keyword),
                subtitle: LandingCopy.searchEmptyAction
            )
            pinTop(state, in: host)
            return
        }

        switch wait.phase {
        case .failed:
            if currentResultsEmpty {
                let failure = FailureStateView { [weak self] in
                    self?.retrySearch()
                }
                host.addSubview(failure)
                NSLayoutConstraint.activate([
                    failure.topAnchor.constraint(equalTo: host.topAnchor, constant: 120),
                    failure.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                    failure.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                    failure.heightAnchor.constraint(equalToConstant: 96),
                ])
            } else {
                let banner = FailureBannerView { [weak self] in
                    self?.retrySearch()
                }
                let stack = UIStackView(arrangedSubviews: [banner, makeResultScroll()])
                stack.axis = .vertical
                stack.alignment = .fill
                stack.spacing = 0
                stack.translatesAutoresizingMaskIntoConstraints = false
                host.addFilling(stack)
            }
        case .skeleton:
            host.addFilling(makeSkeletonScroll())
        case .waiting:
            let spacer = UIView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(spacer)
            NSLayoutConstraint.activate([
                spacer.topAnchor.constraint(equalTo: host.topAnchor),
                spacer.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                spacer.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                spacer.heightAnchor.constraint(equalToConstant: 40),
            ])
        case .idle:
            if currentResultsEmpty {
                let state = LandingStateView(
                    icon: "magnifyingglass",
                    title: LandingCopy.searchEmptyTitle(keyword: model.activeSearchKeyword),
                    subtitle: LandingCopy.searchEmptyAction
                )
                pinTop(state, in: host)
            } else {
                host.addFilling(makeResultScroll())
            }
        }
    }

    private func pinTop(_ view: UIView, in host: UIView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: host.topAnchor),
            view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
    }

    private func makeResultScroll() -> UIScrollView {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = AppleUI.Metric.cardSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        let videos: [VideoItem]
        let media: [SearchMedia]
        let users: [SearchUser]
        switch segment {
        case .all:
            videos = model.searchAllVideos
            media = model.searchMedia
            users = model.searchUsers
        case .video:
            videos = model.searchResults
            media = []
            users = []
        case .media:
            videos = []
            media = model.searchMedia
            users = []
        case .user:
            videos = []
            media = []
            users = model.searchUsers
        }

        for video in videos {
            let row = SearchVideoRowView(video: video) { [weak self] in
                self?.openVideo(video)
            }
            stack.addArrangedSubview(row)
        }
        for item in media {
            stack.addArrangedSubview(SearchMediaRowView(media: item))
        }
        for user in users {
            stack.addArrangedSubview(SearchUserRowView(user: user))
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: AppleUI.Metric.Grid.md),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -AppleUI.Metric.Grid.xl),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),
        ])
        return scroll
    }

    private func makeSkeletonScroll() -> UIScrollView {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = true

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = AppleUI.Metric.cardSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        for _ in 0..<4 {
            stack.addArrangedSubview(SearchSkeletonRowView())
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: AppleUI.Metric.Grid.md),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -AppleUI.Metric.Grid.xl),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),
        ])
        return scroll
    }
}

// MARK: - UISearchBarDelegate

extension MobileSearchViewController: UISearchBarDelegate {
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        if model.searchTerm != searchText {
            model.searchTerm = searchText
        }
        applyHeader()
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        submit()
    }
}
