import UIKit

/// 单条直播聊天消息（`MobileLiveChatRow` 的 UIKit 版）：醒目留言 / 礼物 / 进场 / 系统 / 弹幕。
final class LiveChatRowView: UIView {

    init(message: LiveChatMessage) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build(message)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build(_ message: LiveChatMessage) {
        switch message.kind {
        case .superChat:
            buildSuperChat(message)
        case .gift:
            buildGift(message)
        case .enter:
            buildEnter(message)
        case .system:
            buildSystem(message)
        case .danmaku:
            buildDanmaku(message)
        }
    }

    // MARK: 醒目留言

    private func buildSuperChat(_ message: LiveChatMessage) {
        let wrapper = LiveGradientView(
            colors: [UIColor(hex: 0xFF6A00, alpha: 0.82), UIColor(hex: 0xFF2D55, alpha: 0.72)],
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: 1, y: 1)
        )
        wrapper.layer.cornerRadius = 9
        wrapper.layer.cornerCurve = .continuous
        wrapper.clipsToBounds = true

        let nameLabel = UILabel(
            text: message.userName,
            font: .systemFont(ofSize: 11.5, weight: .bold),
            color: .white
        )
        let topRow = UIStackView(arrangedSubviews: [nameLabel])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 6
        if let price = message.price {
            let pill = UIView()
            pill.translatesAutoresizingMaskIntoConstraints = false
            pill.backgroundColor = UIColor.white.withAlphaComponent(0.22)
            pill.layer.cornerRadius = 8
            let priceLabel = UILabel(
                text: "¥\(price)",
                font: .systemFont(ofSize: 9.5, weight: .bold),
                color: .white
            )
            pill.addSubview(priceLabel)
            NSLayoutConstraint.activate([
                priceLabel.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 5),
                priceLabel.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -5),
                priceLabel.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
                pill.heightAnchor.constraint(equalToConstant: 16),
            ])
            topRow.addArrangedSubview(pill)
        }
        topRow.addArrangedSubview(UIView())

        let textLabel = UILabel(
            text: message.text,
            font: .systemFont(ofSize: 12, weight: .medium),
            color: .white,
            lines: 0
        )
        let stack = UIStackView(arrangedSubviews: [topRow, textLabel])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 9),
            stack.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -9),
            stack.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -9),
        ])
        addFilling(wrapper)
    }

    // MARK: 礼物

    private func buildGift(_ message: LiveChatMessage) {
        let pink = UIColor(hex: 0xFF6699)
        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.backgroundColor = pink.withAlphaComponent(0.10)
        wrapper.layer.cornerRadius = 7

        let icon = UIImageView(image: UIImage(
            systemName: "gift.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .regular)
        ))
        icon.tintColor = pink
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 12),
            icon.heightAnchor.constraint(equalToConstant: 12),
        ])

        let label = UILabel()
        label.numberOfLines = 0
        label.attributedText = liveAttributedText([
            (message.userName + " ", .systemFont(ofSize: 11.5, weight: .semibold), AppThemeUI.text),
            (message.text, .systemFont(ofSize: 11.5), pink),
        ])

        let row = UIStackView(arrangedSubviews: [icon, label, UIView()])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 5
        row.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 5),
            row.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -5),
            row.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -8),
        ])
        addFilling(wrapper)
    }

    // MARK: 进场

    private func buildEnter(_ message: LiveChatMessage) {
        let label = UILabel()
        label.numberOfLines = 0
        label.attributedText = liveAttributedText([
            (message.userName + " ", .systemFont(ofSize: 11, weight: .medium), AppThemeUI.secondary),
            (message.text, .systemFont(ofSize: 11), AppThemeUI.tertiary),
        ])
        addFilling(label)
    }

    // MARK: 系统

    private func buildSystem(_ message: LiveChatMessage) {
        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.backgroundColor = AppThemeUI.accent.withAlphaComponent(0.10)
        wrapper.layer.cornerRadius = 7

        let label = UILabel()
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        label.attributedText = liveAttributedText([
            (message.userName + " ", .systemFont(ofSize: 11, weight: .semibold), AppThemeUI.secondary),
            (message.text, .systemFont(ofSize: 11), AppThemeUI.accent),
        ])
        wrapper.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -5),
            label.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -8),
        ])
        addFilling(wrapper)
    }

    // MARK: 弹幕

    private func buildDanmaku(_ message: LiveChatMessage) {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 5
        row.isUserInteractionEnabled = false

        if let medalName = message.medalName, !medalName.isEmpty {
            let pill = UIView()
            pill.translatesAutoresizingMaskIntoConstraints = false
            pill.backgroundColor = AppThemeUI.brand.withAlphaComponent(0.10)
            pill.layer.cornerRadius = 7.5
            let medalLabel = UILabel(
                text: "\(medalName) \(message.medalLevel ?? 0)",
                font: .systemFont(ofSize: 8.5, weight: .semibold),
                color: AppThemeUI.brand
            )
            pill.addSubview(medalLabel)
            NSLayoutConstraint.activate([
                medalLabel.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 4),
                medalLabel.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -4),
                medalLabel.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
                pill.heightAnchor.constraint(equalToConstant: 15),
            ])
            pill.setContentHuggingPriority(.required, for: .horizontal)
            pill.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(pill)
        }

        let textColor: UIColor
        if let value = message.color, value > 0 {
            textColor = UIColor(hex: value)
        } else {
            textColor = AppThemeUI.text
        }
        let textLabel = UILabel()
        textLabel.numberOfLines = 0
        textLabel.attributedText = liveAttributedText([
            (message.userName + "：", .systemFont(ofSize: 11.5, weight: .medium), AppThemeUI.secondary),
            (message.text, .systemFont(ofSize: 12), textColor),
        ])
        textLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(textLabel)

        if message.isLocal {
            let sending = UILabel(
                text: "发送中",
                font: .systemFont(ofSize: 9),
                color: AppThemeUI.tertiary
            )
            sending.setContentHuggingPriority(.required, for: .horizontal)
            sending.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(sending)
        }

        addFilling(row)
    }
}

