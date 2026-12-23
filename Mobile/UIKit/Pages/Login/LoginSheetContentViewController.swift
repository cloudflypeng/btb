import UIKit

/// 登录 sheet 的内容页（MobileLoginView 的 UIKit 版）。
///
/// 结构：系统导航栏（「账号」inline + 右上「完成」）→ 可滚动表单
/// （提示 → 已登录账号 → 手机号 / 扫码切换 → 手机号登录 / 二维码 → 添加账号）
/// + 底部固定的用户协议 / 隐私政策。
final class LoginSheetContentViewController: UIViewController {

    /// 承载本页的 sheet 控制器（用于在其上 present 极验验证 sheet）。
    weak var presentingHost: UIViewController?

    private let model = MobileUIShell.shared.model

    private enum LoginMode {
        case phone
        case qr
    }

    private static let userAgreementURL = URL(string: "https://www.bilibili.com/protocal/licence.html")!
    private static let privacyPolicyURL = URL(string: "https://www.bilibili.com/blackboard/privacy-pc.html")!
    private static let disabledTextColor = UIColor(hex: 0x8A8A8A)

    // MARK: 状态

    private var mode: LoginMode = .phone
    private var isAddingAccount = false

    // MARK: 视图

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let termsBar = UIView()

    private let noticeLabel = UILabel()
    private let accountHost = UIView()
    private let divider = UIView()
    private let modeHost = UIView()
    private var phonePill: BiliPillControl!
    private var qrPill: BiliPillControl!
    private let phoneHost = UIView()
    private let qrHost = UIView()
    private let addAccountHost = UIView()
    private var addAccountControl: ActionControl!

    // 手机号登录表单
    private let phoneField = UITextField()
    private let codeField = UITextField()
    private let sendButton = UIButton(type: .custom)
    private let sendSpinner = UIActivityIndicatorView(style: .medium)
    private let errorLabel = UILabel()
    private let loginControl = ActionControl(pressScale: nil, haptic: false)
    private let loginLabel = UILabel()
    private let loginSpinner = UIActivityIndicatorView(style: .medium)

    // MARK: 签名（只在结构变化时重建对应区块）

    private var accountSignature = "\u{0}"
    private var qrSignature = "\u{0}"
    private var pollTask: Task<Void, Never>?
    private var polledAuthCode: String?
    private var presentedGeetest: GeetestCaptchaViewController?
    private var presentedCaptchaSignature: String?

    // MARK: 生命周期

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        pollTask?.cancel()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "账号"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = makeDoneItem()

