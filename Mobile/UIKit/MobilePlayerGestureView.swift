import AVFoundation
import UIKit

/// 双击分区：左 1/3 后退、右 1/3 前进、中间播放 / 暂停。
enum MobilePlayerDoubleTapZone {
    case rewind
    case toggle
    case forward
}

/// 手势层产出的提示（规格 §2 表）：±10 秒 / 亮度音量 / 2 倍速 / 横屏左缘退出。
struct MobilePlayerHUD: Equatable {
    enum Kind {
        /// ±10 秒提示。
        case step
        /// 亮度 / 音量 HUD。
        case level
        /// 左缘退出提示（横屏）。
        case edge
        /// 2 倍速提示。
        case boost
    }

    var kind: Kind
    var icon: String
    var text: String
    /// 亮度 / 音量的档位（0…1）。
    var level: Double?
    /// 贴左边（亮度）还是右边（音量）。
    var onLeadingSide = false
    /// ±10 秒：后退还是前进。
    var stepBackward = false
}

/// 手势层与画面层之间的共享状态：HUD、缩放胶囊、画面亮度。
///
/// UIKit 版用 `onChange` 回调代替 SwiftUI 的 `@Observable`：任何字段变化都通知画面层重绘。
@MainActor
final class MobilePlayerHUDModel {
    var hud: MobilePlayerHUD? {
        didSet { if hud != oldValue { onChange?() } }
    }
    var zoomLabel: String? {
        didSet { if zoomLabel != oldValue { onChange?() } }
    }
    /// 画面亮度（0…1）：**只调视频画面这一层**，不改屏幕亮度（规格 §2.2）。
    var videoBrightness: Double = 1 {
        didSet { if videoBrightness != oldValue { onChange?() } }
    }
    /// ±10 秒提示是否在屏上。
    var stepVisible = false
    var onChange: (() -> Void)?

    private var hudTask: Task<Void, Never>?
    private var stepTask: Task<Void, Never>?
    private var zoomTask: Task<Void, Never>?

    /// ±10 秒提示：120ms 淡入 → 保持 400ms → 200ms 淡出（共 700ms）。
    /// 减弱动态效果时：静态显示 1 秒后消失。
    func showStep(_ hud: MobilePlayerHUD) {
        stepTask?.cancel()
        hudTask?.cancel()
        stepVisible = true
        self.hud = hud
        let reduce = UIAccessibility.isReduceMotionEnabled
        stepTask = Task { @MainActor [weak self] in
            let hold: UInt64 = reduce ? 1_000_000_000 : 520_000_000
            try? await Task.sleep(nanoseconds: hold)
            guard !Task.isCancelled else { return }
            self?.hud = nil
            self?.stepVisible = false
        }
    }

    /// 亮度 / 音量 HUD：拖动过程中常驻，松手 300ms 后淡出。
    func showLevel(_ hud: MobilePlayerHUD) {
        hudTask?.cancel()
        self.hud = hud
    }

    /// 松手后 HUD 淡出（300ms 后）。
    func hideLevel() {
        hudTask?.cancel()
        hudTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.hud = nil
        }
    }

    /// 提示立刻消失（拖动被放弃、左缘退出结束）。
    func clearHUD() {
        hudTask?.cancel()
        hud = nil
    }

    /// 缩放胶囊：1.2 秒后淡出。
    func showZoom(_ text: String) {
        zoomTask?.cancel()
        zoomLabel = text
        zoomTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            self?.zoomLabel = nil
        }
    }
}

/// 播放页手势层：全部用系统手势识别器仲裁（规格 `design-player-controls-apple.md` §1 / §2.2）。
///
/// | 手势 | 识别器 | 说明 |
/// |---|---|---|
/// | 单击 | `touchesEnded` 直发 | **0 延迟**，不等双击失败 |
/// | 双击 | `UITapGestureRecognizer`（`numberOfTapsRequired = 2`） | **叠加**在单击之上，不撤销单击 |
/// | 长按 | `UILongPressGestureRecognizer`（500ms，位移 <10pt） | 2 倍速，松手恢复 |
/// | 拖动 | `UIPanGestureRecognizer` | >10pt 取消点击；方向一次锁定 |
/// | 捏合 | `UIPinchGestureRecognizer` | 适应 / 填充 |
final class MobilePlayerGestureView: UIView, UIGestureRecognizerDelegate {

    // MARK: 回调

