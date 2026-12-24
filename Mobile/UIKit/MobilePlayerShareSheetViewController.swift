import UIKit

/// 播放页「分享 / 更多」弹层（`MobilePlayerShareSheet` 的 UIKit 版）。
///
/// 一个半屏 sheet、两个入口：控制层顶栏的「更多」(⋯) 与信息区操作栏的「分享」。
/// 系统分享、复制链接、缓存、稍后再看、投屏，以及播放设置（倍速 / 自动连播 /
/// 字幕 / 清晰度 / 弹幕设置）；清晰度与弹幕设置是二级页。
@MainActor
final class MobilePlayerShareSheetViewController: UIViewController, UITextFieldDelegate {

    private enum Page {
        case quality
        case danmaku
    }

    private let video: VideoItem
    private let detail: VideoInfoData?
    private let playback: MobilePlaybackController
    private let model: AppModel
    private let onCast: (() -> Void)?

    /// 倍速档位（规格 §3.1 C：1.0 / 1.25 / 1.5 / 2.0 / 3.0）。
    private let rates: [Double] = [1.0, 1.25, 1.5, 2.0, 3.0]
    private var page: Page?

    // 根布局
    private let dragBarContainer = UIView()
    private let contentContainer = UIView()
    private let rootScroll = UIScrollView()
    private let qualityPage = UIView()
    private let danmakuPage = UIView()
    private let qualityScroll = UIScrollView()
    private let danmakuScroll = UIScrollView()
    private let qualityContentStack = UIStackView()
    private let danmakuContentStack = UIStackView()

    // 主页控件引用
    private var rateControls: [(rate: Double, control: ActionControl, label: UILabel)] = []
    private var autoPlaySwitch: UISwitch!
    private var subtitleSwitch: UISwitch!
    private var subtitleSwitchHost: UIView!
    private var qualitySummaryLabel: UILabel!
    private var downloadIconView: UIImageView!
    private var downloadSpinner: UIActivityIndicatorView!
    private var watchLaterIconView: UIImageView!

    // 弹幕设置控件引用
    private var danmakuSwitch: UISwitch!
    private var opacitySlider: UISlider!
    private var opacityValueLabel: UILabel!
    private var speedSlider: UISlider!
    private var speedValueLabel: UILabel!
    private var fontScaleSlider: UISlider!
    private var fontScaleValueLabel: UILabel!
    private var blockWordsField: InsetTextField!

    // Toast
    private let toastContainer = UIView()
    private let toastLabel = UILabel()
    private var toastTask: Task<Void, Never>?
    private var toastGeneration = 0

    private var qualitySignature = ""

    init(
        video: VideoItem,
        detail: VideoInfoData?,
        playback: MobilePlaybackController,
        model: AppModel,
        onCast: (() -> Void)?
    ) {
        self.video = video
        self.detail = detail
        self.playback = playback
        self.model = model
        self.onCast = onCast
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        toastTask?.cancel()
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        configureBackground()
        buildLayout()
        buildRootPage()
        buildQualityPage()
        buildDanmakuPage()
        installPages()
        installToast()
        applyState()
        armObserve()
    }

    private func configureBackground() {
        view.backgroundColor = BiliUI.canvas
        view.clipsToBounds = true
        view.layer.cornerRadius = 8
        view.layer.cornerCurve = .continuous
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
    }

