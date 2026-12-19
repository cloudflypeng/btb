import SwiftUI
import Network
import Observation
import UIKit

// MARK: - 阈值与文案（设计规格 §2 / §3 / §3.1）

/// 全局等待 / 失败态的阈值（设计规格 §2）。
///
/// 实测（模拟器主路径 154 个请求）：P50 147ms、P95 333ms、最长 385ms，0 失败。
/// 界面阈值取 8 秒：远高于实测 P95（24 倍），同时 **必须 ≥ 内核 RPC 总超时（8s）**
/// ——否则用户点「重试」时内核那边旧请求还挂着，会叠一个请求、旧结果也会盖掉新结果。
///
/// 内核侧：单次尝试超时 6 秒（幂等 GET 最多重试 2 次），RPC 总超时 8 秒。
enum MobileWaitState {
    /// 0–400ms：不显示骨架、不显示 loading（避免闪）。
    static let skeletonDelay: TimeInterval = 0.4
    /// >8s：停止转圈，切到失败态。必须 ≥ 内核 RPC 总超时（8s）。
    static let timeout: TimeInterval = 8
    /// 「重试」点一下后禁用 1s，防连点。
    static let retryLockout: TimeInterval = 1
}

/// 全局等待 / 失败态文案（设计规格 §3；§3.1 的旧文案统一收到这里）。
enum MobileWaitCopy {
    static let errorTitle = "加载失败，请重试"
    static let errorAction = "重试"
    static let offlineTitle = "当前无网络连接"
}

// MARK: - 三段式等待状态机（设计规格 §2）

/// 一次请求在界面上的等待阶段。
enum MobileWaitPhase: Equatable {
    /// 没有请求在飞（也没有失败）。
    case idle
    /// 0–400ms：什么都不显示，避免骨架闪一下。
    case waiting
    /// 400ms–超时：显示骨架 / ProgressView。
    case skeleton
    /// 超时 或请求失败：显示失败态。
    case failed
}

/// 等待状态机：把「请求在飞」翻译成界面上的四段状态。
///
/// - `begin()`：请求开始。0–400ms 不显示，400ms 起显示骨架，超过 `MobileWaitState.timeout` 切失败态。
/// - `succeed()`：请求成功，回到 `idle`。
/// - `fail()`：请求失败，直接切失败态。
/// - `retry()`：点「重试」——立刻回到骨架态，并从这一刻重新开始一轮超时计时。
@Observable
@MainActor
final class MobileWaitMachine {
    private(set) var phase: MobileWaitPhase = .idle
    @ObservationIgnored private var timer: Task<Void, Never>?
    /// 「重试」后紧接着到来的那次请求：直接续上骨架态，不要退回空白。
    @ObservationIgnored private var isRetryContinuation = false

    /// 把请求状态接进来（pending = 请求在飞，failed = 已经失败）。
    func update(pending: Bool, failed: Bool) {
        if failed {
            fail()
        } else if pending {
            begin()
        } else {
            succeed()
        }
    }

    /// 请求开始。
    func begin() {
        if isRetryContinuation {
            // 沿用「重试」那一刻的骨架态与超时计时，不闪回空白。
            isRetryContinuation = false
            return
        }
        timer?.cancel()
        phase = .waiting
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.nanoseconds(MobileWaitState.skeletonDelay))
            guard !Task.isCancelled else { return }
            self?.phase = .skeleton
            try? await Task.sleep(nanoseconds: Self.nanoseconds(MobileWaitState.timeout - MobileWaitState.skeletonDelay))
            guard !Task.isCancelled else { return }
            self?.phase = .failed
        }
    }

    /// 请求成功。
    func succeed() {
        timer?.cancel()
        timer = nil
        isRetryContinuation = false
        phase = .idle
    }

    /// 请求失败。
    func fail() {
        timer?.cancel()
        timer = nil
        isRetryContinuation = false
        phase = .failed
    }

    /// 「重试」：立刻回到骨架态（不再停在失败态），并重新开始一轮超时计时。
    func retry() {
        timer?.cancel()
        isRetryContinuation = true
        phase = .skeleton
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.nanoseconds(MobileWaitState.timeout))
            guard !Task.isCancelled else { return }
            self?.phase = .failed
        }
    }

    private static func nanoseconds(_ seconds: TimeInterval) -> UInt64 {
        UInt64(max(0, seconds) * 1_000_000_000)
    }
}

/// 状态机的驱动 key：`pending` / `failed` 任一变化就重新对表。
struct MobileWaitKey: Equatable {
    let pending: Bool
    let failed: Bool
}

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

/// 网络状态：只用 `NWPathMonitor` 判断「当前无网络连接」这条细条的显示与否。
@Observable
final class MobileNetworkMonitor {
    static let shared = MobileNetworkMonitor()

    private(set) var isOffline = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "btb.network.monitor")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status != .satisfied
            DispatchQueue.main.async {
                self?.isOffline = offline
            }
        }
        monitor.start(queue: queue)
    }
}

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
