import UIKit

// MARK: - 设置项小工具

enum SettingsUI {
    static func valueLabel(_ text: String, numeric: Bool = false) -> UILabel {
        UILabel(
            text: text,
            font: numeric
                ? UIFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
                : UIFont.systemFont(ofSize: 12.5, weight: .medium),
            color: AppThemeUI.secondary
        )
    }

    static func storedInt(_ key: String, default fallback: Int) -> Int {
        guard UserDefaults.standard.object(forKey: key) != nil else { return fallback }
        return UserDefaults.standard.integer(forKey: key)
    }

    static func storedDouble(_ key: String, default fallback: Double) -> Double {
        guard let value = UserDefaults.standard.object(forKey: key) as? Double else { return fallback }
        return value
    }

    static func storedBool(_ key: String, default fallback: Bool) -> Bool {
        guard UserDefaults.standard.object(forKey: key) != nil else { return fallback }
        return UserDefaults.standard.bool(forKey: key)
    }

    static func storedString(_ key: String, default fallback: String) -> String {
        UserDefaults.standard.string(forKey: key) ?? fallback
    }
}

// MARK: - 分隔线（左缩进 14，透明度 0.5）

final class SettingsDividerView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let line = UIView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.backgroundColor = AppThemeUI.divider
        line.alpha = 0.5
        addSubview(line)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 0.5),
            line.topAnchor.constraint(equalTo: topAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 分组

/// 设置分组：标题 16 semibold + 副标题 11 `secondary`，下面是圆角 10 的 grouped 卡片，行间自动插分隔线。
final class SettingsSectionView: UIStackView {
    init(title: String, subtitle: String? = nil, rows: [UIView]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .vertical
        alignment = .fill
        spacing = 8

        let header = UIStackView()
        header.axis = .vertical
        header.alignment = .fill
        header.spacing = 2
        header.isLayoutMarginsRelativeArrangement = true
        header.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 16, weight: .semibold), color: AppThemeUI.text)
        header.addArrangedSubview(titleLabel)
        if let subtitle, !subtitle.isEmpty {
            header.addArrangedSubview(UILabel(text: subtitle, font: .systemFont(ofSize: 11), color: AppThemeUI.secondary, lines: 0))
        }
        addArrangedSubview(header)

        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = AppThemeUI.surface
        card.layer.cornerRadius = AppleUI.Radius.group
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true

        let content = UIStackView()
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = 0
        content.translatesAutoresizingMaskIntoConstraints = false
        for (index, row) in rows.enumerated() {
            if index > 0 {
                content.addArrangedSubview(SettingsDividerView())
            }
            content.addArrangedSubview(row)
        }
        card.addFilling(content)
        addArrangedSubview(card)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 标准设置行（左标题 + 副标题，右控件）

/// 标准行：最小高 52、左右 14、上下 10；标题 13.5 medium `text`，副标题 11 `secondary`。
final class SettingsRowView: UIStackView {
    init(title: String, subtitle: String?, control: UIView? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .horizontal
        alignment = .center
        spacing = 12
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true

        let texts = UIStackView()
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = 2
        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 13.5, weight: .medium), color: AppThemeUI.text, lines: 0)
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        texts.addArrangedSubview(titleLabel)
        if let subtitle, !subtitle.isEmpty {
            let sub = UILabel(text: subtitle, font: .systemFont(ofSize: 11), color: AppThemeUI.secondary, lines: 0)
            sub.setContentCompressionResistancePriority(.required, for: .vertical)
            texts.addArrangedSubview(sub)
        }
        addArrangedSubview(texts)

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addArrangedSubview(spacer)

        if let control {
            control.translatesAutoresizingMaskIntoConstraints = false
            control.setContentHuggingPriority(.required, for: .horizontal)
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
            addArrangedSubview(control)
        }
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 胶囊小按钮（MobileSettingsButtonStyle 的 UIKit 版）

final class SettingsCapsuleButton: UIButton {
    enum Style {
        case prominent
        case normal
        case destructive
    }

    init(title: String, style: Style, onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setTitle(title, for: .normal)
        titleLabel?.font = .systemFont(ofSize: 12, weight: .medium)
        let foreground: UIColor
        let background: UIColor
        switch style {
        case .prominent:
            foreground = AppThemeUI.selectedText
            background = AppThemeUI.selected
        case .normal:
            foreground = AppThemeUI.text
            background = AppThemeUI.chip
        case .destructive:
            foreground = AppThemeUI.brand
            background = AppThemeUI.chip
        }
        setTitleColor(foreground, for: .normal)
        backgroundColor = background
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        heightAnchor.constraint(equalToConstant: 28).isActive = true
        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : 1 }
    }

    /// 视觉高 28，热区扩到 44。
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: 0, dy: -8).contains(point)
    }
}

// MARK: - 菜单选择钮（Picker .menu 的 UIKit 版）

