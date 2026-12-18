import SwiftUI

extension MobileTab: CaseIterable, Identifiable {
    var id: Self { self }

    static var allCases: [MobileTab] {
        [.home, .dynamic, .discover, .messages, .profile]
    }

    var title: String {
        switch self {
        case .home: "首页"
        case .dynamic: "动态"
        case .discover: "发现"
        case .messages: "消息"
        case .profile: "我的"
        }
    }

    /// 底栏图标：B 站现版语言（规格 §1.5）。「我的」是小电视，自绘 `BiliTvFace`。
    var symbol: String? {
        switch self {
        case .home: "house"
        case .dynamic: "fanblades"
        case .discover: "square.grid.2x2"
        case .messages: "ellipsis.bubble"
        case .profile: nil
        }
    }
}

/// 底部 5 格栏（规格 §2）：首页 / 动态 / 发现 / 消息 / 我的。
///
/// 系统 tab bar 只能整步显示或隐藏，跟顶栏滑走对不上，所以底栏自己画：
/// 白底（深色 canvas）、上沿 0.5pt 线、内容高 50 + 底部安全区；未选 ink2，选中只换 pink。
struct MobileTabBar: View {
    let selection: MobileTab
    var badge: Int = 0
    var hidden = false
    var onSelect: (MobileTab) -> Void

    @Environment(\.colorScheme) private var scheme

    static let barHeight: CGFloat = 50

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(MobileTab.allCases.enumerated()), id: \.element) { index, tab in
                Button {
                    onSelect(tab)
                } label: {
                    item(tab)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(tab.title)，标签页，\(index + 1)/\(MobileTab.allCases.count)")
                .accessibilityAddTraits(selection == tab ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(height: Self.barHeight)
        .background(alignment: .top) {
            Bili.canvas(scheme)
                .overlay(alignment: .top) {
                    Bili.line(scheme).frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .offset(y: hidden ? Self.barHeight + 60 : 0)
        .opacity(hidden ? 0 : 1)
        // Short and damped: the bar should look carried away by the scroll,
        // not animated on its own schedule.
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: hidden)
        .allowsHitTesting(!hidden)
        .accessibilityHidden(hidden)
    }

    private func item(_ tab: MobileTab) -> some View {
        let selected = tab == selection
        return VStack(spacing: 3) {
            icon(tab)
                .frame(width: 25, height: 25)
                .overlay(alignment: .topTrailing) {
                    if tab == .messages, badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 14, minHeight: 14)
                            .background(Bili.pink, in: Capsule())
                            .offset(x: 8, y: -3)
                    }
                }
            Text(tab.title)
                .biliFont(.tabLabel(selected))
                .lineLimit(1)
        }
        .foregroundStyle(selected ? Bili.pink : Bili.ink2(scheme))
        .frame(maxWidth: .infinity)
        .frame(height: Self.barHeight)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func icon(_ tab: MobileTab) -> some View {
        if let symbol = tab.symbol {
            Image(systemName: symbol)
                .font(.system(size: 23, weight: .regular))
        } else {
            BiliTvFace()
                .padding(1.5)
        }
    }
}
