import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 批 C（0.4.0）动效参数。
///
/// **全部写死时长与 spring 的 response / dampingFraction**，不随主题变化。
/// 真源：`team/design/deliverables/btb-bili-replica/design-motion-interaction.md` §1。
///
/// | 名称 | 参数 | 用途 |
/// |---|---|---|
/// | `snappy` | spring(0.32, 0.86) | 列表行增删、卡片展开 |
/// | `press` | 120ms easeOut | 按下瞬间 |
/// | `release` | spring(0.28, 0.72) | 松手回弹 |
/// | `fade` | 180ms easeOut | 内容交叉淡入 |
/// | `fadeOut` | 150ms easeIn | 消失 |
/// | `panel` | spring(0.38, 0.86) | 跟随手指的转场 |
/// | `pop` | spring(0.30, 0.70) | 轻反馈（点赞、勾选） |
enum MobileMotion {
    /// 列表行增删 / 卡片展开。
    static var snappy: Animation { .spring(response: 0.32, dampingFraction: 0.86) }
    /// 按下瞬间（无回弹）。
    static var press: Animation { .easeOut(duration: 0.12) }
    /// 松手回弹。
    static var release: Animation { .spring(response: 0.28, dampingFraction: 0.72) }
    /// 内容交叉淡入。
    static var fade: Animation { .easeOut(duration: 0.18) }
    /// 消失。
    static var fadeOut: Animation { .easeIn(duration: 0.15) }
    /// 跟随手指的转场。
    static var panel: Animation { .spring(response: 0.38, dampingFraction: 0.86) }
    /// 轻反馈（点赞、勾选）。
    static var pop: Animation { .spring(response: 0.30, dampingFraction: 0.70) }
    /// 加载失败态出现。
    static var failureIn: Animation { .easeOut(duration: 0.20) }
    /// 离线顶条进入 / 消失。
    static var bannerIn: Animation { .easeOut(duration: 0.20) }
    static var bannerOut: Animation { .easeIn(duration: 0.20) }
    /// 计数 / 文案淡入（150ms）。
    static var countFade: Animation { .easeOut(duration: 0.15) }
    /// Tab 选中块淡入（150ms）。
    static var selectionFade: Animation { .easeOut(duration: 0.15) }
    /// 骨架 → 内容交叉淡入（180ms，与 `fade` 同参数，语义单独命名）。
    static var skeletonFade: Animation { .easeOut(duration: 0.18) }

    // MARK: - 播放页（规格 §4）

    /// 控制层出现：200ms ease-out，透明度 0→1。
    static var controlLayerIn: Animation { .easeOut(duration: 0.20) }
    /// 控制层隐藏：250ms ease-in（含材质与渐变）。
    static var controlLayerOut: Animation { .easeIn(duration: 0.25) }
    /// 进度条滑块出现：120ms 缩放 0→1。
    static var knobIn: Animation { .easeOut(duration: 0.12) }
    /// ±10 秒提示：120ms 淡入。
    static var stepIn: Animation { .easeOut(duration: 0.12) }
    /// ±10 秒提示：200ms 淡出。
    static var stepOut: Animation { .easeIn(duration: 0.20) }
    /// 2 倍速 / HUD 提示：150ms 淡入。
    static var hudFade: Animation { .easeOut(duration: 0.15) }
    /// 缩放胶囊：150ms 淡入（减弱动态效果时不弹跳）。
    static var capsuleFade: Animation { .easeOut(duration: 0.15) }
    /// 暂停大三角：150ms scale 0.9→1 + 淡入。
    static var pauseTriangleIn: Animation { .easeOut(duration: 0.15) }
    /// 跟手下滑收起：spring(0.38, 0.86)，抬手按速度决定完成或回弹。
    static var dismissPanel: Animation { .spring(response: 0.38, dampingFraction: 0.86) }

