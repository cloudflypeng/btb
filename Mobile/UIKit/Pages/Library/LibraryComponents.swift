import UIKit

// MARK: - 登录门槛容器（MobileLoginPrompt 的 UIKit 版）

/// 整屏可滚动的登录引导：内容垂直居中，登录按钮走 `model.presentLogin()`。
final class LibraryLoginPromptView: UIView {
    private let scrollView = UIScrollView()
    private let container = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        addSubview(scrollView)

        container.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(container)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            container.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            container.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            container.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            container.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            container.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String, message: String, onLogin: @escaping () -> Void) {
        container.subviews.forEach { $0.removeFromSuperview() }
        let gate = LoginGateView(
            icon: "person.crop.circle",
            title: title,
            message: message,
            onLogin: onLogin
        )
        container.addSubview(gate)
        NSLayoutConstraint.activate([
            gate.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            gate.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            gate.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            gate.topAnchor.constraint(greaterThanOrEqualTo: container.topAnchor, constant: 20),
            gate.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -20),
        ])
    }
}

// MARK: - 加载中

/// 顶部留白 50 的居中转圈（ProgressView().padding(.top, 50) 的 UIKit 版）。
final class LibraryLoadingView: UIView {
    init(tint: UIColor? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        if let tint { spinner.color = tint }
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.topAnchor.constraint(equalTo: topAnchor, constant: 50),
            spinner.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 空态文案

/// 媒体库小空态：图标 30 light tertiary + 标题 14 semibold，上下各 60（我的投稿 / 历史 / 稍后再看）。
final class LibraryEmptyHintView: UIView {
    init(icon: String, title: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = UIImageView(image: UIImage(
            systemName: icon,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 30, weight: .light)
        ))
        iconView.tintColor = AppThemeUI.tertiary
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 34),
            iconView.heightAnchor.constraint(equalToConstant: 32),
        ])

        let label = UILabel(text: title, font: .systemFont(ofSize: 14, weight: .semibold), color: AppThemeUI.text, alignment: .center)

        let stack = UIStackView(arrangedSubviews: [iconView, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 60),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -60),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 居中一句提示（收藏夹空态 / UP 空间空态）。
final class LibraryCenteredTextHintView: UIView {
    init(text: String, topPadding: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let label = UILabel(text: text, font: .systemFont(ofSize: 13), color: AppThemeUI.secondary, lines: 0, alignment: .center)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.topAnchor.constraint(equalTo: topAnchor, constant: topPadding),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 历史记录暂停条

/// 「历史记录已暂停」chip 条：高 36、圆角 10、chip 底、12 secondary。
final class LibraryPausedBannerView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.chip
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous

        let icon = UIImageView(image: UIImage(
            systemName: "pause.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        ))
        icon.tintColor = AppThemeUI.secondary
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel(text: "历史记录已暂停", font: .systemFont(ofSize: 12), color: AppThemeUI.secondary)
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(icon)
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 15),
            icon.heightAnchor.constraint(equalToConstant: 15),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 可点行容器

/// 整行可点：`hitTest` 固定返回自己，子视图不抢触摸（与 SwiftUI Button + plain 一致）。
class LibraryRowControl: ActionControl {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }
}

// MARK: - 小胶囊标签

/// 关注列表 / UP 空间的小胶囊标签（高 16 / 18、圆角 = 高一半、左右内边 6 / 7）。
final class LibraryBadgeView: UIView {
    init(
        text: String,
        font: UIFont,
        textColor: UIColor,
        background: UIColor,
        height: CGFloat = 16,
        horizontalPadding: CGFloat = 6
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = background
        layer.cornerRadius = height / 2
        layer.cornerCurve = .continuous

        let label = UILabel(text: text, font: font, color: textColor)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: height),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontalPadding),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontalPadding),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 收藏夹多选栏的胶囊按钮（高 34、左右内边 16、13 semibold）。
final class LibraryCapsuleButton: ActionControl {
    enum Style {
        case brand
        case chip
    }

    private let label = UILabel()

    init(title: String, style: Style, onTap: (() -> Void)? = nil) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        backgroundColor = style == .brand ? AppThemeUI.brand : AppThemeUI.chip
        layer.cornerRadius = 17
        layer.cornerCurve = .continuous

        label.text = title
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = style == .brand ? .white : AppThemeUI.text
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 34),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 内容签名

enum LibrarySignature {
    static func videos(_ list: [VideoItem]) -> String {
        list.map {
            "\($0.bvid)#\($0.title)#\($0.ownerName)#\($0.viewCount)#\($0.danmakuCount)#\($0.durationText)#\($0.coverURL?.absoluteString ?? "")"
        }.joined(separator: "|")
    }

    static func folders(_ list: [FavFolder]) -> String {
        list.map {
            "\($0.id)#\($0.title)#\($0.count)#\($0.isPrivate)#\($0.isDefault)#\($0.coverURL?.absoluteString ?? "")"
        }.joined(separator: "|")
    }
}
