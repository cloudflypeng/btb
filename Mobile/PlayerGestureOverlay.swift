import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

/// 播放页手势层（规格 `design-player-controls-apple.md` §1 / §2.2）。
///
/// **全部用系统手势识别器仲裁，不自己写定时器**：
///
/// | 手势 | 识别器 | 说明 |
/// |---|---|---|
/// | 单击 | `touchesEnded` 直发 | **0 延迟**，不等双击失败 |
/// | 双击 | `UITapGestureRecognizer`（`numberOfTapsRequired = 2`） | **叠加**在单击之上，不撤销单击 |
/// | 长按 | `UILongPressGestureRecognizer`（500ms，位移 <10pt） | 2 倍速，松手恢复 |
/// | 拖动 | `UIPanGestureRecognizer` | >10pt 取消点击；方向一次锁定 |
/// | 捏合 | `UIPinchGestureRecognizer` | 适应 / 填充 |
///
/// **双击的失败依赖**：`doubleTap.require(toFail: singleTapGate)`——`singleTapGate`
/// 是一个 1 拍的 `UITapGestureRecognizer`，它**永远失败**（`gestureRecognizerShouldBegin`
/// 返回 false），所以双击**不必等任何延迟**就能成立；而单击的行为由
/// `touchesEnded` 直接发出（0 延迟），双击**不会撤销**它。
///
/// **单击只发一次**：双击的第二拍到达时，系统双击识别器已经成立
/// （`state == .ended`），这一拍**不再补发单击**，所以控制层不会「闪一下又关掉」。
enum PlayerDoubleTapZone {
    case rewind, toggle, forward
}

/// 手势层产出的提示（由 SwiftUI 层渲染，规格 §2 表）。
struct PlayerHUD: Equatable {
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

/// 手势层与 SwiftUI 层之间的共享状态：HUD、缩放胶囊、画面亮度。
@MainActor
@Observable
final class PlayerOverlayState {
    /// 当前 HUD。
    var hud: PlayerHUD?
    /// 捏合缩放提示胶囊：「适应屏幕」/「填充屏幕」。
    var zoomLabel: String?
    /// ±10 秒提示是否在屏上（控制层据此让开中央大三角）。
    var stepVisible = false
    /// 画面亮度（0…1）：**只调视频画面这一层**，不改屏幕亮度（规格 §2.2）。
    var videoBrightness: Double = 1

    @ObservationIgnored private var hudTask: Task<Void, Never>?
    @ObservationIgnored private var stepTask: Task<Void, Never>?
    @ObservationIgnored private var zoomTask: Task<Void, Never>?

    /// ±10 秒提示：120ms 淡入 → 保持 400ms → 200ms 淡出（共 700ms）。
    /// 减弱动态效果时：静态显示 1 秒后消失。
    func showStep(_ hud: PlayerHUD) {
        stepTask?.cancel()
        hudTask?.cancel()
        stepVisible = true
        let reduce = MobileMotion.reduceMotion
        withAnimation(reduce ? nil : MobileMotion.stepIn) { self.hud = hud }
        stepTask = Task { @MainActor in
            let hold: UInt64 = reduce ? 1_000_000_000 : 520_000_000
            try? await Task.sleep(nanoseconds: hold)
            guard !Task.isCancelled else { return }
            withAnimation(reduce ? nil : MobileMotion.stepOut) { self.hud = nil }
            stepVisible = false
        }
    }

    /// 亮度 / 音量 HUD：拖动过程中常驻，松手 300ms 后淡出。
    func showLevel(_ hud: PlayerHUD) {
        hudTask?.cancel()
        withAnimation(MobileMotion.hudFade) { self.hud = hud }
    }

    /// 松手后 HUD 淡出（300ms 后）。
    func hideLevel() {
        hudTask?.cancel()
        hudTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(MobileMotion.fadeOut) { self.hud = nil }
        }
    }

    /// 提示立刻消失（拖动被放弃、左缘退出结束）。
    func clearHUD() {
        hudTask?.cancel()
        withAnimation(MobileMotion.fadeOut) { self.hud = nil }
    }

