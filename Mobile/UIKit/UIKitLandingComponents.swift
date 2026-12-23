import UIKit

// MARK: - 二级页统一页头（MobileLandingHeader 的 UIKit 版）

/// 全 App 二级页统一页头：高 44、返回 `chevron.left` 20 medium（热区 44、左内边 12）、
/// 标题 17 semibold `ink` **绝对居中**、右侧可选槽位；底部 0.5 `line`。
final class LandingHeaderView: UIView {
    private let titleLabel = UILabel.bili(nil, .videoTitle, color: BiliUI.ink)
    private let backButton = ActionControl(pressScale: 0.96, haptic: false)

    init(title: String, onBack: @escaping () -> Void, middle: UIView? = nil, trailing: UIView? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.canvas

        let backGlyph = UIImageView(image: UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)))
        backGlyph.tintColor = BiliUI.ink2
        backGlyph.contentMode = .scaleAspectFit
        backGlyph.translatesAutoresizingMaskIntoConstraints = false
        backButton.addSubview(backGlyph)
        NSLayoutConstraint.activate([
            backButton.widthAnchor.constraint(equalToConstant: 44),
            backButton.heightAnchor.constraint(equalToConstant: 44),
            backGlyph.centerXAnchor.constraint(equalTo: backButton.centerXAnchor),
            backGlyph.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
        ])
        backButton.onTap = onBack
        backButton.isAccessibilityElement = true
        backButton.accessibilityLabel = "返回"
        backButton.accessibilityTraits = .button

        titleLabel.text = title
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let line = UIView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.backgroundColor = BiliUI.line

        addSubview(backButton)
        addSubview(titleLabel)
        addSubview(line)

        var constraints: [NSLayoutConstraint] = [
            heightAnchor.constraint(equalToConstant: 44),
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            backButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 60),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -60),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor),
            line.heightAnchor.constraint(equalToConstant: 0.5),
        ]

        if let middle {
            middle.translatesAutoresizingMaskIntoConstraints = false
            addSubview(middle)
            titleLabel.isHidden = true
            constraints += [
                middle.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 4),
                middle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: trailing == nil ? 0 : -48),
                middle.centerYAnchor.constraint(equalTo: centerYAnchor),
                middle.heightAnchor.constraint(equalToConstant: 44),
            ]
        }

        if let trailing {
            trailing.translatesAutoresizingMaskIntoConstraints = false
            addSubview(trailing)
            constraints += [
                trailing.trailingAnchor.constraint(equalTo: trailingAnchor),
                trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
                trailing.widthAnchor.constraint(equalToConstant: 44),
                trailing.heightAnchor.constraint(equalToConstant: 44),
            ]
        }

        NSLayoutConstraint.activate(constraints)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTitle(_ title: String) {
        titleLabel.text = title
    }
}

/// 页头右侧的「更多」槽位：20 `ink3` 三点，44×44。
final class LandingMoreButton: ActionControl {
    init(onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)
        let glyph = UIImageView(image: UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)))
        glyph.tintColor = BiliUI.ink3
        glyph.contentMode = .scaleAspectFit
        glyph.isUserInteractionEnabled = false
        addFilling(glyph)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(equalToConstant: 44),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "更多"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 居中分段（MobileLandingSegmented 的 UIKit 版）

/// 居中分段控件：选中 17 semibold `pink` + 底部 36×3 圆角 2 下划线；
/// 未选 15 medium `ink2`；间距 28；高 44。
final class LandingSegmentedControl: UIView {
    struct Item {
        let id: String
        let title: String
        init(id: String, title: String) {
            self.id = id
            self.title = title
        }
    }

    private final class SegmentView: ActionControl {
        let label = UILabel()
        let underline = UIView()
        let id: String

