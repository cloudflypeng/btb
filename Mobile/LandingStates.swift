import SwiftUI


/// 通用空态 / 错误态组件（规格 §6）：图标 32 `ink3` + 主文案 15 `ink2` + 动作 13 `pink`。
/// 所有页面的空 / 错文案都走 `LandingCopy`，改文案只改一处。
struct MobileLandingStateView: View {
    let icon: String
    let title: String
    /// 副文案（一句可执行的下一步）：13 `ink3`。
    var subtitle: String?
    /// 可点的动作（点回首页等）：13 `pink`。
    var actionTitle: String?
    var action: (() -> Void)?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
            Text(title)
                .biliFont(.body)
                .foregroundStyle(Bili.ink2(scheme))
                .multilineTextAlignment(.center)
            if let subtitle {
                Text(subtitle)
                    .biliFont(.caption)
                    .foregroundStyle(Bili.ink3(scheme))
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .biliFont(.caption)
                        .foregroundStyle(Bili.pink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(actionTitle)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
        .multilineTextAlignment(.center)
    }
}

/// 通用错误态：加载失败，请重试 + 重试。
struct MobileLandingErrorView: View {
    var message: String = LandingCopy.errorTitle
    let retry: () -> Void

    var body: some View {
        MobileLandingStateView(
            icon: "exclamationmark.triangle",
            title: message,
            actionTitle: LandingCopy.errorAction,
            action: retry
        )
    }
}