final class SettingsMenuButton: UIButton {
    private var values: [String]
    private var labels: [String]
    private var selectedIndex: Int
    private let onSelect: (Int) -> Void

    init(values: [String], labels: [String]? = nil, selectedIndex: Int, onSelect: @escaping (Int) -> Void) {
        self.values = values
        self.labels = labels ?? values
        self.selectedIndex = min(max(selectedIndex, 0), max(values.count - 1, 0))
        self.onSelect = onSelect
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        showsMenuAsPrimaryAction = true
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 视觉高约 31，热区扩到 44，行高保持 52。
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: 0, dy: -8).contains(point)
    }

    private func apply() {
        var config = UIButton.Configuration.plain()
        config.title = labels.isEmpty ? "" : labels[selectedIndex]
        config.image = UIImage(
            systemName: "chevron.up.chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        )
        config.imagePlacement = .trailing
        config.imagePadding = 4
        config.baseForegroundColor = AppThemeUI.secondary
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 0)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
            return out
        }
        configuration = config

        let actions = values.indices.map { index in
            UIAction(title: labels[index], state: index == selectedIndex ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.selectedIndex = index
                self.apply()
                self.onSelect(index)
            }
        }
        menu = UIMenu(children: actions)
    }
}

// MARK: - 分段选择（默认编码 HEVC / AVC）

final class SettingsCodecSegmentedControl: UISegmentedControl {
    init(codec: String, onChange: @escaping (String) -> Void) {
        super.init(items: ["HEVC", "AVC"])
        translatesAutoresizingMaskIntoConstraints = false
        selectedSegmentIndex = codec.lowercased() == "avc" ? 1 : 0
        addAction(UIAction { [weak self] _ in
            guard let self else { return }
            onChange(self.selectedSegmentIndex == 1 ? "avc" : "hevc")
        }, for: .valueChanged)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 128),
            heightAnchor.constraint(equalToConstant: 32),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 滑块行

final class SettingsSliderRowView: UIStackView {
    private let slider: UISlider
    private let valueLabel: UILabel
    private let format: (Double) -> String
    private let key: String
    private let onChange: ((Double) -> Void)?

    init(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        key: String,
        format: @escaping (Double) -> String,
        onChange: ((Double) -> Void)? = nil
    ) {
        self.slider = UISlider()
        self.valueLabel = UILabel(
            text: format(value),
            font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            color: AppThemeUI.secondary
        )
        self.format = format
        self.key = key
        self.onChange = onChange
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .vertical
        alignment = .fill
        spacing = 4
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 14)

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 13.5, weight: .medium), color: AppThemeUI.text)
        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        let header = UIStackView(arrangedSubviews: [titleLabel, spacer, valueLabel])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8
        addArrangedSubview(header)

        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        slider.value = Float(value)
        slider.minimumTrackTintColor = AppThemeUI.brand
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.addAction(UIAction { [weak self] _ in self?.handleChange() }, for: .valueChanged)
        addArrangedSubview(slider)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func handleChange() {
        let value = Double(slider.value)
        valueLabel.text = format(value)
        UserDefaults.standard.set(value, forKey: key)
        onChange?(value)
    }
}

// MARK: - 屏蔽词输入行

final class SettingsPaddedTextField: UITextField {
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

final class SettingsBlockWordsRowView: UIStackView, UITextFieldDelegate {
    private let textField = SettingsPaddedTextField()

    init(key: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .vertical
        alignment = .fill
        spacing = 8
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)

        let titleLabel = UILabel(text: "屏蔽词", font: .systemFont(ofSize: 13.5, weight: .medium), color: AppThemeUI.text)
        let subtitle = UILabel(
            text: "命中任一关键词的弹幕会被隐藏，用逗号分隔。",
            font: .systemFont(ofSize: 11),
            color: AppThemeUI.secondary,
            lines: 0
        )

        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.font = .systemFont(ofSize: 13)
        textField.textColor = AppThemeUI.text
        textField.tintColor = AppThemeUI.brand
        textField.backgroundColor = AppThemeUI.chip
        textField.layer.cornerRadius = 10
        textField.layer.cornerCurve = .continuous
        textField.text = UserDefaults.standard.string(forKey: key) ?? ""
        textField.attributedPlaceholder = NSAttributedString(
            string: "例如：剧透, 打卡",
            attributes: [
                .font: UIFont.systemFont(ofSize: 13),
                .foregroundColor: AppThemeUI.placeholder,
            ]
        )
        textField.returnKeyType = .done
        textField.autocorrectionType = .no
        textField.autocapitalizationType = .none
        textField.delegate = self
        textField.addAction(UIAction { [weak textField] _ in
            UserDefaults.standard.set(textField?.text ?? "", forKey: key)
        }, for: .editingChanged)
        textField.heightAnchor.constraint(equalToConstant: 38).isActive = true