    /// 系统「减弱动态效果」是否开启。
    static var reduceMotion: Bool {
        #if canImport(UIKit)
        UIAccessibility.isReduceMotionEnabled
        #else
        false
        #endif
    }

    /// 减弱动态效果时把动画降级：
    /// - 位移 / 缩放类（snappy / panel / pop / release）→ 换成淡入淡出；
    /// - 纯淡入淡出（fade / fadeOut）→ 直接替换（返回 `nil`，不动画）。
    static func degrade(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        guard reduceMotion else { return animation }
        switch animation {
        default:
            return .easeOut(duration: 0.15)
        }
    }

    /// 减弱动态效果时「直接替换，不动画」。
    static func none(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : fade
    }
}

// MARK: - 按下反馈

/// 按下反馈（规格 §6）：**透明度 0.9**（列表行不缩放，避免整屏元素抖动）+ light 触感。
///
/// - `scale` 为 `nil` 时只变透明度（列表行用这个）；
/// - `scale` 有值时按 `press` 曲线轻微缩放（独立按钮用这个）；
/// - 开启「减弱动态效果」时**只变透明度，不缩放**（降级表）。
struct MobilePressStyle: ButtonStyle {
    var scale: CGFloat? = nil
    var haptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        MobilePressBody(configuration: configuration, scale: scale, haptic: haptic)
    }
}

private struct MobilePressBody: View {
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat?
    let haptic: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        let canScale = !reduceMotion && scale != nil
        configuration.label
            .opacity(pressed ? 0.9 : 1)
            .scaleEffect(canScale && pressed ? (scale ?? 1) : 1)
            .animation(MobileMotion.press, value: pressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in
                isPressed && haptic
            }
    }
}

extension View {
    /// 列表行的按下反馈：只变透明度 + light 触感（不缩放）。
    func mobileFlatPressStyle() -> some View {
        buttonStyle(MobilePressStyle(scale: nil))
    }

    /// 独立按钮的按下反馈：轻微缩放 + light 触感（减弱动态效果时只变透明度）。
    func mobilePressStyle(scale: CGFloat = 0.96) -> some View {
        buttonStyle(MobilePressStyle(scale: scale))
    }
}

// MARK: - 点赞心形

/// 点赞心形（规格 §1.2）：scale 1 → 1.25 → 1，共 260ms；计数淡入 150ms。
///
/// 「减弱动态效果」时：**心形直接出现，不弹跳**，计数变化保留。
struct MobileLikeHeart: View {
    /// 每次自增即重播一次。
    let trigger: Int
    /// 触发的位置（相对心形自身）。
    var offset: CGSize = .zero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var popped = false

    var body: some View {
        ZStack {
            if visible {
                Image(systemName: "heart.fill")
                    .font(.system(size: 58, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.28), radius: 6, x: 0, y: 2)
                    .scaleEffect(popped ? 1 : 1.25)
                    .opacity(visible ? 1 : 0)
                    .offset(offset)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in play() }
    }

    private func play() {
        guard trigger > 0 else { return }
        if reduceMotion {
            // 不弹跳：直接出现 → 停一下 → 淡出。
            visible = true
            popped = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                withAnimation(MobileMotion.fadeOut) { visible = false }
            }
            return
        }
        popped = false
        visible = true
        withAnimation(MobileMotion.pop) { popped = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            withAnimation(MobileMotion.fadeOut) { visible = false }
        }
    }
}

// MARK: - 内容淡入（骨架 → 内容）

extension View {
    /// 骨架 → 内容的交叉淡入（180ms）。减弱动态效果时直接替换（无淡入）。
    func mobileSkeletonFade(reduceMotion: Bool) -> some View {
        modifier(MobileSkeletonFadeModifier(reduceMotion: reduceMotion))
    }
}

private struct MobileSkeletonFadeModifier: ViewModifier {
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .transition(reduceMotion ? .identity : .opacity)
            .animation(reduceMotion ? nil : MobileMotion.skeletonFade, value: reduceMotion)
    }
}
