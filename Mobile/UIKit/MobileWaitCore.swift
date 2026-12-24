import Foundation
import Network
import Observation

// 全局等待 / 失败态阈值、文案、三段式等待状态机（与 UI 框架无关）和网络状态监视。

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

// MARK: - 离线监视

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