        addArrangedSubview(titleLabel)
        addArrangedSubview(subtitle)
        addArrangedSubview(textField)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

// MARK: - 图片缓存行（BtbCacheSettingsRow 的 UIKit 版）

final class SettingsBorderedButton: UIButton {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setTitle(title, for: .normal)
        titleLabel?.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        setTitleColor(AppThemeUI.text, for: .normal)
        setTitleColor(AppThemeUI.secondary, for: .disabled)
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        heightAnchor.constraint(equalToConstant: 32).isActive = true
        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateBorder()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateBorder()
    }

    private func updateBorder() {
        layer.borderColor = AppThemeUI.divider.resolvedColor(with: traitCollection).cgColor
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : (isEnabled ? 1 : 0.4) }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.4 }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: 0, dy: -6).contains(point)
    }
}

final class SettingsCacheRowView: UIStackView {
    private var actionButton: SettingsBorderedButton!
    private var bytes: Int?
    private var isClearing = false

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .horizontal
        alignment = .center
        spacing = 12
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)

        let texts = UIStackView()
        texts.axis = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        texts.addArrangedSubview(UILabel(text: "图片缓存", font: .systemFont(ofSize: 13.5, weight: .medium), color: AppThemeUI.text))
        texts.addArrangedSubview(UILabel(
            text: "封面与头像缓存，上限 200 MB，超出后自动清理最旧的文件。",
            font: .systemFont(ofSize: 11),
            color: AppThemeUI.secondary,
            lines: 0
        ))
        addArrangedSubview(texts)

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addArrangedSubview(spacer)

        let actionButton = SettingsBorderedButton(title: "清除 ", onTap: {})
        actionButton.setContentHuggingPriority(.required, for: .horizontal)
        actionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        actionButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            Task { await self.clear() }
        }, for: .touchUpInside)
        addArrangedSubview(actionButton)
        self.actionButton = actionButton
        updateButton()

        Task { [weak self] in
            await self?.refresh()
        }
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateButton() {
        let title: String
        if isClearing {
            title = "清理中…"
        } else if let bytes {
            title = "清除 \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))"
        } else {
            title = "清除 "
        }
        actionButton.setTitle(title, for: .normal)
        actionButton.isEnabled = !isClearing && bytes != 0
    }

    private func refresh() async {
        let value = await Task.detached(priority: .utility) {
            BtbImagePipeline.trimDisk()
            return BtbImagePipeline.diskUsageBytes()
        }.value
        bytes = value
        updateButton()
    }

    private func clear() async {
        isClearing = true
        updateButton()
        BtbImageCache.shared.clearMemory()
        await Task.detached(priority: .utility) {
            BtbImagePipeline.clearDisk()
            FeedCache.clear()
        }.value
        isClearing = false
        updateButton()
        await refresh()
    }
}

// MARK: - 账号行

final class SettingsBadgeView: UIView {
    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.chip
        layer.cornerRadius = 11
        layer.cornerCurve = .continuous
        let label = UILabel(text: text, font: .systemFont(ofSize: 11, weight: .semibold), color: AppThemeUI.secondary)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 22),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class SettingsAccountRowView: UIStackView {
    init(
        account: StoredAccount,
        isActive: Bool,
        onSwitch: @escaping () -> Void,
        onLogout: @escaping () -> Void
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .horizontal
        alignment = .center
        spacing = 12
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true

        let avatar = AvatarImageView(url: account.avatarURL, size: 34)

        let nameLabel = UILabel(
            text: account.displayName,
            font: .systemFont(ofSize: 13.5, weight: .medium),
            color: AppThemeUI.text
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let uidLabel = UILabel(
            text: "UID \(account.mid)",
            font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            color: AppThemeUI.secondary
        )
        let texts = UIStackView(arrangedSubviews: [nameLabel, uidLabel])
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = 2
        texts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        addArrangedSubview(avatar)
        addArrangedSubview(texts)

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addArrangedSubview(spacer)

        if isActive {
            addArrangedSubview(SettingsBadgeView(text: "当前"))
            addArrangedSubview(SettingsCapsuleButton(title: "退出", style: .destructive, onTap: onLogout))
        } else {
            addArrangedSubview(SettingsCapsuleButton(title: "切换", style: .normal, onTap: onSwitch))
        }

    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 隐私说明

final class SettingsPrivacyRowView: UIStackView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        axis = .vertical
        alignment = .fill
        spacing = 6
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)

        addArrangedSubview(UILabel(text: "隐私", font: .systemFont(ofSize: 13.5, weight: .medium), color: AppThemeUI.text))
        addArrangedSubview(UILabel(
            text: "登录 Cookie、access key 与观看记录只写入本机数据目录，不会发送给 BTB 以外的任何服务。下载内容仅保存在本机，播放不会上传本地文件。",
            font: .systemFont(ofSize: 11.5),
            color: AppThemeUI.secondary,
            lines: 0
        ))
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
