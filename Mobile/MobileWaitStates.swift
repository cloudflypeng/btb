import SwiftUI
import Network
import Observation
import UIKit


private struct MobileWaitMachineModifier: ViewModifier {
    let pending: Bool
    let failed: Bool
    let machine: MobileWaitMachine

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .task(id: MobileWaitKey(pending: pending, failed: failed)) {
                await machine.update(pending: pending, failed: failed)
            }
            // 骨架 → 内容交叉淡化入（180ms）；减弱动态效果时直接替换（无淡入）。
            .animation(reduceMotion ? nil : MobileMotion.skeletonFade, value: machine.phase)
            .onChange(of: machine.phase) { _, phase in
                // 失败：error 触感（屏幕上同时有文字与图标，不靠触感单独传信息）。
                if phase == .failed {
                    MobileHaptics.error()
                }
            }
    }
}

extension View {
    /// 把请求状态接到等待状态机上：0–400ms 空白 → 400ms–超时 骨架 → 超时 失败态。
    func mobileWait(pending: Bool, failed: Bool, machine: MobileWaitMachine) -> some View {
        modifier(MobileWaitMachineModifier(pending: pending, failed: failed, machine: machine))
    }
}

// MARK: - 失败态组件（设计规格 §3）

/// 全局失败态：`wifi.exclamationmark` 28 `ink3` + 「加载失败，请重试」15 `ink2` +
/// 「重试」pink 文字按钮；居中、垂直间距 8、区块高 96。
struct MobileFailureState: View {
    let onRetry: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
            Text(MobileWaitCopy.errorTitle)
                .biliFont(.body)
                .foregroundStyle(Bili.ink2(scheme))
                .multilineTextAlignment(.center)
            MobileRetryTextButton(onRetry: onRetry)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 96)
        .multilineTextAlignment(.center)
        .transition(.opacity)
    }
}

/// 已有旧数据时的失败轻提示（不清空列表）：图标 12 `ink3` + 文案 12 `ink2` + 「重试」pink。
struct MobileFailureBanner: View {
    let onRetry: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
            Text(MobileWaitCopy.errorTitle)
                .biliFont(.sub12)
                .foregroundStyle(Bili.ink2(scheme))
                .lineLimit(1)
            Spacer(minLength: 8)
            MobileRetryTextButton(style: .sub12, minHeight: 28, onRetry: onRetry)
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 36)
        .background(Bili.canvasAlt(scheme))
        .transition(.opacity)
    }
}

/// 「重试」文字按钮（pink）：点一下后**立即变成加载中并禁用**，防连点叠请求。
struct MobileRetryTextButton: View {
    var style: BiliTextStyle = .caption
    var minHeight: CGFloat = 32
    let onRetry: () -> Void

    @State private var locked = false

    var body: some View {
        Button(action: tap) {
            HStack(spacing: 4) {
                if locked {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Text(MobileWaitCopy.errorAction)
                        .biliFont(style)
                }
            }
            .foregroundStyle(Bili.pink)
            .padding(.horizontal, 8)
            .frame(minHeight: minHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityLabel(MobileWaitCopy.errorAction)
        .animation(MobileMotion.fade, value: locked)
    }

    private func tap() {
        guard !locked else { return }
        locked = true
        onRetry()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(MobileWaitState.retryLockout * 1_000_000_000))
            locked = false
        }
    }
}

/// 播放页视频区的失败态（设计规格 §4）：黑底，中央 `exclamationmark.triangle` 32（白 70%）
/// + 「加载失败，请重试」15 白 + 「重试」白描边胶囊 80×32。不自动重试，等用户点。
struct MobileVideoFailureState: View {
    let onRetry: () -> Void
    @State private var locked = false

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.white.opacity(0.7))
            Text(MobileWaitCopy.errorTitle)
                .biliFont(.body)
                .foregroundStyle(.white)
            Button(action: tap) {
                Text(MobileWaitCopy.errorAction)
                    .biliFont(.caption)
                    .foregroundStyle(.white)
                    .frame(width: 80, height: 32)
                    .overlay {
                        Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1)
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(locked)
        }
        .multilineTextAlignment(.center)
    }

    private func tap() {
        guard !locked else { return }
        locked = true
        onRetry()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(MobileWaitState.retryLockout * 1_000_000_000))
            locked = false
        }
    }
}

