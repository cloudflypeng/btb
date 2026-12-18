import SwiftUI
import UIKit

/// 规格 §3 首页的封面：canvasAlt 占位、不转圈、加载完 0.2s 淡入（不闪白）。
struct BiliCover: View {
    let url: URL?
    var fill: Color? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var pixels = 0

    var body: some View {
        Rectangle()
            .fill(fill ?? Bili.canvasAlt(scheme))
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .animation(.easeOut(duration: 0.2), value: image != nil)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: BiliCoverWidthKey.self, value: proxy.size.width)
                }
            )
            .onPreferenceChange(BiliCoverWidthKey.self) { width in
                guard width > 0 else { return }
                let px = BtbImageCache.bucket(Int((width * displayScale).rounded(.up)))
                if px != pixels { pixels = px }
            }
            .task(id: LoadKey(url: url, pixels: pixels)) { await load() }
            .accessibilityHidden(true)
    }

    private struct LoadKey: Equatable {
        let url: URL?
        let pixels: Int
    }

    private func load() async {
        guard pixels > 0 else { return }
        guard let url else { image = nil; return }
        if let cached = BtbImageCache.shared.image(for: url, pixels: pixels) {
            image = cached
            return
        }
        if image == nil, let any = BtbImageCache.shared.image(for: url) { image = any }
        let loaded = await BtbImageCache.shared.load(url, pixels: pixels)
        guard !Task.isCancelled else { return }
        if let loaded { image = loaded }
    }
}

private struct BiliCoverWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 封面徽标（播放量 / 弹幕数）：白字 11 semibold 等宽，图标在前。
struct BiliStat: View {
    enum Kind { case play, danmaku }
    let kind: Kind
    let text: String
    var size: CGFloat = 11

    var body: some View {
        HStack(spacing: 3) {
            switch kind {
            case .play:
                Image(systemName: "play.fill")
                    .font(.system(size: size, weight: .semibold))
            case .danmaku:
                BiliDanmakuIcon()
                    .frame(width: size + 1, height: size + 1)
            }
            Text(text)
                .biliFont(.badge, numeric: true)
        }
        .foregroundStyle(Bili.overlayText)
    }
}

/// 弹幕开关图标：开 = 白线 `danmaku`，关 = ink3 + 斜线（§3 通栏大卡）。
struct BiliDanmakuToggle: View {
    let on: Bool
    var color: Color = .white

