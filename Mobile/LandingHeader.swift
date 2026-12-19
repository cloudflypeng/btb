import SwiftUI

/// 全 App 二级页统一页头（批次三规格 §5）：
/// 高 44、返回 `chevron.left` 20pt（热区 44，左内边 12）、标题 17 `.semibold` `ink`
/// **绝对居中**（右侧有没有项目都不影响居中）、右侧可选项 20pt `ink3` 槽位。
///
/// 播放页例外（沉浸式，不带页头）。
struct MobileLandingHeader<Trailing: View>: View {
    /// 页头标题；搜索页用 `middle` 放输入框，标题传空串。
    let title: String
    let onBack: () -> Void
    /// 标题位置的自定义内容（搜索页的输入框）；为 nil 时显示居中标题。
    var middle: AnyView?
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.colorScheme) private var scheme

    init(
        title: String,
        onBack: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.onBack = onBack
        self.middle = nil
        self.trailing = trailing
    }

    init(
        title: String,
        onBack: @escaping () -> Void,
        middle: AnyView?,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.onBack = onBack
        self.middle = middle
        self.trailing = trailing
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                backButton
                if let middle {
                    middle
                        .frame(maxWidth: .infinity)
                }
                Spacer(minLength: 0)
                trailing()
                    .frame(width: 44, height: 44)
            }

            if middle == nil {
                Text(title)
                    .biliFont(.videoTitle)
                    .foregroundStyle(Bili.ink(scheme))
                    .lineLimit(1)
                    .padding(.horizontal, 60)
            }
        }
        .frame(height: 44)
        .background(Bili.canvas(scheme))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Bili.line(scheme))
                .frame(height: 0.5)
        }
    }

    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Bili.ink2(scheme))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 12)
        .accessibilityLabel("返回")
    }
}

extension MobileLandingHeader where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack) { EmptyView() }
    }
}

/// 页头右侧的「更多」槽位：20pt `ink3` 三点。
struct MobileLandingMoreButton: View {
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("更多")
    }
}

/// 居中分段控件（分区页「全部 / 最新 / 排行榜」）：
/// 选中 17 `.semibold` `pink` + 底部 36×3 圆角 2 下划线；未选 15 `.medium` `ink2`；间距 28。
struct MobileLandingSegmented<T: Hashable>: View {
    let items: [(value: T, title: String)]
    @Binding var selection: T
    let onSelect: (T) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 28) {
            ForEach(items, id: \.value) { item in
                let selected = item.value == selection
                Button {
                    onSelect(item.value)
                } label: {
                    // The underline sits in the background so it never widens the
                    // label: the gap between the words stays exactly the spacing.
                    Text(item.title)
                        .biliFont(.segTab(selected))
                        .foregroundStyle(selected ? Bili.pink : Bili.ink2(scheme))
                        .padding(.bottom, 9)
                        .background(alignment: .bottom) {
                            Capsule()
                                .fill(Bili.pink)
                                .frame(width: 36, height: 3)
                                .opacity(selected ? 1 : 0)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(height: 44)
    }
}

/// 左对齐分类行（排行榜页「综合热门 / 每周必看 / 入站必刷」）：
/// 选中 16 `.semibold` `ink` + 底部 28×3 `ink` 下划线；未选 15 `.medium` `ink3`；间距 20。
struct MobileLandingCategoryRow<T: Hashable>: View {
    let items: [(value: T, title: String)]
    @Binding var selection: T
    let onSelect: (T) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 20) {
            ForEach(items, id: \.value) { item in
                let selected = item.value == selection
                Button {
                    onSelect(item.value)
                } label: {
                    VStack(spacing: 0) {
                        Text(item.title)
                            .font(.system(size: selected ? 16 : 15, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Bili.ink(scheme) : Bili.ink3(scheme))
                        Rectangle()
                            .fill(Bili.ink(scheme))
                            .frame(width: 28, height: 3)
                            .opacity(selected ? 1 : 0)
                            .padding(.top, 6)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
    }
}