/// 聊天区空态：已连接但还没弹幕 / 正在连接弹幕。
final class LiveChatEmptyView: UIView {
    init(connected: Bool) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8

        if connected {
            let icon = UIImageView(image: UIImage(
                systemName: "bubble.left.and.bubble.right",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .light)
            ))
            icon.tintColor = AppThemeUI.tertiary
            icon.contentMode = .scaleAspectFit
            stack.addArrangedSubview(icon)
            stack.addArrangedSubview(UILabel(
                text: "暂无弹幕，稍等片刻",
                font: .systemFont(ofSize: 11.5),
                color: AppThemeUI.secondary
            ))
        } else {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = AppThemeUI.secondary
            spinner.startAnimating()
            stack.addArrangedSubview(spinner)
            stack.addArrangedSubview(UILabel(
                text: "正在连接弹幕…",
                font: .systemFont(ofSize: 11.5),
                color: AppThemeUI.secondary
            ))
        }

        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 44),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -44),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 直播间聊天列表（`MobileLiveChatList` 的 UIKit 版）：纵向消息流，新消息自动滚到底部。
final class LiveChatListView: UIView {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var signature = "\u{0}"
    private var lastCount = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.surface

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        addFilling(scrollView)

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -14),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -28),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func apply(messages: [LiveChatMessage], connected: Bool) {
        var next = connected ? "c|" : "d|"
        next += messages.map { "\($0.id)#\($0.isLocal ? 1 : 0)#\($0.text)" }.joined(separator: "\u{1F}")
        let countChanged = messages.count != lastCount
        lastCount = messages.count

        if next != signature {
            signature = next
            rebuild(messages: messages, connected: connected)
        }
        if countChanged, !messages.isEmpty {
            DispatchQueue.main.async { [weak self] in
                self?.scrollToBottom()
            }
        }
    }

    private func rebuild(messages: [LiveChatMessage], connected: Bool) {
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        if messages.isEmpty {
            stack.addArrangedSubview(LiveChatEmptyView(connected: connected))
        } else {
            for message in messages {
                stack.addArrangedSubview(LiveChatRowView(message: message))
            }
        }
    }

    func scrollToBottom() {
        layoutIfNeeded()
        let maxY = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
        scrollView.setContentOffset(CGPoint(x: 0, y: maxY), animated: false)
    }
}
