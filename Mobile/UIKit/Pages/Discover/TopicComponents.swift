import UIKit

// MARK: - 小工具

/// 话题页小图标：SF Symbol + 字号 + 颜色。
func topicSymbolView(_ name: String, pointSize: CGFloat, weight: UIImage.SymbolWeight, tint: UIColor) -> UIImageView {
    let view = UIImageView(image: UIImage(
        systemName: name,
        withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    ))
    view.tintColor = tint
    view.contentMode = .scaleAspectFit
    view.translatesAutoresizingMaskIntoConstraints = false
    view.isUserInteractionEnabled = false
    return view
}

/// 话题页标签工厂：`AppleUI.font(size:weight:)` + 可选段落行距；`lines == 0` 时自动换行。
func topicLabel(
    _ text: String,
    size: CGFloat,
    weight: UIFont.Weight,
    color: UIColor,
    lines: Int = 1,
    lineSpacing: CGFloat = 0,
    alignment: NSTextAlignment = .left
) -> UILabel {
    let label = UILabel()
    label.translatesAutoresizingMaskIntoConstraints = false
    label.numberOfLines = lines
    label.textAlignment = alignment
    let mode: NSLineBreakMode = lines == 0 ? .byWordWrapping : .byTruncatingTail
    label.lineBreakMode = mode
    let font = AppleUI.font(size: size, weight: weight)
    if lineSpacing > 0 {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.alignment = alignment
        paragraph.lineBreakMode = mode
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ])
    } else {
        label.text = text
        label.font = font
        label.textColor = color
    }
    label.isUserInteractionEnabled = false
    return label
}

/// 带内边距的标签小底框（时长角标 / 置顶徽标）。
func topicPaddedLabelBox(
    _ text: String,
    font: UIFont,
    color: UIColor,
    background: UIColor,
    radius: CGFloat,
    horizontalPad: CGFloat,
    verticalPad: CGFloat
) -> UIView {
    let box = UIView()
    box.translatesAutoresizingMaskIntoConstraints = false
    box.backgroundColor = background
    box.layer.cornerRadius = radius
    box.layer.cornerCurve = .continuous
    box.clipsToBounds = true
    box.isUserInteractionEnabled = false
    let label = UILabel(text: text, font: font, color: color)
    box.addSubview(label)
    NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: horizontalPad),
        label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -horizontalPad),
        label.topAnchor.constraint(equalTo: box.topAnchor, constant: verticalPad),
        label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -verticalPad),
    ])
    return box
}

// MARK: - 可点控件（.buttonStyle(.plain) 的 UIKit 版）

/// 话题页可点控件：按下时透明度 0.85 + 一次 light 触感；子视图不抢触摸。
class TopicTapControl: UIControl {
    var onTap: (() -> Void)?
    private let dimsOnPress: Bool
    private var hapticFired = false

    init(dimsOnPress: Bool = true, onTap: (() -> Void)? = nil) {
        self.dimsOnPress = dimsOnPress
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTap() {
        onTap?()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }

    override var isHighlighted: Bool {
        didSet {
            guard dimsOnPress else { return }
            if isHighlighted {
                if !hapticFired {
                    hapticFired = true
                    MobileHaptics.light()
                }
            } else {
                hapticFired = false
            }
            alpha = isHighlighted ? 0.85 : 1
        }
    }
}

// MARK: - 居中转圈（ProgressView tinted brand）

/// 话题页加载转圈：品牌色，顶部留 `topPadding`。
final class TopicCenteredSpinnerView: UIView {
    init(topPadding: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = AppThemeUI.brand
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.topAnchor.constraint(equalTo: topAnchor, constant: topPadding),
            spinner.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 话题广场卡片（MobileTopicSquareCard 的 UIKit 版）

/// 话题广场卡片：`#` + 箭头 → 话题名 16 bold 两行 → 描述 11 两行 → 底部统计 10.5。
/// 圆角 12、内距 13、最小高 132；按序号取 6 套配色里的强调色。
final class TopicSquareCardView: TopicTapControl {
    private static let palettes: [UInt32] = [0xFF5A7A, 0x5B8CFF, 0xFFA24D, 0x43C6AC, 0x9D6BFF, 0x3EA6FF]

    init(topic: TopicSquareItem, paletteIndex: Int, onTap: @escaping () -> Void) {
        super.init(dimsOnPress: true, onTap: onTap)
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous

        let accent = UIColor(hex: Self.palettes[abs(paletteIndex) % Self.palettes.count])

        let hash = topicSymbolView("number", pointSize: 12, weight: .bold, tint: accent)
        let arrow = topicSymbolView("arrow.up.right", pointSize: 10, weight: .semibold, tint: AppThemeUI.tertiary)
        let topRow = UIStackView(arrangedSubviews: [hash, UIView(), arrow])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 0

        let nameLabel = topicLabel(topic.name, size: 16, weight: .bold, color: AppThemeUI.text, lines: 2)
        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .vertical)

        var rows: [UIView] = [topRow, nameLabel]
        if let description = topic.description, !description.isEmpty {
            rows.append(topicLabel(description, size: 11, weight: .regular, color: AppThemeUI.secondary, lines: 2))
        }
        rows.append(spacer)
        rows.append(topicLabel(topic.summaryText, size: 10.5, weight: .regular, color: AppThemeUI.tertiary, lines: 1))

        let stack = UIStackView(arrangedSubviews: rows)
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isUserInteractionEnabled = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 13),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -13),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -13),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 132),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "\(topic.name)，\(topic.summaryText)"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 话题广场双列网格

