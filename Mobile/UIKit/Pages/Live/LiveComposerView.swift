import UIKit

/// 直播间底部输入栏（`MobileLiveComposer` 的 UIKit 版）：
/// 已登录：弹幕输入框 + 发送圆钮；未登录：「登录后参与互动」。
final class LiveComposerView: UIView, UITextFieldDelegate {
    private let model: AppModel
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let accountRow = UIView()
    private let field = UITextField()
    private let sendControl = ActionControl(pressScale: 0.94, haptic: true)
    private let sendCircle = UIView()
    private let sendGlyph = UIImageView()
    private let sendSpinner = UIActivityIndicatorView(style: .medium)
    private let loginControl = LiveWideCapsuleButton(pressScale: 0.98, haptic: true)
    private let loginLabel = UILabel()

    init(model: AppModel) {
        self.model = model
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
        armModel()
        applyModel()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 构建

    private func build() {
        addFilling(blur)

        // 已登录：输入框 + 发送
        accountRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(accountRow)

        field.translatesAutoresizingMaskIntoConstraints = false
        field.font = .systemFont(ofSize: 13)
        field.textColor = AppThemeUI.text
        field.backgroundColor = AppThemeUI.chip
        field.layer.cornerRadius = 18
        field.layer.cornerCurve = .continuous
        field.returnKeyType = .send
        field.delegate = self
        field.clearButtonMode = .never
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 36))
        field.leftViewMode = .always
        field.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 36))
        field.rightViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: "发送弹幕…",
            attributes: [
                .font: UIFont.systemFont(ofSize: 13),
                .foregroundColor: AppThemeUI.tertiary,
            ]
        )
        field.addTarget(self, action: #selector(editingChanged), for: .editingChanged)
        accountRow.addSubview(field)

        sendControl.translatesAutoresizingMaskIntoConstraints = false
        sendControl.onTap = { [weak self] in self?.send() }
        sendControl.isAccessibilityElement = true
        sendControl.accessibilityLabel = "发送弹幕"
        sendControl.accessibilityTraits = .button
        accountRow.addSubview(sendControl)

        sendCircle.translatesAutoresizingMaskIntoConstraints = false
        sendCircle.isUserInteractionEnabled = false
        sendCircle.backgroundColor = AppThemeUI.brand
        sendCircle.layer.cornerRadius = 18
        sendControl.addSubview(sendCircle)

        sendGlyph.image = UIImage(
            systemName: "paperplane.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        sendGlyph.tintColor = .white
        sendGlyph.contentMode = .scaleAspectFit
        sendGlyph.translatesAutoresizingMaskIntoConstraints = false
        sendCircle.addSubview(sendGlyph)

        sendSpinner.color = .white
        sendSpinner.hidesWhenStopped = true
        sendSpinner.translatesAutoresizingMaskIntoConstraints = false
        sendCircle.addSubview(sendSpinner)

        NSLayoutConstraint.activate([
            accountRow.leadingAnchor.constraint(equalTo: leadingAnchor),
            accountRow.trailingAnchor.constraint(equalTo: trailingAnchor),
            accountRow.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            accountRow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            accountRow.heightAnchor.constraint(equalToConstant: 44),

            field.leadingAnchor.constraint(equalTo: accountRow.leadingAnchor, constant: 14),
            field.trailingAnchor.constraint(equalTo: sendControl.leadingAnchor, constant: -9),
            field.centerYAnchor.constraint(equalTo: accountRow.centerYAnchor),
            field.heightAnchor.constraint(equalToConstant: 36),

            sendControl.trailingAnchor.constraint(equalTo: accountRow.trailingAnchor, constant: -14),
            sendControl.centerYAnchor.constraint(equalTo: accountRow.centerYAnchor),
            sendControl.widthAnchor.constraint(equalToConstant: 44),
            sendControl.heightAnchor.constraint(equalToConstant: 44),

            sendCircle.centerXAnchor.constraint(equalTo: sendControl.centerXAnchor),
            sendCircle.centerYAnchor.constraint(equalTo: sendControl.centerYAnchor),
            sendCircle.widthAnchor.constraint(equalToConstant: 36),
            sendCircle.heightAnchor.constraint(equalToConstant: 36),

            sendGlyph.centerXAnchor.constraint(equalTo: sendCircle.centerXAnchor),
            sendGlyph.centerYAnchor.constraint(equalTo: sendCircle.centerYAnchor),
            sendSpinner.centerXAnchor.constraint(equalTo: sendCircle.centerXAnchor),
            sendSpinner.centerYAnchor.constraint(equalTo: sendCircle.centerYAnchor),
        ])

        // 未登录：登录后参与互动
        loginControl.translatesAutoresizingMaskIntoConstraints = false
        loginControl.backgroundColor = AppThemeUI.chip
        loginControl.layer.cornerRadius = 18
        loginControl.layer.cornerCurve = .continuous
        loginControl.onTap = { [weak self] in self?.model.presentLogin() }
        loginControl.isAccessibilityElement = true
        loginControl.accessibilityLabel = "登录后参与互动"
        loginControl.accessibilityTraits = .button
        addSubview(loginControl)

        loginLabel.text = "登录后参与互动"
        loginLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        loginLabel.textColor = AppThemeUI.secondary
        loginLabel.translatesAutoresizingMaskIntoConstraints = false
        loginLabel.isUserInteractionEnabled = false
        loginControl.addSubview(loginLabel)

        NSLayoutConstraint.activate([
            loginControl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            loginControl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            loginControl.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            loginControl.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            loginControl.heightAnchor.constraint(equalToConstant: 36),

            loginLabel.centerXAnchor.constraint(equalTo: loginControl.centerXAnchor),
            loginLabel.centerYAnchor.constraint(equalTo: loginControl.centerYAnchor),
        ])
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.hasAccount
            _ = self.model.isSendingLiveMessage
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let hasAccount = model.hasAccount
        accountRow.isHidden = !hasAccount
        loginControl.isHidden = hasAccount
        updateSendState()
    }

    private func updateSendState() {
        let sending = model.isSendingLiveMessage
        let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        sendControl.isEnabled = !text.isEmpty && !sending
        sendControl.alpha = sendControl.isEnabled ? 1 : 0.45
        sendGlyph.isHidden = sending
        if sending {
            sendSpinner.startAnimating()
        } else {
            sendSpinner.stopAnimating()
        }
    }

    // MARK: 发送

    private func send() {
        let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !model.isSendingLiveMessage else { return }
        field.text = ""
        updateSendState()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sent = await self.model.sendLiveMessage(text)
            if !sent, (self.field.text ?? "").isEmpty {
                self.field.text = text
            }
            self.updateSendState()
        }
    }

    @objc private func editingChanged() {
        updateSendState()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        send()
        return false
    }
}
