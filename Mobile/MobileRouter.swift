import Foundation
import Observation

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
