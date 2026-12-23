import SwiftUI

enum MobileSheetRoute: Hashable {
    case up(MobileUPRoute)
}

@MainActor
@Observable
final class MobileRouter {
    var selectedTab: MobileTab = .home
    var isPlayerPresented = false
    /// Bumped when the bottom tab that is already selected is tapped again
    /// (#3): the page jumps back to its top, as the YouTube tab does.
    var retapToken = 0
    /// The bottom bar is off-screen: the feed owns the whole screen while it
    /// scrolls down, exactly like the header.
    var tabBarHidden = false
    private var pushedBarDepth = 0

    /// 推入页出现：收起底部自绘栏（B1-7）。允许多层推入页嵌套。
    func pushHidesTabBar() {
        pushedBarDepth += 1
        tabBarHidden = true
    }

    /// 推入页消失：回到根页面时恢复底栏。
    func popHidesTabBar() {
        pushedBarDepth = max(0, pushedBarDepth - 1)
        if pushedBarDepth == 0 {
            tabBarHidden = false
        }
    }
    var rootVideo: VideoItem?
    var path: [MobileSheetRoute] = []

    /// UIKit 外壳接播放页的入口（临时：未转换的 SwiftUI 页面点卡片也走这里）。
    static var onOpenVideo: ((VideoItem) -> Void)?

    func open(_ video: VideoItem) {
        // A floating window keeps its own stream running; opening a player
        // must not leave two videos playing at once.
        MobilePiPSession.endAll(stopPlayback: true)
        rootVideo = video
        path = []
        isPlayerPresented = true
        if let onOpen = Self.onOpenVideo {
            onOpen(video)
        }
    }

    func play(_ video: VideoItem) {
        MobilePiPSession.endAll(stopPlayback: true)
        rootVideo = video
        path = []
    }

    func pushUP(_ route: MobileUPRoute) {
        path.append(.up(route))
    }

    func dismiss() {
        isPlayerPresented = false
    }
}

struct MobileVideoLink<Label: View>: View {
    let video: VideoItem
    @ViewBuilder let label: () -> Label

    @Environment(MobileRouter.self) private var router
    @Environment(AppModel.self) private var model
    @Environment(\.playerTransitionNamespace) private var transitionNamespace

    var body: some View {
        if #available(iOS 18.0, *), let transitionNamespace {
            button.matchedTransitionSource(id: video.bvid, in: transitionNamespace)
        } else {
            button
        }
    }

    private var button: some View {
        Button {
            if router.isPlayerPresented {
                router.play(video)
            } else {
                router.open(video)
            }
        } label: {
            label()
        }
        // B1: start resolve + stream on touch-down, so the player opens warm.
        .buttonStyle(BtbPressableStyle(onPressDown: { model.prefetchPlayback(video) }))
        // C3: long press shows a muted clip plus the quick actions.
        .videoContextMenu(video, model: model)
    }
}

/// Namespace for the card → player zoom transition (C1), injected at the root
/// so every card can be a transition source.
private struct PlayerTransitionNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var playerTransitionNamespace: Namespace.ID? {
        get { self[PlayerTransitionNamespaceKey.self] }
        set { self[PlayerTransitionNamespaceKey.self] = newValue }
    }
}

/// Zooms the player sheet out of the card that opened it (iOS 18+). On iOS 17
/// the sheet keeps its default slide, since there is no zoom presentation.
struct PlayerZoomTransition: ViewModifier {
    let bvid: String?
    let namespace: Namespace.ID

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let bvid {
            content.navigationTransition(.zoom(sourceID: bvid, in: namespace))
        } else {
            content
        }
    }
}
