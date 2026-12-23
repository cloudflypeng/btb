import UIKit

/// 专栏排行榜行（`MobileArticleRankRow` 的 UIKit 版）：
/// 名次（前 3 品牌色）+ 标题两行 + 摘要两行 + 作者/日期/数据 + 右侧 106×68 封面。
final class ArticleRankRowView: ActionControl {
    private static let rankFont: UIFont = {
        let base = UIFont.systemFont(ofSize: 15, weight: .bold)
        let descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
        return UIFont(descriptor: descriptor, size: 15)
    }()

    init(article: ArticleRankItem, rank: Int, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: true, onTap: onTap)
        isAccessibilityElement = true
        accessibilityLabel = article.title
        accessibilityTraits = .button

        let rankLabel = UILabel(
            text: "\(rank)",
            font: Self.rankFont,
            color: rank <= 3 ? AppThemeUI.brand : AppThemeUI.tertiary
        )
        rankLabel.setContentHuggingPriority(.required, for: .horizontal)
        rankLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        rankLabel.isUserInteractionEnabled = false

        let rankBox = UIView()
        rankBox.translatesAutoresizingMaskIntoConstraints = false
        rankBox.isUserInteractionEnabled = false
        rankBox.addSubview(rankLabel)
        NSLayoutConstraint.activate([
            rankBox.widthAnchor.constraint(equalToConstant: 24),
            rankLabel.leadingAnchor.constraint(equalTo: rankBox.leadingAnchor),
            rankLabel.trailingAnchor.constraint(lessThanOrEqualTo: rankBox.trailingAnchor),
            rankLabel.topAnchor.constraint(equalTo: rankBox.topAnchor, constant: 2),
            rankLabel.bottomAnchor.constraint(equalTo: rankBox.bottomAnchor),
        ])

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 5
        textStack.isUserInteractionEnabled = false

        let titleLabel = UILabel(
            text: article.title,
            font: AppleUI.font(size: 14.5, weight: .semibold),
            color: AppThemeUI.text,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        textStack.addArrangedSubview(titleLabel)

        if !article.summaryText.isEmpty {
            let summaryLabel = UILabel(
                text: article.summaryText,
                font: AppleUI.font(size: 12, weight: .regular),
                color: AppThemeUI.secondary,
                lines: 2
            )
            summaryLabel.lineBreakMode = .byTruncatingTail
            textStack.addArrangedSubview(summaryLabel)
        }

        let meta = [article.authorName, article.publishedText, article.statsText]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        let metaLabel = UILabel(
            text: meta,
            font: AppleUI.font(size: 11, weight: .regular),
            color: AppThemeUI.tertiary,
            lines: 1
        )
        metaLabel.lineBreakMode = .byTruncatingTail
        textStack.addArrangedSubview(metaLabel)

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 12
        row.isUserInteractionEnabled = false
        row.addArrangedSubview(rankBox)
        row.addArrangedSubview(textStack)
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        if let cover = article.coverURL {
            let coverView = RemoteImageView()
            coverView.setImage(url: cover)
            coverView.layer.cornerRadius = 8
            coverView.layer.cornerCurve = .continuous
            coverView.clipsToBounds = true
            coverView.isUserInteractionEnabled = false
            coverView.setContentHuggingPriority(.required, for: .horizontal)
            coverView.setContentCompressionResistancePriority(.required, for: .horizontal)
            NSLayoutConstraint.activate([
                coverView.widthAnchor.constraint(equalToConstant: 106),
                coverView.heightAnchor.constraint(equalToConstant: 68),
            ])
            row.addArrangedSubview(coverView)
        }

        addFilling(row, insets: UIEdgeInsets(top: 9, left: 0, bottom: 9, right: 0))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