    /// 缩放胶囊：1.2 秒后淡出（减弱动态效果时不弹跳，只淡）。
    func showZoom(_ text: String) {
        zoomTask?.cancel()
        withAnimation(MobileMotion.capsuleFade) { zoomLabel = text }
        zoomTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(MobileMotion.fadeOut) { zoomLabel = nil }
        }
    }
}

// MARK: - 手势层（SwiftUI 包装）

struct PlayerGestureOverlay: UIViewRepresentable {
    let playback: MobilePlaybackController
    /// 控制层是否可见：**显示时**左半竖拖＝亮度、右半＝音量；
    /// **隐藏时**竖向下滑＝收起播放页。两者永不同时生效。
    @Binding var showControls: Bool
    @Binding var isFill: Bool
    @Binding var dismissOffset: CGFloat
    /// HUD / 提示的发布口。
    let overlay: PlayerOverlayState
    /// 单击（0 延迟）。
    var onSingleTap: () -> Void
    /// 双击（叠加在单击之上）。
    var onDoubleTap: (PlayerDoubleTapZone) -> Void
    /// 跟手下滑：实时回传拉动距离。
    var onDismissPull: (CGFloat) -> Void
    /// 抬手：true = 完成收起，false = 弹回。
    var onDismissResult: (Bool) -> Void
    /// 捏合结束：倍率（>1 放大、<1 缩小）。
    var onPinch: (CGFloat) -> Void
    /// 竖屏可下滑收起。
    var allowsDismissDrag: Bool
    /// 横屏左缘右滑退出。
    var allowsEdgeDismiss: Bool

    func makeUIView(context: Context) -> PlayerGestureUIView {
        let view = PlayerGestureUIView()
        view.onSingleTap = onSingleTap
        view.onDoubleTap = onDoubleTap
        view.onDismissPull = onDismissPull
        view.onDismissResult = onDismissResult
        view.onPinch = onPinch
        view.playback = playback
        view.overlay = overlay
        view.allowsDismissDrag = allowsDismissDrag
        view.allowsEdgeDismiss = allowsEdgeDismiss
        return view
    }

    func updateUIView(_ uiView: PlayerGestureUIView, context: Context) {
        uiView.onSingleTap = onSingleTap
        uiView.onDoubleTap = onDoubleTap
        uiView.onDismissPull = onDismissPull
        uiView.onDismissResult = onDismissResult
        uiView.onPinch = onPinch
        uiView.playback = playback
        uiView.overlay = overlay
        uiView.allowsDismissDrag = allowsDismissDrag
        uiView.allowsEdgeDismiss = allowsEdgeDismiss
        uiView.controlsVisible = showControls
        uiView.reduceMotion = MobileMotion.reduceMotion
    }
}

// MARK: - 手势层本体

final class PlayerGestureUIView: UIView, UIGestureRecognizerDelegate {

    // MARK: 回调

    var onSingleTap: (() -> Void)?
    var onDoubleTap: ((PlayerDoubleTapZone) -> Void)?
    var onDismissPull: ((CGFloat) -> Void)?
    var onDismissResult: ((Bool) -> Void)?
    var onPinch: ((CGFloat) -> Void)?

    weak var playback: MobilePlaybackController?
    weak var overlay: PlayerOverlayState?

    var allowsDismissDrag = false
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
    private let pinch = UIPinchGestureRecognizer()

    // MARK: 触摸状态

    /// 位移超过这个值就算滑动，取消点击（规格 §1.3）。
    private static let movementCancel: CGFloat = 10
    /// 方向判定的比例：`|dx| > |dy| × 1.2` 判横向。
    private static let horizontalRatio: CGFloat = 1.2
    /// 下滑收起的完成阈值。
    private static let dismissDistance: CGFloat = 110
    /// 下滑收起的速度阈值（预测位移）。
    private static let dismissProjected: CGFloat = 240
    /// 横屏左缘退出的宽度与距离。
    private static let edgeZone: CGFloat = 28
    private static let edgeDistance: CGFloat = 90

    private enum DragMode {
        case none, seek, brightness, volume, dismiss, edgeDismiss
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

