import UIKit

private enum ListColor {
    static func pair(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) }
    }
    static let canvas = pair(0xffffff, 0)
    static let primary = pair(0x111113, 0xf5f5f7)
    static let secondary = pair(0x66666b, 0xb0b0b6)
    static let placeholder = pair(0xeaeaed, 0x29292c)
}

final class MobileHomeSectionListViewController: UIViewController, UITableViewDelegate, UITableViewDataSource {
    private enum State { case loading, videos, login, failed, empty }
    private let section: MobileHomeSection
    private let shell: MobileUIShell
    private var model: AppModel { shell.model }
    private let pager: MobileHomeSectionPager
    private let table = UITableView(frame: .zero, style: .plain)
    private let footer = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let message = UILabel()
    private let retry = UIButton(type: .system)
    private var prompt: UIView?
    private var state: State?
    private var rows: [MobileHomeEntry] = []
    private var inFlight = false
    private var requested = false
    private var width: CGFloat = 0

    init(section: MobileHomeSection, entries: [MobileHomeEntry], shell: MobileUIShell) {
        self.section = section
        self.shell = shell
        pager = MobileHomeSectionPager(section: section)
        super.init(nibName: nil, bundle: nil)
        pager.seed(entries)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ListColor.canvas
        navigationItem.title = section.title
        navigationItem.largeTitleDisplayMode = .always
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 300
        table.cellLayoutMarginsFollowReadableWidth = false
        table.tableHeaderView = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 2))
        table.register(SectionVideoCell.self, forCellReuseIdentifier: "video")
        table.delegate = self
        table.dataSource = self
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            table.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: safe.trailingAnchor)
        ])
        footer.spacing = 8
        footer.alignment = .center
        spinner.color = ListColor.secondary
        message.font = .systemFont(ofSize: 13)
        message.textColor = ListColor.secondary
        retry.setTitle("加载失败，请重试", for: .normal)
        retry.titleLabel?.font = message.font
        retry.tintColor = ListColor.secondary
        retry.heightAnchor.constraint(equalToConstant: 44).isActive = true
        retry.addAction(UIAction { [weak self] _ in self?.request() }, for: .touchUpInside)
        [spinner, message, retry].forEach { footer.addArrangedSubview($0) }
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 56))
        footer.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(footer)
        footer.centerXAnchor.constraint(equalTo: host.centerXAnchor).isActive = true
        footer.centerYAnchor.constraint(equalTo: host.centerYAnchor).isActive = true
        table.tableFooterView = host
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: MobileHomeSectionListViewController, _: UITraitCollection) in
            controller.table.reloadData()
        }
        observe()
        render()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if width != table.bounds.width {
            width = table.bounds.width
            table.reloadData()
        }
    }

    private func observe() {
        observeModel({ [weak self] in
            _ = self?.model.coreState
            _ = self?.model.hasAccount
            _ = self?.pager.isLoading
        }, onChange: { [weak self] in
            self?.observe()
            self?.render()
        })
    }

    private var needsLogin: Bool { section == .follow && !model.hasAccount }

    private func render() {
        if !requested, !needsLogin, model.coreState == .ready { request() }
        let next: State
        if needsLogin { next = .login }
        else if !pager.entries.isEmpty { next = .videos }
        else if case .failed = model.coreState { next = .failed }
        else if pager.failed { next = .failed }
        else { next = pager.hasMore ? .loading : .empty }

        if next != state || rows.count != pager.entries.count {
            state = next
            rows = pager.entries
            table.tableFooterView?.isHidden = next != .videos
            table.reloadData()
            showPrompt(next)
        }
        retry.isHidden = !pager.failed
        message.isHidden = pager.failed || (!pager.isLoading && pager.hasMore)
        message.text = pager.isLoading ? "正在加载更多…" : "没有更多了"
        if pager.isLoading { spinner.startAnimating() } else { spinner.stopAnimating() }
    }

    private func request() {
        guard !inFlight, !needsLogin, !pager.isLoading, pager.hasMore, model.coreState == .ready else { return }
        inFlight = true
        requested = true
        Task { [weak self] in
            guard let self else { return }
            await pager.loadMore(model: model)
            inFlight = false
            render()
            table.layoutIfNeeded()
            loadIfNearEnd(200)
        }
    }

    private func loadIfNearEnd(_ threshold: CGFloat) {
        guard state == .videos, !pager.failed, !pager.isLoading,
              table.contentOffset.y + table.bounds.height > table.contentSize.height - threshold else { return }
        request()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { loadIfNearEnd(240) }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        state == .loading ? 3 : state == .videos ? rows.count : 0
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "video", for: indexPath) as! SectionVideoCell
        cell.configure(state == .videos ? rows[indexPath.row] : nil, section: section,
                       index: indexPath.row, width: table.bounds.width, traits: traitCollection)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard state == .videos, rows.indices.contains(indexPath.row) else { return }
        let video = rows[indexPath.row].video
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }

    private func showPrompt(_ state: State) {
        prompt?.removeFromSuperview()
        prompt = nil
        let icon: String, title: String, detail: String?, action: String?
        switch state {
        case .login: (icon, title, detail, action) = ("person.crop.circle", "登录后查看关注更新", nil, "登录")
        case .failed: (icon, title, detail, action) = ("wifi.exclamationmark", LandingCopy.errorTitle, nil, LandingCopy.errorAction)
        case .empty: (icon, title, detail, action) = ("tray", LandingCopy.partitionEmptyTitle, LandingCopy.partitionEmptyAction, nil)
        default: return
        }
        let image = UIImageView(image: UIImage(systemName: icon))
        image.contentMode = .scaleAspectFit
        image.tintColor = ListColor.secondary
        image.widthAnchor.constraint(equalToConstant: 44).isActive = true
        image.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let heading = UILabel()
        heading.text = title
        heading.textColor = ListColor.primary
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        let stack = UIStackView(arrangedSubviews: [image, heading])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        if let detail {
            let label = UILabel()
            label.text = detail
            label.textColor = ListColor.secondary
            label.font = .systemFont(ofSize: 14)
            stack.addArrangedSubview(label)
        }
        if let action {
            var config = UIButton.Configuration.filled()
            config.cornerStyle = .capsule
            config.baseBackgroundColor = UIColor(hex: 0xd9002b)
            config.baseForegroundColor = .white
            config.contentInsets = .init(top: 0, leading: 24, bottom: 0, trailing: 24)
            config.title = action
            config.titleTextAttributesTransformer = .init { attributes in
                var result = attributes
                result.font = .systemFont(ofSize: 16, weight: .semibold)
                return result
            }
            let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
                guard let self else { return }
                if state == .login { model.presentLogin() }
                else if case .failed = model.coreState {
                    requested = false
                    Task { await self.model.restartCore() }
                } else { request() }
            })
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
            stack.setCustomSpacing(16, after: heading)
            stack.addArrangedSubview(button)
        }
        prompt = stack
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        let safe = view.safeAreaLayoutGuide
        let region = UILayoutGuide()
        stack.addLayoutGuide(region)
        NSLayoutConstraint.activate([
            region.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            region.widthAnchor.constraint(equalTo: stack.widthAnchor),
            region.topAnchor.constraint(equalTo: safe.topAnchor),
            region.heightAnchor.constraint(equalTo: safe.heightAnchor, multiplier: 0.8),
            stack.centerYAnchor.constraint(equalTo: region.centerYAnchor),
            stack.centerXAnchor.constraint(equalTo: safe.centerXAnchor)
        ])
    }
}

