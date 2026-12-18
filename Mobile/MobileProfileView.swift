import SwiftUI

private enum ProfileGridRoute: Hashable {
    case download
    case history
    case favorites
    case watchLater
}

/// 「我的」（规格 §6，照 06-me）：资料行（未登录 tvface + 登录胶囊 / 已登录头像 + 昵称 + UID）
/// → 三列数据（仅已登录）→ 四宫格 → 8pt 灰条 →「我的服务」设置 → 退出登录（仅已登录）。
struct MobileProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    @State private var route: ProfileGridRoute?
    @State private var showLogoutConfirm = false

    private var signedIn: Bool { model.hasAccount }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                profileRow
                if signedIn {
                    statsArea
                }
                grid
                Rectangle()
                    .fill(Bili.canvasAlt(scheme))
                    .frame(height: 8)
                servicesSection
                if signedIn {
                    logoutButton
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .refreshable {
            await model.refreshProfile()
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $route) { destination in
            switch destination {
            case .download: MobileDownloadView()
            case .history: MobileHistoryView(hidesTabBar: true)
            case .favorites: MobilePlaylistsView()
            case .watchLater: MobileWatchLaterView()
            }
        }
        .alert("确定退出登录？", isPresented: $showLogoutConfirm) {
            Button("取消", role: .cancel) {}
            Button("退出", role: .destructive) {
                Task { await model.logout(stayInPlace: true) }
            }
        }
    }

    // MARK: 资料行（上 14 下 16 左右 16）

    private var profileRow: some View {
        HStack(spacing: 12) {
            avatar
                .frame(width: 60, height: 60)

            VStack(alignment: .leading, spacing: 4) {
                if signedIn {
                    HStack(spacing: 6) {
                        Text(model.profile?.name ?? model.activeAccount?.displayName ?? "个人主页")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Bili.ink(scheme))
                            .lineLimit(1)
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(Bili.ink3(scheme))
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: "UID \(model.profile?.mid ?? model.activeAccount?.mid ?? 0)")
                        .biliFont(.caption)
                        .foregroundStyle(Bili.ink3(scheme))
                } else {
                    Text("登录后查看个人主页")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Bili.ink(scheme))
                        .lineLimit(1)
                    Text("同步你的投稿、收藏、关注与观看记录")
                        .biliFont(.caption)
                        .foregroundStyle(Bili.ink2(scheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }

            Spacer(minLength: 4)

            if !signedIn {
                Button {
                    model.presentLogin()
                } label: {
                    Text("登录")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 30)
                        .background(Bili.pink, in: Capsule())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("登录")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var avatar: some View {
        if signedIn {
            if let url = model.profile?.avatarURL ?? model.activeAccount?.avatarURL {
                AvatarView(url: url, size: 60)
            } else {
                placeholderAvatar
            }
        } else {
            placeholderAvatar
        }
    }

    private var placeholderAvatar: some View {
        Circle()
            .fill(Bili.canvasAlt(scheme))
            .frame(width: 60, height: 60)
            .overlay {
                BiliTvFace()
                    .frame(width: 34, height: 34)
                    .foregroundStyle(Bili.ink3(scheme))
            }
            .accessibilityHidden(true)
    }

    // MARK: 三列数据（仅已登录；上 16 下 12）

    @ViewBuilder
    private var statsArea: some View {
        if let profile = model.profile {
            HStack(spacing: 0) {
                statColumn(value: model.uploads.count, label: "动态") {
                    MobileUploadsView()
                }
                statDivider
                statColumn(value: profile.following, label: "关注") {
                    MobileFollowingView()
                }
                statDivider
                statColumn(value: profile.follower, label: "粉丝") {
                    MobileFollowersView()
                }
            }
            .padding(.top, 16)
            .padding(.bottom, 12)
            .padding(.horizontal, 16)
        } else if model.isProfileLoading {
            statsSkeleton
                .padding(.top, 16)
                .padding(.bottom, 12)
                .padding(.horizontal, 16)
        } else {
            Text("数据加载失败，下拉重试")
                .font(.system(size: 13))
                .foregroundStyle(Bili.ink3(scheme))
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .padding(.bottom, 12)
        }
    }

    private func statColumn<D: View>(value: Int, label: String, @ViewBuilder destination: () -> D) -> some View {
        NavigationLink {
            destination()
        } label: {
            VStack(spacing: 2) {
                Text(MobileFormat.count(value))
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Bili.ink(scheme))
                Text(label)
                    .biliFont(.caption)
                    .foregroundStyle(Bili.ink3(scheme))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) \(value)")
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Bili.line(scheme))
            .frame(width: 0.5, height: 24)
    }

    private var statsSkeleton: some View {
        HStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { index in
                VStack(spacing: 6) {
                    SkeletonBar(width: 28, height: 17)
                    SkeletonBar(width: 24, height: 12)
                }
                .frame(maxWidth: .infinity)
                if index < 2 {
                    Rectangle()
                        .fill(Bili.line(scheme))
                        .frame(width: 0.5, height: 24)
                }
            }
        }
        .skeletonPulse()
    }

    // MARK: 四宫格（高 82；上 6 下 16 左右 8）

    private var grid: some View {
        HStack(spacing: 0) {
            gridCell(title: "离线缓存", icon: .offline, route: .download)
            gridCell(title: "历史记录", icon: .history, route: .history)
            gridCell(title: "我的收藏", icon: .favorites, route: .favorites)
            gridCell(title: "稍后再看", icon: .watchLater, route: .watchLater)
        }
        .padding(.top, 6)
        .padding(.bottom, 16)
        .padding(.horizontal, 8)
    }

    private enum GridIcon {
        case offline, history, favorites, watchLater
    }

    private func gridCell(title: String, icon: GridIcon, route destination: ProfileGridRoute) -> some View {
        Button {
            if signedIn {
                route = destination
            } else {
                model.presentLogin()
            }
        } label: {
            VStack(spacing: 8) {
                gridIcon(icon)
                    .foregroundStyle(Bili.blue(scheme))
                    .frame(width: 26, height: 26)
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Bili.ink(scheme))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private func gridIcon(_ icon: GridIcon) -> some View {
        switch icon {
        case .offline:
            BiliOfflineIcon()
        case .history:
            BiliHistoryIcon()
        case .favorites:
            Image(systemName: "star")
                .font(.system(size: 23, weight: .regular))
        case .watchLater:
            BiliWatchLaterIcon()
        }
    }

    // MARK: 我的服务

    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("我的服务")
                .biliFont(.section)
                .foregroundStyle(Bili.ink(scheme))
                .padding(.top, 16)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)

            NavigationLink {
                MobileSettingsView()
            } label: {
                HStack(spacing: 12) {
                    BiliHexGearIcon()
                        .foregroundStyle(Bili.pink)
                        .frame(width: 22, height: 22)
                    Text("设置")
                        .font(.system(size: 15))
                        .foregroundStyle(Bili.ink(scheme))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Bili.ink3(scheme))
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
        }
    }

    // MARK: 退出登录

    private var logoutButton: some View {
        Button {
            showLogoutConfirm = true
        } label: {
            Text("退出登录")
                .font(.system(size: 15))
                .foregroundStyle(Bili.pink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 28)
        .padding(.bottom, 16)
        .accessibilityLabel("退出登录")
    }
}

/// 旧版横滑书架卡（其他页面可能仍在引用，保留）。
struct MobileShelfCard: View {
    let video: VideoItem
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            RemoteImage(url: video.coverURL)
                .frame(width: 176, height: 99)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if !video.durationText.isEmpty {
                        Text(video.durationText)
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(height: 16)
                            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                            .padding(5)
                    }
                }

            Text(video.title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(AppTheme.text(scheme))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: 176, alignment: .leading)

            Text(video.ownerName)
                .font(.system(size: 11))
                .foregroundStyle(AppTheme.secondary(scheme))
                .lineLimit(1)
                .frame(width: 176, alignment: .leading)
        }
    }
}
