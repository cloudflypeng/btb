import SwiftUI

/// Hero 卡（§6 / §9.2）：**今日热门第 1 名**。
///
/// 结构：16:9 封面（右下角时长角标）→ 下面一条浅色文字带（24 bold 标题 + 「UP 名 · 播放量」副行）。
/// 整卡可点 → 进播放页。榜单拿不到时这张卡整块不显示（不出现空卡 / 骨架 / 「暂无」）。
struct MobileHomeHeroCard: View {
    let entry: MobileHomeEntry

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileVideoLink(video: entry.video) {
            VStack(spacing: 0) {
                cover
                infoBand
            }
            .clipShape(RoundedRectangle(cornerRadius: Apple.Radius.card, style: .continuous))
            .shadow(
                color: Apple.Shadow.hero.color,
                radius: Apple.Shadow.hero.radius,
                y: Apple.Shadow.hero.y
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Self.accessibilityLabel(entry))
    }

    // MARK: 封面

    private var cover: some View {
        ZStack(alignment: .bottomTrailing) {
            RemoteImage(url: entry.video.coverURL)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipped()

            if !entry.video.durationText.isEmpty {
                Text(entry.video.durationText)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(4)
            }
        }
    }

    // MARK: 文字带

    private var infoBand: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.video.title)
                .mobileHomeFont(MobileHomeType.heroTitle)
                .foregroundStyle(Apple.label(scheme))
                .lineLimit(1)
                .truncationMode(.tail)

            Text(entry.subtitle)
                .mobileHomeFont(MobileHomeType.heroSubtitle)
                .foregroundStyle(Apple.label2(scheme))
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Apple.Metric.heroTextPadH)
        .padding(.top, Apple.Metric.heroTextPadV)
        .padding(.bottom, 14)
        .frame(height: 78, alignment: .topLeading)
        .background(Apple.card(scheme))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Apple.sep(scheme))
                .frame(height: 0.5)
        }
    }

    static func accessibilityLabel(_ entry: MobileHomeEntry) -> String {
        var parts = [entry.video.title, entry.subtitle]
        if !entry.video.durationText.isEmpty { parts.append("时长 \(entry.video.durationText)") }
        return parts.joined(separator: "，")
    }
}
