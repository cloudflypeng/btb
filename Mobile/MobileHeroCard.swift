import SwiftUI

/// Hero 卡（批 B §2.1）：**今日热门第 1 名**。
///
/// 结构：16:9 封面（右下角时长角标，内缩 8）→ 下面一条文字带（左右 16、上下 12，
/// 高 78 起）：标题 `heroTitle` 24/30 两行，副行 `caption` 13/18「UP 名 · 播放量」。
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

            let duration = MobileFormat.durationText(entry.video.durationText)
            if !duration.isEmpty {
                AppleDurationBadge(text: duration)
            }
        }
    }

    // MARK: 文字带

    private var infoBand: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.video.title)
                .appleFont(Apple.Typeface.heroTitle)
                .foregroundStyle(Apple.label(scheme))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)

            Text(entry.subtitle)
                .appleFont(Apple.Typeface.caption)
                .foregroundStyle(Apple.label2(scheme))
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Apple.Metric.cardPadH)
        .padding(.top, Apple.Metric.cardPadTop)
        .padding(.bottom, Apple.Metric.cardPadBottom)
        .frame(minHeight: 78, alignment: .topLeading)
        .background(Apple.card(scheme))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Apple.sep(scheme))
                .frame(height: 0.5)
        }
    }

    static func accessibilityLabel(_ entry: MobileHomeEntry) -> String {
        var parts = [entry.video.title, entry.subtitle]
        let duration = MobileFormat.durationText(entry.video.durationText)
        if !duration.isEmpty { parts.append("时长 \(duration)") }
        return parts.joined(separator: "，")
    }
}
