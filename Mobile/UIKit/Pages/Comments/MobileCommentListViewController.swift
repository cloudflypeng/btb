import UIKit

/// 独立评论页（批次四规格 §1.3）：从播放页「全部 N ›」进来。
///
/// 版面：系统导航栏大标题「评论」+ 返回 → 贴导航栏下方的系统分段控件（推荐 / 按时间）
/// → 评论列表（复用播放页同一套 `PlayerCommentRowView`）→ 底部固定输入条。
/// 底部 inset = 输入条高 + 安全区。
@MainActor
final class MobileCommentListViewController: UIViewController {

    private let video: VideoItem
    private let model: AppModel

    private let segmentView = CommentSortSegmentView()
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let inputBar = CommentPageInputBar()
    private let footer = InfiniteFooterView(
        loadingText: "正在加载…",
        retryText: "加载失败，请重试",
        spinnerSize: 16
    )
    private var emptyView: PlayerCommentEmptyView!

    private var expandedComments: Set<Int64> = []
    private var replyTarget: VideoComment?
    private var commentText = ""
    private var signature = "\u{0}"
    private var isLoadingMore = false

    init(video: VideoItem, model: AppModel) {
        self.video = video
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background

        navigationItem.title = "评论"
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "chevron.left"),
            style: .plain,
            target: self,
            action: #selector(handleClose)
        )
        navigationItem.leftBarButtonItem?.accessibilityLabel = "返回"

        buildLayout()
        wire()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationController?.navigationBar.prefersLargeTitles = true
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        inputBar.dismissKeyboard()
    }

    // MARK: 构建

    private func buildLayout() {
        emptyView = PlayerCommentEmptyView(
            actionTitle: PlayerCopy.commentsEmptyAction,
            onAction: { [weak self] in
                guard let self else { return }
                self.focusInput()
            }
        )

        segmentView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentView)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.keyboardDismissMode = .interactive
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        inputBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inputBar)

        NSLayoutConstraint.activate([
            segmentView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            segmentView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmentView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            scrollView.topAnchor.constraint(equalTo: segmentView.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: inputBar.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 4),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -12),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),

            inputBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            inputBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    private func wire() {
        segmentView.onChange = { [weak self] index in
            guard let self else { return }
            Task { await self.model.setCommentSort(index) }
        }

        inputBar.onTextChange = { [weak self] text in
            self?.commentText = text
        }
        inputBar.onSend = { [weak self] in self?.sendComment() }
        inputBar.onLogin = { [weak self] in self?.model.presentLogin() }
        inputBar.onCancelReply = { [weak self] in
            self?.replyTarget = nil
            self?.applyInputBar()
        }

        footer.onLoadMore = { [weak self] in
            guard let self else { return }
            Task { await self.model.loadMoreComments() }
        }
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.comments.count
            _ = self.model.commentTotal
            _ = self.model.commentsError
            _ = self.model.isLoadingComments
            _ = self.model.commentSort
            _ = self.model.isPostingComment
            _ = self.model.hasAccount
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let ids = model.comments.map { "\($0.id)" }.joined(separator: ",")
        let key = [
            ids,
            "\(model.commentTotal)",
            "\(model.commentSort)",
            "\(model.hasAccount)",
            "\(model.isPostingComment)",
            expandedComments.sorted().map { "\($0)" }.joined(separator: ","),
            replyTarget == nil ? "-" : "\(replyTarget?.id ?? 0)",
            model.commentsError == nil ? "ok" : "err",
        ].joined(separator: "|")
        guard key != signature else { return }
        signature = key

        segmentView.setSelected(model.commentSort)
        rebuildList()
        applyInputBar()

        footer.update(
            isLoading: model.isLoadingComments,
            hasMore: model.comments.count < model.commentTotal,
            failed: model.commentsError != nil,
            endText: PlayerCopy.commentNoMore
        )
    }

    private func rebuildList() {
        contentStack.arrangedSubviews.forEach {
            contentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        if model.comments.isEmpty {
            contentStack.addArrangedSubview(emptyView)
            return
        }

        for comment in model.comments {
            contentStack.addArrangedSubview(makeRow(comment))
        }
        contentStack.addArrangedSubview(footer)
    }

    // MARK: 评论行

    private func makeRow(_ comment: VideoComment) -> UIView {
        let row = PlayerCommentRowView(
            comment: comment,
            isEnabled: model.hasAccount,
            isExpanded: expandedComments.contains(comment.id)
        )
        row.onToggleExpand = { [weak self] in
            guard let self else { return }
            if self.expandedComments.contains(comment.id) {
                self.expandedComments.remove(comment.id)
            } else {
                self.expandedComments.insert(comment.id)
            }
            self.applyModel()
        }
        row.onLike = { [weak self] in
            guard let self else { return }
            Task { await self.model.toggleCommentLike(comment) }
        }
        row.onReply = { [weak self] in self?.beginReply(to: comment) }
        row.onCopy = { UIPasteboard.general.string = comment.message }
        row.onReport = { [weak self] reason in
            guard let self else { return }
            Task { await self.model.reportComment(comment, reason: reason) }
        }
        row.onCompose = { [weak self] in self?.focusInput() }
        row.onRequestReport = { [weak self] in
            guard let self else { return }
            self.presentCommentReportReasons { reason in
                Task { await self.model.reportComment(comment, reason: reason) }
            }
        }
        return row
    }

    // MARK: 输入

    private func applyInputBar() {
        inputBar.update(
            loggedIn: model.hasAccount,
            replyTarget: replyTarget,
            isPosting: model.isPostingComment
        )
    }

    private func focusInput() {
        guard model.hasAccount else {
            model.presentLogin()
            return
        }
        inputBar.focusInput()
    }

    /// 点「回复」：把这条根评论设为回复目标并聚焦输入框。
    private func beginReply(to comment: VideoComment) {
        guard model.hasAccount else {
            model.presentLogin()
            return
        }
        replyTarget = comment
        applyInputBar()
        inputBar.focusInput()
    }

    private func sendComment() {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sent = await self.model.postComment(text, replyTo: self.replyTarget)
            if sent {
                self.commentText = ""
                self.replyTarget = nil
                self.inputBar.setText("")
                self.applyInputBar()
                self.inputBar.dismissKeyboard()
            }
        }
    }

    // MARK: 滚动 / 返回

    @objc private func handleClose() {
        inputBar.dismissKeyboard()
        dismiss(animated: true)
    }
}

extension MobileCommentListViewController: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let distance = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if distance < 240 {
            footer.triggerIfNeeded()
        }
    }
}
