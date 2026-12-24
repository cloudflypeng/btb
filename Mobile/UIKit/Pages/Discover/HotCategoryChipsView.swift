import UIKit

// MARK: - 分类 chip

/// 热门榜分类 chip（批次四规格 §2.2）：横向滚动的一行，
/// 选中是品牌粉文字 + 2pt 品牌粉下划线，未选中是 15 灰。
final class HotCategoryChipView: UIView {

    var onTap: (() -> Void)?

    private let titleLabel = UILabel()
    private let underline = UIView()

    var isChipSelected = false {
        didSet { refresh() }
    }

    init(title: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = title
        titleLabel.font = AppleUI.font(size: 15, weight: .regular)
        titleLabel.isUserInteractionEnabled = false
        addSubview(titleLabel)

        underline.translatesAutoresizingMaskIntoConstraints = false
        underline.backgroundColor = AppleUI.Role.brand
        underline.layer.cornerRadius = 1
        underline.layer.cornerCurve = .continuous
        underline.isUserInteractionEnabled = false
        addSubview(underline)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            underline.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            underline.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            underline.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            underline.heightAnchor.constraint(equalToConstant: 2),
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func refresh() {
        titleLabel.textColor = isChipSelected ? AppleUI.Role.brand : AppleUI.Role.textSecondary
        titleLabel.font = AppleUI.font(size: 15, weight: isChipSelected ? .semibold : .regular)
        underline.isHidden = !isChipSelected
        accessibilityTraits = isChipSelected ? [.button, .selected] : .button
    }

    @objc private func handleTap() {
        onTap?()
    }
}

/// 分类 chip 行：横向滚动的 chip 容器。
final class HotCategoryChipsView: UIView {

    var onSelect: ((Int) -> Void)?

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var chips: [HotCategoryChipView] = []
    private var selectedIndex = 0

    init(titles: [String]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        addSubview(scroll)

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])

        for (index, title) in titles.enumerated() {
            let chip = HotCategoryChipView(title: title)
            chip.isChipSelected = index == 0
            chip.onTap = { [weak self] in self?.select(index) }
            chips.append(chip)
            stack.addArrangedSubview(chip)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 选中某个分类（不重复触发回调）。
    func setSelected(_ index: Int) {
        guard index != selectedIndex, chips.indices.contains(index) else { return }
        selectedIndex = index
        for (i, chip) in chips.enumerated() {
            chip.isChipSelected = i == index
        }
        onSelect?(index)
    }
}
