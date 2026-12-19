import SwiftUI
import UIKit
import CoreText

/// 动态页（规格 08 / 09）：「视频 / 关注」两段 + 最常访问 + 视频卡 / 图文卡混排。
struct MobileDynamicView: View {
    @Environment(AppModel.self) private var model
    @Environment(MobileRouter.self) private var router
    @Environment(\.colorScheme) private var scheme

    @State private var segment: BiliDynamicSegment = .video
    @State private var hiddenIDs = Set<String>()
    @State private var selectedUP: MobileUPRoute?
    @State private var showFollowing = false
    @State private var selectedCard: DynamicCard?
    /// 等待状态机：0–400ms 不显示 → 400ms–超时 骨架 → >超时 切失败态（设计规格 §2）。
    @State private var wait = MobileWaitMachine()

    private var state: BiliDynamicFeedState { model.biliDynamicState(segment) }

    var body: some View {
        VStack(spacing: 0) {
            segmentBar
            content
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedUP) { route in
            MobileUPView(route: route)
        }
        .navigationDestination(isPresented: $showFollowing) {
            MobileFollowingView()
        }
        .navigationDestination(item: $selectedCard) { card in
            MobileDynamicDetailView(card: card)
        }
        .task(id: model.activeAccount?.mid) {
            guard model.hasAccount else { return }
            await model.loadBiliFrequentUPs()
            await model.loadBiliDynamic(segment: segment)
        }
        .onChange(of: segment) { _, newValue in
            guard model.hasAccount else { return }
            Task { await model.loadBiliDynamic(segment: newValue) }
        }
        .mobileWait(
            pending: state.isLoading && state.cards.isEmpty,
            failed: state.error != nil,
            machine: wait
        )
        .mobileOfflineBanner()
    }

    // MARK: 分段条（高 40）

    private var segmentBar: some View {
        // 下划线定宽 36 使每个 tab 占宽 36：原图两 tab 中心距 64.75 → 间距 = 64.75 - 36 = 28.5
        HStack(spacing: 28.5) {
            ForEach(BiliDynamicSegment.allCases) { tab in
                let selected = segment == tab
                Button {
                    guard segment != tab else { return }
                    segment = tab
                } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Text(tab.title)
                            .biliFont(.segTab(selected))
                            .foregroundStyle(selected ? Bili.pink : Bili.ink2(scheme))
                        Spacer().frame(height: 9)
                        Capsule()
                            .fill(Bili.pink)
                            .frame(width: 36, height: 3)
                            .opacity(selected ? 1 : 0)
                        Spacer().frame(height: 5)
                    }
                    .frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 40)
    }

    // MARK: 正文

