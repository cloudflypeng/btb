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

    /// 底栏图标：SF Symbols 风格（苹果风，规格 §8）。
    /// 选中态用 `.fill` 变体，未选中用线性变体。
    var symbol: String? {
        switch self {
        case .home: "house"
        case .dynamic: "paperplane"
        case .discover: "square.grid.2x2"
        case .messages: "ellipsis.bubble"
        case .profile: "person"
        }
    }

    /// 选中态的实心图标名。
    var filledSymbol: String? {
        switch self {
        case .home: "house.fill"
        case .dynamic: "paperplane.fill"
        case .discover: "square.grid.2x2.fill"
        case .messages: "ellipsis.bubble.fill"
        case .profile: "person.fill"
        }
    }
}

/// 悬浮玻璃 Tab 条（苹果外观 + B 站功能，规格 §8 / §9.2）。
///
/// 形态：浮在内容之上的胶囊，左右各留 20，底边距屏底 14（安全区自动垫在下面）。
/// 材质：浅色 `.regularMaterial` + 白 55% 覆色；深色 `.regularMaterial` + 黑 40% 覆色。
/// 选中态：图标 + 标签都变 B 站粉，图标后面垫一块 58×34、圆角 10 的高亮块
/// （浅色白 45%，深色白 12%）。
///
/// 五个功能仍是 B 站的：首页 / 动态 / 发现 / 消息 / 我的，只换外观与位置。
struct MobileTabBar: View {
    let selection: MobileTab
    var badge: Int = 0
    var hidden = false
    var onSelect: (MobileTab) -> Void

    @Environment(\.colorScheme) private var scheme

    /// 胶囊本体高（规格 §8：56）。
    static let barHeight: CGFloat = Apple.Metric.tabBarH
    /// 胶囊底到安全区顶的距离（规格 §8：14）。
    static let bottomMargin: CGFloat = Apple.Metric.tabBarBottom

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
        .background {
            Capsule()
                .fill(.regularMaterial)
                .overlay {
                    Capsule().fill(Apple.glass(scheme))
                }
        }
        .clipShape(Capsule())
        .shadow(
            color: Apple.Shadow.glass.color,
            radius: Apple.Shadow.glass.radius,
            y: Apple.Shadow.glass.y
        )
        .padding(.horizontal, Apple.Metric.tabBarSide)
        // 14 在安全区之上；安全区的高度由系统垫在胶囊下面。
        .safeAreaPadding(.bottom, Self.bottomMargin)
        .offset(y: hidden ? Self.barHeight + Self.bottomMargin + 24 : 0)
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
            ZStack {
                if selected {
                    // 选中项高亮块：58×34、圆角 10（规格 §8）。
                    RoundedRectangle(cornerRadius: Apple.Radius.selection, style: .continuous)
                        .fill(Apple.selectionFill(scheme))
                        .frame(width: Apple.Metric.selectionW, height: Apple.Metric.selectionH)
                }
                icon(tab, selected: selected)
                    .frame(width: Apple.Metric.tabIcon, height: Apple.Metric.tabIcon)
                    .overlay(alignment: .topTrailing) {
                        if tab == .messages, badge > 0 {
                            Text(badge > 99 ? "99+" : "\(badge)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 3)
                                .frame(minWidth: 14, minHeight: 14)
                                .background(Apple.accent(scheme), in: Capsule())
                                .offset(x: 8, y: -3)
                        }
                    }
            }
            Text(tab.title)
                .appleFont(Apple.Typeface.tabLabel)
                .lineLimit(1)
        }
        .foregroundStyle(selected ? Apple.accent(scheme) : Apple.label3(scheme))
        .frame(maxWidth: .infinity)
        .frame(height: Self.barHeight)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func icon(_ tab: MobileTab, selected: Bool) -> some View {
        let name = selected ? (tab.filledSymbol ?? tab.symbol) : tab.symbol
        if let name {
            Image(systemName: name)
                .font(.system(size: 21, weight: .regular))
        }
    }
}
