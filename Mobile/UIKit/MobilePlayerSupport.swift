import MediaPlayer
import UIKit

// MARK: - 穿透容器（空白处不吞触摸，交还给下面的手势层）

/// 自身不接收触摸、空白处直接穿透的容器：用在控制层 / HUD 这类
/// 只让按钮、进度条等子控件接收触摸的浮层上。
class PlayerPassthroughView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

/// 同上，给 UIStackView 用（栈容器本身不接收触摸）。
final class PlayerPassthroughStackView: UIStackView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

// MARK: - 自绘图标（UIKit 版 BiliCoinIcon / BiliDanmakuIcon / BiliOfflineIcon / BiliShareIcon）

/// 24×24 viewBox 的线条图标，与 SwiftUI 版 `BiliIcons.swift` 的路径一致（线宽 1.8）。
final class PlayerGlyphView: UIView {
    enum Kind {
        case coin
        case danmaku
        case offline
        case share
    }

    private let kind: Kind
    private var color: UIColor

    init(kind: Kind, color: UIColor, size: CGFloat) {
        self.kind = kind
        self.color = color
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        isUserInteractionEnabled = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setColor(_ newColor: UIColor) {
        guard newColor != color else { return }
        color = newColor
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let s = min(bounds.width, bounds.height) / 24
        let ox = (bounds.width - 24 * s) / 2
        let oy = (bounds.height - 24 * s) / 2
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        func setStroke(_ width: CGFloat) {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(width * s)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
        }

        switch kind {
        case .coin:
            setStroke(1.8)
            ctx.strokeEllipse(in: CGRect(x: ox + (12 - 11.4) * s, y: oy + (12 - 11.4) * s, width: 22.8 * s, height: 22.8 * s))
            setStroke(1.6)
            let path = CGMutablePath()
            // 币：顶部撇、横、巾
            path.move(to: P(13.6, 5.4)); path.addLine(to: P(10.6, 7.4))
            path.move(to: P(7.6, 8.6)); path.addLine(to: P(16.4, 8.6))
            path.move(to: P(8.6, 11.2)); path.addLine(to: P(8.6, 16.4))
            path.move(to: P(8.6, 11.2)); path.addLine(to: P(15.4, 11.2)); path.addLine(to: P(15.4, 16.4))
            path.move(to: P(12, 8.6)); path.addLine(to: P(12, 18.6))
            ctx.addPath(path)
            ctx.strokePath()

        case .danmaku:
            setStroke(1.8)
            let box = CGRect(x: ox + 3 * s, y: oy + (12 - 1.1 - 6.2) * s, width: 18 * s, height: 12.4 * s)
            ctx.addPath(UIBezierPath(roundedRect: box, cornerRadius: 3 * s).cgPath)
            ctx.strokePath()
            let path = CGMutablePath()
            // 小尾
            path.move(to: P(7.2, 16.7)); path.addLine(to: P(7.2, 20.4)); path.addLine(to: P(10.6, 16.7))
            // 两横线
            path.move(to: P(7.6, 10.2)); path.addLine(to: P(16.4, 10.2))
            path.move(to: P(7.6, 13.0)); path.addLine(to: P(13.4, 13.0))
            ctx.addPath(path)
            ctx.strokePath()

        case .offline:
            setStroke(1.8)
            let path = CGMutablePath()
            path.move(to: P(2.8, 17.2))
            path.addLine(to: P(2.8, 8.4))
            path.addQuadCurve(to: P(5.4, 5.8), control: P(2.8, 5.8))
            path.addLine(to: P(8.0, 5.8))
            path.addQuadCurve(to: P(9.9, 6.8), control: P(9.1, 5.8))
            path.addLine(to: P(10.5, 7.6))
            path.addQuadCurve(to: P(12.2, 8.5), control: P(11.2, 8.5))
            path.addLine(to: P(18.6, 8.5))
            path.addQuadCurve(to: P(21.2, 11.1), control: P(21.2, 8.5))
            path.addLine(to: P(21.2, 17.2))
            path.addQuadCurve(to: P(18.6, 19.8), control: P(21.2, 19.8))
            path.addLine(to: P(5.4, 19.8))
            path.addQuadCurve(to: P(2.8, 17.2), control: P(2.8, 19.8))
            path.closeSubpath()
            path.move(to: P(12, 11.4)); path.addLine(to: P(12, 16.4))
            path.move(to: P(9.5, 13.9)); path.addLine(to: P(12, 16.4)); path.addLine(to: P(14.5, 13.9))
            ctx.addPath(path)
            ctx.strokePath()

        case .share:
            setStroke(1.8)
            let path = CGMutablePath()
            path.move(to: P(2.2, 21.6))
            path.addCurve(to: P(13.4, 8.6), control1: P(2.2, 13.4), control2: P(6.4, 8.6))
            path.addLine(to: P(13.4, 3.2))
            path.addLine(to: P(22.4, 11.8))
            path.addLine(to: P(13.4, 20.4))
            path.addLine(to: P(13.4, 15.2))
            path.addCurve(to: P(2.2, 21.6), control1: P(8.8, 15.2), control2: P(4.8, 17.2))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.strokePath()
        }
    }
}

// MARK: - 系统音量（隐藏的 MPVolumeView 滑块）

/// 设置系统输出音量：`AVAudioSession.outputVolume` 只读，只能改 `MPVolumeView` 里的隐藏滑块。
@MainActor
final class MobileSystemVolume {
    static let shared = MobileSystemVolume()

    private let slider: UISlider?

    private init() {
        let view = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 1, height: 1))
        slider = view.subviews.compactMap { $0 as? UISlider }.first
    }

    var value: Float { AVAudioSession.sharedInstance().outputVolume }

    func set(_ value: Float) {
        slider?.value = min(max(value, 0), 1)
    }
}

// MARK: - 一次性观察循环（给 @Observable 的非 View 对象用）

/// `withObservationTracking` 是一次性的；这个循环在每次变化后重新挂上，
/// 用来持续跟踪 `MobileWaitMachine.phase` 这类非视图模型的状态。
@MainActor
final class ObservedValueLoop {
    private var task: Task<Void, Never>?

    func run(read: @escaping () -> Void, onChange: @escaping () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            while !Task.isCancelled {
                onChange()
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    withObservationTracking(read, onChange: {
                        continuation.resume()
                    })
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    deinit { task?.cancel() }
}

// MARK: - 带内边距的标签（字幕条等）

final class PlayerPaddedLabel: UILabel {
    var insets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + insets.left + insets.right,
            height: size.height + insets.top + insets.bottom
        )
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let fitted = super.sizeThatFits(CGSize(
            width: size.width - insets.left - insets.right,
            height: size.height
        ))
        return CGSize(
            width: fitted.width + insets.left + insets.right,
            height: fitted.height + insets.top + insets.bottom
        )
    }
}
