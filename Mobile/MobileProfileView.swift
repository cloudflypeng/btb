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
            // 刷新完成：一次 success 触感（不叠加）。
            MobileHaptics.refreshComplete()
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

    /// 头部：头像 64 圆 + 昵称 `heroTitle` 24/30 + 简介 `caption` 13/18 两行（批 B §2.5）。
    private var profileRow: some View {
        HStack(spacing: Apple.Metric.Grid.md) {
            avatar
                .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: Apple.Metric.Grid.xs) {
                if signedIn {
                    HStack(spacing: Apple.Metric.Grid.xs) {
                        Text(model.profile?.name ?? model.activeAccount?.displayName ?? "个人主页")
                            .appleFont(Apple.Typeface.heroTitle)
                            .foregroundStyle(Apple.label(scheme))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(Apple.label3(scheme))
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: "UID \(model.profile?.mid ?? model.activeAccount?.mid ?? 0)")
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label3(scheme))
                } else {
                    Text("登录后查看个人主页")
                        .appleFont(Apple.Typeface.heroTitle)
                        .foregroundStyle(Apple.label(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text("同步你的投稿、收藏、关注与观看记录")
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label2(scheme))
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: Apple.Metric.Grid.xs)

            if !signedIn {
                Button {
                    model.presentLogin()
                } label: {
                    Text("登录")
                        .appleFont(Apple.Typeface.body)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 32)
                        .background(Apple.accent(scheme), in: Capsule())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("登录")
            }
        }
        .padding(.horizontal, Apple.Metric.pageMargin)
        .padding(.top, Apple.Metric.Grid.md)
        .padding(.bottom, Apple.Metric.Grid.lg)
    }

    @ViewBuilder
    private var avatar: some View {
        if signedIn {
            if let url = model.profile?.avatarURL ?? model.activeAccount?.avatarURL {
                AvatarView(url: url, size: 64)
            } else {
                placeholderAvatar
            }
        } else {
            placeholderAvatar
        }
    }

    private var placeholderAvatar: some View {
        Circle()
            .fill(Apple.cardInset(scheme))
            .frame(width: 64, height: 64)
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
            .padding(.top, Apple.Metric.Grid.sm)
            .padding(.bottom, Apple.Metric.Grid.md)
            .padding(.horizontal, Apple.Metric.pageMargin)
        } else if model.isProfileLoading {
            statsSkeleton
                .padding(.top, Apple.Metric.Grid.sm)
                .padding(.bottom, Apple.Metric.Grid.md)
                .padding(.horizontal, Apple.Metric.pageMargin)
        } else {
            Text("数据加载失败，下拉重试")
                .appleFont(Apple.Typeface.caption)
                .foregroundStyle(Apple.label3(scheme))
                .frame(maxWidth: .infinity)
                .padding(.top, Apple.Metric.Grid.sm)
                .padding(.bottom, Apple.Metric.Grid.md)
        }
    }

    /// 数字 `cardTitle` 17/22 Medium + 标签 `meta` 12/16 `label3`，项间距 28（批 B §2.5）。
    private func statColumn<D: View>(value: Int, label: String, @ViewBuilder destination: () -> D) -> some View {
        NavigationLink {
            destination()
        } label: {
            VStack(spacing: Apple.Metric.Grid.xs) {
                Text(MobileFormat.count(value))
                    .appleFont(Apple.Typeface.cardTitle)
                    .monospacedDigit()
                    .foregroundStyle(Apple.label(scheme))
                Text(label)
                    .appleFont(Apple.Typeface.meta)
                    .foregroundStyle(Apple.label3(scheme))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: Apple.Metric.hitArea)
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
                    .appleFont(Apple.Typeface.caption)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(MobilePressStyle(scale: nil))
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

    /// 分组用系统 grouped 列表样式（圆角 10、行高 44+、行内无分隔线）。
    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 分组标题用 `cardTitle`（同屏字阶 ≤4 级：heroTitle / cardTitle / body / caption / meta）。
            Text("我的服务")
                .appleFont(Apple.Typeface.cardTitle)
                .foregroundStyle(Apple.label(scheme))
                .padding(.top, Apple.Metric.Grid.lg)
                .padding(.horizontal, Apple.Metric.pageMargin)
                .padding(.bottom, Apple.Metric.Grid.sm)

            NavigationLink {
                MobileSettingsView()
            } label: {
                HStack(spacing: Apple.Metric.Grid.md) {
                    BiliHexGearIcon()
                        .foregroundStyle(Apple.accent(scheme))
                        .frame(width: 22, height: 22)
                    Text("设置")
                        .appleFont(Apple.Typeface.body)
                        .foregroundStyle(Apple.label(scheme))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Apple.label3(scheme))
                }
                .padding(.horizontal, Apple.Metric.cardPadH)
                .frame(height: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
            .padding(.horizontal, Apple.Metric.pageMargin)
            .background(
                Apple.card(scheme),
                in: RoundedRectangle(cornerRadius: Apple.Radius.group, style: .continuous)
            )
        }
    }

    // MARK: 退出登录

    private var logoutButton: some View {
        Button {
            showLogoutConfirm = true
        } label: {
            Text("退出登录")
                .appleFont(Apple.Typeface.body)
                .foregroundStyle(Apple.accent(scheme))
                .frame(maxWidth: .infinity)
                .frame(height: Apple.Metric.hitArea)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, Apple.Metric.Grid.xl)
        .padding(.bottom, Apple.Metric.Grid.lg)
        .padding(.horizontal, Apple.Metric.pageMargin)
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
