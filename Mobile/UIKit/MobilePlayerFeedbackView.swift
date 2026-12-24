import UIKit

/// 手势反馈层：±10 秒 / 亮度 / 音量 / 2 倍速 / 左缘退出 HUD + 缩放胶囊（规格 §2 表）。
///
/// 压在控制层**之上**（与 SwiftUI `PlayerFeedbackLayer` 同一层级），不接收触摸。
final class MobilePlayerFeedbackView: PlayerPassthroughView {

    private let stepBox = UIView()
    private let stepIcon = UIImageView()
    private let levelBox = UIView()
    private let levelIcon = UIImageView()
    private let levelBar = UIView()
    private let boostBox = UIView()
    private let boostLabel = UILabel()
    private let edgeBox = UIView()
    private let edgeIcon = UIImageView()
    private let edgeLabel = UILabel()
    private let zoomCapsule = UIView()
    private let zoomLabel = UILabel()

    private var stepBackward = false
    private var level: Double = 0
    private var levelLeading = false
    private var currentKind: MobilePlayerHUD.Kind?
    private var visibleKind: MobilePlayerHUD.Kind?
    private var lastZoom: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isUserInteractionEnabled = false

        let white12 = UIColor.white.withAlphaComponent(0.12)

        // ±10 秒：120×48，圆角 12，白 12% 底 + 32 白图标。
        stepBox.backgroundColor = white12
        stepBox.layer.cornerRadius = 12
        stepBox.layer.cornerCurve = .continuous
        stepBox.isHidden = true
        stepIcon.contentMode = .scaleAspectFit
        stepIcon.tintColor = .white
        stepBox.addFilling(stepIcon)
        addSubview(stepBox)

        // 亮度 / 音量：64 圆 + 白 12% 底 + 28 图标 + 圆内竖向进度条。
        levelBox.backgroundColor = white12
        levelBox.layer.cornerRadius = 32
        levelBox.layer.cornerCurve = .continuous
        levelBox.isHidden = true
        levelIcon.contentMode = .scaleAspectFit
        levelIcon.tintColor = .white
        levelBox.addSubview(levelIcon)
        levelIcon.translatesAutoresizingMaskIntoConstraints = false
        levelBar.backgroundColor = .white
        levelBox.addSubview(levelBar)
        addSubview(levelBox)

        // 2 倍速：64 圆 + 「2.0x」15/20 Medium。
        boostBox.backgroundColor = white12
        boostBox.layer.cornerRadius = 32
        boostBox.layer.cornerCurve = .continuous
        boostBox.isHidden = true
        boostLabel.font = .systemFont(ofSize: 15, weight: .medium)
        boostLabel.textColor = .white
        boostLabel.textAlignment = .center
        boostBox.addFilling(boostLabel)
        addSubview(boostBox)

        // 左缘退出提示。
        edgeBox.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        edgeBox.layer.cornerRadius = 12
        edgeBox.layer.cornerCurve = .continuous
        edgeBox.isHidden = true
        edgeIcon.tintColor = .white
        edgeIcon.contentMode = .scaleAspectFit
        edgeLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        edgeLabel.textColor = .white
        let edgeStack = UIStackView(arrangedSubviews: [edgeIcon, edgeLabel])
        edgeStack.axis = .vertical
        edgeStack.alignment = .center
        edgeStack.spacing = 6
        edgeStack.translatesAutoresizingMaskIntoConstraints = false
        edgeBox.addSubview(edgeStack)
        NSLayoutConstraint.activate([
            edgeStack.topAnchor.constraint(equalTo: edgeBox.topAnchor, constant: 12),
            edgeStack.bottomAnchor.constraint(equalTo: edgeBox.bottomAnchor, constant: -12),
            edgeStack.leadingAnchor.constraint(equalTo: edgeBox.leadingAnchor, constant: 16),
            edgeStack.trailingAnchor.constraint(equalTo: edgeBox.trailingAnchor, constant: -16),
            edgeIcon.widthAnchor.constraint(equalToConstant: 26),
            edgeIcon.heightAnchor.constraint(equalToConstant: 24),
        ])
        addSubview(edgeBox)