// MARK: - 图片失败（设计规格 §5）

/// 封面 / 图片：底色 `canvasAlt`，加载失败时中间一个 12pt `wifi.exclamationmark`（`ink3`）。
/// 单张图慢或失败不影响其它行，也不弹整屏错误。
struct MobileCoverImage: View {
    let url: URL?
    var fill: Color? = nil
    /// 已知的显示尺寸（点）。给了它就不测量宽度：行内不用 `GeometryReader`，
    /// 封面直接按「显示尺寸 × scale」降采样（规格 §5 第 3 条）。
    var displaySize: CGSize? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var failed = false
    @State private var pixels = 0

    var body: some View {
        Rectangle()
            .fill(fill ?? Bili.canvasAlt(scheme))
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else if failed {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Bili.ink3(scheme))
                }
            }
            .clipped()
            .animation(.easeOut(duration: 0.2), value: image != nil)
            .background {
                if displaySize == nil {
                    GeometryReader { proxy in
                        Color.clear.preference(key: MobileCoverWidthKey.self, value: proxy.size.width)
                    }
                }
            }
            .onPreferenceChange(MobileCoverWidthKey.self) { width in
                guard displaySize == nil, width > 0 else { return }
                let px = BtbImageCache.bucket(Int((width * displayScale).rounded(.up)))
                if px != pixels { pixels = px }
            }
            .onChange(of: displaySize) { _, size in
                guard let size else { return }
                let px = BtbImageCache.bucket(Int((size.width * displayScale).rounded(.up)))
                if px != pixels { pixels = px }
            }
            .task(id: LoadKey(url: url, pixels: pixels)) { await load() }
            .accessibilityHidden(true)
    }

    private struct LoadKey: Equatable {
        let url: URL?
        let pixels: Int
    }

    private func load() async {
        guard pixels > 0 else { return }
        guard let url else {
            image = nil
            failed = false
            return
        }
        if let cached = BtbImageCache.shared.image(for: url, pixels: pixels) {
            image = cached
            failed = false
            return
        }
        if image == nil, let any = BtbImageCache.shared.image(for: url) {
            image = any
            failed = false
            return
        }
        let loaded = await BtbImageCache.shared.load(url, pixels: pixels)
        guard !Task.isCancelled else { return }
        if let loaded {
            image = loaded
            failed = false
        } else {
            failed = true
        }
    }
}

private struct MobileCoverWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - 离线提示（设计规格 §6）


/// 离线细条：「当前无网络连接」12 `ink3`，高 24，只在无网时出现，有网即消失。
struct MobileOfflineBanner: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(MobileWaitCopy.offlineTitle)
            .biliFont(.sub12)
            .foregroundStyle(Bili.ink3(scheme))
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .background(Bili.canvasAlt(scheme))
            .accessibilityLabel(MobileWaitCopy.offlineTitle)
            .transition(.opacity)
    }
}

/// 在页面顶部挂一条离线细条。
struct MobileOfflineBannerModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if MobileNetworkMonitor.shared.isOffline {
                MobileOfflineBanner()
            }
            content
        }
        // 离线顶条：进入 200ms easeOut、消失 200ms easeIn；减弱动态效果时直接出现。
        .animation(MobileMotion.reduceMotion ? nil : MobileMotion.bannerIn, value: MobileNetworkMonitor.shared.isOffline)
    }
}

extension View {
    /// 顶部挂离线细条（只在无网时出现）。
    func mobileOfflineBanner() -> some View {
        modifier(MobileOfflineBannerModifier())
    }
}