    var body: some View {
        ZStack {
            BiliDanmakuIcon()
                .foregroundStyle(on ? color : Bili.ink3Light)
            if !on {
                Path { p in
                    p.move(to: CGPoint(x: 4, y: 4))
                    p.addLine(to: CGPoint(x: 20, y: 20))
                }
                .stroke(Bili.ink3Light, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 通栏大卡（§3）：封面 390×219 贴两边、底部 34 蒙层内左侧数据 + 右侧弹幕开关与静音、
/// 封面下 44 白条：标题单行 + 赞数 + 更多。
struct BiliHeroCard: View {
    let video: VideoItem
    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model
    @State private var danmakuOn = true
    @State private var muted = true

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                MobileVideoLink(video: video) {
                    BiliCover(url: video.coverURL)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Self.coverLabel(video))

                Bili.coverScrim
                    .frame(height: 34)
                    .allowsHitTesting(false)

                HStack(spacing: 0) {
                    HStack(spacing: 12) {
                        BiliStat(kind: .play, text: video.viewText)
                        BiliStat(kind: .danmaku, text: video.danmakuText)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("播放量 \(video.viewText)，弹幕 \(video.danmakuText)")

                    Spacer(minLength: 0)

                    Button {
                        danmakuOn.toggle()
                    } label: {
                        BiliDanmakuToggle(on: danmakuOn)
                            .frame(width: 20, height: 20)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(danmakuOn ? "弹幕开关，开" : "弹幕开关，关")

                    Button {
                        muted.toggle()
                    } label: {
                        Image(systemName: muted ? "speaker.slash" : "speaker.wave.2")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(muted ? "取消静音" : "静音")
                }
                .padding(.leading, 12)
                .padding(.trailing, 2)
                .padding(.bottom, 0)
                .frame(height: 34)
            }

            infoRow
        }
    }

    private var infoRow: some View {
        HStack(spacing: 8) {
            Text(video.title)
                .biliFont(.bodyMedium)
                .foregroundStyle(Bili.ink(scheme))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            if video.likeCount > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "hand.thumbsup")
                        .font(.system(size: 11, weight: .regular))
                    Text(video.likeText)
                        .biliFont(.meta, numeric: true)
                }
                .foregroundStyle(Bili.ink3(scheme))
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(video.likeText) 赞")
            }

            Button {
                // 更多：沿用长按菜单里的操作入口（稍后再看 / 分享 / 不感兴趣）
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Bili.ink3(scheme))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("更多")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 44)
        .background(Bili.canvas(scheme))
    }

    static func coverLabel(_ video: VideoItem) -> String {
        var parts = ["封面：\(video.title)", video.ownerName]
        if !video.viewText.isEmpty { parts.append("播放量 \(video.viewText)") }
        if !video.danmakuText.isEmpty { parts.append("弹幕 \(video.danmakuText)") }
        if !video.durationText.isEmpty { parts.append("时长 \(video.durationText)") }
        return parts.joined(separator: "，")
    }
}

/// 双列网格卡（§3）：封面圆角 6、底部 30 蒙层内播放/弹幕 + 右下时长、标题 14/19 两行、
/// 元信息行高 22（人形 + UP 名 + 更多）。
struct BiliGridCard: View {
    let video: VideoItem
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MobileVideoLink(video: video) {
                ZStack(alignment: .bottom) {
                    BiliCover(url: video.coverURL)
                        .aspectRatio(179.0 / 110.0, contentMode: .fit)
                        .frame(maxWidth: .infinity)

                    Bili.coverScrim
                        .frame(height: 30)
                        .allowsHitTesting(false)

                    HStack(spacing: 0) {
                        HStack(spacing: 6) {
                            BiliStat(kind: .play, text: video.viewText)
                            BiliStat(kind: .danmaku, text: video.danmakuText)
                        }
                        Spacer(minLength: 4)
                        if !video.durationText.isEmpty {
                            Text(video.durationText)
                                .biliFont(.badge, numeric: true)
                                .foregroundStyle(Bili.overlayText)
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 30)
                    .padding(.bottom, 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .accessibilityLabel(BiliHeroCard.coverLabel(video))

            Text(video.title)
                .biliFont(.gridTitle)
                .foregroundStyle(Bili.ink(scheme))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(height: 38, alignment: .topLeading)
                .padding(.top, 7)

            HStack(spacing: 3) {
                Image(systemName: "person")
                    .font(.system(size: 11, weight: .regular))
                Text(video.ownerName)
                    .biliFont(.meta)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Bili.ink3(scheme))
            .frame(height: 22)
            .padding(.trailing, 20)
        }
        .overlay(alignment: .bottomTrailing) {
            Button {
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Bili.ink3(scheme))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .offset(x: 12, y: 11)
            .accessibilityLabel("更多")
        }
    }
}

/// 热门列表行（§3.2）：缩略图 132×74 圆角 6 + 时长、右侧标题 15/20 两行、UP 名与数据 12 ink3。
struct BiliHotRow: View {
    let video: VideoItem
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileVideoLink(video: video) {
            HStack(alignment: .top, spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    BiliCover(url: video.coverURL)
                        .frame(width: 132, height: 74)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    if !video.durationText.isEmpty {
                        Text(video.durationText)
                            .biliFont(.badge, numeric: true)
                            .foregroundStyle(Bili.overlayText)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Bili.badgeFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .padding(4)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(video.title)
                        .biliFont(.bodyMedium)
                        .foregroundStyle(Bili.ink(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(video.ownerName)
                        .biliFont(.meta)
                        .foregroundStyle(Bili.ink3(scheme))
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            Image(systemName: "play.fill").font(.system(size: 9))
                            Text(video.viewText).biliFont(.meta, numeric: true)
                        }
                        HStack(spacing: 2) {
                            BiliDanmakuIcon().frame(width: 12, height: 12)
                            Text(video.danmakuText).biliFont(.meta, numeric: true)
                        }
                    }
                    .foregroundStyle(Bili.ink3(scheme))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(BiliHeroCard.coverLabel(video))
    }
}

/// 首页首屏骨架（§3.1）：大卡封面 219 + 标题条 120×16 + 双列 4 张封面卡。
struct BiliHomeSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Bili.canvasAlt(scheme))
                .frame(height: 219)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Bili.canvasAlt(scheme))
                .frame(width: 120, height: 16)
                .padding(.horizontal, 12)
                .padding(.vertical, 14)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 10) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 7) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Bili.canvasAlt(scheme))
                            .aspectRatio(179.0 / 110.0, contentMode: .fit)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Bili.canvasAlt(scheme))
                            .frame(height: 12)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Bili.canvasAlt(scheme))
                            .frame(width: 90, height: 12)
                    }
                }
            }
            .padding(.horizontal, 8)
        }
        .skeletonPulse()
        .accessibilityHidden(true)
    }
}
