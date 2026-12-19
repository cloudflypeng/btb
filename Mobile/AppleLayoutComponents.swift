import SwiftUI

// MARK: - 封面角标（批 B §1.5：位置全 App 一致）

/// 时长角标：**封面右下角**，内缩 8，黑 55%、白字 `meta` 12/16、圆角 4、内距 4/1。
///
/// 位置全 App 一致（首页 hero、横滑卡、分区页大卡、搜索结果大卡、播放页相关推荐）。
struct AppleDurationBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .padding(8)
            .accessibilityLabel("时长 \(text)")
    }
}

/// 序号徽章：**封面左上角**，内缩 8，24×24、圆角 6、`meta` 12/16 Bold 白字。
///
/// 1 粉 #FB7299 / 2 橙 #FB8F3C / 3 蓝 #3B9CFF（批 B §1.6 的榜单语义色）。
struct AppleRankBadge: View {
    let rank: Int
    /// 徽章边长（榜单分区页与首页横滑卡用 24，紧凑列表用 20）。
    var size: CGFloat = 24

    var body: some View {
        Text("\(rank)")
            .font(.system(size: 12, weight: .bold).monospacedDigit())
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                fill,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .accessibilityLabel("第 \(rank) 名")
    }

    private var fill: Color {
        switch rank {
        case 1: return Color(hex: 0xFB7299)
        case 2: return Color(hex: 0xFB8F3C)
        default: return Color(hex: 0x3B9CFF)
        }
    }
}

// MARK: - 大卡（单列纵向大卡：分区页 / 搜索结果 / 排行榜分区页共用）

/// 单列大卡（批 B §2.2 / §2.3）：封面 16:9（圆角 12）→ 标题 `cardTitle` 17/22 两行
/// → 副行 `caption` 13/18 一行。
///
/// 封面左上角是序号徽章（可选）、右下角是时长角标（位置全 App 一致）。
struct AppleLargeVideoCard: View {
    let video: VideoItem
    /// 副行「UP 名 · 播放量」。
    var subtitle: String?
    /// 榜单名次（1/2/3），有则显示左上角徽章。
    var rank: Int?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileVideoLink(video: video) {
            VStack(alignment: .leading, spacing: 0) {
                cover

                VStack(alignment: .leading, spacing: 0) {
                    Text(video.title)
                        .appleFont(Apple.Typeface.cardTitle)
                        .foregroundStyle(Apple.label(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Apple.Metric.cardPadTop)

                    Text(subtitle ?? video.ownerName)
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label2(scheme))
                        .monospacedDigit()
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.top, 4)
                }
                .padding(.horizontal, Apple.Metric.cardPadH)
                .padding(.bottom, Apple.Metric.cardPadBottom)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(accessibilityLabel)
    }

    private var cover: some View {
        ZStack(alignment: .bottomTrailing) {
            RemoteImage(url: video.coverURL)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipped()

            let duration = MobileFormat.durationText(video.durationText)
            if !duration.isEmpty {
                AppleDurationBadge(text: duration)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Apple.Radius.card, style: .continuous))
        .overlay(alignment: .topLeading) {
            if let rank {
                AppleRankBadge(rank: rank)
                    .padding(8)
            }
        }
    }

    private var accessibilityLabel: String {
        var parts = [video.title]
        if let subtitle, !subtitle.isEmpty { parts.append(subtitle) }
        let duration = MobileFormat.durationText(video.durationText)
        if !duration.isEmpty { parts.append("时长 \(duration)") }
        return parts.joined(separator: "，")
    }
}

// MARK: - 骨架

/// 大卡骨架（分区页 / 搜索结果共用）。
struct AppleLargeCardSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: Apple.Metric.Grid.sm) {
            RoundedRectangle(cornerRadius: Apple.Radius.card, style: .continuous)
                .fill(Bili.skeletonFill(scheme))
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
            SkeletonBar(height: 14)
            SkeletonBar(width: 140, height: 11)
        }
        .accessibilityHidden(true)
    }
}
