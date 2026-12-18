import SwiftUI

/// 推送页（批次三规格 §5）：页头 + 占位推送列表（图标 32 r8 + 标题 + 时间 + 箭头，行高 64）。
struct MobilePushLandingView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var entries: [PlaceholderData.PushEntry] = []
    @State private var isLoading = true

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
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            entries = PlaceholderData.pushEntries
            isLoading = false
        }
    }

    private var header: some View {
        MobileLandingHeader(title: "推送", onBack: { dismiss() })
    }

    private func reload() async {
        try? await Task.sleep(nanoseconds: 200_000_000)
        entries = PlaceholderData.pushEntries
        isLoading = false
    }

    @ViewBuilder
    private var content: some View {
        if LandingDebug.forceError {
            MobileLandingErrorView {
                Task { await reload() }
            }
        } else if LandingDebug.forceEmpty {
            MobileLandingStateView(
                icon: "bell",
                title: LandingCopy.pushEmptyTitle,
                subtitle: LandingCopy.pushEmptyAction
            )
        } else if isLoading {
            skeleton
        } else if entries.isEmpty {
            MobileLandingStateView(
                icon: "bell",
                title: LandingCopy.pushEmptyTitle,
                subtitle: LandingCopy.pushEmptyAction
            )
        } else {
            list
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Bili.canvasAlt(scheme))
                    .frame(height: 10)

                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Bili.canvasAlt(scheme))
                            .frame(width: 32, height: 32)
                            .overlay {
                                Image(systemName: entry.symbol)
                                    .font(.system(size: 18, weight: .regular))
                                    .foregroundStyle(Bili.blue(scheme))
                            }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.title)
                                .biliFont(.bodyMedium)
                                .foregroundStyle(Bili.ink(scheme))
                                .lineLimit(1)
                            Text(entry.time)
                                .biliFont(.meta)
                                .foregroundStyle(Bili.ink3(scheme))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(Bili.ink3(scheme))
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 64)
                    .contentShape(Rectangle())

                    if index < entries.count - 1 {
                        Rectangle()
                            .fill(Bili.line(scheme))
                            .frame(height: 0.5)
                            .padding(.leading, 50)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var skeleton: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Bili.canvasAlt(scheme))
                .frame(height: 10)
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Bili.skeletonFill(scheme))
                        .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 8) {
                        SkeletonBar(height: 14)
                        SkeletonBar(width: 80, height: 12)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 64)
            }
        }
        .skeletonPulse()
    }
}
