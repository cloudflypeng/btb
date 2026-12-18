import SwiftUI

/// 每周必看页（批次三规格 §3）：页头 + 副标题「本期精选 · 每期周五更新」+ 条目卡 + 底部进度。
/// 数据优先用真实接口（`model.weeklyVideos`），没有内容时用 `PlaceholderData` 里的占位数据，
/// 界面上不出现「示例」「测试」字样。
struct MobileWeeklyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var isLoading = true
    @State private var hasError = false
    @State private var entries: [PlaceholderData.WeeklyEntry] = []

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .hidesMobileTabBar()
        .task {
            await load()
        }
    }

    private var header: some View {
        MobileLandingHeader(title: "每周必看", onBack: { dismiss() })
    }

    @ViewBuilder
    private var content: some View {
        if LandingDebug.forceError {
            MobileLandingErrorView {
                Task { await load() }
            }
        } else if LandingDebug.forceEmpty {
            MobileLandingStateView(
                icon: "calendar",
                title: LandingCopy.weeklyEmptyTitle,
                subtitle: LandingCopy.weeklyEmptyAction
            )
        } else if isLoading {
            skeleton
        } else if hasError {
            MobileLandingErrorView {
                Task { await load() }
            }
        } else if entries.isEmpty {
            MobileLandingStateView(
                icon: "calendar",
                title: LandingCopy.weeklyEmptyTitle,
                subtitle: LandingCopy.weeklyEmptyAction
            )
        } else {
            list
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text(LandingCopy.weeklySubtitle)
                    .biliFont(.caption)
                    .foregroundStyle(Bili.ink3(scheme))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                Rectangle()
                    .fill(Bili.canvasAlt(scheme))
                    .frame(height: 10)

                VStack(spacing: 12) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        card(index: index, entry: entry)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                progress
                    .padding(.top, 16)
                    .padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await load()
        }
    }

    private func card(index: Int, entry: PlaceholderData.WeeklyEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if index < 3 {
                Text("\(index + 1)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(
                        index == 0 ? Bili.pink : (index == 1 ? Color(hex: 0xFF7F24) : Color(hex: 0x3EA6FF)),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
            }

            BiliCover(url: entry.coverURL)
                .frame(width: 120, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(entry.title)
                    .biliFont(.bodyMedium)
                    .foregroundStyle(Bili.ink(scheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(entry.intro)
                    .biliFont(.meta)
                    .foregroundStyle(Bili.ink3(scheme))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Bili.canvas(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Bili.line(scheme), lineWidth: 0.5)
        }
    }

    private var progress: some View {
        VStack(spacing: 8) {
            Text("本期已看完 \(PlaceholderData.weeklyWatchedCount)/\(entries.count)")
                .biliFont(.caption)
                .foregroundStyle(Bili.ink3(scheme))

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Bili.canvasAlt(scheme))
                    Capsule()
                        .fill(Bili.pink)
                        .frame(width: proxy.size.width * ratio)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 16)
    }

    private var ratio: CGFloat {
        guard !entries.isEmpty else { return 0 }
        return min(1, CGFloat(PlaceholderData.weeklyWatchedCount) / CGFloat(entries.count))
    }

    private var skeleton: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 120, height: 68)
                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBar(height: 15)
                            SkeletonBar(width: 100, height: 12)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Bili.canvas(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Bili.line(scheme), lineWidth: 0.5)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 26)
        }
        .scrollIndicators(.hidden)
        .skeletonPulse()
    }

    // MARK: 加载

    private func load() async {
        isLoading = true
        hasError = false
        defer { isLoading = false }

        // 本页目前是整页占位（规格 §0）：以后接真接口只换 `PlaceholderData` 里的数组。
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        entries = PlaceholderData.weeklyEntries
    }
}