private final class SectionVideoCell: UITableViewCell {
    private let cover = RemoteImageView()
    private let headline = UILabel()
    private let author = UILabel()
    private let stat = UILabel()
    private let duration = UILabel()
    private let metadata = UIStackView()
    private let column = UIStackView()
    private var badge: UIView?
    private var geometry: [NSLayoutConstraint] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectedBackgroundView = UIView()
        selectedBackgroundView?.backgroundColor = .systemGray5
        cover.placeholderIcon = nil
        cover.backgroundColor = ListColor.placeholder
        cover.layer.cornerRadius = 16
        contentView.addSubview(cover)
        duration.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        duration.textColor = .white
        duration.textAlignment = .center
        duration.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        duration.layer.cornerRadius = 5
        duration.clipsToBounds = true
        duration.translatesAutoresizingMaskIntoConstraints = false
        cover.addSubview(duration)
        headline.textColor = ListColor.primary
        author.textColor = ListColor.secondary
        stat.textColor = ListColor.secondary
        stat.textAlignment = .left
        author.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        author.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        metadata.spacing = 0
        metadata.addArrangedSubview(author)
        metadata.addArrangedSubview(stat)
        column.axis = .vertical
        column.spacing = 5
        column.addArrangedSubview(headline)
        column.addArrangedSubview(metadata)
        column.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(column)
        NSLayoutConstraint.activate([
            duration.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -5),
            duration.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -5),
            duration.heightAnchor.constraint(equalToConstant: ceil(duration.font.lineHeight) + 4),
            cover.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            column.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func prepareForReuse() {
        super.prepareForReuse()
        cover.setImage(url: nil)
        badge?.removeFromSuperview()
        duration.isHidden = true
    }

