import UIKit

// MARK: - 推送列表行（MobilePushLandingView 的 UIKit 版）

/// 推送行：图标底 32×32（圆角 8、canvasAlt 底、18pt 蓝色图标）+ 标题 bodyMedium + 时间 meta
/// + 右侧 chevron；行高 64、左右内边 16。
final class PushLandingRowView: UIView {
    init(entry: PlaceholderData.PushEntry) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 64).isActive = true

        let iconBox = UIView()
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        iconBox.backgroundColor = BiliUI.canvasAlt
        iconBox.layer.cornerRadius = 8
        iconBox.layer.cornerCurve = .continuous
        let icon = UIImageView(image: UIImage(
            systemName: entry.symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
        ))
        icon.tintColor = BiliUI.blue
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(icon)
        NSLayoutConstraint.activate([
            iconBox.widthAnchor.constraint(equalToConstant: 32),
            iconBox.heightAnchor.constraint(equalToConstant: 32),
            icon.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
        ])

        let titleLabel = UILabel.bili(entry.title, .bodyMedium, color: BiliUI.ink)
        let timeLabel = UILabel.bili(entry.time, .meta, color: BiliUI.ink3)
        let textStack = UIStackView(arrangedSubviews: [titleLabel, timeLabel])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 3

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        ))
        chevron.tintColor = BiliUI.ink3
        chevron.contentMode = .scaleAspectFit

        let row = UIStackView(arrangedSubviews: [iconBox, textStack, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
        ])
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 推送页骨架

/// 推送页骨架：顶部 10pt 灰带 + 3 行（32×32 图标块 + 14 高 / 80×12 骨架条）。
final class PushLandingSkeletonView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let band = UIView()
        band.translatesAutoresizingMaskIntoConstraints = false
        band.backgroundColor = BiliUI.canvasAlt
        band.heightAnchor.constraint(equalToConstant: 10).isActive = true
        stack.addArrangedSubview(band)

        for _ in 0..<3 {
            let block = SkeletonBlockView(cornerRadius: 8)
            NSLayoutConstraint.activate([
                block.widthAnchor.constraint(equalToConstant: 32),
                block.heightAnchor.constraint(equalToConstant: 32),
            ])
            let bar1 = SkeletonBarView(height: 14)
            let bar2 = SkeletonBarView(width: 80, height: 12)
            let info = UIStackView(arrangedSubviews: [bar1, bar2])
            info.axis = .vertical
            info.alignment = .fill
            info.spacing = 8
            let row = UIStackView(arrangedSubviews: [block, info])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 10
            let host = UIView()
            host.translatesAutoresizingMaskIntoConstraints = false
            host.heightAnchor.constraint(equalToConstant: 64).isActive = true
            row.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(row)
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 16),
                row.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -16),
                row.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            ])
            stack.addArrangedSubview(host)
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
