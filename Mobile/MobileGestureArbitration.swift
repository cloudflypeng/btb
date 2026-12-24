import UIKit

/// 批 C 手势仲裁（规格 §2 / 播放页控件规格 §1）。
///
/// **优先级**：系统边缘手势 > 长按 > 拖动 > 双击 > 单击。
///
/// 实现铁律（规格 §2.2）：
/// 1. **单击立即响应（0 延迟）**：单击走 `touchesEnded` 直调回调，不等双击失败；
/// 2. **双击不撤销单击**：双击是**叠加**的一层反馈（点赞 / ±10 秒 / 播放暂停），单击的行为照样发生；
/// 3. **用系统手势识别器判定双击**，不自己写定时器：双击用系统的 `UITapGestureRecognizer`
///    （`numberOfTapsRequired = 2`，内部即失败依赖），长按用系统的 `UILongPressGestureRecognizer`；
/// 4. 滑动超过 10pt 取消点击。
///
/// 方向判定（规格 §2.3）：`|dx| > |dy| × 1.2` 判横向，否则纵向；**一次触摸内判定一次即锁定，不改判**。
/// 一次触摸结束前没有任何手势成立 → **什么都不发生**（宁可无反馈，不要误触）。
// MARK: - 单击 / 长按 仲裁

/// 仲裁层本体。
final class MobileArbitrationUIView: UIView, UIGestureRecognizerDelegate {
    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?
    var onDoubleTap: (() -> Void)?
    var doubleTapID: String?
    var doubleTapAnchor: CGPoint?

    /// 位移超过这个值就算滑动，取消点击。
    private static let movementCancel: CGFloat = 10

    private var startPoint: CGPoint = .zero
    private var didMove = false
    private var longPressFired = false
    /// 一次触摸内的方向锁定：横向 / 纵向 / 未定。
    private var lockedAxis: Axis?

    enum Axis { case horizontal, vertical }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = true

        // 长按用系统识别器（≥500ms）。不自己写定时器。
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.5
        longPress.cancelsTouchesInView = false
        longPress.delegate = self
        addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: 触摸

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        startPoint = touches.first?.location(in: self) ?? .zero
        didMove = false
        longPressFired = false
        lockedAxis = nil
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        let dx = abs(point.x - startPoint.x)
        let dy = abs(point.y - startPoint.y)
        guard dx > Self.movementCancel || dy > Self.movementCancel else { return }
        didMove = true
        if lockedAxis == nil {
            // |dx| > |dy| × 1.2 判横向，否则纵向；一次触摸内锁定后不再改判。
            lockedAxis = dx > dy * 1.2 ? .horizontal : .vertical
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        // 滑动了、长按已经触发过 → 本次触摸不再算点击。
        guard !didMove, !longPressFired else { return }
        let point = touches.first?.location(in: self) ?? startPoint
        onTap?()
        // 双击用系统识别器判定：登记这次单击，窗口层的双击识别器会拿它对上号。
        if let id = doubleTapID {
            MobileDoubleTapCoordinator.shared.registerSingleTap(
                id: id,
                point: doubleTapAnchor ?? point,
                screenPoint: point,
                action: onDoubleTap
            )
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        didMove = true
    }

    // MARK: 长按

    @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        longPressFired = true
        onLongPress?()
    }

    // MARK: 同时识别

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

// MARK: - 窗口层双击（系统识别器）

/// 双击协调器：把「系统双击识别器」的结果和「上一次单击」对上号。
///
/// 为什么需要窗口层：单击必须 0 延迟立即响应（可能已经 push 了新页面），
/// 第二次点击落在新页面上；双击识别器必须挂在窗口上才能接住这第二次点击，
/// 从而**在单击已经生效的基础上叠加**双击反馈（规格 §2.2）。
final class MobileDoubleTapCoordinator {
    static let shared = MobileDoubleTapCoordinator()

    private struct Pending {
        let id: String
        let point: CGPoint
        let screenPoint: CGPoint
        let timestamp: CFTimeInterval
        let action: (() -> Void)?
    }

    private var pending: Pending?

    /// 登记一次单击，供随后的双击对上号。
    func registerSingleTap(id: String, point: CGPoint, screenPoint: CGPoint, action: (() -> Void)?) {
        pending = Pending(
            id: id,
            point: point,
            screenPoint: screenPoint,
            timestamp: CACurrentMediaTime(),
            action: action
        )
    }

    /// 窗口层双击识别器命中。
    /// - Returns: 是否消费了这次双击。
    func handleDoubleTap(at screenPoint: CGPoint) -> Bool {
        guard let pending else { return false }
        // 系统双击间隔内、且两次点击落在同一处（≤80pt）才算同一个双击。
        let age = CACurrentMediaTime() - pending.timestamp
        guard age <= 0.35 else {
            self.pending = nil
            return false
        }
        let distance = hypot(screenPoint.x - pending.screenPoint.x, screenPoint.y - pending.screenPoint.y)
        guard distance <= 80 else { return false }
        self.pending = nil
        pending.action?()
        return true
    }

    /// 清掉登记（页面切换、列表刷新时调用，避免陈旧的单击被后面的双击误用）。
    func reset() {
        pending = nil
    }
}