    func configure(_ entry: MobileHomeEntry?, section: MobileHomeSection, index: Int,
                   width: CGFloat, traits: UITraitCollection) {
        NSLayoutConstraint.deactivate(geometry)
        let margin: CGFloat = 16
        let available = max(1, width - margin * 2)
        let stacked = traits.preferredContentSizeCategory.isAccessibilityCategory
        let size = available
        geometry = [
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            cover.widthAnchor.constraint(equalToConstant: size),
            cover.heightAnchor.constraint(equalToConstant: (size * 9 / 16).rounded()),
            column.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -margin),
            column.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            column.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 10),
            contentView.bottomAnchor.constraint(greaterThanOrEqualTo: cover.bottomAnchor, constant: 10)
        ]
        metadata.axis = stacked ? .vertical : .horizontal
        let titleFont = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17, weight: .semibold), compatibleWith: traits)
        headline.font = titleFont
        headline.numberOfLines = stacked ? 0 : 2
        headline.lineBreakMode = stacked ? .byWordWrapping : .byTruncatingTail
        for label in [author, stat] {
            label.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 14), compatibleWith: traits)
            label.numberOfLines = stacked ? 0 : 1
            label.lineBreakMode = stacked ? .byWordWrapping : .byTruncatingTail
        }
        badge?.removeFromSuperview()
        badge = nil
        duration.isHidden = true
        cover.setImage(url: entry?.video.coverURL)
        selectionStyle = entry == nil ? .none : .default
        isAccessibilityElement = entry != nil
        accessibilityElementsHidden = entry == nil
        for label in [headline, author] {
            label.backgroundColor = entry == nil ? ListColor.placeholder : .clear
            label.layer.cornerRadius = 5
            label.clipsToBounds = true
        }
        metadata.isHidden = false
        guard let entry else {
            headline.text = " "
            author.text = " "
            author.isHidden = false
            stat.isHidden = true
            metadata.alignment = .fill
            metadata.axis = .horizontal
            stat.text = " "
            stat.isHidden = false
            geometry.append(author.widthAnchor.constraint(equalTo: column.widthAnchor, multiplier: 0.5))
            NSLayoutConstraint.activate(geometry)
            return
        }
        metadata.alignment = .fill
        let video = entry.video
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = ceil(titleFont.pointSize * 23 / 17)
        paragraph.lineBreakMode = headline.lineBreakMode
        headline.attributedText = NSAttributedString(string: video.title, attributes: [.paragraphStyle: paragraph, .font: titleFont])
        author.text = video.ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
        author.isHidden = author.text?.isEmpty == true
        author.bindProfile(mid: video.ownerMid, name: video.ownerName, avatarURL: video.ownerFaceURL, bvid: video.bvid)
        author.bindProfile(mid: video.ownerMid, name: video.ownerName, avatarURL: video.ownerFaceURL, bvid: video.bvid)
        switch section {
        case .hot:
            stat.text = video.viewCount > 0 ? entry.viewText : nil
            if index < 3 {
                let rank = ShelfRankBadgeView(rank: index + 1, size: 24)
                cover.addSubview(rank)
                badge = rank
                geometry += [rank.topAnchor.constraint(equalTo: cover.topAnchor, constant: 10),
                             rank.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 10)]
            }
        case .follow:
            stat.text = video.publishedAt.map { MobileFormat.relativeTime(Int64($0.timeIntervalSince1970)) }
        case .recommend: stat.text = nil
        }
        stat.isHidden = stat.text?.isEmpty != false
        metadata.isHidden = author.isHidden && stat.isHidden
        if !stacked, !author.isHidden, !stat.isHidden { stat.text = " · " + (stat.text ?? "") }
        let time = MobileFormat.durationText(video.durationText)
        let parts = time.components(separatedBy: ":").compactMap { Int($0) }
        if (2...3).contains(parts.count), parts.count == time.components(separatedBy: ":").count,
           parts[0] >= 0, parts.dropFirst().allSatisfy({ (0..<60).contains($0) }), parts.contains(where: { $0 > 0 }) {
            duration.text = time
            duration.isHidden = false
            geometry.append(duration.widthAnchor.constraint(equalToConstant: ceil(duration.intrinsicContentSize.width) + 10))
        }
        NSLayoutConstraint.activate(geometry)
        accessibilityTraits = .button
        accessibilityHint = "播放视频"
        accessibilityLabel = [badge != nil ? "第 \(index + 1) 名" : nil,
                              video.title, author.text, stat.text.map { section == .hot ? "播放量 \($0)" : $0 },
                              duration.isHidden ? nil : "时长 \(time)"].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "，")
    }
}