        init(id: String, title: String, onTap: @escaping () -> Void) {
            self.id = id
            super.init(pressScale: 0.96, haptic: false, onTap: onTap)
            label.text = title
            label.translatesAutoresizingMaskIntoConstraints = false
            label.isUserInteractionEnabled = false
            underline.backgroundColor = BiliUI.pink
            underline.layer.cornerRadius = 1.5
            underline.translatesAutoresizingMaskIntoConstraints = false
            underline.isUserInteractionEnabled = false
            addSubview(label)
            addSubview(underline)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: leadingAnchor),
                label.trailingAnchor.constraint(equalTo: trailingAnchor),
                label.centerXAnchor.constraint(equalTo: centerXAnchor),
                label.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -4),
                underline.centerXAnchor.constraint(equalTo: centerXAnchor),
                underline.bottomAnchor.constraint(equalTo: bottomAnchor),
                underline.widthAnchor.constraint(equalToConstant: 36),
                underline.heightAnchor.constraint(equalToConstant: 3),
                heightAnchor.constraint(equalToConstant: 44),
            ])
            isAccessibilityElement = true
            accessibilityLabel = title
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func setSelected(_ selected: Bool) {
            label.font = BiliTextStyle.segTab(selected).uiFont()
            label.textColor = selected ? BiliUI.pink : BiliUI.ink2
            underline.isHidden = !selected
            accessibilityTraits = selected ? [.button, .selected] : .button
        }
    }

    private let segments: [SegmentView]
    let onSelect: (String) -> Void
    private(set) var selectedID: String

    init(items: [Item], selectedID: String, onSelect: @escaping (String) -> Void) {
        self.selectedID = selectedID
        self.onSelect = onSelect
        var views: [SegmentView] = []
        for item in items {
            let segment = SegmentView(id: item.id, title: item.title, onTap: {
                onSelect(item.id)
            })
            views.append(segment)
        }
        self.segments = views
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 28
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSelected(_ id: String) {
        guard id != selectedID else { return }
        selectedID = id
        apply()
    }

    private func apply() {
        for segment in segments {
            segment.setSelected(segment.id == selectedID)
        }
    }
}

// MARK: - 左对齐分类行（MobileLandingCategoryRow 的 UIKit 版）

/// 左对齐分类行：选中 16 semibold `ink` + 底部 28×3 `ink` 下划线；
/// 未选 15 medium `ink3`；间距 20；左右内边 16；高 36。
final class LandingCategoryRow: UIView {
    struct Item {
        let id: String
        let title: String
        init(id: String, title: String) {
            self.id = id
            self.title = title
        }
    }

    private final class ItemView: ActionControl {
        let label = UILabel()
        let underline = UIView()
        let id: String

        init(id: String, title: String, onTap: @escaping () -> Void) {
            self.id = id
            super.init(pressScale: 0.96, haptic: false, onTap: onTap)
            label.text = title
            label.translatesAutoresizingMaskIntoConstraints = false
            label.isUserInteractionEnabled = false
            underline.backgroundColor = BiliUI.ink
            underline.translatesAutoresizingMaskIntoConstraints = false
            underline.isUserInteractionEnabled = false
            addSubview(label)
            addSubview(underline)
            NSLayoutConstraint.activate([
                label.topAnchor.constraint(equalTo: topAnchor),
                label.leadingAnchor.constraint(equalTo: leadingAnchor),
                label.trailingAnchor.constraint(equalTo: trailingAnchor),
                label.centerXAnchor.constraint(equalTo: centerXAnchor),
                underline.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 6),
                underline.centerXAnchor.constraint(equalTo: centerXAnchor),
                underline.widthAnchor.constraint(equalToConstant: 28),
                underline.heightAnchor.constraint(equalToConstant: 3),
                heightAnchor.constraint(equalToConstant: 36),
            ])
            isAccessibilityElement = true
            accessibilityLabel = title
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func setSelected(_ selected: Bool) {
            label.font = .systemFont(ofSize: selected ? 16 : 15, weight: selected ? .semibold : .medium)
            label.textColor = selected ? BiliUI.ink : BiliUI.ink3
            underline.isHidden = !selected
            accessibilityTraits = selected ? [.button, .selected] : .button
        }
    }

    private let items: [ItemView]
    private let onSelect: (String) -> Void
    private(set) var selectedID: String

    init(items: [Item], selectedID: String, onSelect: @escaping (String) -> Void) {
        self.selectedID = selectedID
        self.onSelect = onSelect
        let views = items.map { item in
            ItemView(id: item.id, title: item.title, onTap: { onSelect(item.id) })
        }
        self.items = views
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let stack = UIStackView(arrangedSubviews: views + [UIView()])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSelected(_ id: String) {
        guard id != selectedID else { return }
        selectedID = id
        apply()
    }

    private func apply() {
        for item in items {
            item.setSelected(item.id == selectedID)
        }
    }
}
