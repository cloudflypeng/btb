import UIKit

// MARK: - 评论页底部输入条

/// 独立评论页的底部输入条（批次四规格 §1.4）：
/// 36 高、圆角 18 的次级面输入框 + 品牌粉发送图标。
/// 空内容时发送图标 0.3 透明且不可点；有内容时全不透明。
/// 未登录时整条换成次级面胶囊「登录后评论」。
final class CommentPageInputBar: UIView {

    var onTextChange: ((String) -> Void)?
    var onSend: (() -> Void)?
    var onLogin: (() -> Void)?
    var onCancelReply: (() -> Void)?

    /// 输入条本体高度（不含安全区）。
    static let contentHeight: CGFloat = 52

    private let hairline = UIView()
    private let field = UIView()
    private let textField = UITextField()
    private let cancelButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .custom)
    private let sendIcon = UIImageView()
    private let loginButton = UIButton(type: .custom)

    private var replyTarget: VideoComment?
    private var isPosting = false

    // MARK: 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.background
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func applyPlayerStyle() {
        backgroundColor = PlayerPalette.surface
        hairline.isHidden = true
        loginButton.setTitleColor(.white, for: .normal)
        loginButton.backgroundColor = PlayerPalette.control
        field.backgroundColor = PlayerPalette.control
        textField.tintColor = PlayerPalette.accent
        sendIcon.tintColor = PlayerPalette.accent
    }

    private func build() {
        // 上沿一条发丝线。
        hairline.translatesAutoresizingMaskIntoConstraints = false
        hairline.backgroundColor = AppleUI.Role.hairline
        addSubview(hairline)

        // 输入框：次级面 + 圆角 18 + 高 36。
        field.translatesAutoresizingMaskIntoConstraints = false
        field.backgroundColor = AppleUI.Role.surface2
        field.layer.cornerRadius = 18
        field.layer.cornerCurve = .continuous
        addSubview(field)

        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.font = AppleUI.font(size: 15, weight: .regular)
        textField.textColor = AppleUI.Role.textPrimary
        textField.tintColor = AppleUI.Role.brand
        textField.placeholder = PlayerCopy.commentInputPlaceholder
        textField.returnKeyType = .send
        textField.delegate = self
        textField.addTarget(self, action: #selector(handleEditingChanged), for: .editingChanged)
        textField.accessibilityLabel = PlayerCopy.commentInputLabel
        field.addSubview(textField)

        // 取消回复（回复态才出现）。
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.setImage(
            UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)),
            for: .normal
        )
        cancelButton.tintColor = AppleUI.Role.textTertiary
        cancelButton.isHidden = true
        cancelButton.accessibilityLabel = "取消回复"
        cancelButton.addAction(UIAction { [weak self] _ in self?.onCancelReply?() }, for: .touchUpInside)
        field.addSubview(cancelButton)

        // 发送：品牌粉图标（空内容 0.3 透明不可点）。
        sendButton.translatesAutoresizingMaskIntoConstraints = false
        sendButton.addAction(UIAction { [weak self] _ in self?.onSend?() }, for: .touchUpInside)
        sendButton.accessibilityLabel = PlayerCopy.commentSend
        addSubview(sendButton)

        sendIcon.translatesAutoresizingMaskIntoConstraints = false
        sendIcon.image = UIImage(
            systemName: "arrow.up.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .semibold)
        )
        sendIcon.tintColor = AppleUI.Role.brand
        sendIcon.contentMode = .scaleAspectFit
        sendIcon.isUserInteractionEnabled = false
        sendButton.addSubview(sendIcon)

        // 未登录：次级面胶囊「登录后评论」。
        loginButton.translatesAutoresizingMaskIntoConstraints = false
        loginButton.setTitle("登录后评论", for: .normal)
        loginButton.setTitleColor(AppleUI.Role.textSecondary, for: .normal)
        loginButton.titleLabel?.font = AppleUI.font(size: 15, weight: .regular)
        loginButton.backgroundColor = AppleUI.Role.surface2
        loginButton.layer.cornerRadius = 18
        loginButton.layer.cornerCurve = .continuous
        loginButton.isHidden = true
        loginButton.addAction(UIAction { [weak self] _ in self?.onLogin?() }, for: .touchUpInside)
        loginButton.accessibilityLabel = "登录后评论"
        addSubview(loginButton)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.contentHeight),

            hairline.topAnchor.constraint(equalTo: topAnchor),
            hairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 0.5),

            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            field.topAnchor.constraint(equalTo: hairline.bottomAnchor, constant: 8),
            field.heightAnchor.constraint(equalToConstant: 36),
            field.trailingAnchor.constraint(equalTo: sendButton.leadingAnchor, constant: -8),

            sendButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            sendButton.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 32),
            sendButton.heightAnchor.constraint(equalToConstant: 32),

            sendIcon.centerXAnchor.constraint(equalTo: sendButton.centerXAnchor),
            sendIcon.centerYAnchor.constraint(equalTo: sendButton.centerYAnchor),
            sendIcon.widthAnchor.constraint(equalToConstant: 24),
            sendIcon.heightAnchor.constraint(equalToConstant: 24),

            cancelButton.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 8),
            cancelButton.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            cancelButton.widthAnchor.constraint(equalToConstant: 26),
            cancelButton.heightAnchor.constraint(equalToConstant: 26),

            textField.leadingAnchor.constraint(equalTo: cancelButton.trailingAnchor, constant: 2),
            textField.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -12),
            textField.centerYAnchor.constraint(equalTo: field.centerYAnchor),

            loginButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            loginButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            loginButton.topAnchor.constraint(equalTo: hairline.bottomAnchor, constant: 8),
            loginButton.heightAnchor.constraint(equalToConstant: 36),
        ])
    }

    // MARK: 状态

    /// 刷新输入条（登录态 / 回复目标 / 发送中状态）。
    func update(loggedIn: Bool, replyTarget: VideoComment?, isPosting: Bool) {
        self.replyTarget = replyTarget
        self.isPosting = isPosting

        field.isHidden = !loggedIn
        sendButton.isHidden = !loggedIn
        loginButton.isHidden = loggedIn

        let replying = replyTarget != nil
        cancelButton.isHidden = !replying
        textField.placeholder = replying
            ? "回复 \(replyTarget?.author ?? "")"
            : PlayerCopy.commentInputPlaceholder
        refreshSendState()
    }

    /// 设置输入框文字。
    func setText(_ text: String) {
        textField.text = text
        refreshSendState()
    }

    /// 当前输入文字。
    var text: String {
        textField.text ?? ""
    }

    /// 聚焦输入框。
    func focusInput() {
        textField.becomeFirstResponder()
    }

    /// 收起键盘。
    func dismissKeyboard() {
        textField.resignFirstResponder()
    }

    private var canSend: Bool {
        let text = textField.text ?? ""
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func refreshSendState() {
        let enabled = canSend && !isPosting
        sendButton.isEnabled = enabled
        sendIcon.alpha = enabled ? 1 : 0.3
    }

    @objc private func handleEditingChanged() {
        refreshSendState()
        onTextChange?(textField.text ?? "")
    }
}

