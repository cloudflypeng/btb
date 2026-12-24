import UIKit

/// 投屏设备选择弹层（`MobileCastSheet` 的 UIKit 版）。
///
/// 展示 Go core 通过 SSDP 发现的电视 / 投影设备；连接后给出「停止投屏」。
/// medium / large 两个 detent + 系统拖拽指示条。
@MainActor
final class MobileCastSheetViewController: UIViewController {

    private let video: VideoItem
    private let playback: MobilePlaybackController
    private let cast: MobileCastController
    private var didRequestDiscovery = false

    init(video: VideoItem, playback: MobilePlaybackController, cast: MobileCastController) {
        self.video = video
        self.playback = playback
        self.cast = cast
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        armObserve()
        rebuild()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didRequestDiscovery else { return }
        didRequestDiscovery = true
        if cast.target == nil {
            Task { @MainActor [weak self] in
                await self?.cast.discover()
            }
        }
    }

    // MARK: - 观察

    private func armObserve() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.cast.devices
            _ = self.cast.isDiscovering
            _ = self.cast.isBusy
            _ = self.cast.target
            _ = self.cast.error
        }, onChange: { [weak self] in
            self?.armObserve()
            self?.rebuildIfLoaded()
        })
    }

    private func rebuildIfLoaded() {
        guard isViewLoaded else { return }
        rebuild()
    }

    // MARK: - 重建界面（与 SwiftUI 的状态驱动一致）

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }

        let header = makeHeader()
        view.addSubview(header)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])

        let errorText = cast.error
        let errorLabel: UILabel? = errorText.map {
            UILabel(text: $0, font: .systemFont(ofSize: 12), color: .systemRed, lines: 0)
        }

        if let target = cast.target {
            let connected = makeConnected(target)
            view.addSubview(connected)
            NSLayoutConstraint.activate([
                connected.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 16),
                connected.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
                connected.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            ])
            if let errorLabel {
                view.addSubview(errorLabel)
                NSLayoutConstraint.activate([
                    errorLabel.topAnchor.constraint(equalTo: connected.bottomAnchor, constant: 10),
                    errorLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
                    errorLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
                    errorLabel.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
                ])
            } else {
                connected.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12).isActive = true
            }
        } else {
            let hasDevices = !cast.devices.isEmpty
            let deviceList = makeDeviceList()
            view.addSubview(deviceList)
            NSLayoutConstraint.activate([
                deviceList.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
                deviceList.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                deviceList.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])

            if let errorLabel {
                view.addSubview(errorLabel)
                NSLayoutConstraint.activate([
                    errorLabel.topAnchor.constraint(equalTo: deviceList.bottomAnchor, constant: 10),
                    errorLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
                    errorLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
                ])
                if hasDevices {
                    errorLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12).isActive = true
                } else {
                    errorLabel.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12).isActive = true
                }
            } else {
                if hasDevices {
                    deviceList.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12).isActive = true
                } else {
                    deviceList.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12).isActive = true
                }
            }
        }
    }

    // MARK: - 顶栏

    private func makeHeader() -> UIView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel(text: "投屏", font: .systemFont(ofSize: 20, weight: .semibold), color: AppThemeUI.text)
        title.setContentHuggingPriority(.required, for: .horizontal)
        title.setContentCompressionResistancePriority(.required, for: .horizontal)
        stack.addArrangedSubview(title)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        stack.addArrangedSubview(spacer)

        if cast.target == nil {
            stack.addArrangedSubview(makeRefreshControl())
        }
        stack.addArrangedSubview(makeCloseControl())
        return stack
    }

    private func makeRefreshControl() -> ActionControl {
        let discovering = cast.isDiscovering
        let control = ActionControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self, !self.cast.isDiscovering else { return }
            Task { @MainActor [weak self] in
                await self?.cast.discover()
            }
        })
        control.isAccessibilityElement = true
        control.accessibilityLabel = "重新搜索"
        control.accessibilityTraits = discovering ? [.button, .notEnabled] : .button
        control.isUserInteractionEnabled = !discovering

        if discovering {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = AppThemeUI.secondary
            spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.startAnimating()
            control.addSubview(spinner)
            NSLayoutConstraint.activate([
                spinner.leadingAnchor.constraint(equalTo: control.leadingAnchor),
                spinner.trailingAnchor.constraint(equalTo: control.trailingAnchor),
                spinner.topAnchor.constraint(equalTo: control.topAnchor),
                spinner.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            ])
        } else {
            let glyph = UIImageView(image: castSymbol("arrow.clockwise", size: 15, weight: .semibold))
            glyph.tintColor = AppThemeUI.secondary
            glyph.contentMode = .center
            glyph.translatesAutoresizingMaskIntoConstraints = false
            control.addSubview(glyph)
            NSLayoutConstraint.activate([
                glyph.leadingAnchor.constraint(equalTo: control.leadingAnchor),
                glyph.trailingAnchor.constraint(equalTo: control.trailingAnchor),
                glyph.topAnchor.constraint(equalTo: control.topAnchor),
                glyph.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            ])
        }
        return control
    }

    private func makeCloseControl() -> ActionControl {
        let control = ActionControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            self?.dismiss(animated: true)
        })
        control.backgroundColor = AppThemeUI.chip
        control.layer.cornerRadius = 15
        control.layer.cornerCurve = .continuous
        control.isAccessibilityElement = true
        control.accessibilityLabel = "关闭"
        control.accessibilityTraits = .button

        let glyph = UIImageView(image: castSymbol("xmark", size: 13, weight: .semibold))
        glyph.tintColor = AppThemeUI.secondary
        glyph.contentMode = .center
        glyph.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(glyph)

        NSLayoutConstraint.activate([
            control.widthAnchor.constraint(equalToConstant: 30),
            control.heightAnchor.constraint(equalToConstant: 30),
            glyph.centerXAnchor.constraint(equalTo: control.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: control.centerYAnchor),
        ])
        return control
    }

    // MARK: - 已连接

    private func makeConnected(_ target: MobileCastController.Target) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let description = UILabel(
            text: target.isDirect
                ? "电视正在直接从 B 站拉流，关掉手机也能继续播放"
                : "电视通过这台手机取流，回到桌面后请保持 App 在后台运行",
            font: .systemFont(ofSize: 12),
            color: AppThemeUI.secondary,
            lines: 0
        )

        let card = makeConnectedCard(target)
        let stop = makeStopControl()

        let stack = UIStackView(arrangedSubviews: [description, card, stop])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addFilling(stack)
        return container
    }

    private func makeConnectedCard(_ target: MobileCastController.Target) -> UIView {
        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = AppThemeUI.brand.withAlphaComponent(0.10)
        card.layer.cornerRadius = 16
        card.layer.cornerCurve = .continuous

        let icon = UIImageView(image: castSymbol("tv.fill", size: 26, weight: .regular))
        icon.tintColor = AppThemeUI.brand
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 34).isActive = true

        let nameLabel = UILabel(
            text: "正在投屏到 \(target.device.name)",
            font: .systemFont(ofSize: 15, weight: .semibold),
            color: AppThemeUI.text
        )
        nameLabel.lineBreakMode = .byTruncatingTail

        let titleLabel = UILabel(
            text: target.title,
            font: .systemFont(ofSize: 12),
            color: AppThemeUI.secondary,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail

        let textStack = UIStackView(arrangedSubviews: [nameLabel, titleLabel])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 3
        textStack.translatesAutoresizingMaskIntoConstraints = false

        let spacer = UIView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)

        let row = UIStackView(arrangedSubviews: [icon, textStack, spacer])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 14
        row.translatesAutoresizingMaskIntoConstraints = false
        card.addFilling(row, insets: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
        return card
    }

    private func makeStopControl() -> ActionControl {
        let busy = cast.isBusy
        let title = busy ? "正在停止…" : "停止投屏"
        let control = ActionControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self, !self.cast.isBusy else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.cast.stop(playback: self.playback)
            }
        })
        control.backgroundColor = AppThemeUI.chip
        control.layer.cornerRadius = 14
        control.layer.cornerCurve = .continuous
        control.isAccessibilityElement = true
        control.accessibilityLabel = title
        control.accessibilityTraits = busy ? [.button, .notEnabled] : .button
        control.isUserInteractionEnabled = !busy
        control.heightAnchor.constraint(equalToConstant: 46).isActive = true

        let label = UILabel(text: title, font: .systemFont(ofSize: 15, weight: .semibold), color: AppThemeUI.text, alignment: .center)
        label.isUserInteractionEnabled = false
        control.addFilling(label)
        return control
    }

    // MARK: - 设备列表

    private func makeDeviceList() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addFilling(stack)

        let titleContainer = UIView()
        titleContainer.translatesAutoresizingMaskIntoConstraints = false
        let titleLabel = UILabel(text: "选择一台电视或投影设备", font: .systemFont(ofSize: 12), color: AppThemeUI.secondary)
        titleContainer.addFilling(titleLabel, insets: UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20))
        titleContainer.setContentHuggingPriority(.required, for: .vertical)
        stack.addArrangedSubview(titleContainer)

        if cast.devices.isEmpty {
            let emptyTitle = UILabel(
                text: cast.isDiscovering ? "正在搜索附近的设备…" : "没有找到设备",
                font: .systemFont(ofSize: 14, weight: .medium),
                color: AppThemeUI.text
            )
            let emptyMessage = UILabel(
                text: "确认电视已开机、和手机连着同一个 WiFi；「云视听小电视」打开后即可被找到。",
                font: .systemFont(ofSize: 12),
                color: AppThemeUI.secondary,
                lines: 0
            )

            let emptyStack = UIStackView(arrangedSubviews: [emptyTitle, emptyMessage])
            emptyStack.axis = .vertical
            emptyStack.alignment = .fill
            emptyStack.spacing = 6
            emptyStack.translatesAutoresizingMaskIntoConstraints = false

            let emptyContainer = UIView()
            emptyContainer.translatesAutoresizingMaskIntoConstraints = false
            emptyContainer.addFilling(emptyStack, insets: UIEdgeInsets(top: 16, left: 20, bottom: 16, right: 20))
            emptyContainer.setContentHuggingPriority(.required, for: .vertical)
            stack.addArrangedSubview(emptyContainer)
        } else {
            let scroll = UIScrollView()
            scroll.translatesAutoresizingMaskIntoConstraints = false
            scroll.alwaysBounceVertical = true
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.setContentHuggingPriority(.init(1), for: .vertical)
            scroll.setContentCompressionResistancePriority(.init(1), for: .vertical)

            let rows = UIStackView()
            rows.axis = .vertical
            rows.alignment = .fill
            rows.spacing = 0
            rows.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(rows)
            NSLayoutConstraint.activate([
                rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
                rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
                rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
                rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
                rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            ])

            for device in cast.devices {
                rows.addArrangedSubview(makeDeviceRow(device))
                rows.addArrangedSubview(makeCastDivider())
            }
            stack.addArrangedSubview(scroll)
        }
        return container
    }

    private func makeDeviceRow(_ device: CastDeviceInfo) -> UIView {
        let busy = cast.isBusy
        let name = device.name.isEmpty ? "电视" : device.name
        let control = ActionControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self, !self.cast.isBusy else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.cast.cast(to: device, video: self.video, playback: self.playback)
                if self.cast.target != nil {
                    self.dismiss(animated: true)
                }
            }
        })
        control.heightAnchor.constraint(equalToConstant: 58).isActive = true
        control.isAccessibilityElement = true
        control.accessibilityLabel = name
        if !device.subtitle.isEmpty { control.accessibilityValue = device.subtitle }
        control.accessibilityTraits = busy ? [.button, .notEnabled] : .button
        control.isUserInteractionEnabled = !busy

        let icon = UIImageView(image: castSymbol("tv", size: 20, weight: .regular))
        icon.tintColor = AppThemeUI.secondary
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 28).isActive = true

        let nameLabel = UILabel(text: name, font: .systemFont(ofSize: 15, weight: .medium), color: AppThemeUI.text)
        nameLabel.lineBreakMode = .byTruncatingTail

        let textStack = UIStackView(arrangedSubviews: [nameLabel])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false
        if !device.subtitle.isEmpty {
            let subtitleLabel = UILabel(text: device.subtitle, font: .systemFont(ofSize: 11), color: AppThemeUI.secondary)
            subtitleLabel.lineBreakMode = .byTruncatingTail
            textStack.addArrangedSubview(subtitleLabel)
        }

        let spacer = UIView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)

        let row = UIStackView(arrangedSubviews: [icon, textStack, spacer])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 14
        row.translatesAutoresizingMaskIntoConstraints = false

        if busy {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = AppThemeUI.secondary
            spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            spinner.startAnimating()
            row.addArrangedSubview(spinner)
        }

        control.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: control.leadingAnchor, constant: 20),
            row.trailingAnchor.constraint(equalTo: control.trailingAnchor, constant: -20),
            row.centerYAnchor.constraint(equalTo: control.centerYAnchor),
        ])
        return control
    }

    private func makeCastDivider() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let line = UIView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.backgroundColor = AppThemeUI.divider
        container.addSubview(line)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 0.5),
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 56),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            line.topAnchor.constraint(equalTo: container.topAnchor),
            line.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }
}

private func castSymbol(_ name: String, size: CGFloat, weight: UIImage.SymbolWeight) -> UIImage? {
    UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
}
