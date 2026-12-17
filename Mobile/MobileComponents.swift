import SwiftUI

struct AppMark: View {
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let image = Self.appIcon {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(AppTheme.brand)
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.system(size: size * 0.38, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: size * 0.02)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }

    private static let appIcon: UIImage? = {
        if let url = Bundle.main.url(forResource: "AppMark", withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        return UIImage(named: "AppMark")
    }()
}

struct AvatarView: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        BtbAvatar(url: url, size: size)
    }
}

struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill

    var body: some View {
        BtbRemoteImage(
            url: url,
            contentMode: contentMode,
            placeholderIcon: "play.rectangle",
            showsLoadingIndicator: true
        )
    }
}

typealias InfiniteScrollFooter = BtbInfiniteScrollFooter

struct MobileErrorBanner: View {
    let text: String
    let retry: () -> Void

    var body: some View {
        BtbNoticeBanner(text: Self.userFacing(text), kind: .warning, retry: retry)
    }

    /// 接口返回的内部错误码（如「B 站接口错误 -352：-352」）对用户没有意义，
    /// 统一换成一句能看懂的提示。
    static func userFacing(_ text: String) -> String {
        if text.contains("B 站接口错误") || text.contains("核心错误") {
            return "加载失败，请重试"
        }
        return text
    }
}

/// 不禁用压暗的按钮样式。`.buttonStyle(.plain)` 加 `.disabled` 时 SwiftUI 会把
/// label 再乘约 50% 透明度，把调用方写好的禁用色（#8A8A8A / #F2F2F2）压暗一截；
/// 这里只在按下时降到 0.85，禁用态的颜色完全由调用方决定。
struct MobileNoDimButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// 主按钮：高 44pt、胶囊（圆角 22）、左右内边距 24pt、最小宽 120pt；
/// 可用时品牌红 #FF0033 + 白字 15pt semibold，按下加深到 #E0002B。
struct MobilePrimaryButton: View {
    let title: String
    var fixedWidth: CGFloat?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(MobilePrimaryButtonStyle(fixedWidth: fixedWidth))
    }
}

private struct MobilePrimaryButtonStyle: ButtonStyle {
    let fixedWidth: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, fixedWidth == nil ? 24 : 0)
            .frame(minWidth: fixedWidth ?? 120)
            .frame(width: fixedWidth, height: 44)
            .background(
                configuration.isPressed ? Color(hex: 0xE0002B) : AppTheme.brand,
                in: Capsule()
            )
            .contentShape(Capsule())
            .animation(BtbMotion.snappy, value: configuration.isPressed)
    }
}

/// 未登录门槛：全 App 统一的一套（动态、消息、我的、媒体库各页）。
/// 图标 64pt → 标题 20pt bold → 副标题 15pt → 主按钮 132×44。
struct MobileLoginGate: View {
    var icon: String = "person.crop.circle"
    let title: String
    let message: String
    var showsAppMark = false

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if showsAppMark {
                    AppMark(size: 64)
                } else {
                    ZStack {
                        Circle()
                            .fill(AppTheme.surface(scheme))
                        Image(systemName: icon)
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(AppTheme.secondary(scheme))
                    }
                    .frame(width: 64, height: 64)
                }
            }
            .accessibilityHidden(true)

            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(AppTheme.text(scheme))
                .multilineTextAlignment(.center)
                .padding(.top, 16)

            Text(message)
                .font(.system(size: 15))
                .foregroundStyle(AppTheme.secondary(scheme))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.horizontal, 32)

            MobilePrimaryButton(title: "登录", fixedWidth: 132) {
                model.presentLogin()
            }
            .padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 推入页的返回圆钮：36×36pt，白底、1pt #E5E5E5 描边、chevron.left 17pt semibold；热区 44×44。
struct MobileBackButton: View {
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(AppTheme.text(scheme))
                .frame(width: 36, height: 36)
                .background(AppTheme.background(scheme), in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(AppTheme.divider(scheme), lineWidth: 1)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
    }
}

/// 推入页的刷新圆钮：32×32pt，底 #F2F2F2，arrow.clockwise 14pt semibold #606060；热区 44×44。
struct MobileRefreshButton: View {
    var disabled = false
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AppTheme.secondary(scheme))
                .frame(width: 32, height: 32)
                .background(AppTheme.surface(scheme), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel("刷新")
    }
}

/// 推入页头部：第一行返回圆钮，第二行左对齐 20pt bold 标题（右侧可带刷新圆钮）。
struct MobilePushedHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                MobileBackButton(action: onBack)
                Spacer(minLength: 0)
            }
            .frame(height: 36)
            .padding(.leading, 12)

            HStack(alignment: .center, spacing: 10) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(AppTheme.text(scheme))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(AppTheme.secondary(scheme))
                }
                Spacer(minLength: 8)
                trailing()
            }
            .frame(minHeight: 44)
            .padding(.leading, 16)
            .padding(.trailing, 10)
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

extension MobilePushedHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, onBack: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, onBack: onBack) { EmptyView() }
    }
}

struct MobileSectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        BtbSectionHeader(title: title, actionTitle: actionTitle, action: action)
    }
}

struct MobileEmptyState: View {
    let icon: String
    let title: String
    var message: String?

    var body: some View {
        BtbStateView(
            icon: icon,
            title: title,
            message: message,
            iconSize: 32,
            verticalPadding: 80
        )
    }
}

struct MobilePill: View {
    let title: String
    let isSelected: Bool
    var badge: String?
    let action: () -> Void

    var body: some View {
        BtbPill(title: title, isSelected: isSelected, badge: badge, action: action)
    }
}

/// 推入页收起底部自绘栏：系统的 `.hidesMobileTabBar()` 对自绘栏不起作用，
/// 以 `router.tabBarHidden` 为准（B1-7）。
private struct MobileHidesTabBar: ViewModifier {
    @Environment(MobileRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .onAppear { router.pushHidesTabBar() }
            .onDisappear { router.popHidesTabBar() }
    }
}

extension View {
    func hidesMobileTabBar() -> some View {
        modifier(MobileHidesTabBar())
    }
}

enum MobileFormat {
    static func count(_ count: Int) -> String {
        let value = Double(count)
        if value >= 100_000_000 {
            return String(format: "%.1f亿", value / 100_000_000)
        }
        if value >= 10_000 {
            return String(format: "%.1f万", value / 10_000)
        }
        return "\(count)"
    }

    static func seconds(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