        // 单击锚点：永远失败（双击的失败依赖）。
        // 所有识别器都不推迟向视图交付触摸（`delaysTouchesEnded = false`）：
        // 否则双击识别器等第二拍时会把**第一拍的 touchesEnded** 扣住，
        // 单击就不再是 0 延迟，也没法「单击先发生、双击再叠加」。
        singleTapGate.cancelsTouchesInView = false
        singleTapGate.delaysTouchesBegan = false
        singleTapGate.delaysTouchesEnded = false
        singleTapGate.delegate = self
        singleTapGate.addTarget(self, action: #selector(handleSingleTapGate))
        addGestureRecognizer(singleTapGate)

        // 双击：系统识别器，2 拍。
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
        // 划过 10pt 以上就不再算点击。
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
        // 双击的第二拍：系统双击识别器已经成立 → **不补发单击**，
        // 控制层不会「闪一下又关掉」。
        guard !doubleJustRecognized, doubleTap.state != .ended else { return }
        onSingleTap?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        didDrag = true
    }

    // MARK: - 双击

    /// 单击锚点的空动作：它永远失败（见 `gestureRecognizerShouldBegin`）。
    @objc private func handleSingleTapGate(_ recognizer: UITapGestureRecognizer) {
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        switch recognizer.state {
        case .ended:
            doubleJustRecognized = true
            fireDoubleTap()
        default:
            break
        }
    }