/// 两列话题卡网格：列距 10、行距 10；同一行两张卡等高。
final class TopicSquareGridView: UIView {
    init(items: [TopicSquareItem], onSelect: @escaping (TopicSquareItem) -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let grid = UIStackView()
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 10
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)

        var index = 0
        while index < items.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.spacing = 10
            row.distribution = .fillEqually

            let first = items[index]
            let firstCard = TopicSquareCardView(topic: first, paletteIndex: index) {
                onSelect(first)
            }
            row.addArrangedSubview(firstCard)
            index += 1

            if index < items.count {
                let second = items[index]
                let secondCard = TopicSquareCardView(topic: second, paletteIndex: index) {
                    onSelect(second)
                }
                row.addArrangedSubview(secondCard)
                index += 1
            } else {
                let blank = UIView()
                blank.translatesAutoresizingMaskIntoConstraints = false
                row.addArrangedSubview(blank)
            }
            grid.addArrangedSubview(row)
        }

        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: topAnchor),
            grid.leadingAnchor.constraint(equalTo: leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 话题详情头卡

/// 话题详情页头卡：彩色底（取话题 backColor，缺省品牌红）、圆角 16、内距 16、白字；
/// 标题 22 bold + 描述 12.5（白 86%）+ 右上刷新圆钮 + 底部统计（讨论 / 浏览 / 动态）。
final class TopicHeaderCardView: UIView {
    init(
        name: String,
        description: String?,
        discuss: Int?,
        view: Int?,
        dynamics: Int?,
        backColor: UIColor,
        isDetailLoading: Bool,
        isRefreshDisabled: Bool,
        onRefresh: @escaping () -> Void
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = backColor
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let titleLabel = topicLabel(name, size: 22, weight: .bold, color: .white, lines: 0)
        var textRows: [UIView] = [titleLabel]
        if let description {
            let descLabel = topicLabel(
                description,
                size: 12.5,
                weight: .regular,
                color: UIColor.white.withAlphaComponent(0.86),
                lines: 3
            )
            textRows.append(descLabel)
        }
        let textStack = UIStackView(arrangedSubviews: textRows)
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 5
        textStack.isUserInteractionEnabled = false

        let refreshButton = UIButton(type: .custom)
        refreshButton.translatesAutoresizingMaskIntoConstraints = false
        refreshButton.backgroundColor = UIColor.white.withAlphaComponent(0.14)
        refreshButton.layer.cornerRadius = 15
        refreshButton.clipsToBounds = true
        refreshButton.setImage(UIImage(
            systemName: "arrow.clockwise",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        ), for: .normal)
        refreshButton.tintColor = UIColor.white.withAlphaComponent(0.85)
        refreshButton.isEnabled = !isRefreshDisabled
        refreshButton.addAction(UIAction { _ in onRefresh() }, for: .touchUpInside)
        refreshButton.applyPlainPressFeedback()
        refreshButton.accessibilityLabel = "刷新"
        NSLayoutConstraint.activate([
            refreshButton.widthAnchor.constraint(equalToConstant: 30),
            refreshButton.heightAnchor.constraint(equalToConstant: 30),
        ])

        let topRow = UIStackView(arrangedSubviews: [textStack, refreshButton])
        topRow.axis = .horizontal
        topRow.alignment = .top
        topRow.spacing = 10
        topRow.isUserInteractionEnabled = true

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)

        var statViews: [UIView] = []
        if let discuss, discuss > 0 { statViews.append(Self.makeStat(title: "讨论", value: discuss)) }
        if let view, view > 0 { statViews.append(Self.makeStat(title: "浏览", value: view)) }
        if let dynamics, dynamics > 0 { statViews.append(Self.makeStat(title: "动态", value: dynamics)) }
        statViews.append(spacer)
        if isDetailLoading {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.color = .white
            spinner.startAnimating()
            statViews.append(spinner)
        }
        let statsRow = UIStackView(arrangedSubviews: statViews)
        statsRow.axis = .horizontal
        statsRow.alignment = .center
        statsRow.spacing = 14

        let stack = UIStackView(arrangedSubviews: [topRow, statsRow])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func makeStat(title: String, value: Int) -> UIView {
        let valueLabel = UILabel(text: MobileFormat.count(value), font: AppleUI.font(size: 12.5, weight: .semibold), color: .white)
        let titleLabel = UILabel(text: title, font: AppleUI.font(size: 10.5, weight: .regular), color: UIColor.white.withAlphaComponent(0.68))
        let row = UIStackView(arrangedSubviews: [valueLabel, titleLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 4
        row.isAccessibilityElement = true
        row.accessibilityLabel = "\(title) \(MobileFormat.count(value))"
        return row
    }
}

// MARK: - 单图（按原比例适配，最高 320）

/// 动态单图：宽度撑满、按原图比例定高（最高 320，超出按高度 320 居中高度、靠左）。
final class TopicAspectImageView: UIView {
    private let imageView = RemoteImageView()
    private let ratio: CGFloat
    private var heightConstraint: NSLayoutConstraint?

    init(url: URL?, ratio: CGFloat, cornerRadius: CGFloat) {
        self.ratio = ratio > 0 ? ratio : 16.0 / 9.0
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        backgroundColor = BiliUI.canvasAlt

        imageView.translatesAutoresizingMaskIntoConstraints = true
        imageView.setImage(url: url)
        addSubview(imageView)

        let height = heightAnchor.constraint(equalToConstant: 200)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 0 else { return }
        let naturalHeight = width / ratio
        let height = min(naturalHeight, 320)
        let imageWidth = naturalHeight > 320 ? 320 * ratio : width
        imageView.frame = CGRect(x: 0, y: 0, width: imageWidth, height: height)
        if let heightConstraint, abs(heightConstraint.constant - height) > 0.5 {
            heightConstraint.constant = height
        }
    }
}

/// 九宫格小图：正方形、圆角 6、裁剪填充。
@MainActor
private func topicSquareImageTile(url: URL?) -> UIView {
    let tile = RemoteImageView()
    tile.layer.cornerRadius = 6
    tile.layer.cornerCurve = .continuous
    tile.clipsToBounds = true
    tile.setImage(url: url)
    tile.heightAnchor.constraint(equalTo: tile.widthAnchor).isActive = true
    return tile
}

// MARK: - 动态图片网格（MobileDynamicImageGrid 的 UIKit 版）

/// 动态图片：单图按比例（圆角 8）；多图按最多 3 列方格（圆角 6、间距 4）。
final class TopicDynamicImageGridView: UIView {
    init(pictures: [DynamicPicture]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        if pictures.count == 1, let picture = pictures.first {
            let ratio: CGFloat
            if picture.width > 0, picture.height > 0 {
                ratio = CGFloat(picture.width) / CGFloat(picture.height)
            } else {
                ratio = 16.0 / 9.0
            }
            let single = TopicAspectImageView(url: picture.url, ratio: ratio, cornerRadius: 8)
            addFilling(single)
            return
        }

        let columns = max(1, min(pictures.count, 3))
        let grid = UIStackView()
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 4
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)

        var index = 0
        while index < pictures.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.spacing = 4
            row.distribution = .fillEqually
            for _ in 0..<columns {
                if index < pictures.count {
                    row.addArrangedSubview(topicSquareImageTile(url: pictures[index].url))
                    index += 1
                } else {
                    let blank = UIView()
                    blank.translatesAutoresizingMaskIntoConstraints = false
                    row.addArrangedSubview(blank)
                }
            }
            grid.addArrangedSubview(row)
        }

        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: topAnchor),
            grid.leadingAnchor.constraint(equalTo: leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 动态卡片（MobileDynamicCardView 的 UIKit 版）

/// 话题动态流：动态卡（头像 / 作者 / 时间 / 分享 → 正文 → 附件（视频 / 九图 / 番剧 / 直播 / 专栏）
/// → 转发引用 → 点赞 / 评论 / 转发操作条）。整卡可点；子控件各自响应。
final class TopicDynamicCardView: UIView, UIGestureRecognizerDelegate {
    private let card: DynamicCard
    private let onOpen: () -> Void
    private let onOpenVideo: (VideoItem) -> Void
    private let onComment: () -> Void
    private let onLike: () -> Void
    private let onShare: (URL) -> Void
    private let onOpenPGC: ((Int64) -> Void)?
    private let onOpenLive: ((DynamicLiveAttachment) -> Void)?
    private let avatarTap: (() -> Void)?

    init(
        card: DynamicCard,
        onOpen: @escaping () -> Void,
        onOpenUP: ((DynamicAuthor) -> Void)?,
        onOpenPGC: ((Int64) -> Void)?,
        onOpenLive: ((DynamicLiveAttachment) -> Void)?,
        onOpenVideo: @escaping (VideoItem) -> Void,
        onComment: @escaping () -> Void,
        onLike: @escaping () -> Void,
        onShare: @escaping (URL) -> Void
    ) {
        self.card = card
        self.onOpen = onOpen
        self.onOpenVideo = onOpenVideo
        self.onComment = onComment
        self.onLike = onLike
        self.onShare = onShare
        self.onOpenPGC = onOpenPGC
        self.onOpenLive = onOpenLive

        var avatarTap: (() -> Void)?
        if let pgc = card.attachment.pgc, let seasonID = Int64(pgc.seasonID), let onOpenPGC {
            avatarTap = { onOpenPGC(seasonID) }
        } else if let onOpenUP, card.author.mid != nil {
            avatarTap = { onOpenUP(card.author) }
        }
        self.avatarTap = avatarTap

        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        stack.addArrangedSubview(makeHeader())
        if !card.text.isEmpty {
            stack.addArrangedSubview(topicLabel(
                card.text,
                size: 14,
                weight: .regular,
                color: AppThemeUI.text,
                lines: 8,
                lineSpacing: 4
            ))
        }
        if let attachmentView = makeAttachment() {
            stack.addArrangedSubview(attachmentView)
        }
        if let orig = card.orig {
            stack.addArrangedSubview(makeQuote(orig))
        }
        stack.addArrangedSubview(makeActionBar())

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleCardTap))
        tap.delegate = self
        addGestureRecognizer(tap)

        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleCardTap() {
        onOpen()
    }

    /// 点在子控件（作者、分享、点赞、视频卡…）上时不触发整卡点击。
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var current = touch.view
        while let view = current, view !== self {
            if view is UIControl { return false }
            current = view.superview
        }
        return true
    }

    private var webURL: URL {
        URL(string: "https://t.bilibili.com/\(card.id)") ?? URL(string: "https://t.bilibili.com")!
    }

    // MARK: 头部

    private func makeHeader() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10

        let avatar = AvatarImageView(url: card.author.avatarURL, size: 38)
        if let avatarTap {
            let control = TopicTapControl(dimsOnPress: true, onTap: avatarTap)
            control.addFilling(avatar)
            NSLayoutConstraint.activate([
                control.widthAnchor.constraint(equalToConstant: 38),
                control.heightAnchor.constraint(equalToConstant: 38),
            ])
            control.isAccessibilityElement = true
            control.accessibilityLabel = card.author.name
            control.accessibilityTraits = .button
            row.addArrangedSubview(control)
        } else {
            row.addArrangedSubview(avatar)
        }

        let nameLabel = topicLabel(card.author.name, size: 13, weight: .semibold, color: AppThemeUI.text)
        let nameView: UIView
        if let avatarTap {
            let control = TopicTapControl(dimsOnPress: true, onTap: avatarTap)
            control.addFilling(nameLabel)
            nameView = control
        } else {
            nameView = nameLabel
        }
        let nameRow = UIStackView(arrangedSubviews: [nameView])
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 6
        if card.author.isTop {
            let badge = topicPaddedLabelBox(
                "置顶",
                font: AppleUI.font(size: 9.5, weight: .semibold),
                color: AppThemeUI.brand,
                background: AppThemeUI.brand.withAlphaComponent(0.12),
                radius: 8,
                horizontalPad: 5,
                verticalPad: 0
            )
            badge.heightAnchor.constraint(equalToConstant: 16).isActive = true
            nameRow.addArrangedSubview(badge)
        }
        nameRow.addArrangedSubview(UIView())

        var subViews: [UIView] = []
        if !card.author.pubAction.isEmpty {
            subViews.append(topicLabel(card.author.pubAction, size: 11, weight: .regular, color: AppThemeUI.secondary))
        }
        subViews.append(topicLabel(card.author.pubTime, size: 11, weight: .regular, color: AppThemeUI.tertiary))
        subViews.append(UIView())
        let subRow = UIStackView(arrangedSubviews: subViews)
        subRow.axis = .horizontal
        subRow.alignment = .center
        subRow.spacing = 6

        let info = UIStackView(arrangedSubviews: [nameRow, subRow])
        info.axis = .vertical
        info.alignment = .fill
        info.spacing = 3

        row.addArrangedSubview(info)

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        let shareIcon = topicSymbolView("square.and.arrow.up", pointSize: 13, weight: .semibold, tint: AppThemeUI.tertiary)
        let share = TopicTapControl(dimsOnPress: true) { [weak self] in
            guard let self else { return }
            self.onShare(self.webURL)
        }
        share.addFilling(shareIcon)
        NSLayoutConstraint.activate([
            share.widthAnchor.constraint(equalToConstant: 28),
            share.heightAnchor.constraint(equalToConstant: 28),
        ])
        share.isAccessibilityElement = true
        share.accessibilityLabel = "分享"
        share.accessibilityTraits = .button
        row.addArrangedSubview(share)

        return row
    }

    // MARK: 附件

    private func makeAttachment() -> UIView? {
        if let video = card.attachment.video {
            return makeVideoCard(video)
        }
        if !card.attachment.pictures.isEmpty {
            return TopicDynamicImageGridView(pictures: card.attachment.pictures)
        }
        if let pgc = card.attachment.pgc {
            let media = makeMediaCard(
                cover: pgc.coverURL,
                badge: pgc.badge,
                title: pgc.title.isEmpty ? "番剧" : pgc.title,
                subtitle: "番剧"
            )
            if let seasonID = Int64(pgc.seasonID), let onOpenPGC {
                return wrapTap(media) { onOpenPGC(seasonID) }
            }
            return media
        }
        if let live = card.attachment.live {
            let media = makeMediaCard(
                cover: live.coverURL,
                badge: "直播中",
                title: live.title,
                subtitle: live.areaName
            )
            if let onOpenLive {
                return wrapTap(media) { onOpenLive(live) }
            }
            return media
        }
        if let article = card.attachment.article {
            return makeMediaCard(
                cover: article.coverURL,
                badge: "专栏",
                title: article.title,
                subtitle: article.summary
            )
        }
        return nil
    }

    private func wrapTap(_ content: UIView, onTap: @escaping () -> Void) -> UIView {
        let control = TopicTapControl(dimsOnPress: true, onTap: onTap)
        control.addFilling(content)
        return control
    }

    private func makeVideoCard(_ video: DynamicVideoAttachment) -> UIView {
        let control = TopicTapControl(dimsOnPress: true) { [weak self] in
            guard let self else { return }
            self.onOpenVideo(VideoItem(
                dynamicVideo: video,
                ownerName: self.card.author.name,
                ownerFaceURL: self.card.author.avatarURL,
                ownerMid: self.card.author.mid
            ))
        }
        control.backgroundColor = AppThemeUI.chip
        control.layer.cornerRadius = 10
        control.layer.cornerCurve = .continuous

        let coverHost = UIView()
        coverHost.translatesAutoresizingMaskIntoConstraints = false
        coverHost.backgroundColor = BiliUI.canvasAlt
        coverHost.layer.cornerRadius = 8
        coverHost.layer.cornerCurve = .continuous
        coverHost.clipsToBounds = true
        coverHost.isUserInteractionEnabled = false
        let image = RemoteImageView()
        image.setImage(url: video.coverURL)
        coverHost.addFilling(image)
        if !video.durationText.isEmpty {
            let badge = topicPaddedLabelBox(
                video.durationText,
                font: AppleUI.font(size: 10, weight: .medium),
                color: .white,
                background: UIColor.black.withAlphaComponent(0.65),
                radius: 3,
                horizontalPad: 4,
                verticalPad: 1
            )
            coverHost.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: coverHost.trailingAnchor, constant: -5),
                badge.bottomAnchor.constraint(equalTo: coverHost.bottomAnchor, constant: -5),
            ])
        }

        let titleLabel = topicLabel(video.title.isEmpty ? "视频" : video.title, size: 13, weight: .semibold, color: AppThemeUI.text, lines: 2)
        var infoRows: [UIView] = [titleLabel]
        if !video.desc.isEmpty {
            infoRows.append(topicLabel(video.desc, size: 11.5, weight: .regular, color: AppThemeUI.secondary, lines: 2))
        }
        var metaViews: [UIView] = []
        if !video.playText.isEmpty {
            let icon = topicSymbolView("play.rectangle", pointSize: 10.5, weight: .regular, tint: AppThemeUI.tertiary)
            let text = topicLabel(video.playText, size: 10.5, weight: .regular, color: AppThemeUI.tertiary)
            let stat = UIStackView(arrangedSubviews: [icon, text])
            stat.axis = .horizontal
            stat.alignment = .center
            stat.spacing = 3
            metaViews.append(stat)
        }
        metaViews.append(topicLabel(card.author.name, size: 10.5, weight: .regular, color: AppThemeUI.tertiary))
        metaViews.append(UIView())
        let metaRow = UIStackView(arrangedSubviews: metaViews)
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 8
        infoRows.append(metaRow)

        let info = UIStackView(arrangedSubviews: infoRows)
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 5

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)

        let row = UIStackView(arrangedSubviews: [coverHost, info, spacer])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isUserInteractionEnabled = false
        control.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: control.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: control.leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: control.trailingAnchor, constant: -10),
            row.bottomAnchor.constraint(equalTo: control.bottomAnchor, constant: -10),
            coverHost.widthAnchor.constraint(equalToConstant: 132),
            coverHost.heightAnchor.constraint(equalTo: coverHost.widthAnchor, multiplier: 9.0 / 16.0),
        ])
        return control
    }

    private func makeMediaCard(cover: URL?, badge: String, title: String, subtitle: String) -> UIView {
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = AppThemeUI.chip
        box.layer.cornerRadius = 10
        box.layer.cornerCurve = .continuous

        let coverHost = UIView()
        coverHost.translatesAutoresizingMaskIntoConstraints = false
        coverHost.backgroundColor = AppThemeUI.chip
        coverHost.layer.cornerRadius = 8
        coverHost.layer.cornerCurve = .continuous
        coverHost.clipsToBounds = true
        let image = RemoteImageView()
        image.backgroundColor = AppThemeUI.chip
        image.setImage(url: cover)
        coverHost.addFilling(image)

        var textRows: [UIView] = []
        if !badge.isEmpty {
            textRows.append(topicLabel(badge, size: 10, weight: .semibold, color: AppThemeUI.brand))
        }
        textRows.append(topicLabel(title, size: 13, weight: .semibold, color: AppThemeUI.text, lines: 3))
        if !subtitle.isEmpty {
            textRows.append(topicLabel(subtitle, size: 11, weight: .regular, color: AppThemeUI.secondary, lines: 2))
        }
        let info = UIStackView(arrangedSubviews: textRows)
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 6

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)

        let row = UIStackView(arrangedSubviews: [coverHost, info, spacer])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
            row.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
            coverHost.widthAnchor.constraint(equalToConstant: 84),
            coverHost.heightAnchor.constraint(equalToConstant: 112),
        ])
        return box
    }

    // MARK: 转发引用

    private func makeQuote(_ orig: DynamicOriginal) -> UIView {
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = AppThemeUI.chip
        box.layer.cornerRadius = 10
        box.layer.cornerCurve = .continuous

        var authorViews: [UIView] = [AvatarImageView(url: orig.author.avatarURL, size: 20)]
        authorViews.append(topicLabel(orig.author.name, size: 11.5, weight: .semibold, color: AppThemeUI.text))
        if !orig.author.pubTime.isEmpty {
            authorViews.append(topicLabel(orig.author.pubTime, size: 10.5, weight: .regular, color: AppThemeUI.tertiary))
        }
        authorViews.append(UIView())
        let authorRow = UIStackView(arrangedSubviews: authorViews)
        authorRow.axis = .horizontal
        authorRow.alignment = .center
        authorRow.spacing = 6

        var rows: [UIView] = [authorRow]
        if !orig.text.isEmpty {
            rows.append(topicLabel(orig.text, size: 12.5, weight: .regular, color: AppThemeUI.text, lines: 6, lineSpacing: 3))
        }
        if let video = orig.attachment.video {
            rows.append(makeQuoteVideo(video, author: orig.author))
        } else if !orig.attachment.pictures.isEmpty {
            rows.append(TopicDynamicImageGridView(pictures: orig.attachment.pictures))
        }

        let stack = UIStackView(arrangedSubviews: rows)
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
        ])
        return box
    }

    private func makeQuoteVideo(_ video: DynamicVideoAttachment, author: DynamicAuthor) -> UIView {
        let control = TopicTapControl(dimsOnPress: true) { [weak self] in
            guard let self else { return }
            self.onOpenVideo(VideoItem(
                dynamicVideo: video,
                ownerName: author.name,
                ownerFaceURL: author.avatarURL,
                ownerMid: author.mid
            ))
        }

        let coverHost = UIView()
        coverHost.translatesAutoresizingMaskIntoConstraints = false
        coverHost.backgroundColor = BiliUI.canvasAlt
        coverHost.layer.cornerRadius = 6
        coverHost.layer.cornerCurve = .continuous
        coverHost.clipsToBounds = true
        let image = RemoteImageView()
        image.setImage(url: video.coverURL)
        coverHost.addFilling(image)

        let titleLabel = topicLabel(video.title, size: 12, weight: .semibold, color: AppThemeUI.text, lines: 2)
        var infoRows: [UIView] = [titleLabel]
        if !video.playText.isEmpty {
            infoRows.append(topicLabel("\(video.playText) 播放", size: 10.5, weight: .regular, color: AppThemeUI.tertiary))
        }
        let info = UIStackView(arrangedSubviews: infoRows)
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 3

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)

        let row = UIStackView(arrangedSubviews: [coverHost, info, spacer])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isUserInteractionEnabled = false
        control.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: control.topAnchor),
            row.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: control.trailingAnchor),
            row.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            coverHost.widthAnchor.constraint(equalToConstant: 110),
            coverHost.heightAnchor.constraint(equalTo: coverHost.widthAnchor, multiplier: 9.0 / 16.0),
        ])
        return control
    }

    // MARK: 操作条

    private func makeActionBar() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 22

        row.addArrangedSubview(makeActionControl(
            symbol: card.isLiked ? "heart.fill" : "heart",
            text: card.likeCount > 0 ? MobileFormat.count(card.likeCount) : "点赞",
            color: card.isLiked ? AppThemeUI.brand : AppThemeUI.secondary,
            label: "点赞"
        ) { [weak self] in self?.onLike() })

        row.addArrangedSubview(makeActionControl(
            symbol: "text.bubble",
            text: card.commentCount > 0 ? MobileFormat.count(card.commentCount) : "评论",
            color: AppThemeUI.secondary,
            label: "评论"
        ) { [weak self] in self?.onComment() })

        row.addArrangedSubview(makeActionControl(
            symbol: "arrowshape.turn.up.right",
            text: card.forwardCount > 0 ? MobileFormat.count(card.forwardCount) : "转发",
            color: AppThemeUI.secondary,
            label: "转发"
        ) { [weak self] in
            guard let self else { return }
            self.onShare(self.webURL)
        })

        row.addArrangedSubview(UIView())
        return row
    }

    private func makeActionControl(
        symbol: String,
        text: String,
        color: UIColor,
        label: String,
        onTap: @escaping () -> Void
    ) -> UIView {
        let control = TopicTapControl(dimsOnPress: true, onTap: onTap)
        let icon = topicSymbolView(symbol, pointSize: 12.5, weight: .medium, tint: color)
        let textLabel = topicLabel(text, size: 12.5, weight: .medium, color: color)
        let stack = UIStackView(arrangedSubviews: [icon, textLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        control.addFilling(stack)
        control.isAccessibilityElement = true
        control.accessibilityLabel = "\(label) \(text)"
        control.accessibilityTraits = .button
        return control
    }
}