    @ViewBuilder
    private var content: some View {
        if !model.hasAccount {
            ScrollView {
                BiliMessageStateView(
                    icon: "bolt.horizontal.circle",
                    title: "登录后查看关注动态",
                    message: "关注的人发新视频会出现在这里",
                    actionTitle: "登录"
                ) {
                    model.presentLogin()
                }
                .frame(maxWidth: .infinity, minHeight: 420)
            }
            .scrollIndicators(.hidden)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    frequentSection
                    feedContent
                }
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await model.loadBiliFrequentUPs(force: true)
                await model.loadBiliDynamic(segment: segment, force: true)
            }
            .tint(Bili.pink)
        }
    }

    // MARK: 最常访问（§3.1 / §6）

    @ViewBuilder
    private var frequentSection: some View {
        if !model.biliFrequentUPs.isEmpty {
            VStack(spacing: 0) {
                HStack {
                    Text("最常访问")
                        .biliFont(.frequentTitle)
                        .foregroundStyle(Bili.ink(scheme))
                    Spacer()
                    if segment == .follow {
                        Button {
                            showFollowing = true
                        } label: {
                            HStack(spacing: 2) {
                                Text("更多")
                                    .biliFont(.summary13)
                                    .foregroundStyle(Bili.ink2(scheme))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Bili.ink2(scheme))
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(height: 16)
                        .accessibilityLabel("更多关注")
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .frame(height: 16)
                .padding(.top, 2)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 21) {
                        ForEach(model.biliFrequentUPs) { up in
                            Button {
                                selectedUP = MobileUPRoute(mid: up.mid, name: up.name, avatarURL: up.avatarURL)
                            } label: {
                                VStack(spacing: 6) {
                                    MobileCoverImage(url: up.avatarURL, fill: Bili.skeletonFill(scheme))
                                        .frame(width: 48, height: 48)
                                        .clipShape(Circle())
                                    BiliFrequentName(text: up.name)
                                        .frame(width: 69, alignment: .center)
                                        .frame(height: 28, alignment: .top)
                                }
                                .frame(width: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(up.name)
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.top, 12)
                .padding(.bottom, 13)
            }
            .background(Bili.canvas(scheme))
            cardGap
        } else {
            cardGap
        }
    }

    private var cardGap: some View {
        Bili.canvasAlt(scheme)
            .frame(height: 10)
            .frame(maxWidth: .infinity)
    }

    // MARK: 动态流

    @ViewBuilder
    private var feedContent: some View {
        let cards = state.cards.filter { !hiddenIDs.contains($0.id) }
        switch wait.phase {
        case .failed:
            if cards.isEmpty {
                MobileFailureState { retryDynamic() }
                    .padding(.top, 110)
            } else {
                // 已经有旧数据：失败只是一条轻提示，不清空列表。
                VStack(spacing: 0) {
                    MobileFailureBanner { retryDynamic() }
                    dynamicCards(cards)
                }
            }
        case .skeleton:
            VStack(spacing: 0) {
                BiliDynamicSkeleton()
                cardGap
                BiliDynamicSkeleton()
                cardGap
            }
        case .waiting:
            Color.clear.frame(height: 80)
        case .idle:
            if cards.isEmpty {
                BiliMessageStateView(
                    icon: "play.rectangle",
                    title: segment == .video ? "还没有视频动态" : "还没有关注动态",
                    message: segment == .video ? "关注的人投稿视频时会出现在这里" : "关注的人发动态时会出现在这里",
                    actionTitle: nil,
                    action: nil
                )
                .padding(.top, 110)
            } else {
                dynamicCards(cards)
            }
        }
    }

    /// 「重试」：立刻回到骨架态；按钮本身禁用 1s 防连点。
    private func retryDynamic() {
        wait.retry()
        Task { await model.loadBiliDynamic(segment: segment, force: true) }
    }

    @ViewBuilder
    private func dynamicCards(_ cards: [DynamicCard]) -> some View {
        ForEach(cards) { card in
            BiliDynamicCard(
                card: card,
                onOpenVideo: { video in openVideo(video, card: card) },
                onOpenUP: { author in openUP(author) },
                onOpenCard: { selectedCard = card },
                onHide: { hiddenIDs.insert(card.id) },
                onRefresh: { Task { await model.loadBiliDynamic(segment: segment, force: true) } }
            )
            .onAppear {
                if card.id == cards.last?.id {
                    Task { await model.loadMoreBiliDynamic(segment: segment) }
                }
            }
            cardGap
        }
        if state.isLoadingMore {
            ProgressView()
                .tint(Bili.pink)
                .padding(.vertical, 16)
        }
    }

    private func openVideo(_ video: DynamicVideoAttachment, card: DynamicCard) {
        router.open(VideoItem(
            dynamicVideo: video,
            ownerName: card.author.name,
            ownerFaceURL: card.author.avatarURL,
            ownerMid: card.author.mid
        ))
    }

    private func openUP(_ author: DynamicAuthor) {
        guard let mid = author.mid else { return }
        selectedUP = MobileUPRoute(mid: mid, name: author.name, avatarURL: author.avatarURL)
    }
}

// MARK: - 动态卡（卡型 A 视频 / 卡型 B 图文）

private struct BiliDynamicCard: View {
    let card: DynamicCard
    let onOpenVideo: (DynamicVideoAttachment) -> Void
    let onOpenUP: (DynamicAuthor) -> Void
    let onOpenCard: () -> Void
    let onHide: () -> Void
    let onRefresh: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var expanded = false
    @State private var bodyWidth: CGFloat = 361

    private var video: DynamicVideoAttachment? { card.attachment.video }
    private var pictures: [DynamicPicture] { card.attachment.pictures }

    private var title: String {
        if let video {
            let archiveTitle = video.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = video.desc.trimmingCharacters(in: .whitespacesAndNewlines)
            return archiveTitle == body ? "" : archiveTitle
        }
        return card.opusTitle
    }

    private var bodyText: String {
        if let video {
            let raw = video.desc.trimmingCharacters(in: .whitespacesAndNewlines)
            return raw
        }
        let summary = card.opusSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !summary.isEmpty { return summary }
        if title.isEmpty { return card.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        return ""
    }

    private var subtitle: String {
        let time = BiliFormat.relativeTime(card.author.pubTs)
        let action = card.author.pubAction.trimmingCharacters(in: .whitespacesAndNewlines)
        if time.isEmpty { return action }
        if action.isEmpty { return time }
        return time + " · " + action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, 17)
            if !title.isEmpty {
                Text(title)
                    .biliFont(video != nil ? .videoCardTitle : .cardTitle)
                    .foregroundStyle(Bili.ink(scheme))
                    .lineSpacing(2.7)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.top, 6.4)
            }
            if !bodyText.isEmpty {
                expandableBody
                    .padding(.horizontal, 12)
                    .padding(.top, title.isEmpty ? 8 : 26)
            }
            media
            actionRow
                .padding(.top, 38)
                .padding(.bottom, 5)
        }
        .background(Bili.canvas(scheme))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 0) {
            Button {
                onOpenUP(card.author)
            } label: {
                MobileCoverImage(url: card.author.avatarURL, fill: Bili.skeletonFill(scheme))
                    .frame(width: 38, height: 38)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(card.author.name)

            VStack(alignment: .leading, spacing: 2) {
                Text(card.author.name)
                    .biliFont(.cardName)
                    .foregroundStyle(Bili.pink)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .biliFont(.sub12)
                        .foregroundStyle(Bili.ink3(scheme))
                        .lineLimit(1)
                }
            }
            .padding(.leading, 14)
            .padding(.top, 1)

            Spacer(minLength: 4)

            Menu {
                Button {
                    onRefresh()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                Button(role: .destructive) {
                    onHide()
                } label: {
                    Label("不感兴趣", systemImage: "eye.slash")
                }
            } label: {
                BiliVerticalDots()
                    .foregroundStyle(Bili.ink2(scheme))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("更多操作")
        }
        .padding(.leading, 18)
        .padding(.trailing, 1)
        .frame(height: 44, alignment: .top)
    }

    // MARK: 正文（折叠 2 行 + 内联「… 展开」/「收起」）

    private var expandableBody: some View {
        let text = bodyText
        let long = isLongBody(text, width: bodyWidth)
        return VStack(alignment: .leading, spacing: 4) {
            Group {
                if expanded || !long {
                    Text(text)
                } else {
                    Text(collapsedPrefix(text, width: bodyWidth))
                    + Text("… ")
                    + Text("展开").foregroundColor(Bili.blue(scheme))
                }
            }
            .biliFont(.postBody)
            .foregroundStyle(Bili.ink(scheme))
            .lineLimit(expanded ? nil : 2)
            .lineSpacing(3.1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bodyWidth = $0 }
            if expanded && long {
                Text("收起")
                    .biliFont(.postBody)
                    .foregroundStyle(Bili.blue(scheme))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard long else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                expanded.toggle()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .accessibilityHint(long ? (expanded ? "双击收起" : "双击展开全文") : "")
        .accessibilityAddTraits(long ? .isButton : [])
    }

    private func bodyFont() -> UIFont {
        UIFont.systemFont(ofSize: 16, weight: .regular)
    }

    private func bodyLineLimitHeight() -> CGFloat {
        ceil(bodyFont().lineHeight * 2 + 3.1)
    }

    private func textHeight(_ string: String, width: CGFloat) -> CGFloat {
        let attr = NSAttributedString(string: string, attributes: [.font: bodyFont()])
        let rect = attr.boundingRect(
            with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(rect.height)
    }

    private func isLongBody(_ text: String, width: CGFloat) -> Bool {
        textHeight(text, width: width) > bodyLineLimitHeight() + 1
    }

    /// 折叠时按实际宽度二分出能放进 2 行、后接「… 展开」的最大前缀。
    private func collapsedPrefix(_ text: String, width: CGFloat) -> String {
        let ns = text as NSString
        let suffix = "… 展开"
        let limit = bodyLineLimitHeight()
        var low = 0
        var high = ns.length
        while low < high {
            let mid = (low + high + 1) / 2
            let candidate = ns.substring(to: mid) + suffix
            if textHeight(candidate, width: width) <= limit {
                low = mid
            } else {
                high = mid - 1
            }
        }
        return ns.substring(to: low).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 封面 / 图片

    @ViewBuilder
    private var media: some View {
        if let video {
            Button {
                onOpenVideo(video)
            } label: {
                videoCover(video)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(coverAccessibility(video))
            .padding(.horizontal, 12)
            .padding(.top, 11)
        } else if !pictures.isEmpty {
            pictureContent
                .padding(.top, title.isEmpty ? 8 : 12)
        }
    }

    private func videoCover(_ video: DynamicVideoAttachment) -> some View {
        MobileCoverImage(url: video.coverURL)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .bottom) {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0), location: 0),
                        .init(color: .black.opacity(0.45), location: 0.45),
                        .init(color: .black.opacity(0.85), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 48)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    if !video.durationText.isEmpty {
                        Text(video.durationText)
                    }
                    let play = BiliFormat.compactNumeric(video.playText)
                    if !play.isEmpty {
                        Text("\(play)播放")
                    }
                    let danmaku = BiliFormat.compactNumeric(video.danmakuText)
                    if !danmaku.isEmpty {
                        Text("\(danmaku)弹幕")
                    }
                }
                .biliFont(.coverMeta)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 2, x: 0, y: 1)
                .padding(.leading, 10)
                .padding(.bottom, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func coverAccessibility(_ video: DynamicVideoAttachment) -> String {
        var parts = [video.title, video.playText.isEmpty ? "" : BiliFormat.compactNumeric(video.playText) + "播放"]
        parts = parts.filter { !$0.isEmpty }
        return parts.joined(separator: "，")
    }

    @ViewBuilder
    private var pictureContent: some View {
        if pictures.count == 1, let picture = pictures.first {
            MobileCoverImage(url: picture.url)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(.horizontal, 12)
                .accessibilityLabel("动态图片")
        } else {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
                ForEach(pictures.prefix(9)) { picture in
                    GeometryReader { geo in
                        MobileCoverImage(url: picture.url)
                            .frame(width: geo.size.width, height: geo.size.width)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .accessibilityLabel("动态图片")
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: 行动行（转发 / 评论 / 赞）

    private var actionRow: some View {
        HStack(spacing: 0) {
            actionItem(
                symbol: "arrowshape.turn.up.right",
                text: card.forwardCount > 0 ? BiliFormat.count(card.forwardCount) : "转发",
                label: card.forwardCount > 0 ? "转发 \(card.forwardCount)" : "转发"
            )
            actionItem(
                symbol: "bubble.left",
                text: BiliFormat.count(card.commentCount),
                label: "评论 \(card.commentCount)"
            )
            actionItem(
                symbol: "hand.thumbsup",
                text: BiliFormat.count(card.likeCount),
                label: "赞 \(card.likeCount)"
            )
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
    }

    private func actionItem(symbol: String, text: String, label: String) -> some View {
        Button {
            if let video {
                onOpenVideo(video)
            } else {
                onOpenCard()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .regular))
                Text(text)
                    .biliFont(.actionNum, numeric: true)
            }
            .foregroundStyle(Bili.ink2(scheme))
            .frame(maxWidth: .infinity, minHeight: 36)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - 骨架

private struct BiliDynamicSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Circle()
                    .fill(Bili.skeletonFill(scheme))
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 6) {
                    bar(width: 110, height: 14)
                    bar(width: 150, height: 12)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            bar(width: 280, height: 16)
                .padding(.horizontal, 12)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Bili.skeletonFill(scheme))
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .padding(.horizontal, 12)
        }
        .padding(.top, 17)
        .padding(.bottom, 5)
        .background(Bili.canvas(scheme))
    }

    private func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Bili.skeletonFill(scheme))
            .frame(width: width, height: height)
    }
}

// MARK: - 最常访问昵称（12 / 行距 13.3）

/// 规格 §3.1：12 号字、两行行距 13.3（系统默认行高 14.33，`Text.lineSpacing` 不能为负），
/// 所以用 CoreText 按 69 宽折行后逐行画，用负 spacing 把行距压到 13.3。
private struct BiliFrequentName: View {
    let text: String

    @Environment(\.colorScheme) private var scheme
    @Environment(\.sizeCategory) private var sizeCategory

    var body: some View {
        let font = BiliTextStyle.sub12.uiFont(for: sizeCategory)
        let gap = font.pointSize * (13.3 / 12.0) - font.lineHeight
        let lines = split(font: font)
        VStack(spacing: gap) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .biliFont(.sub12)
                    .foregroundStyle(Bili.ink2(scheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.9)
                    .frame(width: 69, alignment: .center)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func split(font: UIFont) -> [String] {
        let ns = text as NSString
        let width: CGFloat = 68
        let attr = NSAttributedString(string: text, attributes: [.font: font])
        let typesetter = CTTypesetterCreateWithAttributedString(attr)
        let first = CTTypesetterSuggestLineBreak(typesetter, 0, Double(width))
        guard first > 0, first < ns.length else { return [text] }
        let head = ns.substring(to: first).trimmingCharacters(in: .whitespaces)
        let tail = ns.substring(from: first).trimmingCharacters(in: .whitespaces)
        return [head, tail]
    }
}
