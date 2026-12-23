import UIKit

/// 「设置」（UIKit 版，对应 `MobileSettingsView`）：账号、外观、播放、弹幕、下载、关于。
/// 分组卡片（圆角 10、分隔线左缩进、无描边）、原生 `UISwitch`、退出登录红色文字 + 确认。
final class MobileSettingsViewController: UIViewController {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var signature = "\u{0}"
    private var accountToLogout: StoredAccount?

    private let qualities = [127, 126, 125, 120, 116, 112, 80, 74, 64, 32, 16]
    private let rates: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
    private let limitOptions = [0, 512, 1024, 2048, 5120]

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "设置"
        navigationItem.largeTitleDisplayMode = .never

        buildScroll()
        armModel()
        applyModel()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardFrameWillChange(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillHide),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )

        Task { [weak self] in
            guard let self else { return }
            await self.model.applyDownloadConfig()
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
        scrollView.keyboardDismissMode = .interactive
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        scrollView.addGestureRecognizer(tap)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 24
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -32),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -32),
        ])
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func keyboardFrameWillChange(_ note: Notification) {
        guard let frameValue = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else { return }
        let frame = view.convert(frameValue.cgRectValue, from: nil)
        let overlap = max(0, view.bounds.maxY - frame.minY)
        scrollView.contentInset.bottom = overlap
        scrollView.verticalScrollIndicatorInsets.bottom = overlap
    }

    @objc private func keyboardWillHide() {
        scrollView.contentInset.bottom = 0
        scrollView.verticalScrollIndicatorInsets.bottom = 0
    }

    // MARK: - 观察与渲染

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.accounts
            _ = self.model.activeAccount?.mid
            _ = self.model.eventHub.capabilities
            _ = self.model.coreState
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let accountsKey = model.accounts.map {
            "\($0.mid)|\($0.displayName)|\($0.avatarURL?.absoluteString ?? "")|\($0.active == true ? 1 : 0)"
        }.joined(separator: ",")
        let caps = model.eventHub.capabilities
        let capsKey = caps.map { "\($0.version ?? "")|\($0.methods ?? -1)|\($0.protocolVersion ?? -1)" } ?? "nil"
        let sig = accountsKey + "##" + capsKey
        guard sig != signature else { return }
        signature = sig

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        contentStack.addArrangedSubview(makeAccountSection())
        contentStack.addArrangedSubview(makeAppearanceSection())
        contentStack.addArrangedSubview(makePlaybackSection())
        contentStack.addArrangedSubview(makeDanmakuSection())
        contentStack.addArrangedSubview(makeDownloadSection())
        contentStack.addArrangedSubview(makeAboutSection())
    }

    // MARK: - 账号

    private func makeAccountSection() -> UIView {
        var rows: [UIView] = []
        if model.accounts.isEmpty {
            let login = SettingsCapsuleButton(title: "手机号登录", style: .prominent) { [weak self] in
                self?.model.presentLogin()
            }
            rows.append(SettingsRowView(
                title: "未登录",
                subtitle: "登录后可同步收藏、关注、历史与消息。",
                control: login
            ))
        } else {
            for account in model.accounts {
                let isActive = account.active == true
                let row = SettingsAccountRowView(
                    account: account,
                    isActive: isActive,
                    onSwitch: { [weak self] in
                        guard let self else { return }
                        Task { await self.model.useAccount(account.mid, stayInPlace: true) }
                    },
                    onLogout: { [weak self] in
                        self?.accountToLogout = account
                        self?.presentLogoutConfirm()
                    }
                )
                rows.append(row)
            }
            let add = SettingsCapsuleButton(title: "登录", style: .normal) { [weak self] in
                self?.model.presentLogin()
            }
            rows.append(SettingsRowView(title: "添加账号", subtitle: nil, control: add))
        }
        return SettingsSectionView(title: "账号", subtitle: "登录凭据只保存在本机。", rows: rows)
    }

    private func presentLogoutConfirm() {
        guard accountToLogout != nil else { return }
        let sheet = UIAlertController(
            title: "退出当前账号？",
            message: "退出后仍会保留本机下载与设置。",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "退出登录", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.accountToLogout = nil
            Task { await self.model.logout(stayInPlace: true) }
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
            self?.accountToLogout = nil
        })
        present(sheet, animated: true)
    }

    // MARK: - 外观

    private func makeAppearanceSection() -> UIView {
        let values = ["system", "light", "dark"]
        let labels = ["跟随系统", "浅色", "深色"]
        let current = SettingsUI.storedString("app.appearance", default: "system")
        let index = values.firstIndex(of: current) ?? 0
        let menu = SettingsMenuButton(values: values, labels: labels, selectedIndex: index) { selected in
            UserDefaults.standard.set(values[selected], forKey: "app.appearance")
        }
        let row = SettingsRowView(title: "主题", subtitle: "深色、浅色或跟随系统。", control: menu)
        return SettingsSectionView(title: "外观", subtitle: nil, rows: [row])
    }

    // MARK: - 播放

    private func makePlaybackSection() -> UIView {
        let qualityValues = qualities
        let qn = SettingsUI.storedInt("player.defaultQN", default: 80)
        let qnIndex = qualityValues.firstIndex(of: qn) ?? (qualityValues.firstIndex(of: 80) ?? 0)
        let qualityMenu = SettingsMenuButton(
            values: qualityValues.map(String.init),
            labels: qualityValues.map(qnLabel),
            selectedIndex: qnIndex
        ) { selected in
            UserDefaults.standard.set(qualityValues[selected], forKey: "player.defaultQN")
        }

        let codec = SettingsUI.storedString("player.defaultCodec", default: "hevc")
        let codecControl = SettingsCodecSegmentedControl(codec: codec) { value in
            UserDefaults.standard.set(value, forKey: "player.defaultCodec")
        }

        let rateValues = rates
        let rate = SettingsUI.storedDouble("player.defaultRate", default: 1.0)
        let rateIndex = rateValues.firstIndex(where: { abs($0 - rate) < 0.001 }) ?? 2
        let rateMenu = SettingsMenuButton(
            values: rateValues.map { String($0) },
            labels: rateValues.map(rateLabel),
            selectedIndex: rateIndex
        ) { selected in
            UserDefaults.standard.set(rateValues[selected], forKey: "player.defaultRate")
        }

        let autoplay = makeSwitch(key: "player.autoplayNext", fallback: true)

        let rows: [UIView] = [
            SettingsRowView(title: "默认清晰度", subtitle: "超出权限时自动回退。", control: qualityMenu),
            SettingsRowView(title: "默认编码", subtitle: nil, control: codecControl),
            SettingsRowView(title: "默认倍速", subtitle: nil, control: rateMenu),
            SettingsRowView(title: "自动连播", subtitle: "播放结束后自动打开相关推荐。", control: autoplay),
        ]
        return SettingsSectionView(
            title: "播放",
            subtitle: "打开视频时默认使用的清晰度、编码与速度。",
            rows: rows
        )
    }

    // MARK: - 弹幕

    private func makeDanmakuSection() -> UIView {
        let enabled = makeSwitch(key: "player.danmakuEnabled", fallback: true)

        let opacity = SettingsSliderRowView(
            title: "不透明度",
            value: SettingsUI.storedDouble("danmaku.opacity", default: 0.92),
            range: 0.2...1.0,
            key: "danmaku.opacity",
            format: { "\(Int($0 * 100))%" }
        )
        let speed = SettingsSliderRowView(
            title: "滚动速度",
            value: SettingsUI.storedDouble("danmaku.speed", default: 1.0),
            range: 0.5...2.0,
            key: "danmaku.speed",
            format: { String(format: "%.1fx", $0) }
        )
        let fontScale = SettingsSliderRowView(
            title: "字号",
            value: SettingsUI.storedDouble("danmaku.fontScale", default: 1.0),
            range: 0.7...1.6,
            key: "danmaku.fontScale",
            format: { "\(Int($0 * 100))%" }
        )
        let blockWords = SettingsBlockWordsRowView(key: "danmaku.blockWords")

        let rows: [UIView] = [
            SettingsRowView(title: "默认开启弹幕", subtitle: nil, control: enabled),
            opacity,
            speed,
            fontScale,
            blockWords,
        ]
        return SettingsSectionView(
            title: "弹幕",
            subtitle: "新打开的播放器会使用这些默认值。",
            rows: rows
        )
    }

    // MARK: - 下载

    private func makeDownloadSection() -> UIView {
        let qualityValues = qualities
        let qn = SettingsUI.storedInt("download.defaultQN", default: 80)
        let qnIndex = qualityValues.firstIndex(of: qn) ?? (qualityValues.firstIndex(of: 80) ?? 0)
        let qualityMenu = SettingsMenuButton(
            values: qualityValues.map(String.init),
            labels: qualityValues.map(qnLabel),
            selectedIndex: qnIndex
        ) { selected in
            UserDefaults.standard.set(qualityValues[selected], forKey: "download.defaultQN")
        }

        let codec = SettingsUI.storedString("download.defaultCodec", default: "hevc")
        let codecControl = SettingsCodecSegmentedControl(codec: codec) { value in
            UserDefaults.standard.set(value, forKey: "download.defaultCodec")
        }

        let storedConcurrency = SettingsUI.storedInt("download.concurrency", default: 1)
        let concurrency = min(max(storedConcurrency, 1), 8)
        let concurrencyMenu = SettingsMenuButton(
            values: (1...8).map(String.init),
            labels: (1...8).map { "\($0)" },
            selectedIndex: concurrency - 1
        ) { [weak self] selected in
            UserDefaults.standard.set(selected + 1, forKey: "download.concurrency")
            guard let self else { return }
            Task { await self.model.applyDownloadConfig() }
        }

        let storedLimit = SettingsUI.storedInt("download.limitKbps", default: 0)
        let limitIndex = limitOptions.firstIndex(of: storedLimit) ?? 0
        let limitMenu = SettingsMenuButton(
            values: limitOptions.map(String.init),
            labels: limitOptions.map(limitLabel),
            selectedIndex: limitIndex
        ) { [weak self] selected in
            UserDefaults.standard.set(self?.limitOptions[selected] ?? 0, forKey: "download.limitKbps")
            guard let self else { return }
            Task { await self.model.applyDownloadConfig() }
        }

        let location = SettingsUI.valueLabel("本机")

        let rows: [UIView] = [
            SettingsRowView(title: "默认清晰度", subtitle: nil, control: qualityMenu),
            SettingsRowView(title: "默认编码", subtitle: nil, control: codecControl),
            SettingsRowView(title: "同时下载数", subtitle: "1–8 个任务并行。", control: concurrencyMenu),
            SettingsRowView(title: "下载限速", subtitle: "限制所有任务的总速度。", control: limitMenu),
            SettingsRowView(title: "保存位置", subtitle: "下载内容保存在本机应用数据目录。", control: location),
        ]
        return SettingsSectionView(
            title: "下载",
            subtitle: "任务在后台运行，离线也能观看。",
            rows: rows
        )
    }

    // MARK: - 关于

    private func makeAboutSection() -> UIView {
        let appRow = SettingsRowView(
            title: "BTB",
            subtitle: "哔哩哔哩原生客户端",
            control: SettingsUI.valueLabel(appVersion, numeric: true)
        )
        let coreRow = SettingsRowView(
            title: "bbcore",
            subtitle: coreSummary,
            control: SettingsUI.valueLabel(coreVersion, numeric: true)
        )
        let rows: [UIView] = [
            appRow,
            coreRow,
            SettingsCacheRowView(),
            SettingsPrivacyRowView(),
        ]
        return SettingsSectionView(title: "关于", subtitle: nil, rows: rows)
    }

    // MARK: - 控件与文案

    private func makeSwitch(key: String, fallback: Bool) -> UISwitch {
        let control = UISwitch()
        control.onTintColor = AppThemeUI.brand
        control.isOn = SettingsUI.storedBool(key, default: fallback)
        control.addAction(UIAction { [weak control] _ in
            guard let control else { return }
            UserDefaults.standard.set(control.isOn, forKey: key)
        }, for: .valueChanged)
        return control
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.0"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    private var coreVersion: String {
        guard let capabilities = model.eventHub.capabilities else { return "未连接" }
        return capabilities.version ?? "未知版本"
    }

    private var coreSummary: String {
        guard let capabilities = model.eventHub.capabilities else { return "核心尚未就绪" }
        var parts: [String] = []
        if let methods = capabilities.methods {
            parts.append("\(methods) 个方法")
        }
        if let protocolVersion = capabilities.protocolVersion {
            parts.append("协议 v\(protocolVersion)")
        }
        return parts.isEmpty ? "本机 Go 核心" : parts.joined(separator: " · ")
    }

    private func qnLabel(_ qn: Int) -> String {
        let label = DownloadJob.qualityLabel(qn)
        return label == "QN\(qn)" ? "\(qn)" : label
    }

    private func rateLabel(_ rate: Double) -> String {
        rate == floor(rate) ? "\(Int(rate)).0x" : String(format: "%.2gx", rate)
    }

    private func limitLabel(_ kbps: Int) -> String {
        if kbps <= 0 { return "不限速" }
        if kbps >= 1024 { return "\(kbps / 1024) MB/s" }
        return "\(kbps) KB/s"
    }
}
