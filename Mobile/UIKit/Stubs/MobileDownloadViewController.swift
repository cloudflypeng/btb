import UIKit

/// 「下载」（UIKit 版，对应 `MobileDownloadView`）：磁盘概要 + 刷新、错误提示、
/// 空态（一句提示 + 下一步）、按状态分组的任务行（进度条、操作按钮、长按菜单、删除确认）。
final class MobileDownloadViewController: UIViewController {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }

    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private var signature = "\u{0}"
    private var jobToRemove: DownloadJob?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "下载"
        navigationItem.largeTitleDisplayMode = .never

        buildScroll()
        armModel()
        applyModel()

        Task { [weak self] in
            guard let self else { return }
            await self.model.loadDownloads()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: - 构建

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        refreshControl.tintColor = AppThemeUI.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 18
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 6),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -32),
        ])
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadDownloads(force: true)
            self.refreshControl.endRefreshing()
        }
    }

    // MARK: - 观察与渲染

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.downloadJobs
            _ = self.model.isLoadingDownloads
            _ = self.model.downloadError
            _ = self.model.downloadUsedBytes
            _ = self.model.downloadFreeBytes
            _ = self.model.downloadDiskBytes
            _ = self.model.downloadActionIDs
            _ = self.model.photoSavingIDs
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let jobs = model.downloadJobs
        let jobsKey = jobs.map {
            "\($0.id)|\($0.status)|\($0.downloadedBytes)|\($0.totalBytes)|\($0.title)|\($0.cover ?? "")|\($0.owner ?? "")|\($0.qn ?? 0)|\($0.codec ?? "")|\($0.updatedAt ?? 0)|\($0.error ?? "")"
        }.joined(separator: ",")
        let actionKey = model.downloadActionIDs.sorted().joined(separator: ",")
        let photoKey = model.photoSavingIDs.sorted().joined(separator: ",")
        let savedKey = jobs.map { model.isSavedToPhotos($0) ? "1" : "0" }.joined()
        let sig = [
            summaryText,
            model.downloadError ?? "",
            "\(model.isLoadingDownloads)",
            jobsKey,
            actionKey,
            photoKey,
            savedKey,
        ].joined(separator: "##")
        guard sig != signature else { return }
        signature = sig

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        contentStack.addArrangedSubview(DownloadSummaryView(
            summaryText: summaryText,
            isLoading: model.isLoadingDownloads
        ) { [weak self] in
            self?.refreshDownloads()
        })

        if let error = model.downloadError {
            let banner = ErrorBannerView(text: error) { [weak self] in
                self?.refreshDownloads()
            }
            contentStack.addArrangedSubview(banner)
        }

        if model.isLoadingDownloads && jobs.isEmpty {
            contentStack.addArrangedSubview(makeLoadingView())
        } else if jobs.isEmpty {
            if model.downloadError == nil {
                contentStack.addArrangedSubview(DownloadEmptyStateView())
            }
        } else {
            let active = jobs.filter(\.isDownloading)
            let paused = jobs.filter(\.isPaused)
            let failed = jobs.filter(\.isFailed)
            let completed = jobs.filter(\.isCompleted)
            let groups: [(String, [DownloadJob])] = [
                ("下载中", active),
                ("已暂停", paused),
                ("下载失败", failed),
                ("已完成", completed),
            ]
            for (title, items) in groups where !items.isEmpty {
                let section = DownloadJobSectionView(title: title, jobs: items) { [weak self] job in
                    guard let self else { return UIView() }
                    return self.makeRow(job)
                }
                contentStack.addArrangedSubview(section)
            }
        }
    }

    private var summaryText: String {
        guard model.downloadDiskBytes > 0 else {
            return model.downloadJobs.isEmpty ? "下载后可离线观看" : "\(model.downloadJobs.count) 个任务"
        }
        if model.downloadJobs.isEmpty {
            return "可用空间 \(DownloadJob.byteText(model.downloadFreeBytes))"
        }
        return "已用 \(DownloadJob.byteText(model.downloadUsedBytes)) · 可用 \(DownloadJob.byteText(model.downloadFreeBytes))"
    }

    private func makeLoadingView() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()
        container.addSubview(spinner)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 110),
            spinner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: container.topAnchor, constant: 50),
        ])
        return container
    }

    private func makeRow(_ job: DownloadJob) -> UIView {
        let saved = model.isSavedToPhotos(job)
        let saving = model.photoSavingIDs.contains(job.id)
        let busy = model.downloadActionIDs.contains(job.id)
        return DownloadJobRowView(
            job: job,
            isSaved: saved,
            isSaving: saving,
            isBusy: busy,
            onPlay: { [weak self] in self?.play(job) },
            onRemove: { [weak self] in self?.confirmRemove(job) },
            onSave: { [weak self] in
                guard let self else { return }
                Task { await self.model.saveDownloadToPhotos(job, manual: true) }
            },
            onPause: { [weak self] in
                guard let self else { return }
                Task { await self.model.pauseDownload(job) }
            },
            onResume: { [weak self] in
                guard let self else { return }
                Task { await self.model.resumeDownload(job) }
            }
        )
    }

    // MARK: - 交互

    private func refreshDownloads() {
        Task { [weak self] in
            guard let self else { return }
            await self.model.loadDownloads(force: true)
        }
    }

    private func play(_ job: DownloadJob) {
        guard job.isCompleted else { return }
        MobileUIShell.shared.presentPlayer(job.videoItem)
    }

    private func confirmRemove(_ job: DownloadJob) {
        jobToRemove = job
        let sheet = UIAlertController(
            title: "删除这个下载？",
            message: "已下载的文件会从本机删除。",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.jobToRemove = nil
            Task { await self.model.removeDownload(job) }
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
            self?.jobToRemove = nil
        })
        present(sheet, animated: true)
    }
}
