import SwiftUI
import UIKit

/// 搜索页（批次三规格 §4）：页头（返回 + 内联搜索框 + 搜索）→ 落地页（热搜榜 / 搜索历史 /
/// 搜索发现）→ 搜索后本页替换为结果页（综合 / 视频 / 番剧 / 用户）。
/// 搜索结果走现有的搜索接口（`AppModel` 的 search 系列）。
struct MobileSearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool

    @State private var segment: SearchSegment = .all
    @State private var showClearConfirm = false
    /// 等待状态机：0–400ms 不显示 → 400ms–超时 骨架 → 超时 切失败态（设计规格 §2）。
    @State private var wait = MobileWaitMachine()

    enum SearchSegment: String, Hashable, CaseIterable {
        case all
        case video
        case media
        case user

        var title: String {
            switch self {
            case .all: return "综合"
            case .video: return "视频"
            case .media: return "番剧"
            case .user: return "用户"
            }
        }

        var modelTab: SearchTab {
            switch self {
            case .all: return .all
            case .video: return .video
            case .media: return .media
            case .user: return .user
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if hasSearched {
                resultContent
            } else {
                landingContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .hidesMobileTabBar()
        .task {
            await model.loadSearchHotWords()
        }
        .mobileWait(
            pending: model.isSearching && currentResultsEmpty,
            failed: model.searchError != nil,
            machine: wait
        )
        .mobileOfflineBanner()
        .confirmationDialog(
            LandingCopy.clearHistoryConfirm,
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button(LandingCopy.clearHistoryCancel, role: .cancel) {}
            Button(LandingCopy.clearHistoryConfirmAction, role: .destructive) {
                model.clearSearchHistory()
            }
        }
    }

    // MARK: 页头（返回 + 内联搜索框 + 搜索）

    private var header: some View {
        @Bindable var model = model

        return MobileLandingHeader(
            title: "",
            onBack: { dismiss() },
            middle: AnyView(
                // 系统 `UISearchBar`：放大镜、聚焦态、清除按钮都是系统的（批 B §2.3）。
                MobileEditableSearchBar(
                    text: $model.searchTerm,
                    placeholder: "搜索视频、番剧或up主"
                ) {
                    submit()
                }
                .frame(height: 36)
            )
        ) {
            Button {
                submit()
            } label: {
                Text("搜索")
                    .appleFont(Apple.Typeface.body)
                    .foregroundStyle(canSubmit ? Apple.accent(scheme) : Apple.label3(scheme))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MobilePressStyle(scale: nil))
            .disabled(!canSubmit)
            .accessibilityLabel("搜索")
        }
    }

    private var canSubmit: Bool {
        !model.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submit() {
        guard canSubmit else { return }
        isFocused = false
        segment = .all
        Task { await model.submitSearch() }
    }

    // MARK: 落地页

    private var landingContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Apple.Metric.Grid.lg) {
                hotSection
                if model.hasAccount {
                    historySection
                }
                discoverSection
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            .padding(.top, Apple.Metric.Grid.md)
            .padding(.bottom, Apple.Metric.Grid.xl)
        }
        .scrollIndicators(.hidden)
    }

    private var hotSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LandingCopy.hotSearchGroupTitle)
                    .appleFont(Apple.Typeface.sectionTitle)
                    .foregroundStyle(Apple.label(scheme))
                Spacer()
                Text(LandingCopy.hotSearchFullTitle)
                    .appleFont(Apple.Typeface.caption)
                    .foregroundStyle(Apple.label3(scheme))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .onTapGesture { model.showToast("完整榜单即将上线") }
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8),
                ],
                spacing: 8
            ) {
                ForEach(hotKeywords) { item in
                    Button {
                        model.searchTerm = item.title
                        submit()
                    } label: {
                        HStack(spacing: 5) {
                            if let badge = item.badge {
                                Image(systemName: badge.symbol)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(badge.color)
                                    .frame(width: 12, height: 12)
                            }
                            Text(item.title)
                                .appleFont(Apple.Typeface.caption)
                                .foregroundStyle(Apple.label2(scheme))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Bili.canvasAlt(scheme), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(MobilePressStyle(scale: nil))
                    .accessibilityLabel(item.title)
                }
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LandingCopy.searchHistoryGroupTitle)
                    .appleFont(Apple.Typeface.sectionTitle)
                    .foregroundStyle(Apple.label(scheme))
                Spacer()
                Button {
                    showClearConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Bili.ink3(scheme))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索历史")
            }

            if model.searchHistory.isEmpty {
                Text("还没有搜索记录")
                    .biliFont(.caption)
                    .foregroundStyle(Bili.ink3(scheme))
            } else {
                SearchHistoryChips(
                    items: model.searchHistory,
                    onTap: { keyword in
                        model.searchTerm = keyword
                        submit()
                    }
                )
            }
        }
    }

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LandingCopy.searchDiscoverGroupTitle)
                .appleFont(Apple.Typeface.sectionTitle)
                .foregroundStyle(Apple.label(scheme))

            VStack(spacing: 8) {
                ForEach(PlaceholderData.searchDiscoverItems) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .appleFont(Apple.Typeface.cardTitle)
                                .foregroundStyle(Apple.label(scheme))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(item.subtitle)
                                .appleFont(Apple.Typeface.caption)
                                .foregroundStyle(Apple.label2(scheme))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(Bili.ink3(scheme))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(Bili.canvas(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Bili.line(scheme), lineWidth: 0.5)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { model.showToast("敬请期待") }
                }
            }
        }
    }

    // MARK: 结果页

    private var hasSearched: Bool {
        model.searchAttempted && !model.activeSearchKeyword.isEmpty
    }

    private var resultContent: some View {
        VStack(spacing: 0) {
            MobileLandingCategoryRow(
                items: SearchSegment.allCases.map { (value: $0, title: $0.title) },
                selection: $segment
            ) { value in
                segment = value
                Task { await model.selectSearchTab(value.modelTab) }
            }

            if LandingDebug.forceError {
                MobileLandingErrorView(message: LandingCopy.errorTitle) {
                    Task { await model.search() }
                }
            } else if LandingDebug.forceEmpty {
                MobileLandingStateView(
                    icon: "magnifyingglass",
                    title: LandingCopy.searchEmptyTitle(keyword: model.activeSearchKeyword.isEmpty ? "关键词" : model.activeSearchKeyword),
                    subtitle: LandingCopy.searchEmptyAction
                )
            } else {
                searchResultBody
            }
        }
    }

    /// 搜索结果的三段式等待态（设计规格 §2 / §3）。
    @ViewBuilder
    private var searchResultBody: some View {
        switch wait.phase {
        case .failed:
            if currentResultsEmpty {
                MobileFailureState { retrySearch() }
                    .padding(.top, 120)
            } else {
                // 已经有旧结果：失败只是一条轻提示，不清空列表。
                VStack(spacing: 0) {
                    MobileFailureBanner { retrySearch() }
                    resultList
                }
            }
        case .skeleton:
            resultSkeleton
        case .waiting:
            Color.clear.frame(height: 40)
        case .idle:
            if currentResultsEmpty {
                MobileLandingStateView(
                    icon: "magnifyingglass",
                    title: LandingCopy.searchEmptyTitle(keyword: model.activeSearchKeyword),
                    subtitle: LandingCopy.searchEmptyAction
                )
            } else {
                resultList
            }
        }
    }

    /// 「重试」：立刻回到骨架态；`model.search()` 会取消上一次搜索请求并用新的
    /// 请求序号覆盖旧结果（不会叠请求）。
    private func retrySearch() {
        wait.retry()
        Task { await model.search() }
    }

    private var currentResultsEmpty: Bool {
        switch segment {
        case .all: return model.searchAllVideos.isEmpty && model.searchMedia.isEmpty && model.searchUsers.isEmpty
        case .video: return model.searchResults.isEmpty
        case .media: return model.searchMedia.isEmpty
        case .user: return model.searchUsers.isEmpty
        }
    }

    private var resultList: some View {
        ScrollView {
            // 单列大卡（同分区页卡片样式），卡间距 12（批 B §2.3）。
            LazyVStack(spacing: Apple.Metric.cardSpacing) {
                switch segment {
                case .all:
                    ForEach(model.searchAllVideos) { video in
                        AppleLargeVideoCard(video: video, subtitle: videoSubtitle(video))
                    }
                    ForEach(model.searchMedia) { media in
                        MobileSearchMediaRow(media: media)
                    }
                    ForEach(model.searchUsers) { user in
                        MobileSearchUserRow(user: user)
                    }
                case .video:
                    ForEach(model.searchResults) { video in
                        AppleLargeVideoCard(video: video, subtitle: videoSubtitle(video))
                    }
                case .media:
                    ForEach(model.searchMedia) { media in
                        MobileSearchMediaRow(media: media)
                    }
                case .user:
                    ForEach(model.searchUsers) { user in
                        MobileSearchUserRow(user: user)
                    }
                }
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            .padding(.top, Apple.Metric.Grid.md)
            .padding(.bottom, Apple.Metric.Grid.xl)
        }
        .scrollIndicators(.hidden)
    }

    /// 副行「UP 名 · 播放量」。
    private func videoSubtitle(_ video: VideoItem) -> String {
        let owner = video.ownerName.isEmpty ? "未知 UP 主" : video.ownerName
        let views = MobileFormat.count(video.viewCount)
        return views.isEmpty ? owner : "\(owner) · \(views)"
    }

    private var resultSkeleton: some View {
        VStack(spacing: Apple.Metric.cardSpacing) {
            ForEach(0..<4, id: \.self) { _ in
                AppleLargeCardSkeleton()
            }
        }
        .padding(.horizontal, Apple.Metric.pageMargin)
        .padding(.top, Apple.Metric.Grid.md)
        .skeletonPulse()
    }

    // MARK: 热搜数据

    private var hotKeywords: [PlaceholderData.HotKeyword] {
        if !model.searchHotWords.isEmpty {
            return model.searchHotWords.prefix(10).enumerated().map { index, word in
                let badge: PlaceholderData.HotBadge? = {
                    switch index {
                    case 0: return .hot
                    case 1: return .new
                    case 2: return .rising
                    default: return nil
                    }
                }()
                return PlaceholderData.HotKeyword(id: index, title: word.display, badge: badge)
            }
        }
        return PlaceholderData.hotKeywords
    }
}

// MARK: - 搜索历史胶囊

/// 搜索历史胶囊流：高 28 圆角 14，底 `canvasAlt`，文字 13 `ink3`。
private struct SearchHistoryChips: View {
    let items: [String]
    let onTap: (String) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(items.chunked(into: 3).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        Button {
                            onTap(item)
                        } label: {
                            Text(item)
                                .appleFont(Apple.Typeface.caption)
                                .foregroundStyle(Apple.label3(scheme))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(Bili.canvasAlt(scheme), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - 结果行

private struct MobileSearchMediaRow: View {
    let media: SearchMedia

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            MobileCoverImage(url: media.coverURL, displaySize: CGSize(width: 72, height: 96))
                .frame(width: 72, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                Text(media.title)
                    .appleFont(Apple.Typeface.cardTitle)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .truncationMode(.tail)
                if !media.infoText.isEmpty {
                    Text(media.infoText)
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label2(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct MobileSearchUserRow: View {
    let user: SearchUser

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            AvatarView(url: user.avatarURL, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(user.uname)
                    .appleFont(Apple.Typeface.cardTitle)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !user.statsText.isEmpty {
                    Text(user.statsText)
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label2(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
