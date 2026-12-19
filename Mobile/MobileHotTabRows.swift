import SwiftUI

/// 排名徽章（20×20、圆角 6、白字 13 semibold；1 粉 / 2 橙 / 3 蓝）。
///
/// 与排行榜页（`MobileRankingView.rankBadge`）、每周必看页用的是同一套配色与尺寸，
/// 数值完全一致，避免首页热门与那两页长成两副样子。
struct BiliRankBadge: View {
    let rank: Int

    var body: some View {
        Text("\(rank)")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(
                fill,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
    }

    private var fill: Color {
        switch rank {
        case 1: return Bili.pink
        case 2: return Color(hex: 0xFF7F24)
        default: return Color(hex: 0x3EA6FF)
        }
    }
}

/// 首页「热门」tab 的榜单行（批次四规格 §2.1–§2.3）。
enum MobileHotTabRow {
    /// 前三名：徽章 + 160×90 封面 + 标题 16/22 semibold + 副行。
    static func top(rank: Int, video: VideoItem) -> some View {
        MobileHotTabTopRow(rank: rank, video: video)
    }

    /// 四名以后：104×59 封面 + 标题 14/19 medium + 「UP 名 · 播放量」。
    static func normal(video: VideoItem) -> some View {
        MobileHotTabNormalRow(video: video)
    }
}

/// 前三名行（与排行榜页前三名同款）。
struct MobileHotTabTopRow: View {
    let rank: Int
    let video: VideoItem

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileVideoLink(video: video) {
            HStack(alignment: .center, spacing: 8) {
                BiliRankBadge(rank: rank)

                MobileHotTabCover(url: video.coverURL, duration: video.durationText)
                    .frame(width: 160, height: 90)

                VStack(alignment: .leading, spacing: 6) {
                    Text(video.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Bili.ink(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        // UP 名固定宽度并截尾：不让它把播放量挤成两行，也避免出现半个字。
                        Text(video.ownerName)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(width: 72, alignment: .leading)

                        // 数字段固定单行、不折行也不被压缩；UP 名空间不够时自己截断。
                        HStack(spacing: 3) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .regular))
                            Text(MobileHotTabCount.text(video.viewCount))
                                .biliFont(.meta, numeric: true)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        if video.danmakuCount > 0 {
                            HStack(spacing: 3) {
                                BiliDanmakuIcon()
                                    .frame(width: 12, height: 12)
                                Text(MobileHotTabCount.text(video.danmakuCount))
                                    .biliFont(.meta, numeric: true)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .lineLimit(1)
                    .biliFont(.meta, numeric: true)
                    .foregroundStyle(Bili.ink3(scheme))
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
    }
}

/// 四名以后的普通行。
struct MobileHotTabNormalRow: View {
    let video: VideoItem

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileVideoLink(video: video) {
            HStack(alignment: .top, spacing: 10) {
                MobileHotTabCover(url: video.coverURL, duration: video.durationText)
                    .frame(width: 104, height: 59)

                VStack(alignment: .leading, spacing: 5) {
                    Text(video.title)
                        .biliFont(.gridTitle)
                        .foregroundStyle(Bili.ink(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(video.ownerName) · \(MobileHotTabCount.text(video.viewCount))")
                        .biliFont(.meta, numeric: true)
                        .foregroundStyle(Bili.ink3(scheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
    }
}

/// 封面：右下角只放时长角标（播放量在副行里，不重复出现）。
/// 角标 = 白字 10.5 semibold + 底黑 55% + 圆角 4 + 内距 4/1（规格 §2.3）。
struct MobileHotTabCover: View {
    let url: URL?
    let duration: String

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RemoteImage(url: url)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            if !duration.isEmpty {
                Text(duration)
                    .biliFont(.durationBadge, numeric: true)
                    .foregroundStyle(Bili.overlayText)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Bili.badgeFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// 热门 tab 的加载骨架：10 条（缩略图 + 标题条）。
struct MobileHotTabSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<10, id: \.self) { _ in
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Bili.skeletonFill(scheme))
                        .frame(width: 104, height: 59)
                    VStack(alignment: .leading, spacing: 8) {
                        SkeletonBar(height: 14)
                        SkeletonBar(width: 120, height: 14)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .skeletonPulse()
    }
}

/// 热门 tab 空态 / 错误态（规格 §2.4）。
struct MobileHotTabStateView: View {
    let icon: String
    let iconSize: CGFloat
    let title: String
    let actionTitle: String?
    let action: (() -> Void)?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
                .frame(width: 32, height: 32)

            Text(title)
                .biliFont(.caption)
                .foregroundStyle(Bili.ink3(scheme))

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
        .padding(.top, 120)
    }
}