        buildScroll()
        buildTermsBar()
        buildNotice()
        buildModePicker()
        buildPhoneSection()
        buildAddAccount()
        buildLayout()
        armModel()
        apply()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        apply()
    }

    private func makeDoneItem() -> UIBarButtonItem {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle("完成", for: .normal)
        button.setTitleColor(AppThemeUI.text, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.addAction(UIAction { [weak self] _ in self?.closeSheet() }, for: .touchUpInside)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
        button.accessibilityLabel = "完成"
        return UIBarButtonItem(customView: button)
    }

    private func closeSheet() {
        view.endEditing(true)
        model.isLoginSheetPresented = false
    }

    // MARK: 构建

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 22
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 18),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -18),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 18),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -18),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -36),
        ])
    }

    private func buildTermsBar() {
        termsBar.translatesAutoresizingMaskIntoConstraints = false
        termsBar.backgroundColor = AppThemeUI.background
        view.addSubview(termsBar)

        let prefix = UILabel(text: "登录代表同意哔哩哔哩的", font: .systemFont(ofSize: 13), color: AppThemeUI.secondary)
        let and = UILabel(text: "与", font: .systemFont(ofSize: 13), color: AppThemeUI.secondary)
        let agreement = LoginTermLinkControl(title: "用户协议") {
            UIApplication.shared.open(Self.userAgreementURL)
        }
        let privacy = LoginTermLinkControl(title: "隐私政策") {
            UIApplication.shared.open(Self.privacyPolicyURL)
        }

        let row = UIStackView(arrangedSubviews: [prefix, agreement, and, privacy])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 0
        row.translatesAutoresizingMaskIntoConstraints = false
        termsBar.addSubview(row)

        NSLayoutConstraint.activate([
            termsBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            termsBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            termsBar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            termsBar.heightAnchor.constraint(equalToConstant: 44),

            row.centerXAnchor.constraint(equalTo: termsBar.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: termsBar.centerYAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: termsBar.leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(lessThanOrEqualTo: termsBar.trailingAnchor, constant: -8),

            scrollView.bottomAnchor.constraint(equalTo: termsBar.topAnchor),
        ])
    }

    private func buildNotice() {
        noticeLabel.font = .systemFont(ofSize: 13)
        noticeLabel.textColor = AppThemeUI.secondary
        noticeLabel.numberOfLines = 0
        noticeLabel.translatesAutoresizingMaskIntoConstraints = false

        accountHost.translatesAutoresizingMaskIntoConstraints = false

        qrHost.translatesAutoresizingMaskIntoConstraints = false

        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = BiliUI.line
        divider.heightAnchor.constraint(equalToConstant: 0.5).isActive = true

        contentStack.addArrangedSubview(noticeLabel)
        contentStack.addArrangedSubview(accountHost)
        contentStack.addArrangedSubview(divider)
        contentStack.addArrangedSubview(modeHost)
        contentStack.addArrangedSubview(phoneHost)
        contentStack.addArrangedSubview(qrHost)
        contentStack.addArrangedSubview(addAccountHost)

        noticeLabel.isHidden = true
        accountHost.isHidden = true
        divider.isHidden = true
        qrHost.isHidden = true
        addAccountHost.isHidden = true
    }

    private func buildModePicker() {
        modeHost.translatesAutoresizingMaskIntoConstraints = false
        phonePill = BiliPillControl(title: "手机号登录", isSelected: true) { [weak self] in
            self?.setMode(.phone)
        }
        qrPill = BiliPillControl(title: "扫码登录", isSelected: false) { [weak self] in
            self?.setMode(.qr)
        }
        let row = UIStackView(arrangedSubviews: [phonePill, qrPill, UIView()])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        modeHost.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: modeHost.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: modeHost.trailingAnchor),
            row.topAnchor.constraint(equalTo: modeHost.topAnchor),
            row.bottomAnchor.constraint(equalTo: modeHost.bottomAnchor),
        ])
    }

    private func buildPhoneSection() {
        phoneHost.translatesAutoresizingMaskIntoConstraints = false

        let phoneRow = makePhoneRow()
        let codeRow = makeCodeRow()

        let inputs = UIStackView(arrangedSubviews: [phoneRow, codeRow])
        inputs.axis = .vertical
        inputs.alignment = .fill
        inputs.spacing = 12

        let hint = UILabel(text: "未注册的手机号将自动创建账号", font: .systemFont(ofSize: 13), color: AppThemeUI.secondary)

        let topGroup = UIStackView(arrangedSubviews: [inputs, hint])
        topGroup.axis = .vertical
        topGroup.alignment = .fill
        topGroup.spacing = 8

        errorLabel.font = .systemFont(ofSize: 12)
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true

        // 登录主按钮：18pt 面板内边 + 6pt = 24pt 屏幕边距。
        let loginContainer = UIView()
        loginContainer.translatesAutoresizingMaskIntoConstraints = false
        loginControl.translatesAutoresizingMaskIntoConstraints = false
        loginControl.layer.cornerRadius = 24
        loginControl.layer.cornerCurve = .continuous
        loginControl.isAccessibilityElement = true
        loginControl.accessibilityLabel = "登录"
        loginControl.accessibilityTraits = .button
        loginControl.onTap = { [weak self] in self?.loginTapped() }

        loginLabel.text = "登录"
        loginLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        loginLabel.isUserInteractionEnabled = false

        loginSpinner.hidesWhenStopped = true
        loginSpinner.translatesAutoresizingMaskIntoConstraints = false

        let loginStack = UIStackView(arrangedSubviews: [loginSpinner, loginLabel])
        loginStack.axis = .horizontal
        loginStack.alignment = .center
        loginStack.spacing = 6
        loginStack.isUserInteractionEnabled = false
        loginStack.translatesAutoresizingMaskIntoConstraints = false
        loginControl.addSubview(loginStack)
        NSLayoutConstraint.activate([
            loginStack.centerXAnchor.constraint(equalTo: loginControl.centerXAnchor),
            loginStack.centerYAnchor.constraint(equalTo: loginControl.centerYAnchor),
        ])

        loginContainer.addSubview(loginControl)
        NSLayoutConstraint.activate([
            loginControl.leadingAnchor.constraint(equalTo: loginContainer.leadingAnchor, constant: 6),
            loginControl.trailingAnchor.constraint(equalTo: loginContainer.trailingAnchor, constant: -6),
            loginControl.topAnchor.constraint(equalTo: loginContainer.topAnchor),
            loginControl.bottomAnchor.constraint(equalTo: loginContainer.bottomAnchor),
            loginControl.heightAnchor.constraint(equalToConstant: 48),
        ])

        let section = UIStackView(arrangedSubviews: [topGroup, errorLabel, loginContainer])
        section.axis = .vertical
        section.alignment = .fill
        section.spacing = 16
        section.translatesAutoresizingMaskIntoConstraints = false
        phoneHost.addSubview(section)
        NSLayoutConstraint.activate([
            section.topAnchor.constraint(equalTo: phoneHost.topAnchor),
            section.leadingAnchor.constraint(equalTo: phoneHost.leadingAnchor),
            section.trailingAnchor.constraint(equalTo: phoneHost.trailingAnchor),
            section.bottomAnchor.constraint(equalTo: phoneHost.bottomAnchor),
        ])
    }

    private func makePhoneRow() -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = AppThemeUI.surface
        row.layer.cornerRadius = 12
        row.layer.cornerCurve = .continuous

        let prefix = UILabel(text: "+86", font: .systemFont(ofSize: 15, weight: .medium), color: AppThemeUI.text, alignment: .center)
        let line = UIView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.backgroundColor = .dynamic(light: 0xE5E5E5, dark: 0x333333)

        configure(textField: phoneField, placeholder: "手机号")
        phoneField.keyboardType = .phonePad
        phoneField.textContentType = .telephoneNumber
        phoneField.addTarget(self, action: #selector(phoneChanged), for: .editingChanged)

        row.addSubview(prefix)
        row.addSubview(line)
        row.addSubview(phoneField)
        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 48),
            prefix.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            prefix.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            prefix.widthAnchor.constraint(equalToConstant: 64),
            prefix.heightAnchor.constraint(equalToConstant: 48),

            line.leadingAnchor.constraint(equalTo: prefix.trailingAnchor),
            line.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            line.widthAnchor.constraint(equalToConstant: 1),
            line.heightAnchor.constraint(equalToConstant: 24),

            phoneField.leadingAnchor.constraint(equalTo: line.trailingAnchor, constant: 14),
            phoneField.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -14),
            phoneField.topAnchor.constraint(equalTo: row.topAnchor),
            phoneField.bottomAnchor.constraint(equalTo: row.bottomAnchor),
        ])
        return row
    }

    private func makeCodeRow() -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = AppThemeUI.surface
        row.layer.cornerRadius = 12
        row.layer.cornerCurve = .continuous

        configure(textField: codeField, placeholder: "验证码")
        codeField.keyboardType = .numberPad
        codeField.textContentType = .oneTimeCode
        codeField.addTarget(self, action: #selector(codeChanged), for: .editingChanged)

        sendButton.translatesAutoresizingMaskIntoConstraints = false
        sendButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        sendButton.titleLabel?.adjustsFontSizeToFitWidth = true
        sendButton.titleLabel?.minimumScaleFactor = 0.8
        sendButton.titleLabel?.lineBreakMode = .byTruncatingTail
        sendButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 0)
        sendButton.contentHorizontalAlignment = .right
        sendButton.addTarget(self, action: #selector(sendCodeTapped), for: .touchUpInside)

        sendSpinner.translatesAutoresizingMaskIntoConstraints = false
        sendSpinner.hidesWhenStopped = true
        sendSpinner.color = AppThemeUI.secondary
        sendSpinner.isUserInteractionEnabled = false

        row.addSubview(codeField)
        row.addSubview(sendButton)
        row.addSubview(sendSpinner)
        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 48),
            codeField.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 14),
            codeField.topAnchor.constraint(equalTo: row.topAnchor),
            codeField.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            codeField.trailingAnchor.constraint(equalTo: sendButton.leadingAnchor),

            sendButton.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -14),
            sendButton.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            sendButton.heightAnchor.constraint(equalToConstant: 44),
            sendButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),

            sendSpinner.centerXAnchor.constraint(equalTo: sendButton.centerXAnchor),
            sendSpinner.centerYAnchor.constraint(equalTo: sendButton.centerYAnchor),
        ])
        return row
    }

    private func configure(textField: UITextField, placeholder: String) {
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.borderStyle = .none
        textField.backgroundColor = .clear
        textField.font = .systemFont(ofSize: 15)
        textField.textColor = AppThemeUI.text
        textField.tintColor = AppThemeUI.brandText
        textField.autocorrectionType = .no
        textField.autocapitalizationType = .none
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: AppThemeUI.placeholder,
                .font: UIFont.systemFont(ofSize: 15),
            ]
        )
    }

    private func buildAddAccount() {
        addAccountHost.translatesAutoresizingMaskIntoConstraints = false
        let control = ActionControl(pressScale: nil, haptic: false) { [weak self] in
            self?.addAccountTapped()
        }
        control.translatesAutoresizingMaskIntoConstraints = false

        let iconHost = UIView()
        iconHost.translatesAutoresizingMaskIntoConstraints = false
        let icon = UIImageView(image: UIImage(
            systemName: "plus.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = AppThemeUI.brandText
        icon.contentMode = .scaleAspectFit
        iconHost.addFilling(icon)
        NSLayoutConstraint.activate([
            iconHost.widthAnchor.constraint(equalToConstant: 18),
            iconHost.heightAnchor.constraint(equalToConstant: 18),
        ])

        let label = UILabel(text: "添加账号", font: .systemFont(ofSize: 14, weight: .medium), color: AppThemeUI.brandText)
        label.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [iconHost, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: control.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: control.centerYAnchor),
            control.heightAnchor.constraint(equalToConstant: 44),
        ])
        control.isAccessibilityElement = true
        control.accessibilityLabel = "添加账号"
        control.accessibilityTraits = .button

        addAccountHost.addSubview(control)
        NSLayoutConstraint.activate([
            control.leadingAnchor.constraint(equalTo: addAccountHost.leadingAnchor),
            control.topAnchor.constraint(equalTo: addAccountHost.topAnchor),
            control.bottomAnchor.constraint(equalTo: addAccountHost.bottomAnchor),
            control.trailingAnchor.constraint(lessThanOrEqualTo: addAccountHost.trailingAnchor),
        ])
        addAccountControl = control
    }

    private func buildLayout() {
        // 约束在 buildScroll / buildTermsBar 中已经设置；这里只保证 scrollView.bottom 接在 termsBar.top。
        view.bringSubviewToFront(termsBar)
    }

    // MARK: 账号区块

    private func makeAccountStack(accounts: [StoredAccount], active: StoredAccount?) -> UIStackView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel(text: "已登录账号", font: .systemFont(ofSize: 16, weight: .semibold), color: AppThemeUI.text)
        let header = UIStackView(arrangedSubviews: [title, UIView()])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8

        if active != nil {
            let logout = ActionControl(pressScale: nil, haptic: false) { [weak self] in
                self?.showLogoutConfirm()
            }
            let logoutLabel = UILabel(text: "退出当前账号", font: .systemFont(ofSize: 12.5), color: .systemRed)
            logoutLabel.isUserInteractionEnabled = false
            logout.addSubview(logoutLabel)
            NSLayoutConstraint.activate([
                logoutLabel.centerYAnchor.constraint(equalTo: logout.centerYAnchor),
                logoutLabel.leadingAnchor.constraint(equalTo: logout.leadingAnchor, constant: 8),
                logoutLabel.trailingAnchor.constraint(equalTo: logout.trailingAnchor),
                logout.heightAnchor.constraint(equalToConstant: 44),
            ])
            logout.isAccessibilityElement = true
            logout.accessibilityLabel = "退出当前账号"
            logout.accessibilityTraits = .button
            header.addArrangedSubview(logout)
        }
        stack.addArrangedSubview(header)

        for account in accounts {
            stack.addArrangedSubview(makeAccountRow(account))
        }
        return stack
    }

    private func makeAccountRow(_ account: StoredAccount) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = AppThemeUI.surface
        row.layer.cornerRadius = 10
        row.layer.cornerCurve = .continuous

        let avatar = AvatarImageView(url: account.avatarURL, size: 36)

        let name = UILabel(text: account.displayName, font: .systemFont(ofSize: 13.5, weight: .medium), color: AppThemeUI.text)
        name.lineBreakMode = .byTruncatingTail
        let uid = UILabel(text: "UID \(account.mid)", font: .systemFont(ofSize: 11), color: AppThemeUI.secondary)
        let textStack = UIStackView(arrangedSubviews: [name, uid])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        let trailing: UIView
        if account.active == true {
            let icon = UIImageView(image: UIImage(
                systemName: "checkmark.circle.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
            ))
            icon.tintColor = .systemGreen
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalToConstant: 14).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 14).isActive = true
            let current = UILabel(text: "当前", font: .systemFont(ofSize: 11.5), color: .systemGreen)
            let badge = UIStackView(arrangedSubviews: [icon, current])
            badge.axis = .horizontal
            badge.alignment = .center
            badge.spacing = 4
            trailing = badge
        } else {
            trailing = LoginSwitchAccountControl { [weak self] in
                Task { await self?.model.useAccount(account.mid) }
            }
        }

        let rowStack = UIStackView(arrangedSubviews: [avatar, textStack, UIView(), trailing])
        rowStack.axis = .horizontal
        rowStack.alignment = .center
        rowStack.spacing = 10
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(rowStack)
        NSLayoutConstraint.activate([
            rowStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            rowStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            rowStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
            rowStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -10),
        ])
        return row
    }

    private func rebuildAccounts(accounts: [StoredAccount], active: StoredAccount?) {
        accountHost.subviews.forEach { $0.removeFromSuperview() }
        let stack = makeAccountStack(accounts: accounts, active: active)
        accountHost.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: accountHost.topAnchor),
            stack.bottomAnchor.constraint(equalTo: accountHost.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: accountHost.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: accountHost.trailingAnchor),
        ])
    }

    private func showLogoutConfirm() {
        let alert = UIAlertController(
            title: "退出当前账号？",
            message: "退出后仍会保留本机下载与设置。",
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: "退出登录", style: .destructive) { [weak self] _ in
            Task { await self?.model.logout() }
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = alert.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(alert, animated: true)
    }

    // MARK: 扫码区块

    private func qrStateKey() -> String {
        let state: String
        switch model.loginState {
        case .idle: state = "idle"
        case .loading: state = "loading"
        case .waiting: state = "waiting"
        case .scanned: state = "scanned"
        case .expired: state = "expired"
        case .success: state = "success"
        case .failed(let message): state = "failed:\(message)"
        }
        let payload = model.qrPayload.map { "\($0.authCode)|\($0.url)" } ?? "-"
        return "\(state)|\(payload)|\(model.accounts.isEmpty)"
    }

    private func applyQR(accountsEmpty: Bool) {
        let signature = qrStateKey()
        if signature == qrSignature, !qrHost.subviews.isEmpty { return }
        qrSignature = signature
        qrHost.subviews.forEach { $0.removeFromSuperview() }

        let title = UILabel(
            text: accountsEmpty ? "扫码登录" : "扫码添加账号",
            font: .systemFont(ofSize: 17, weight: .bold),
            color: AppThemeUI.text
        )
        let subtitle = UILabel(
            text: "使用哔哩哔哩手机客户端扫描二维码",
            font: .systemFont(ofSize: 12),
            color: AppThemeUI.secondary
        )
        let content = makeQRContent()

        let stack = UIStackView(arrangedSubviews: [title, subtitle, content])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        qrHost.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: qrHost.topAnchor),
            stack.bottomAnchor.constraint(equalTo: qrHost.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: qrHost.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: qrHost.trailingAnchor),
        ])
    }

    private func makeQRContent() -> UIView {
        switch model.loginState {
        case .idle, .loading:
            return makeLoadingQR()
        case .expired:
            return makeExpiredQR()
        case .failed(let message):
            return makeFailedQR(message: message)
        case .waiting, .scanned, .success:
            if let payload = model.qrPayload {
                return makeActiveQR(payload: payload)
            }
            return makeSpinnerQR()
        }
    }

    private func makeLoadingQR() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = AppThemeUI.secondary
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()
        let label = UILabel(text: "正在生成二维码…", font: .systemFont(ofSize: 15), color: AppThemeUI.secondary)
        let stack = UIStackView(arrangedSubviews: [spinner, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 44),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -44),
        ])
        return container
    }

    private func makeSpinnerQR() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = AppThemeUI.secondary
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()
        container.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: container.topAnchor, constant: 40),
            spinner.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -40),
        ])
        return container
    }

    private func makeExpiredQR() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "qrcode",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 52, weight: .regular)
        ))
        icon.tintColor = .secondaryLabel
        icon.contentMode = .scaleAspectFit
        let iconHost = UIView()
        iconHost.translatesAutoresizingMaskIntoConstraints = false
        iconHost.addFilling(icon)
        NSLayoutConstraint.activate([
            iconHost.widthAnchor.constraint(equalToConstant: 60),
            iconHost.heightAnchor.constraint(equalToConstant: 60),
        ])

        let label = UILabel(text: "二维码已过期", font: .systemFont(ofSize: 17), color: AppThemeUI.text, alignment: .center)
        let refresh = LoginQRRefreshControl(title: "刷新二维码") { [weak self] in
            Task { await self?.model.beginQRLogin() }
        }

        let stack = UIStackView(arrangedSubviews: [iconHost, label, refresh])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 30),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -30),
        ])
        return container
    }

    private func makeFailedQR(message: String) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "wifi.exclamationmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 42, weight: .regular)
        ))
        icon.tintColor = .systemOrange
        icon.contentMode = .scaleAspectFit
        let iconHost = UIView()
        iconHost.translatesAutoresizingMaskIntoConstraints = false
        iconHost.addFilling(icon)
        NSLayoutConstraint.activate([
            iconHost.widthAnchor.constraint(equalToConstant: 50),
            iconHost.heightAnchor.constraint(equalToConstant: 50),
        ])

        let label = UILabel(text: message, font: .systemFont(ofSize: 12.5), color: AppThemeUI.secondary, lines: 0, alignment: .center)
        label.preferredMaxLayoutWidth = max(180, UIScreen.main.bounds.width - 18 * 2 - 32)

        let retry = LoginProminentButtonControl(title: "重新生成") { [weak self] in
            Task { await self?.model.beginQRLogin() }
        }

        let stack = UIStackView(arrangedSubviews: [iconHost, label, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 30),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -30),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
        ])
        return container
    }

    private func makeActiveQR(payload: QRPayload) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = .white
        card.layer.cornerRadius = 12
        card.layer.cornerCurve = .continuous
        let qr = LoginQRCodeView(text: payload.url)
        card.addFilling(qr, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))

        var items: [UIView] = [card]
        if let status = makeQRStatus() {
            items.append(status)
        }
        items.append(LoginQRRefreshControl(title: "刷新二维码") { [weak self] in
            Task { await self?.model.beginQRLogin() }
        })

        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            card.widthAnchor.constraint(equalToConstant: 264),
            card.heightAnchor.constraint(equalToConstant: 264),
        ])
        return container
    }

    private func makeQRStatus() -> UIView? {
        switch model.loginState {
        case .waiting:
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = AppThemeUI.secondary
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.startAnimating()
            let label = UILabel(text: "等待扫码", font: .systemFont(ofSize: 15), color: AppThemeUI.secondary)
            let stack = UIStackView(arrangedSubviews: [spinner, label])
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = 6
            return stack
        case .scanned, .success:
            let text = model.loginState == .scanned ? "已扫码，请在手机上确认" : "登录成功"
            let icon = UIImageView(image: UIImage(
                systemName: "checkmark.circle.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            ))
            icon.tintColor = .systemGreen
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 18).isActive = true
            let label = UILabel(text: text, font: .systemFont(ofSize: 15), color: .systemGreen)
            let stack = UIStackView(arrangedSubviews: [icon, label])
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = 4
            return stack
        default:
            return nil
        }
    }

    // MARK: 手机号交互

    private var smsFormReady: Bool {
        model.isSMSPhoneValid && !model.smsCode.isEmpty && model.smsCaptchaKey != nil
    }

    private var canLogin: Bool {
        smsFormReady && !model.isLoggingInSMS
    }

    private var canSendCode: Bool {
        model.isSMSPhoneValid && model.smsCooldown == 0 && !model.isSendingSMS
    }

    @objc private func phoneChanged() {
        let digits = String((phoneField.text ?? "").filter(\.isNumber).prefix(11))
        if phoneField.text != digits { phoneField.text = digits }
        if model.smsPhone != digits { model.smsPhone = digits }
    }

    @objc private func codeChanged() {
        let digits = String((codeField.text ?? "").filter(\.isNumber).prefix(8))
        if codeField.text != digits { codeField.text = digits }
        if model.smsCode != digits { model.smsCode = digits }
    }

    @objc private func sendCodeTapped() {
        codeField.becomeFirstResponder()
        Task { await model.sendSMSCode() }
    }

    private func loginTapped() {
        view.endEditing(true)
        guard canLogin else { return }
        Task { await model.loginWithSMS() }
    }

    private func setMode(_ newMode: LoginMode) {
        guard mode != newMode else { return }
        mode = newMode
        if newMode == .qr {
            view.endEditing(true)
            model.resetSMSLogin()
            apply()
            if model.qrPayload == nil {
                Task { await model.beginQRLogin() }
            }
        } else {
            apply()
        }
    }

    private func addAccountTapped() {
        isAddingAccount = true
        apply()
        if mode == .qr, model.qrPayload == nil {
            Task { await model.beginQRLogin() }
        }
    }

    private func applyPhone() {
        if phoneField.text != model.smsPhone { phoneField.text = model.smsPhone }
        if codeField.text != model.smsCode { codeField.text = model.smsCode }

        let sendTitle: String
        if model.smsCooldown > 0 {
            sendTitle = "\(model.smsCooldown)s 后重发"
        } else if model.smsCaptchaKey == nil {
            sendTitle = "获取验证码"
        } else {
            sendTitle = "重新获取"
        }
        sendButton.setTitle(sendTitle, for: .normal)
        let sendColor = canSendCode ? AppThemeUI.brandText : Self.disabledTextColor
        sendButton.setTitleColor(sendColor, for: .normal)
        sendButton.setTitleColor(sendColor, for: .disabled)
        sendButton.isEnabled = canSendCode
        sendButton.titleLabel?.alpha = model.isSendingSMS ? 0 : 1
        if model.isSendingSMS { sendSpinner.startAnimating() } else { sendSpinner.stopAnimating() }

        if let error = model.smsError {
            errorLabel.text = error
            errorLabel.isHidden = false
        } else {
            errorLabel.text = nil
            errorLabel.isHidden = true
        }

        let ready = smsFormReady
        loginControl.backgroundColor = ready ? AppThemeUI.brand : AppThemeUI.surface
        loginLabel.textColor = ready ? .white : Self.disabledTextColor
        loginSpinner.color = ready ? .white : Self.disabledTextColor
        if model.isLoggingInSMS { loginSpinner.startAnimating() } else { loginSpinner.stopAnimating() }
        let enabled = canLogin
        loginControl.isUserInteractionEnabled = enabled
        loginControl.accessibilityTraits = enabled ? .button : [.button, .notEnabled]
    }

    // MARK: 观察与同步

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.loginNotice
            _ = self.model.accounts
            _ = self.model.activeAccount?.mid
            _ = self.model.loginState
            _ = self.model.qrPayload
            _ = self.model.smsPhone
            _ = self.model.smsCode
            _ = self.model.smsCaptchaKey
            _ = self.model.smsCooldown
            _ = self.model.isSendingSMS
            _ = self.model.isLoggingInSMS
            _ = self.model.smsError
            _ = self.model.smsCaptchaChallenge
        }, onChange: { [weak self] in
            self?.armModel()
            self?.apply()
        })
    }

    private func apply() {
        // 提示
        noticeLabel.text = model.loginNotice
        noticeLabel.isHidden = model.loginNotice == nil

        // 已登录账号
        let accounts = model.accounts
        let active = model.activeAccount
        let accountKey = accounts.map {
            "\($0.mid)|\($0.displayName)|\($0.active ?? false)|\($0.avatarURL?.absoluteString ?? "")"
        }.joined(separator: "~") + "|active:\(active?.mid ?? 0)"
        if accountKey != accountSignature {
            accountSignature = accountKey
            rebuildAccounts(accounts: accounts, active: active)
        }
        accountHost.isHidden = accounts.isEmpty
        divider.isHidden = accounts.isEmpty

        // 表单显隐
        let showForm = accounts.isEmpty || isAddingAccount
        modeHost.isHidden = !showForm
        phoneHost.isHidden = !(showForm && mode == .phone)
        qrHost.isHidden = !(showForm && mode == .qr)
        addAccountHost.isHidden = !(!accounts.isEmpty && !isAddingAccount)
        phonePill.setPillSelected(mode == .phone)
        qrPill.setPillSelected(mode == .qr)

        applyPhone()

        if qrHost.isHidden {
            qrSignature = "\u{0}"
        } else {
            applyQR(accountsEmpty: accounts.isEmpty)
        }

        syncPolling()
        applyCaptcha()
    }

    // MARK: 二维码轮询

    private func syncPolling() {
        let code = model.qrPayload?.authCode
        guard code != polledAuthCode else { return }
        pollTask?.cancel()
        pollTask = nil
        polledAuthCode = code
        guard let payload = model.qrPayload else { return }
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if Task.isCancelled { return }
                guard let self else { return }
                guard self.model.qrPayload?.authCode == payload.authCode else { return }
                let result = await self.model.pollQRLogin()
                switch result {
                case .waiting, .scanned:
                    continue
                case .expired, .success, .failed:
                    return
                }
            }
        }
    }

    // MARK: 极验验证

    private func applyCaptcha() {
        if let challenge = model.smsCaptchaChallenge {
            let signature = "\(challenge.gt)|\(challenge.challenge)|\(challenge.token)"
            guard presentedGeetest == nil, signature != presentedCaptchaSignature else { return }
            let presenter = presentingHost ?? self
            guard presenter.view.window != nil, presenter.presentedViewController == nil else { return }
            let geetest = GeetestCaptchaViewController(
                challenge: challenge,
                onSuccess: { [weak self] validate, seccode in
                    guard let self else { return }
                    self.presentedGeetest = nil
                    self.presentedCaptchaSignature = nil
                    Task { await self.model.completeSMSCaptcha(validate: validate, seccode: seccode) }
                },
                onCancel: { [weak self] in
                    guard let self else { return }
                    self.presentedGeetest = nil
                    self.presentedCaptchaSignature = nil
                    self.model.cancelSMSCaptcha()
                }
            )
            presentedGeetest = geetest
            presentedCaptchaSignature = signature
            presenter.present(geetest, animated: true)
        } else {
            presentedCaptchaSignature = nil
            if let geetest = presentedGeetest {
                presentedGeetest = nil
                geetest.dismiss(animated: true)
            }
        }
    }
}