    var onSingleTap: (() -> Void)?
    var onDoubleTap: ((MobilePlayerDoubleTapZone) -> Void)?
    var onDismissPull: ((CGFloat) -> Void)?
    var onDismissResult: ((Bool) -> Void)?
    /// 左缘 20pt 内起手左滑 → 返回上一级（关闭播放页）。
    var onEdgeBack: (() -> Void)?
    var onPinch: ((CGFloat) -> Void)?

    weak var playback: MobilePlaybackController?
    var hudModel: MobilePlayerHUDModel?

    /// 竖屏可下滑收起。
    var allowsDismissDrag = true
    /// 横屏左缘右滑退出。
    var allowsEdgeDismiss = false
    /// 控制层是否可见（决定竖向拖动是亮度 / 音量还是收起）。
    var controlsVisible = true
    var reduceMotion = false

    // MARK: 识别器

    /// 单击的**失败锚点**：永远失败，双击因此不必等延迟。
    private let singleTapGate = UITapGestureRecognizer()
    /// 双击：`numberOfTapsRequired = 2`，失败依赖上面的单击锚点。
    private let doubleTap = UITapGestureRecognizer()
    private let longPress = UILongPressGestureRecognizer()
    private let pan = UIPanGestureRecognizer()

    func deferPan(to edge: UIGestureRecognizer) { pan.require(toFail: edge) }
    private let pinch = UIPinchGestureRecognizer()

    // MARK: 触摸状态

    /// 位移超过这个值就算滑动，取消点击（规格 §1.3）。
    private static let movementCancel: CGFloat = 10
    /// 方向判定的比例：`|dx| > |dy| × 1.2` 判横向。
    private static let horizontalRatio: CGFloat = 1.2
    /// 下滑收起的距离 / 预测位移阈值。
    private static let dismissDistance: CGFloat = 110
    private static let dismissProjected: CGFloat = 240
    /// 横屏左缘退出的距离。
    private static let edgeDistance: CGFloat = 90
    /// 左缘返回带：宽度 20pt，带内优先判为返回，带外才是横向拖动进度。
    private static let edgeBackZone: CGFloat = 20
    /// 左滑返回的提交距离（松手时左滑超过这个距离就返回）。
    private static let edgeBackDistance: CGFloat = 60

    private enum DragMode {
        case none, seek, brightness, volume, dismiss, edgeDismiss, edgeBack
    }

    private var mode: DragMode = .none
    private var startValue: Double = 0
    private var startPoint: CGPoint = .zero
    private var didDrag = false
    private var longPressFired = false
    private var doubleJustRecognized = false
    private var isBoosting = false
    private var restoreRate: Double = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = true
        isMultipleTouchEnabled = true