    private func buildLayout() {
        // 自绘拖拽条：Capsule 36×4，ink3 60%，上 8 / 下 4。
        dragBarContainer.translatesAutoresizingMaskIntoConstraints = false
        dragBarContainer.isUserInteractionEnabled = false
        view.addSubview(dragBarContainer)

        let capsule = UIView()
        capsule.translatesAutoresizingMaskIntoConstraints = false
        capsule.backgroundColor = BiliUI.ink3.withAlphaComponent(0.6)
        capsule.layer.cornerRadius = 2
        capsule.layer.cornerCurve = .continuous
        dragBarContainer.addSubview(capsule)

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(contentContainer)

        NSLayoutConstraint.activate([
            dragBarContainer.topAnchor.constraint(equalTo: view.topAnchor),
            dragBarContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dragBarContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            dragBarContainer.heightAnchor.constraint(equalToConstant: 16),

            capsule.topAnchor.constraint(equalTo: dragBarContainer.topAnchor, constant: 8),
            capsule.centerXAnchor.constraint(equalTo: dragBarContainer.centerXAnchor),
            capsule.widthAnchor.constraint(equalToConstant: 36),
            capsule.heightAnchor.constraint(equalToConstant: 4),

            contentContainer.topAnchor.constraint(equalTo: dragBarContainer.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])

        rootScroll.translatesAutoresizingMaskIntoConstraints = false
        rootScroll.showsVerticalScrollIndicator = false
        rootScroll.alwaysBounceVertical = true
        rootScroll.contentInsetAdjustmentBehavior = .never

        qualityPage.translatesAutoresizingMaskIntoConstraints = false
        danmakuPage.translatesAutoresizingMaskIntoConstraints = false
    }

    private func installPages() {
        contentContainer.addSubview(rootScroll)
        contentContainer.addSubview(qualityPage)
        contentContainer.addSubview(danmakuPage)
        for sub in [rootScroll, qualityPage, danmakuPage] {
            sub.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                sub.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                sub.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                sub.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
                sub.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
            ])
        }
        setPage(nil)
    }

    private func installToast() {
        toastContainer.translatesAutoresizingMaskIntoConstraints = false
        toastContainer.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        toastContainer.layer.cornerRadius = 16
        toastContainer.layer.cornerCurve = .continuous
        toastContainer.isUserInteractionEnabled = false
        toastContainer.alpha = 0
        toastContainer.isHidden = true
        view.addSubview(toastContainer)

        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastLabel.font = .systemFont(ofSize: 13)
        toastLabel.textColor = .white
        toastLabel.numberOfLines = 1
        toastContainer.addSubview(toastLabel)

        NSLayoutConstraint.activate([
            toastContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            toastContainer.heightAnchor.constraint(equalToConstant: 32),

            toastLabel.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 14),
            toastLabel.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -14),
            toastLabel.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
        ])
    }

    private func setPage(_ newPage: Page?) {
        page = newPage
        rootScroll.isHidden = newPage != nil
        qualityPage.isHidden = newPage != .quality
        danmakuPage.isHidden = newPage != .danmaku
        if newPage == .quality {
            applyState()
        }
    }

    // MARK: - 主页

    private func buildRootPage() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        rootScroll.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: rootScroll.contentLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: rootScroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: rootScroll.contentLayoutGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: rootScroll.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: rootScroll.frameLayoutGuide.widthAnchor),
        ])

        stack.addArrangedSubview(makeChannelRow())
        stack.addArrangedSubview(makeTileRow())
        stack.addArrangedSubview(makeSettingsGroup())
    }

    // MARK: 第一排：分享渠道

    private func makeChannelRow() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let systemControl = makeChannelControl(
            icon: "square.and.arrow.up",
            label: PlayerCopy.shareSystem,
            fill: BiliUI.blue,
            glyphColor: .white,
            stroke: false,
            onTap: { [weak self] in self?.presentSystemShare() }
        )
        let copyControl = makeChannelControl(
            icon: "link",
            label: PlayerCopy.shareCopyLink,
            fill: BiliUI.canvas,
            glyphColor: BiliUI.ink3,
            stroke: true,
            onTap: { [weak self] in
                guard let self else { return }
                UIPasteboard.general.string = self.video.pageURL.absoluteString
                self.showToast(PlayerCopy.shareCopied)
            }
        )

        let row = UIStackView(arrangedSubviews: [systemControl, copyControl])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 60
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            row.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
        ])
        return container
    }

    private func makeChannelControl(
        icon: String,
        label: String,
        fill: UIColor,
        glyphColor: UIColor,
        stroke: Bool,
        onTap: @escaping () -> Void
    ) -> ActionControl {
        let control = ActionControl(pressScale: 0.94, haptic: false, onTap: onTap)
        control.isAccessibilityElement = true
        control.accessibilityLabel = label
        control.accessibilityTraits = .button

        let circle = BorderShapeView()
        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.backgroundColor = fill
        circle.layer.cornerRadius = 20
        circle.layer.cornerCurve = .continuous
        if stroke {
            circle.layer.borderWidth = 1
            circle.borderColor = BiliUI.ink3.withAlphaComponent(0.5)
        }
        NSLayoutConstraint.activate([
            circle.widthAnchor.constraint(equalToConstant: 40),
            circle.heightAnchor.constraint(equalToConstant: 40),
        ])

        let glyph = UIImageView(image: symbolImage(icon, size: 18, weight: .medium))
        glyph.tintColor = glyphColor
        glyph.contentMode = .center
        glyph.translatesAutoresizingMaskIntoConstraints = false
        circle.addSubview(glyph)
        NSLayoutConstraint.activate([
            glyph.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
        ])

        let labelView = UILabel(text: label, font: .systemFont(ofSize: 11), color: BiliUI.ink2)
        labelView.lineBreakMode = .byTruncatingTail
        labelView.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [circle, labelView])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: control.topAnchor),
            stack.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: control.trailingAnchor),
        ])
        return control
    }

    private func presentSystemShare() {
        let activity = UIActivityViewController(activityItems: [video.pageURL], applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(activity, animated: true)
    }

    // MARK: 第二排：功能磁贴

    private func makeTileRow() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let download = makeTileControl(icon: "arrow.down.circle", label: PlayerCopy.tileDownload) { [weak self] in
            self?.handleDownloadTap()
        }
        downloadIconView = download.iconView
        downloadSpinner = download.spinner

        let watchLater = makeTileControl(icon: "clock", label: PlayerCopy.tileWatchLater) { [weak self] in
            guard let self else { return }
            Task { @MainActor [weak self] in
                await self?.model.addToWatchLater()
            }
        }
        watchLaterIconView = watchLater.iconView

        let castTile = makeTileControl(icon: "airplayvideo", label: PlayerCopy.tileCast) { [weak self] in
            guard let self else { return }
            let onCast = self.onCast
            self.dismiss(animated: true) { onCast?() }
        }

        let row = UIStackView(arrangedSubviews: [download.control, watchLater.control, castTile.control])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 60
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            row.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
        ])
        return container
    }

    private func makeTileControl(
        icon: String,
        label: String,
        onTap: @escaping () -> Void
    ) -> (control: ActionControl, iconView: UIImageView, spinner: UIActivityIndicatorView) {
        let control = ActionControl(pressScale: 0.94, haptic: true, onTap: onTap)
        control.isAccessibilityElement = true
        control.accessibilityLabel = label
        control.accessibilityTraits = .button

        let box = BorderShapeView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = BiliUI.canvas
        box.layer.cornerRadius = 12
        box.layer.cornerCurve = .continuous
        box.layer.borderWidth = 0.5
        box.borderColor = BiliUI.line
        NSLayoutConstraint.activate([
            box.widthAnchor.constraint(equalToConstant: 44),
            box.heightAnchor.constraint(equalToConstant: 44),
        ])

        let iconView = UIImageView(image: symbolImage(icon, size: 22, weight: .regular))
        iconView.tintColor = BiliUI.ink
        iconView.contentMode = .center
        iconView.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(iconView)

        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = BiliUI.ink3
        spinner.hidesWhenStopped = true
        spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.isHidden = true
        box.addSubview(spinner)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            spinner.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])

        let labelView = UILabel(text: label, font: .systemFont(ofSize: 11), color: BiliUI.ink2)
        labelView.lineBreakMode = .byTruncatingTail
        labelView.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [box, labelView])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 11
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: control.topAnchor),
            stack.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: control.trailingAnchor),
        ])
        return (control, iconView, spinner)
    }

    private func handleDownloadTap() {
        if let job = model.downloadJob(for: video) {
            if job.isCompleted {
                model.showToast(PlayerCopy.tileCached)
            } else if job.isDownloading {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    await self.model.pauseDownload(job)
                }
            } else {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    await self.model.resumeDownload(job)
                }
            }
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.startDownload(for: self.video, detail: self.detail)
        }
    }

    // MARK: 第三块：播放设置

    private func makeSettingsGroup() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.backgroundColor = BiliUI.canvas

        let stack = UIStackView(arrangedSubviews: [
            makeRateRow(),
            makeDivider(leading: 50),
            makeAutoPlayRow(),
            makeDivider(leading: 50),
            makeSubtitleRow(),
            makeDivider(leading: 50),
            makeQualityRow(),
            makeDivider(leading: 50),
            makeDanmakuRow(),
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
        ])
        return container
    }

    private func makeSettingIcon(_ name: String) -> UIImageView {
        let view = UIImageView(image: symbolImage(name, size: 22, weight: .regular))
        view.tintColor = BiliUI.ink
        view.contentMode = .center
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: 22),
            view.heightAnchor.constraint(equalToConstant: 22),
        ])
        return view
    }

    private func makeSettingStack(icon: String, title: String, accessory: UIView) -> UIStackView {
        let iconView = makeSettingIcon(icon)
        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 15), color: BiliUI.ink)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 8).isActive = true

        accessory.translatesAutoresizingMaskIntoConstraints = false
        accessory.setContentHuggingPriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, spacer, accessory])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func makeSettingRow(icon: String, title: String, accessory: UIView) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true
        let stack = makeSettingStack(icon: icon, title: title, accessory: accessory)
        stack.isUserInteractionEnabled = false
        row.addFilling(stack)
        return row
    }

    private func makeTappableSettingRow(
        icon: String,
        title: String,
        accessory: UIView,
        accessibilityLabel: String,
        onTap: @escaping () -> Void
    ) -> UIView {
        let control = ActionControl(pressScale: nil, haptic: false, onTap: onTap)
        control.heightAnchor.constraint(equalToConstant: 48).isActive = true
        control.isAccessibilityElement = true
        control.accessibilityLabel = accessibilityLabel
        control.accessibilityTraits = .button

        let stack = makeSettingStack(icon: icon, title: title, accessory: accessory)
        stack.isUserInteractionEnabled = false
        control.addFilling(stack)
        return control
    }

    /// 倍速行：五个档位排在一行（不折行），项间距 46，当前项 `pink`。
    private func makeRateRow() -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let iconView = makeSettingIcon("speedometer")
        let titleLabel = UILabel(text: PlayerCopy.settingRate, font: .systemFont(ofSize: 15), color: BiliUI.ink)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = false
        scroll.contentInsetAdjustmentBehavior = .never

        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)

        let rateStack = UIStackView()
        rateStack.axis = .horizontal
        rateStack.alignment = .center
        rateStack.spacing = 46
        rateStack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(rateStack)

        for rate in rates {
            let control = ActionControl(pressScale: nil, haptic: false, onTap: { [weak self] in
                self?.playback.setRate(rate)
            })
            let label = UILabel(text: Self.rateText(rate), font: .systemFont(ofSize: 15), color: BiliUI.ink3)
            label.lineBreakMode = .byClipping
            label.translatesAutoresizingMaskIntoConstraints = false
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            control.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: control.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: control.trailingAnchor),
                label.topAnchor.constraint(equalTo: control.topAnchor),
                label.bottomAnchor.constraint(equalTo: control.bottomAnchor),
                control.heightAnchor.constraint(equalToConstant: 44),
            ])
            control.isAccessibilityElement = true
            control.accessibilityLabel = "\(Self.rateText(rate)) 倍速"
            control.accessibilityTraits = .button
            rateControls.append((rate: rate, control: control, label: label))
            rateStack.addArrangedSubview(control)
        }

        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.heightAnchor.constraint(equalToConstant: 44),
            content.widthAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.widthAnchor),

            rateStack.topAnchor.constraint(equalTo: content.topAnchor),
            rateStack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            rateStack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            rateStack.leadingAnchor.constraint(greaterThanOrEqualTo: content.leadingAnchor),
        ])
        let widthMatch = content.widthAnchor.constraint(equalTo: rateStack.widthAnchor)
        widthMatch.priority = .defaultHigh
        widthMatch.isActive = true

        row.addSubview(iconView)
        row.addSubview(titleLabel)
        row.addSubview(scroll)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: row.centerYAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: row.centerYAnchor),

            scroll.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 32),
            scroll.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            scroll.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 44),
        ])
        return row
    }

    private func makeAutoPlayRow() -> UIView {
        let sw = UISwitch()
        sw.onTintColor = BiliUI.pink
        sw.transform = CGAffineTransform(scaleX: 0.75, y: 0.75)
        sw.isOn = playback.autoplayNext
        sw.accessibilityLabel = PlayerCopy.settingAutoPlay
        sw.addAction(UIAction { [weak self] action in
            guard let self, let sw = action.sender as? UISwitch else { return }
            self.playback.autoplayNext = sw.isOn
            sw.accessibilityValue = sw.isOn ? "开" : "关"
        }, for: .valueChanged)
        autoPlaySwitch = sw

        let host = makeSwitchHost(sw)
        return makeSettingRow(icon: "arrow.triangle.2.circlepath", title: PlayerCopy.settingAutoPlay, accessory: host)
    }

    private func makeSubtitleRow() -> UIView {
        let sw = UISwitch()
        sw.onTintColor = BiliUI.pink
        sw.transform = CGAffineTransform(scaleX: 0.75, y: 0.75)
        sw.isOn = playback.selectedSubtitle != nil
        sw.accessibilityLabel = PlayerCopy.settingSubtitle
        sw.addAction(UIAction { [weak self] action in
            guard let self, let sw = action.sender as? UISwitch else { return }
            let on = sw.isOn
            sw.accessibilityValue = on ? "开" : "关"
            Task { @MainActor [weak self] in
                guard let self else { return }
                if on {
                    if let first = self.playback.subtitles.first {
                        await self.playback.loadSubtitle(first)
                    }
                } else {
                    await self.playback.loadSubtitle(nil)
                }
                self.applyState()
            }
        }, for: .valueChanged)
        subtitleSwitch = sw

        let host = makeSwitchHost(sw)
        subtitleSwitchHost = host
        return makeSettingRow(icon: "captions.bubble", title: PlayerCopy.settingSubtitle, accessory: host)
    }

    private func makeSwitchHost(_ sw: UISwitch) -> UIView {
        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        sw.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(sw)
        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalToConstant: 51),
            host.heightAnchor.constraint(equalToConstant: 31),
            sw.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            sw.centerYAnchor.constraint(equalTo: host.centerYAnchor),
        ])
        return host
    }

    private func makeQualityRow() -> UIView {
        let summary = UILabel(text: qualitySummary, font: .systemFont(ofSize: 13), color: BiliUI.ink3)
        summary.lineBreakMode = .byTruncatingTail
        summary.setContentHuggingPriority(.required, for: .horizontal)
        summary.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        qualitySummaryLabel = summary

        let chevron = UIImageView(image: symbolImage("chevron.right", size: 14, weight: .regular))
        chevron.tintColor = BiliUI.ink3
        chevron.contentMode = .center
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let accessory = UIStackView(arrangedSubviews: [summary, chevron])
        accessory.axis = .horizontal
        accessory.alignment = .center
        accessory.spacing = 4
        accessory.translatesAutoresizingMaskIntoConstraints = false

        return makeTappableSettingRow(
            icon: "rectangle.inset.filled",
            title: PlayerCopy.settingQuality,
            accessory: accessory,
            accessibilityLabel: PlayerCopy.settingQuality,
            onTap: { [weak self] in self?.setPage(.quality) }
        )
    }

    private func makeDanmakuRow() -> UIView {
        let chevron = UIImageView(image: symbolImage("chevron.right", size: 14, weight: .regular))
        chevron.tintColor = BiliUI.ink3
        chevron.contentMode = .center
        return makeTappableSettingRow(
            icon: "text.bubble",
            title: PlayerCopy.settingDanmaku,
            accessory: chevron,
            accessibilityLabel: PlayerCopy.settingDanmaku,
            onTap: { [weak self] in self?.setPage(.danmaku) }
        )
    }

    private var qualitySummary: String {
        if let label = playback.localQualityLabel { return label }
        if let selected = playback.selectedQuality { return selected.displayLabel }
        if let first = playback.qualities.first { return first.displayLabel }
        return "自动"
    }

    private func makeDivider(leading: CGFloat) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let line = UIView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.backgroundColor = BiliUI.line
        container.addSubview(line)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 0.5),
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: leading),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            line.topAnchor.constraint(equalTo: container.topAnchor),
            line.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    // MARK: - 二级页：清晰度

    private func buildQualityPage() {
        let header = makeSubpageHeader(PlayerCopy.settingQuality) { [weak self] in self?.setPage(nil) }
        qualityPage.addSubview(header)

        qualityScroll.translatesAutoresizingMaskIntoConstraints = false
        qualityScroll.showsVerticalScrollIndicator = false
        qualityScroll.alwaysBounceVertical = true
        qualityScroll.contentInsetAdjustmentBehavior = .never
        qualityPage.addSubview(qualityScroll)

        qualityContentStack.axis = .vertical
        qualityContentStack.alignment = .fill
        qualityContentStack.spacing = 0
        qualityContentStack.translatesAutoresizingMaskIntoConstraints = false
        qualityScroll.addSubview(qualityContentStack)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: qualityPage.topAnchor),
            header.leadingAnchor.constraint(equalTo: qualityPage.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: qualityPage.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 44),

            qualityScroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            qualityScroll.leadingAnchor.constraint(equalTo: qualityPage.leadingAnchor),
            qualityScroll.trailingAnchor.constraint(equalTo: qualityPage.trailingAnchor),
            qualityScroll.bottomAnchor.constraint(equalTo: qualityPage.bottomAnchor),

            qualityContentStack.topAnchor.constraint(equalTo: qualityScroll.contentLayoutGuide.topAnchor),
            qualityContentStack.leadingAnchor.constraint(equalTo: qualityScroll.contentLayoutGuide.leadingAnchor, constant: 16),
            qualityContentStack.trailingAnchor.constraint(equalTo: qualityScroll.contentLayoutGuide.trailingAnchor, constant: -16),
            qualityContentStack.bottomAnchor.constraint(equalTo: qualityScroll.contentLayoutGuide.bottomAnchor),
            qualityContentStack.widthAnchor.constraint(equalTo: qualityScroll.frameLayoutGuide.widthAnchor, constant: -32),
        ])
    }

    private func rebuildQualityRows(_ qualities: [PlaybackQuality]) {
        qualityContentStack.arrangedSubviews.forEach {
            qualityContentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        if qualities.isEmpty {
            let empty = UILabel(text: "暂无可用清晰度", font: .systemFont(ofSize: 13), color: BiliUI.ink3, alignment: .center)
            empty.heightAnchor.constraint(equalToConstant: 96).isActive = true
            qualityContentStack.addArrangedSubview(empty)
            return
        }

        for quality in qualities {
            let control = ActionControl(pressScale: nil, haptic: false, onTap: { [weak self] in
                guard let self else { return }
                Task { @MainActor [weak self] in
                    await self?.playback.switchQuality(quality)
                }
            })
            control.heightAnchor.constraint(equalToConstant: 48).isActive = true
            control.isAccessibilityElement = true
            control.accessibilityLabel = quality.displayLabel
            control.accessibilityTraits = .button

            let label = UILabel(text: quality.displayLabel, font: .systemFont(ofSize: 15), color: BiliUI.ink)
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false

            let check = UIImageView(image: symbolImage("checkmark", size: 14, weight: .regular))
            check.tintColor = BiliUI.pink
            check.contentMode = .center
            check.isHidden = playback.selectedQuality?.id != quality.id
            check.translatesAutoresizingMaskIntoConstraints = false

            control.addSubview(label)
            control.addSubview(check)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: control.leadingAnchor),
                label.centerYAnchor.constraint(equalTo: control.centerYAnchor),
                label.trailingAnchor.constraint(lessThanOrEqualTo: check.leadingAnchor, constant: -8),
                check.trailingAnchor.constraint(equalTo: control.trailingAnchor),
                check.centerYAnchor.constraint(equalTo: control.centerYAnchor),
            ])
            qualityContentStack.addArrangedSubview(control)
            qualityContentStack.addArrangedSubview(makeDivider(leading: 16))
        }
    }

    // MARK: - 二级页：弹幕设置

    private func buildDanmakuPage() {
        let header = makeSubpageHeader(PlayerCopy.settingDanmaku) { [weak self] in self?.setPage(nil) }
        danmakuPage.addSubview(header)

        danmakuScroll.translatesAutoresizingMaskIntoConstraints = false
        danmakuScroll.showsVerticalScrollIndicator = false
        danmakuScroll.alwaysBounceVertical = true
        danmakuScroll.keyboardDismissMode = .interactive
        danmakuScroll.contentInsetAdjustmentBehavior = .never
        danmakuPage.addSubview(danmakuScroll)

        danmakuContentStack.axis = .vertical
        danmakuContentStack.alignment = .fill
        danmakuContentStack.spacing = 0
        danmakuContentStack.translatesAutoresizingMaskIntoConstraints = false
        danmakuScroll.addSubview(danmakuContentStack)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: danmakuPage.topAnchor),
            header.leadingAnchor.constraint(equalTo: danmakuPage.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: danmakuPage.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 44),

            danmakuScroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            danmakuScroll.leadingAnchor.constraint(equalTo: danmakuPage.leadingAnchor),
            danmakuScroll.trailingAnchor.constraint(equalTo: danmakuPage.trailingAnchor),
            danmakuScroll.bottomAnchor.constraint(equalTo: danmakuPage.bottomAnchor),

            danmakuContentStack.topAnchor.constraint(equalTo: danmakuScroll.contentLayoutGuide.topAnchor),
            danmakuContentStack.leadingAnchor.constraint(equalTo: danmakuScroll.contentLayoutGuide.leadingAnchor, constant: 16),
            danmakuContentStack.trailingAnchor.constraint(equalTo: danmakuScroll.contentLayoutGuide.trailingAnchor, constant: -16),
            danmakuContentStack.bottomAnchor.constraint(equalTo: danmakuScroll.contentLayoutGuide.bottomAnchor, constant: -12),
            danmakuContentStack.widthAnchor.constraint(equalTo: danmakuScroll.frameLayoutGuide.widthAnchor, constant: -32),
        ])

        let showRow = makeShowDanmakuRow()
        danmakuContentStack.addArrangedSubview(showRow)

        let opacity = makeSliderRow(
            title: "不透明度",
            range: 0.2...1.0,
            initial: playback.danmakuOpacity,
            format: { "\(Int(($0 * 100).rounded()))%" },
            onChange: { [weak self] value in self?.playback.danmakuOpacity = value }
        )
        opacitySlider = opacity.slider
        opacityValueLabel = opacity.valueLabel
        danmakuContentStack.addArrangedSubview(opacity.row)

        let speed = makeSliderRow(
            title: "滚动速度",
            range: 0.5...2.0,
            initial: playback.danmakuSpeed,
            format: { String(format: "%.1fx", $0) },
            onChange: { [weak self] value in self?.playback.danmakuSpeed = value }
        )
        speedSlider = speed.slider
        speedValueLabel = speed.valueLabel
        danmakuContentStack.addArrangedSubview(speed.row)

        let fontScale = makeSliderRow(
            title: "字号",
            range: 0.6...1.6,
            initial: playback.danmakuFontScale,
            format: { "\(Int(($0 * 100).rounded()))%" },
            onChange: { [weak self] value in self?.playback.danmakuFontScale = value }
        )
        fontScaleSlider = fontScale.slider
        fontScaleValueLabel = fontScale.valueLabel
        danmakuContentStack.addArrangedSubview(fontScale.row)
        danmakuContentStack.setCustomSpacing(8, after: fontScale.row)

        let field = InsetTextField()
        field.translatesAutoresizingMaskIntoConstraints = false
        field.font = .systemFont(ofSize: 15)
        field.textColor = BiliUI.ink
        field.backgroundColor = BiliUI.canvasAlt
        field.layer.cornerRadius = 8
        field.layer.cornerCurve = .continuous
        field.attributedPlaceholder = NSAttributedString(
            string: "屏蔽词，用逗号分隔",
            attributes: [
                .foregroundColor: UIColor.placeholderText,
                .font: UIFont.systemFont(ofSize: 15),
            ]
        )
        field.text = playback.danmakuBlockWords
        field.returnKeyType = .done
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.delegate = self
        field.addAction(UIAction { [weak self] action in
            guard let self, let field = action.sender as? UITextField else { return }
            self.playback.danmakuBlockWords = field.text ?? ""
        }, for: .editingChanged)
        field.heightAnchor.constraint(equalToConstant: 40).isActive = true
        blockWordsField = field
        danmakuContentStack.addArrangedSubview(field)
    }

    private func makeShowDanmakuRow() -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let title = UILabel(text: "显示弹幕", font: .systemFont(ofSize: 15), color: BiliUI.ink)
        title.translatesAutoresizingMaskIntoConstraints = false

        let sw = UISwitch()
        sw.onTintColor = BiliUI.pink
        sw.transform = CGAffineTransform(scaleX: 0.75, y: 0.75)
        sw.isOn = playback.danmakuEnabled
        sw.accessibilityLabel = "显示弹幕"
        sw.addAction(UIAction { [weak self] action in
            guard let self, let sw = action.sender as? UISwitch else { return }
            self.playback.danmakuEnabled = sw.isOn
            sw.accessibilityValue = sw.isOn ? "开" : "关"
        }, for: .valueChanged)
        danmakuSwitch = sw

        let host = makeSwitchHost(sw)
        row.addSubview(title)
        row.addSubview(host)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            title.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            title.trailingAnchor.constraint(lessThanOrEqualTo: host.leadingAnchor, constant: -8),
            host.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            host.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    private func makeSliderRow(
        title: String,
        range: ClosedRange<Double>,
        initial: Double,
        format: @escaping (Double) -> String,
        onChange: @escaping (Double) -> Void
    ) -> (row: UIView, slider: UISlider, valueLabel: UILabel) {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 15), color: BiliUI.ink)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        let valueLabel = UILabel(
            text: format(initial),
            font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular),
            color: BiliUI.ink3
        )
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)

        let header = UIStackView(arrangedSubviews: [titleLabel, spacer, valueLabel])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 0

        let slider = UISlider()
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        slider.value = Float(initial)
        slider.minimumTrackTintColor = BiliUI.pink
        slider.addAction(UIAction { [weak slider, weak valueLabel] _ in
            guard let slider, let valueLabel else { return }
            let value = Double(slider.value)
            valueLabel.text = format(value)
            onChange(value)
        }, for: .valueChanged)

        let stack = UIStackView(arrangedSubviews: [header, slider])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: row.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: row.trailingAnchor),
        ])
        return (row, slider, valueLabel)
    }

    private func makeSubpageHeader(_ title: String, onBack: @escaping () -> Void) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let back = ActionControl(pressScale: nil, haptic: false, onTap: onBack)
        back.isAccessibilityElement = true
        back.accessibilityLabel = "返回"
        back.accessibilityTraits = .button

        let chevron = UIImageView(image: symbolImage("chevron.left", size: 16, weight: .medium))
        chevron.tintColor = BiliUI.ink
        chevron.contentMode = .center
        chevron.translatesAutoresizingMaskIntoConstraints = false
        back.addSubview(chevron)
        NSLayoutConstraint.activate([
            chevron.centerXAnchor.constraint(equalTo: back.centerXAnchor),
            chevron.centerYAnchor.constraint(equalTo: back.centerYAnchor),
        ])

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 16, weight: .semibold), color: BiliUI.ink)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(back)
        container.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            back.topAnchor.constraint(equalTo: container.topAnchor),
            back.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            back.widthAnchor.constraint(equalToConstant: 44),

            titleLabel.leadingAnchor.constraint(equalTo: back.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -8),
        ])
        return container
    }

    // MARK: - 状态同步

    private func armObserve() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.playback.playbackRate
            _ = self.playback.autoplayNext
            _ = self.playback.selectedSubtitle
            _ = self.playback.subtitles
            _ = self.playback.localJob
            _ = self.playback.selectedQuality
            _ = self.playback.qualities
            _ = self.playback.danmakuEnabled
            _ = self.playback.danmakuOpacity
            _ = self.playback.danmakuSpeed
            _ = self.playback.danmakuFontScale
            _ = self.playback.danmakuBlockWords
            _ = self.model.watchLaterVideos
            _ = self.model.downloadJobs
        }, onChange: { [weak self] in
            self?.armObserve()
            self?.applyState()
        })
    }

    private func applyState() {
        // 倍速
        let currentRate = playback.playbackRate
        for item in rateControls {
            let selected = abs(currentRate - item.rate) < 0.001
            item.label.textColor = selected ? BiliUI.pink : BiliUI.ink3
            item.control.accessibilityTraits = selected ? [.button, .selected] : .button
        }

        // 自动连播
        if autoPlaySwitch.isOn != playback.autoplayNext {
            autoPlaySwitch.setOn(playback.autoplayNext, animated: false)
        }
        autoPlaySwitch.accessibilityValue = playback.autoplayNext ? "开" : "关"

        // 字幕
        let subtitleOn = playback.selectedSubtitle != nil
        if subtitleSwitch.isOn != subtitleOn {
            subtitleSwitch.setOn(subtitleOn, animated: false)
        }
        let noSubtitles = playback.subtitles.isEmpty
        subtitleSwitch.isEnabled = !noSubtitles
        subtitleSwitchHost.alpha = noSubtitles ? 0.35 : 1
        subtitleSwitch.accessibilityValue = subtitleOn ? "开" : "关"

        // 清晰度摘要
        qualitySummaryLabel.text = qualitySummary

        // 缓存磁贴
        let downloading = model.downloadJob(for: video)?.isDownloading ?? false
        if downloading {
            downloadIconView.isHidden = true
            downloadSpinner.isHidden = false
            downloadSpinner.startAnimating()
        } else {
            downloadSpinner.stopAnimating()
            downloadSpinner.isHidden = true
            downloadIconView.isHidden = false
        }

        // 稍后再看磁贴
        watchLaterIconView.tintColor = model.watchLaterVideos.contains(video.bvid) ? BiliUI.pink : BiliUI.ink

        // 清晰度列表
        let qualities = playback.qualities
        let signature = qualities.map { $0.id }.joined(separator: "|") + "#" + (playback.selectedQuality?.id ?? "")
        if signature != qualitySignature {
            qualitySignature = signature
            rebuildQualityRows(qualities)
        }

        // 弹幕设置
        if danmakuSwitch.isOn != playback.danmakuEnabled {
            danmakuSwitch.setOn(playback.danmakuEnabled, animated: false)
        }
        danmakuSwitch.accessibilityValue = playback.danmakuEnabled ? "开" : "关"

        applySlider(
            opacitySlider,
            value: playback.danmakuOpacity,
            label: opacityValueLabel,
            text: "\(Int((playback.danmakuOpacity * 100).rounded()))%"
        )
        applySlider(
            speedSlider,
            value: playback.danmakuSpeed,
            label: speedValueLabel,
            text: String(format: "%.1fx", playback.danmakuSpeed)
        )
        applySlider(
            fontScaleSlider,
            value: playback.danmakuFontScale,
            label: fontScaleValueLabel,
            text: "\(Int((playback.danmakuFontScale * 100).rounded()))%"
        )

        if blockWordsField.markedTextRange == nil, blockWordsField.text != playback.danmakuBlockWords {
            blockWordsField.text = playback.danmakuBlockWords
        }
    }

    private func applySlider(_ slider: UISlider, value: Double, label: UILabel, text: String) {
        let floatValue = Float(value)
        if abs(slider.value - floatValue) > 0.0001 {
            slider.value = floatValue
        }
        label.text = text
    }

    // MARK: - UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    // MARK: - Toast

    private func showToast(_ text: String) {
        toastTask?.cancel()
        toastGeneration += 1
        let generation = toastGeneration
        toastLabel.text = text
        let wasHidden = toastContainer.isHidden
        toastContainer.isHidden = false
        if wasHidden { toastContainer.alpha = 0 }
        view.bringSubviewToFront(toastContainer)

        let reduce = UIAccessibility.isReduceMotionEnabled
        if reduce {
            toastContainer.alpha = 1
        } else {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.toastContainer.alpha = 1
            }
        }

        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled, let self, self.toastGeneration == generation else { return }
            if UIAccessibility.isReduceMotionEnabled {
                self.toastContainer.alpha = 0
                self.toastContainer.isHidden = true
            } else {
                UIView.animate(
                    withDuration: 0.25,
                    delay: 0,
                    options: [.curveEaseIn, .beginFromCurrentState],
                    animations: {
                        self.toastContainer.alpha = 0
                    },
                    completion: { _ in
                        if self.toastGeneration == generation {
                            self.toastContainer.isHidden = true
                        }
                    }
                )
            }
        }
    }

    // MARK: - 倍速文案

    private static func rateText(_ rate: Double) -> String {
        rate == rate.rounded() ? String(format: "%.0f", rate) : String(format: "%g", rate)
    }
}

// MARK: - 局部小工具

private func symbolImage(_ name: String, size: CGFloat, weight: UIImage.SymbolWeight) -> UIImage? {
    UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
}

/// 描边颜色走动态 token：切深色时按当前 trait 重新解析 CGColor。
private final class BorderShapeView: UIView {
    var borderColor: UIColor? {
        didSet { updateBorderColor() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateBorderColor()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateBorderColor()
    }

    private func updateBorderColor() {
        layer.borderColor = borderColor?.resolvedColor(with: traitCollection).cgColor
    }
}

/// 屏蔽词输入框：左右内边距 12（对应 SwiftUI 的 `.padding(.horizontal, 12)`）。
private final class InsetTextField: UITextField {
    private let insets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(by: insets)
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(by: insets)
    }

    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(by: insets)
    }
}