extension CommentPageInputBar: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard canSend else { return false }
        onSend?()
        return false
    }
}

// MARK: - 排序分段

/// 评论页顶部的系统分段控件（推荐 / 按时间，高 32）。
final class CommentSortSegmentView: UIView {
    var onChange: ((Int) -> Void)?

    private let segment = UISegmentedControl(items: ["推荐", "按时间"])

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        segment.translatesAutoresizingMaskIntoConstraints = false
        segment.selectedSegmentIndex = 0
        segment.selectedSegmentTintColor = AppleUI.Role.brand
        segment.setTitleTextAttributes([
            .foregroundColor: AppleUI.Role.onBrand,
            .font: AppleUI.font(size: 13, weight: .semibold),
        ], for: .selected)
        segment.setTitleTextAttributes([
            .foregroundColor: AppleUI.Role.textSecondary,
            .font: AppleUI.font(size: 13, weight: .regular),
        ], for: .normal)
        segment.addTarget(self, action: #selector(handleChange), for: .valueChanged)
        segment.accessibilityLabel = "评论排序"
        addSubview(segment)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            segment.topAnchor.constraint(equalTo: topAnchor),
            segment.bottomAnchor.constraint(equalTo: bottomAnchor),
            segment.leadingAnchor.constraint(equalTo: leadingAnchor),
            segment.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 同步选中项（不触发回调）。
    func setSelected(_ index: Int) {
        guard segment.selectedSegmentIndex != index else { return }
        segment.selectedSegmentIndex = index
    }

    @objc private func handleChange() {
        onChange?(segment.selectedSegmentIndex)
    }
}
