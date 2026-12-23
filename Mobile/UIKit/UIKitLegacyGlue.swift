import AVFoundation
import UIKit

// MARK: - 基础类型与播放画布

/// 底部五个 Tab。
enum MobileTab: Hashable, CaseIterable, Identifiable {
    case home
    case dynamic
    case discover
    case messages
    case profile

    var id: Self { self }

    var title: String {
        switch self {
        case .home: return "首页"
        case .dynamic: return "动态"
        case .discover: return "发现"
        case .messages: return "消息"
        case .profile: return "我的"
        }
    }

    /// 底栏图标：SF Symbols 风格（苹果风，规格 §8）。
    var symbol: String? {
        switch self {
        case .home: return "house"
        case .dynamic: return "paperplane"
        case .discover: return "square.grid.2x2"
        case .messages: return "ellipsis.bubble"
        case .profile: return "person"
        }
    }

    /// 选中态的实心图标名。
    var filledSymbol: String? {
        switch self {
        case .home: return "house.fill"
        case .dynamic: return "paperplane.fill"
        case .discover: return "square.grid.2x2.fill"
        case .messages: return "ellipsis.bubble.fill"
        case .profile: return "person.fill"
        }
    }
}

/// 播放页的两个内容区（规格 §1.1）：简介与评论互斥显示。
enum PlayerInfoTab {
    case intro
    case comments
}

/// 播放画布：`AVPlayerLayer` 直接做 backing layer。
final class VideoSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var onLayerReady: ((AVPlayerLayer) -> Void)?
    /// Fires once the layer has a decoded frame to present (B2 first frame).
    var onLayerReadyForDisplay: (() -> Void)?

    private var readyObservation: NSKeyValueObservation?
    private var reportedReadyForDisplay = false

    private var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    var player: AVPlayer? {
        get { playerLayer.player }
        set {
            playerLayer.player = newValue
            observeDisplayReadiness()
            notifyLayerReady()
        }
    }

    /// D1: pinch switches between fit and fill.
    var isFill: Bool = false {
        didSet {
            guard oldValue != isFill else { return }
            playerLayer.videoGravity = isFill ? .resizeAspectFill : .resizeAspect
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        notifyLayerReady()
    }

    private func observeDisplayReadiness() {
        readyObservation?.invalidate()
        readyObservation = nil
        reportedReadyForDisplay = false
        readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor [weak self] in
                guard let self, !self.reportedReadyForDisplay else { return }
                self.reportedReadyForDisplay = true
                self.onLayerReadyForDisplay?()
            }
        }
    }

    func notifyLayerReady() {
        guard window != nil, playerLayer.player != nil else { return }
        onLayerReady?(playerLayer)
    }
}

// MARK: - 屏幕方向与顶层控制器

@MainActor
func requestVideoOrientation(_ mask: UIInterfaceOrientationMask) {
    let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
        ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard let scene else { return }
    scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
}

extension UIApplication {
    func topViewController() -> UIViewController? {
        let scene = connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