        // 缩放胶囊：黑 75%，圆角 18，高 36。
        zoomCapsule.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        zoomCapsule.layer.cornerRadius = 18
        zoomCapsule.layer.cornerCurve = .continuous
        zoomCapsule.isHidden = true
        zoomLabel.font = .systemFont(ofSize: 15, weight: .medium)
        zoomLabel.textColor = .white
        zoomLabel.textAlignment = .center
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        zoomCapsule.addSubview(zoomLabel)
        NSLayoutConstraint.activate([
            zoomLabel.topAnchor.constraint(equalTo: zoomCapsule.topAnchor),
            zoomLabel.bottomAnchor.constraint(equalTo: zoomCapsule.bottomAnchor),
            zoomLabel.leadingAnchor.constraint(equalTo: zoomCapsule.leadingAnchor, constant: 16),
            zoomLabel.trailingAnchor.constraint(equalTo: zoomCapsule.trailingAnchor, constant: -16),
        ])
        addSubview(zoomCapsule)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 按 HUD 模型刷新。hud 为 nil 时淡出，出现时淡入（减弱动态效果直接切换）。
    func apply(hud: MobilePlayerHUD?, zoom: String?) {
        if let hud {
            configure(hud)
            let kind = hud.kind
            let changed = visibleKind != kind || boxes(for: kind).allSatisfy(\.isHidden)
            currentKind = kind
            visibleKind = kind
            let target = box(for: kind)
            let show = {
                for each in [self.stepBox, self.levelBox, self.boostBox, self.edgeBox] { each.isHidden = each !== target }
                target.isHidden = false
                target.alpha = 1
            }
            if changed, !UIAccessibility.isReduceMotionEnabled {
                target.alpha = 0
                show()
                UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: {
                    target.alpha = 1
                })
            } else {
                show()
            }
            // 内容变了（例如亮度数值 / 进度条）就重排。
            setNeedsLayout()
        } else if visibleKind != nil {
            currentKind = nil
            let hide = {
                for each in [self.stepBox, self.levelBox, self.boostBox, self.edgeBox] {
                    each.alpha = 0
                }
            }
            let finish = { [weak self] in
                guard let self, self.currentKind == nil else { return }
                for each in [self.stepBox, self.levelBox, self.boostBox, self.edgeBox] {
                    each.isHidden = true
                }
                self.visibleKind = nil
            }
            if UIAccessibility.isReduceMotionEnabled {
                hide()
                finish()
            } else {
                UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn, .allowUserInteraction], animations: hide, completion: { _ in finish() })
            }
        } else {
            // 没有 HUD：保证全部隐藏（首次进入）。
            for each in [stepBox, levelBox, boostBox, edgeBox] { each.isHidden = true }
        }

        if let zoom, !zoom.isEmpty {
            zoomLabel.text = zoom
            if lastZoom == nil {
                zoomCapsule.isHidden = false
                if UIAccessibility.isReduceMotionEnabled {
                    zoomCapsule.alpha = 1
                } else {
                    zoomCapsule.alpha = 0
                    UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                        self.zoomCapsule.alpha = 1
                    }
                }
            }
            lastZoom = zoom
            setNeedsLayout()
        } else if lastZoom != nil {
            lastZoom = nil
            if UIAccessibility.isReduceMotionEnabled {
                zoomCapsule.isHidden = true
                zoomCapsule.alpha = 0
            } else {
                UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseIn, .allowUserInteraction], animations: {
                    self.zoomCapsule.alpha = 0
                }, completion: { _ in
                    if self.lastZoom == nil { self.zoomCapsule.isHidden = true }
                })
            }
        }
    }

    private func configure(_ hud: MobilePlayerHUD) {
        let symbol = UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)
        switch hud.kind {
        case .step:
            stepBackward = hud.stepBackward
            stepIcon.image = UIImage(systemName: hud.icon, withConfiguration: symbol)
        case .level:
            level = hud.level ?? 0
            levelLeading = hud.onLeadingSide
            levelIcon.image = UIImage(systemName: hud.icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .regular))
            levelBox.setNeedsLayout()
        case .boost:
            boostLabel.text = hud.text
        case .edge:
            edgeIcon.image = UIImage(systemName: hud.icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))
            edgeLabel.text = hud.text
            edgeBox.setNeedsLayout()
        }
    }

    private func box(for kind: MobilePlayerHUD.Kind) -> UIView {
        switch kind {
        case .step: return stepBox
        case .level: return levelBox
        case .boost: return boostBox
        case .edge: return edgeBox
        }
    }

    private func boxes(for kind: MobilePlayerHUD.Kind) -> [UIView] {
        [stepBox, levelBox, boostBox, edgeBox]
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height

        stepBox.frame = CGRect(x: 0, y: 0, width: 120, height: 48)
        stepBox.center = CGPoint(x: stepBackward ? w / 6 : w * 5 / 6, y: h / 2)

        levelBox.frame = CGRect(x: 0, y: 0, width: 64, height: 64)
        levelBox.center = CGPoint(x: levelLeading ? 32 + 32 : w - 32 - 32, y: h / 2)
        levelIcon.frame = levelBox.bounds
        let barHeight = max(54 * CGFloat(level), 2)
        levelBar.frame = CGRect(x: 31, y: 64 - 8 - barHeight, width: 2, height: barHeight)

        boostBox.frame = CGRect(x: 0, y: 0, width: 64, height: 64)
        boostBox.center = CGPoint(x: w / 2, y: h / 2)

        edgeBox.sizeToFit()
        edgeBox.center = CGPoint(x: w / 2, y: h / 2)

        zoomCapsule.sizeToFit()
        zoomCapsule.frame.size.height = 36
        zoomCapsule.center = CGPoint(x: w / 2, y: h / 2)
    }
}
