import UIKit

/// 「我的」Tab 根页（UIKit 版，对应 `MobileProfileView`）：
/// 资料行（未登录小电视头像 + 登录胶囊 / 已登录头像 + 昵称 + UID）
/// → 消息入口行（规格 §11.2）→ 三列数据（仅已登录）→ 四宫格 → 8pt 灰条 →「我的服务」设置 → 退出登录（仅已登录）。
final class MobileProfileViewController: UIViewController {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }

    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private var signature = "\u{0}"
    /// 消息入口行（单独持有，用于只更新未读角标而不重建整页）。
    private var messageRow: ProfileMessageRowControl?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas
        buildScroll()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: - 构建

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        refreshControl.tintColor = AppleUI.accent
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppleUI.Metric.contentBottomInset),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.refreshProfile()
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }

    // MARK: - 观察与渲染

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.hasAccount
            _ = self.model.profile
            _ = self.model.activeAccount
            _ = self.model.uploads.count
            _ = self.model.isProfileLoading
            _ = self.model.messageUnread?.total
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let signedIn = model.hasAccount
        let profile = model.profile
        let account = model.activeAccount
        // 未读数只影响消息行的角标：先单独更新（不重建整页）。
        let unread = model.messageUnread?.total ?? 0
        messageRow?.setUnreadCount(unread)
        let sig = [
            signedIn ? "1" : "0",
            profile.map { "\($0.mid)|\($0.name)|\($0.avatarURL?.absoluteString ?? "")|\($0.following)|\($0.follower)" } ?? "-",
            account.map { "\($0.mid)|\($0.displayName)|\($0.avatarURL?.absoluteString ?? "")" } ?? "-",
            "\(model.uploads.count)",
            model.isProfileLoading ? "1" : "0",
        ].joined(separator: "#")
        guard sig != signature else { return }
        signature = sig

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        messageRow = nil
        contentStack.addArrangedSubview(makeProfileRow(signedIn: signedIn, profile: profile, account: account))
        contentStack.addArrangedSubview(makeMessageRow(unread: unread))
        if signedIn {
            contentStack.addArrangedSubview(makeStatsArea())
        }
        contentStack.addArrangedSubview(makeGrid(signedIn: signedIn))
        contentStack.addArrangedSubview(makeSeparator())
        contentStack.addArrangedSubview(makeServicesSection())
        if signedIn {
            contentStack.addArrangedSubview(makeLogoutRow())
        }
    }

    // MARK: - 资料行

    private func makeProfileRow(signedIn: Bool, profile: UserProfile?, account: StoredAccount?) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = AppleUI.Metric.Grid.md
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: AppleUI.Metric.Grid.md,
            leading: AppleUI.Metric.pageMargin,
            bottom: AppleUI.Metric.Grid.lg,
            trailing: AppleUI.Metric.pageMargin
        )

        let avatarURL: URL? = signedIn ? (profile?.avatarURL ?? account?.avatarURL) : nil
        let avatar: UIView
        if let avatarURL {
            avatar = AvatarImageView(url: avatarURL, size: 64)
        } else {
            avatar = ProfilePlaceholderAvatarView(size: 64, iconSize: 34)
        }
        row.addArrangedSubview(avatar)

        let texts = UIStackView()
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = AppleUI.Metric.Grid.xs
        texts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        if signedIn {
            let nameLabel = UILabel(
                text: profile?.name ?? account?.displayName ?? "个人主页",
                font: AppleUI.font(AppleUI.Typeface.heroTitle),
                color: AppleUI.label
            )
            nameLabel.lineBreakMode = .byTruncatingTail
            nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let editIcon = UIImageView(image: UIImage(
                systemName: "square.and.pencil",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            ))
            editIcon.translatesAutoresizingMaskIntoConstraints = false
            editIcon.tintColor = AppleUI.label3
            editIcon.contentMode = .scaleAspectFit
            editIcon.setContentHuggingPriority(.required, for: .horizontal)
            editIcon.setContentCompressionResistancePriority(.required, for: .horizontal)
            NSLayoutConstraint.activate([
                editIcon.widthAnchor.constraint(equalToConstant: 18),
                editIcon.heightAnchor.constraint(equalToConstant: 18),
            ])

            let nameSpacer = UIView()
            nameSpacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
            let nameRow = UIStackView(arrangedSubviews: [nameLabel, editIcon, nameSpacer])
            nameRow.axis = .horizontal
            nameRow.alignment = .center
            nameRow.spacing = AppleUI.Metric.Grid.xs
            texts.addArrangedSubview(nameRow)

            let uid = UILabel(
                text: "UID \(profile?.mid ?? account?.mid ?? 0)",
                font: AppleUI.font(AppleUI.Typeface.caption, numeric: true),
                color: AppleUI.label3
            )
            texts.addArrangedSubview(uid)
        } else {
            let title = UILabel(
                text: "登录查看个人主页",
                font: AppleUI.font(AppleUI.Typeface.heroTitle),
                color: AppleUI.label,
                lines: 2
            )
            title.lineBreakMode = .byTruncatingTail
            title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            texts.addArrangedSubview(title)

            let subtitle = UILabel(
                text: "同步你的投稿、收藏、关注与观看记录",
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: AppleUI.label2,
                lines: 2
            )
            subtitle.lineBreakMode = .byTruncatingTail
            texts.addArrangedSubview(subtitle)
        }
        row.addArrangedSubview(texts)

        if signedIn {
            let spacer = UIView()
            spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
            spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            row.addArrangedSubview(spacer)
        } else {
            let spacer = UIView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
            spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: AppleUI.Metric.Grid.xs).isActive = true
            let login = ProfileLoginButtonControl { [weak self] in
                self?.model.presentLogin()
            }
            row.addArrangedSubview(spacer)
            row.addArrangedSubview(login)
        }

        return row
    }

    // MARK: - 消息入口行（规格 §11.2）

    /// 「我的」页里第一个分组的头一行：消息入口（未读角标 + 右箭头）。
    /// 点击 push 消息页（与深链走同一个入口）。
    private func makeMessageRow(unread: Int) -> UIView {
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        let row = ProfileMessageRowControl(unreadCount: unread) { [weak self] in
            guard let self else { return }
            self.push(MobileMessageViewController())
        }
        messageRow = row
        wrap.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: wrap.topAnchor, constant: AppleUI.Metric.Grid.sm),
            row.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -AppleUI.Metric.Grid.sm),
            row.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            row.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
        ])
        return wrap
    }

    // MARK: - 三列数据

    private func makeStatsArea() -> UIView {
        if let profile = model.profile {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 0
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(
                top: AppleUI.Metric.Grid.sm,
                leading: AppleUI.Metric.pageMargin,
                bottom: AppleUI.Metric.Grid.md,
                trailing: AppleUI.Metric.pageMargin
            )

            let uploads = ProfileStatColumnControl(value: model.uploads.count, label: "动态") { [weak self] in
                self?.push(MobileUploadsViewController())
            }
            let following = ProfileStatColumnControl(value: profile.following, label: "关注") { [weak self] in
                self?.push(MobileFollowingViewController())
            }
            let followers = ProfileStatColumnControl(value: profile.follower, label: "粉丝") { [weak self] in
                self?.push(MobileFollowersViewController())
            }
            let divider1 = makeStatDivider()
            let divider2 = makeStatDivider()
            [uploads, divider1, following, divider2, followers].forEach { row.addArrangedSubview($0) }

            NSLayoutConstraint.activate([
                uploads.widthAnchor.constraint(equalTo: following.widthAnchor),
                following.widthAnchor.constraint(equalTo: followers.widthAnchor),
                divider1.widthAnchor.constraint(equalToConstant: 0.5),
                divider2.widthAnchor.constraint(equalToConstant: 0.5),
                divider1.heightAnchor.constraint(equalToConstant: 24),
                divider2.heightAnchor.constraint(equalToConstant: 24),
            ])
            return row
        }

        if model.isProfileLoading {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 0
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(
                top: AppleUI.Metric.Grid.sm,
                leading: AppleUI.Metric.pageMargin,
                bottom: AppleUI.Metric.Grid.md,
                trailing: AppleUI.Metric.pageMargin
            )
            let c1 = makeSkeletonColumn()
            let c2 = makeSkeletonColumn()
            let c3 = makeSkeletonColumn()
            let divider1 = makeStatDivider()
            let divider2 = makeStatDivider()
            [c1, divider1, c2, divider2, c3].forEach { row.addArrangedSubview($0) }
            NSLayoutConstraint.activate([
                c1.widthAnchor.constraint(equalTo: c2.widthAnchor),
                c2.widthAnchor.constraint(equalTo: c3.widthAnchor),
                divider1.widthAnchor.constraint(equalToConstant: 0.5),
                divider2.widthAnchor.constraint(equalToConstant: 0.5),
                divider1.heightAnchor.constraint(equalToConstant: 24),
                divider2.heightAnchor.constraint(equalToConstant: 24),
            ])
            return row
        }

        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        let label = UILabel(
            text: "数据加载失败，下拉重试",
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label3,
            alignment: .center
        )
        wrap.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: wrap.centerXAnchor),
            label.topAnchor.constraint(equalTo: wrap.topAnchor, constant: AppleUI.Metric.Grid.sm),
            label.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -AppleUI.Metric.Grid.md),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: wrap.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            label.trailingAnchor.constraint(lessThanOrEqualTo: wrap.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
        ])
        return wrap
    }

    private func makeStatDivider() -> UIView {
        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = BiliUI.line
        return divider
    }

    private func makeSkeletonColumn() -> UIView {
        let stack = UIStackView(arrangedSubviews: [
            SkeletonBarView(width: 28, height: 17),
            SkeletonBarView(width: 24, height: 12),
        ])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        return stack
    }

    // MARK: - 四宫格

    private func makeGrid(signedIn: Bool) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 0
        row.distribution = .fillEqually
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 16, trailing: 8)

        let cells: [(String, ProfileGridIconKind, () -> UIViewController)] = [
            ("离线缓存", .offline, { MobileDownloadViewController() }),
            ("历史记录", .history, { MobileHistoryViewController() }),
            ("我的收藏", .favorites, { MobileFavoriteFoldersViewController() }),
            ("稍后再看", .watchLater, { MobileWatchLaterViewController() }),
        ]
        for (title, icon, destination) in cells {
            let cell = ProfileGridCellControl(title: title, icon: icon) { [weak self] in
                guard let self else { return }
                if self.model.hasAccount || LandingDebug.isFavoriteDebugState {
                    self.push(destination())
                } else {
                    self.model.presentLogin()
                }
            }
            row.addArrangedSubview(cell)
        }
        return row
    }

    private func makeSeparator() -> UIView {
        let bar = UIView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.backgroundColor = BiliUI.canvasAlt
        bar.heightAnchor.constraint(equalToConstant: 8).isActive = true
        return bar
    }

    // MARK: - 我的服务

    private func makeServicesSection() -> UIView {
        let section = UIStackView()
        section.axis = .vertical
        section.alignment = .fill
        section.spacing = 0

        let titleWrap = UIView()
        titleWrap.translatesAutoresizingMaskIntoConstraints = false
        let title = UILabel(
            text: "我的服务",
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label
        )
        title.translatesAutoresizingMaskIntoConstraints = false
        titleWrap.addSubview(title)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: titleWrap.topAnchor, constant: AppleUI.Metric.Grid.lg),
            title.leadingAnchor.constraint(equalTo: titleWrap.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            title.trailingAnchor.constraint(lessThanOrEqualTo: titleWrap.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            title.bottomAnchor.constraint(equalTo: titleWrap.bottomAnchor, constant: -AppleUI.Metric.Grid.sm),
        ])
        section.addArrangedSubview(titleWrap)

        let cardWrap = UIView()
        cardWrap.translatesAutoresizingMaskIntoConstraints = false
        let settingRow = ProfileSettingRowControl { [weak self] in
            self?.push(MobileSettingsViewController())
        }
        cardWrap.addSubview(settingRow)
        NSLayoutConstraint.activate([
            settingRow.topAnchor.constraint(equalTo: cardWrap.topAnchor),
            settingRow.bottomAnchor.constraint(equalTo: cardWrap.bottomAnchor),
            settingRow.leadingAnchor.constraint(equalTo: cardWrap.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            settingRow.trailingAnchor.constraint(equalTo: cardWrap.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
        ])
        section.addArrangedSubview(cardWrap)
        return section
    }

    // MARK: - 退出登录

    private func makeLogoutRow() -> UIView {
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        let control = ProfileLogoutControl { [weak self] in
            self?.confirmLogout()
        }
        wrap.addSubview(control)
        NSLayoutConstraint.activate([
            control.topAnchor.constraint(equalTo: wrap.topAnchor, constant: AppleUI.Metric.Grid.xl),
            control.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -AppleUI.Metric.Grid.lg),
            control.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            control.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
        ])
        return wrap
    }

    private func confirmLogout() {
        let alert = UIAlertController(title: "确定退出登录？", message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "退出", style: .destructive) { [weak self] _ in
            guard let self else { return }
            Task { await self.model.logout(stayInPlace: true) }
        })
        present(alert, animated: true)
    }

    // MARK: - 跳转

    private func push(_ controller: UIViewController) {
        navigationController?.pushViewController(controller, animated: true)
    }
}
