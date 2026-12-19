import SwiftUI

/// 消息列表的滑动手势（规格 §1.5）：**左滑露出「删除」，右滑无操作**。
///
/// - 左滑（向左）：跟手位移，露出删除按钮；松手按位置决定展开或回弹（`snappy`）；
/// - 右滑（向右）：**无操作**（位移被钳在 0，不露出任何东西）；
/// - 纵向滑动：交给列表滚动（方向判定一次锁定：`|dx| > |dy| × 1.2` 判横向）。
struct MobileSwipeDeleteRow<Content: View>: View {
    var deleteTitle: String = "删除"
    var buttonWidth: CGFloat = 84
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var axis: Axis?
    @State private var gestureStartOffset: CGFloat = 0

    enum Axis { case horizontal, vertical }

    var body: some View {
        ZStack(alignment: .trailing) {
            // 背景：删除按钮（右滑时不会出现，因为位移被钳在 0）。
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Button {
                    delete()
                } label: {
                    Text(deleteTitle)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: buttonWidth, height: 66)
                        .background(Color.red)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(deleteTitle)
            }
            .opacity(offset < -1 ? 1 : 0)

            content()
                .environment(\.mobileSwipeRow, SwipeRowState(isOpen: offset < -buttonWidth / 2, close: close))
                .offset(x: offset)
                .simultaneousGesture(drag)
        }
        .clipShape(Rectangle())
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if axis == nil {
                    if abs(dx) > 10 || abs(dy) > 10 {
                        // 方向判定一次锁定：横向才吃这次滑动，纵向交给列表滚动。
                        axis = abs(dx) > abs(dy) * 1.2 ? .horizontal : .vertical
                        gestureStartOffset = offset
                    }
                }
                guard axis == .horizontal else { return }
                // 右滑无操作：位移钳在 0（不露出任何东西）。
                offset = min(max(gestureStartOffset + dx, -buttonWidth), 0)
            }
            .onEnded { _ in
                guard axis == .horizontal else {
                    axis = nil
                    return
                }
                axis = nil
                let shouldOpen = offset < -buttonWidth / 2
                withAnimation(reduceMotion ? nil : MobileMotion.snappy) {
                    offset = shouldOpen ? -buttonWidth : 0
                }
            }
    }

    private func close() {
        withAnimation(reduceMotion ? nil : MobileMotion.snappy) {
            offset = 0
        }
    }

    private func delete() {
        close()
        onDelete()
    }
}

/// 行内滑开状态（供行内容里的点击判断：已滑开时第一次点击只收起）。
struct SwipeRowState {
    var isOpen: Bool = false
    var close: () -> Void = {}
}

private struct MobileSwipeRowKey: EnvironmentKey {
    static let defaultValue = SwipeRowState()
}

extension EnvironmentValues {
    var mobileSwipeRow: SwipeRowState {
        get { self[MobileSwipeRowKey.self] }
        set { self[MobileSwipeRowKey.self] = newValue }
    }
}