        // 单击锚点：永远失败（双击的失败依赖）。
        // 所有识别器都不推迟向视图交付触摸（delaysTouchesEnded = false）。
        singleTapGate.cancelsTouchesInView = false
        singleTapGate.delaysTouchesBegan = false
        singleTapGate.delaysTouchesEnded = false
        singleTapGate.delegate = self
        singleTapGate.addTarget(self, action: #selector(handleSingleTapGate))
        addGestureRecognizer(singleTapGate)

        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        doubleTap.delaysTouchesBegan = false
        doubleTap.delaysTouchesEnded = false
        doubleTap.delegate = self
        doubleTap.addTarget(self, action: #selector(handleDoubleTap))
        addGestureRecognizer(doubleTap)
        doubleTap.require(toFail: singleTapGate)

        // 长按：≥500ms 且位移 <10pt → 2 倍速。
        longPress.minimumPressDuration = 0.5
        longPress.allowableMovement = Self.movementCancel
        longPress.cancelsTouchesInView = false
        longPress.delaysTouchesBegan = false
        longPress.delaysTouchesEnded = false
        longPress.delegate = self
        longPress.addTarget(self, action: #selector(handleLongPress))
        addGestureRecognizer(longPress)

        // 拖动：单指。
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.delaysTouchesBegan = false
        pan.delaysTouchesEnded = false
        pan.delegate = self
        pan.addTarget(self, action: #selector(handlePan))
        addGestureRecognizer(pan)

        // 捏合：双指。
        pinch.cancelsTouchesInView = false
        pinch.delaysTouchesBegan = false
        pinch.delaysTouchesEnded = false
        pinch.delegate = self
        pinch.addTarget(self, action: #selector(handlePinch))
        addGestureRecognizer(pinch)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 原始触摸（单击 0 延迟）

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        startPoint = touches.first?.location(in: self) ?? .zero
        didDrag = false
        longPressFired = false
        doubleJustRecognized = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        let dx = abs(point.x - startPoint.x)
        let dy = abs(point.y - startPoint.y)
        if dx > Self.movementCancel || dy > Self.movementCancel {
            didDrag = true
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        // 滑动了、长按已经触发 → 本次触摸不算点击。
        guard !didDrag, !longPressFired else { return }
        // 多指（捏合）不当作单击。
        guard touches.count == 1, (event?.allTouches?.count ?? 1) == 1 else { return }
        // 双击的第二拍：系统双击识别器已经成立 → 不补发单击。
        guard !doubleJustRecognized, doubleTap.state != .ended else { return }
        onSingleTap?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        didDrag = true
    }

    // MARK: - 双击

    @objc private func handleSingleTapGate(_ recognizer: UITapGestureRecognizer) {
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        doubleJustRecognized = true
        fireDoubleTap()
    }

    private func fireDoubleTap() {
        let width = max(bounds.width, 1)
        let x = doubleTap.location(in: self).x
        let fraction = x / width
        let zone: MobilePlayerDoubleTapZone = fraction < 1.0 / 3.0 ? .rewind
            : (fraction > 2.0 / 3.0 ? .forward : .toggle)
        switch zone {
        case .rewind:
            hudModel?.showStep(MobilePlayerHUD(kind: .step, icon: "gobackward.10", text: "后退 10 秒", stepBackward: true))
            MobileHaptics.light()
        case .forward:
            hudModel?.showStep(MobilePlayerHUD(kind: .step, icon: "goforward.10", text: "前进 10 秒"))
            MobileHaptics.light()
        case .toggle:
            MobileHaptics.selection()
        }
        onDoubleTap?(zone)
    }

    // MARK: - 长按（2 倍速）

    @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            longPressFired = true
            startBoost()
        case .ended, .cancelled, .failed:
            endBoost()
        default:
            break
        }
    }

    private func startBoost() {
        guard !isBoosting,
              let playback,
              playback.isReady,
              playback.isPlaying,
              !playback.isScrubbing else { return }
        isBoosting = true
        restoreRate = playback.playbackRate
        playback.playbackRate = max(2.0, restoreRate)
        hudModel?.showLevel(MobilePlayerHUD(
            kind: .boost,
            icon: "forward.fill",
            text: String(format: "%.1fx", playback.playbackRate)
        ))
        MobileHaptics.medium()
    }

    private func endBoost() {
        guard isBoosting else { return }
        isBoosting = false
        playback?.playbackRate = restoreRate
        hudModel?.clearHUD()
    }

    // MARK: - 拖动（方向一次锁定）

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        switch recognizer.state {
        case .began:
            // UIKit can deliver .began with zero translation. Wait for a real
            // direction before locking seek vs brightness/volume for this pan.
            mode = .none
            didDrag = true
            fallthrough
        case .changed:
            if mode == .none {
                guard max(abs(translation.x), abs(translation.y)) >= 3 else { return }
                beginDrag(translation: translation)
            }
            updateDrag(translation: translation)
        case .ended, .cancelled, .failed:
            if mode == .seek && recognizer.state == .ended { updateDrag(translation: translation) }
            endDrag(translation: translation, cancelled: recognizer.state != .ended)
        default:
            break
        }
    }

    private func beginDrag(translation: CGPoint) {
        guard let playback, playback.isReady, !isBoosting else { return }
        didDrag = true
        // 方向判定：`|dx| > |dy| × 1.2` 判横向，否则纵向；一次触摸内锁定不改判。
        let dx = abs(translation.x)
        let dy = abs(translation.y)
        let horizontal = dx > dy * Self.horizontalRatio
        if horizontal {
            if startPoint.x <= Self.edgeBackZone {
                // 左缘 20pt 带内：优先判为返回，不当作拖动进度。
                if allowsEdgeDismiss, translation.x > 0 {
                    // 横屏保留原有的「左缘右滑退出」。
                    mode = .edgeDismiss
                    hudModel?.showLevel(MobilePlayerHUD(
                        kind: .edge,
                        icon: "chevron.left",
                        text: "继续右滑退出"
                    ))
                    return
                }
                // 竖屏：带内拖动即返回上一级（系统返回手势同款：左缘往右滑）。
                mode = .edgeBack
                hudModel?.showLevel(MobilePlayerHUD(
                    kind: .edge,
                    icon: "arrow.left",
                    text: translation.x < 0 ? "继续左滑返回" : "继续右滑返回"
                ))
                return
            }
            mode = .seek
            startValue = playback.currentTime
            playback.isScrubbing = true
        } else if allowsDismissDrag && !controlsVisible {
            // 控制层隐藏时，竖向下滑＝收起播放页（与亮度 / 音量互斥）。
            mode = .dismiss
        } else {
            // 控制层显示时：左半＝亮度，右半＝音量。
            let leftHalf = startPoint.x < bounds.width / 2
            mode = leftHalf ? .brightness : .volume
            startValue = leftHalf ? (hudModel?.videoBrightness ?? 1) : Double(MobileSystemVolume.shared.value)
        }
    }

    private func updateDrag(translation: CGPoint) {
        guard let playback else { return }
        switch mode {
        case .seek:
            let span = max(playback.duration, 1)
            let delta = Double(translation.x / max(bounds.width, 1)) * span
            let target = min(max(startValue + delta, 0), span)
            playback.scrubTime = target
        case .brightness:
            let level = min(max(startValue + Double(translation.y) / -300, 0.02), 1)
            hudModel?.videoBrightness = level
            hudModel?.showLevel(MobilePlayerHUD(
                kind: .level,
                icon: "sun.max.fill",
                text: "\(Int(level * 100))%",
                level: level,
                onLeadingSide: true
            ))
        case .volume:
            let level = min(max(startValue + Double(translation.y) / -300, 0), 1)
            MobileSystemVolume.shared.set(Float(level))
            hudModel?.showLevel(MobilePlayerHUD(
                kind: .level,
                icon: Self.volumeIcon(level),
                text: "\(Int(level * 100))%",
                level: level,
                onLeadingSide: false
            ))
        case .dismiss:
            let pull = max(translation.y, 0)
            onDismissPull?(pull)
        case .edgeDismiss:
            let progress = min(max(translation.x / Self.edgeDistance, 0), 1)
            hudModel?.showLevel(MobilePlayerHUD(
                kind: .edge,
                icon: "chevron.left",
                text: progress >= 1 ? "松手退出" : "继续右滑退出"
            ))
        case .edgeBack:
            let travel = translation.x > 0 ? translation.x : -translation.x
            let progress = min(max(travel / Self.edgeBackDistance, 0), 1)
            hudModel?.showLevel(MobilePlayerHUD(
                kind: .edge,
                icon: "arrow.left",
                text: progress >= 1 ? "松手返回" : (translation.x < 0 ? "继续左滑返回" : "继续右滑返回")
            ))
        case .none:
            break
        }
    }

    private func endDrag(translation: CGPoint, cancelled: Bool) {
        switch mode {
        case .seek:
            if cancelled { playback?.isScrubbing = false } else { playback?.finishScrub() }
            hudModel?.clearHUD()
        case .brightness, .volume:
            // 松手保留（不回弹），HUD 300ms 后淡出。
            hudModel?.hideLevel()
        case .dismiss:
            let pull = max(translation.y, 0)
            let projected = cancelled ? pull : max(translation.y, pull)
            let committed = !cancelled && (pull > Self.dismissDistance || projected > Self.dismissProjected)
            onDismissResult?(committed)
        case .edgeDismiss:
            hudModel?.clearHUD()
            if !cancelled, translation.x > Self.edgeDistance {
                onDismissResult?(true)
            }
        case .edgeBack:
            hudModel?.clearHUD()
            // 松手时在带内拖动超过 60pt → 返回上一级。
            let travel = abs(translation.x)
            if !cancelled, travel > Self.edgeBackDistance {
                MobileHaptics.light()
                onEdgeBack?()
            }
        case .none:
            break
        }
        mode = .none
    }

    // MARK: - 捏合（适应 / 填充）

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        let magnification = recognizer.scale
        guard magnification > 0 else { return }
        onPinch?(magnification)
    }

    /// 音量分三档换图标（规格 §2.2）。
    static func volumeIcon(_ level: Double) -> String {
        if level <= 0.001 { return "speaker.slash.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    // MARK: - 识别器代理

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    /// 单击锚点永远失败：双击因此不必等任何延迟。
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer !== singleTapGate
    }
}
