import SwiftUI

/// 分区列表（发现 → 分区）：点一个分区进入该分区的落地页（批次三规格 §1）。
struct MobilePartitionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(MobileRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var selected: LandingPartition?

    var body: some View {
        VStack(spacing: 0) {
            MobileLandingHeader(title: "分区", onBack: { dismiss() })

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(LandingPartition.all.enumerated()), id: \.element.id) { index, partition in
                        Button {
                            selected = partition
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: partition.icon)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(Bili.blue(scheme))
                                    .frame(width: 24)

                                Text(partition.name)
                                    .biliFont(.bodyMedium)
                                    .foregroundStyle(Bili.ink(scheme))

                                Spacer(minLength: 8)

                                if model.homeFilter.title == partition.name {
                                    Text("当前")
                                        .biliFont(.meta)
                                        .foregroundStyle(Bili.ink3(scheme))
                                }

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Bili.ink3(scheme))
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(partition.name)

                        if index < LandingPartition.all.count - 1 {
                            Rectangle()
                                .fill(Bili.line(scheme))
                                .frame(height: 0.5)
                                .padding(.leading, 52)
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .hidesMobileTabBar()
        .navigationDestination(item: $selected) { partition in
            MobilePartitionLandingView(partition: partition)
        }
    }
}