    private func fireDoubleTap() {
        let width = max(bounds.width, 1)
        let x = doubleTap.location(in: self).x
        let fraction = x / width
        let zone: PlayerDoubleTapZone = fraction < 1.0 / 3.0 ? .rewind
            : (fraction > 2.0 / 3.0 ? .forward : .toggle)
        switch zone {
        case .rewind:
            overlay?.showStep(PlayerHUD(kind: .step, icon: "gobackward.10", text: "后退 10 秒", stepBackward: true))
            MobileHaptics.light()
        case .forward:
            overlay?.showStep(PlayerHUD(kind: .step, icon: "goforward.10", text: "前进 10 秒"))
            MobileHaptics.light()
        case .toggle:
            // 播放 / 暂停（规格 §5：选择类触感）。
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
        overlay?.showLevel(PlayerHUD(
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
        overlay?.clearHUD()
    }

    // MARK: - 拖动（方向一次锁定）

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        switch recognizer.state {
        case .began:
            beginDrag(translation: translation)
        case .changed:
            updateDrag(translation: translation)
        case .ended, .cancelled, .failed:
            endDrag(translation: translation, cancelled: recognizer.state == .cancelled)
        default:
            break
        }
    }

    private func beginDrag(translation: CGPoint) {
        guard let playback, playback.isReady, !isBoosting else { return }
        // 拖动一旦成立，本次触摸就不再是点击。
        didDrag = true
        // 方向判定：`|dx| > |dy| × 1.2` 判横向，否则纵向；**一次触摸内锁定不改判**。
        let dx = abs(translation.x)
        let dy = abs(translation.y)
        let horizontal = dx > dy * Self.horizontalRatio
        if horizontal {
            if allowsEdgeDismiss,
               startPoint.x <= Self.edgeZone,
               translation.x > 0 {
                mode = .edgeDismiss
                overlay?.showLevel(PlayerHUD(
                    kind: .edge,
                    icon: "chevron.left",
                    text: "继续右滑退出"
                ))
            } else {
                mode = .seek
                startValue = playback.currentTime
                playback.isScrubbing = true
            }
        } else if allowsDismissDrag && !controlsVisible {
            // 控制层隐藏时，竖向下滑＝收起播放页（与亮度 / 音量互斥）。
            mode = .dismiss
        } else {
            // 控制层显示时：左半＝亮度，右半＝音量。
            let leftHalf = startPoint.x < bounds.width / 2
            mode = leftHalf ? .brightness : .volume
            startValue = leftHalf ? (overlay?.videoBrightness ?? 1) : Double(SystemVolume.shared.value)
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
            overlay?.videoBrightness = level
            overlay?.showLevel(PlayerHUD(
                kind: .level,
                icon: "sun.max.fill",
                text: "\(Int(level * 100))%",
                level: level,
                onLeadingSide: true
            ))
        case .volume:
            let level = min(max(startValue + Double(translation.y) / -300, 0), 1)
            SystemVolume.shared.set(Float(level))
            overlay?.showLevel(PlayerHUD(
                kind: .level,
                icon: Self.volumeIcon(level),
                text: "\(Int(level * 100))%",
                level: level,
                onLeadingSide: false
            ))
        case .dismiss:
            // 只往下拉，不越过顶部。
            let pull = max(translation.y, 0)
            onDismissPull?(pull)
        case .edgeDismiss:
            let progress = min(max(translation.x / Self.edgeDistance, 0), 1)
            overlay?.showLevel(PlayerHUD(
                kind: .edge,
                icon: "chevron.left",
                text: progress >= 1 ? "松手退出" : "继续右滑退出"
            ))
        case .none:
            break
        }
    }

    private func endDrag(translation: CGPoint, cancelled: Bool) {
        switch mode {
        case .seek:
            playback?.finishScrub()
            overlay?.clearHUD()
        case .brightness, .volume:
            // 松手保留（不回弹），HUD 300ms 后淡出。
            overlay?.hideLevel()
        case .dismiss:
            let pull = max(translation.y, 0)
            let projected = cancelled ? pull : max(translation.y, pull)
            let committed = !cancelled && (pull > Self.dismissDistance || projected > Self.dismissProjected)
            onDismissResult?(committed)
        case .edgeDismiss:
            overlay?.clearHUD()
            if !cancelled, translation.x > Self.edgeDistance {
                onDismissResult?(true)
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

// MARK: - HUD 渲染（SwiftUI 层）

/// 手势层产出的 HUD：±10 秒、亮度 / 音量、2 倍速、左缘退出。
struct PlayerFeedbackLayer: View {
    let overlay: PlayerOverlayState

    var body: some View {
        ZStack {
            if let hud = overlay.hud {
                hudView(hud)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if let label = overlay.zoomLabel {
                // 缩放胶囊：黑 75%，圆角 18，高 36（规格 §2.2）。
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(Color.black.opacity(0.75), in: Capsule())
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(MobileMotion.fade, value: overlay.hud)
        .animation(MobileMotion.fade, value: overlay.zoomLabel)
    }

    @ViewBuilder
    private func hudView(_ hud: PlayerHUD) -> some View {
        switch hud.kind {
        case .step:
            // ±10 秒：120×48，圆角 12，白 12% 底 + 32 白图标（规格 §2 表），
            // 落在画面左 / 右 1/3。
            GeometryReader { geo in
                Image(systemName: hud.icon)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.white)
                    .frame(width: 120, height: 48)
                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .position(
                        x: hud.stepBackward ? geo.size.width / 6 : geo.size.width * 5 / 6,
                        y: geo.size.height / 2
                    )
            }
        case .level:
            levelHUD(hud)
        case .boost:
            // 2 倍速：64 圆，白 12% 底 + 「2.0x」15/20 Medium。
            Text(hud.text)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Color.white.opacity(0.12), in: Circle())
        case .edge:
            VStack(spacing: 6) {
                Image(systemName: hud.icon)
                    .font(.system(size: 22, weight: .semibold))
                Text(hud.text)
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    /// 亮度 / 音量 HUD：64 圆 + 白 12% 底 + 28 图标 + 圆内竖向进度条（规格 §2.2）。
    private func levelHUD(_ hud: PlayerHUD) -> some View {
        let level = hud.level ?? 0
        return ZStack {
            Circle()
                .fill(.white.opacity(0.12))
                .frame(width: 64, height: 64)

            Image(systemName: hud.icon)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.white)

            // 圆内竖向进度条：白、高 2、底部对齐。
            GeometryReader { geo in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2, height: max(geo.size.height * CGFloat(level), 2))
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: 64, height: 64)
            .padding(.bottom, 10)
        }
        .frame(width: 64, height: 64)
        .frame(maxWidth: .infinity, alignment: hud.onLeadingSide ? .leading : .trailing)
        .padding(.horizontal, 32)
    }
}

/// Sets the system output volume through the hidden `MPVolumeView` slider;
/// `AVAudioSession.outputVolume` is read-only.
@MainActor
final class SystemVolume {
    static let shared = SystemVolume()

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
