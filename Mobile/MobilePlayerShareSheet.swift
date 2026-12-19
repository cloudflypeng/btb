import SwiftUI
import UIKit

/// 播放页「分享 / 更多」弹层（规格 §3）。
///
/// 一个 sheet、两个入口：控制层顶栏的「更多」(⋯) 与信息区操作栏的「分享」。
/// 只画 btb 真的有的渠道（苞米 2026-12-19 拍板）：系统分享、复制链接、缓存、
/// 稍后再看、投屏，以及播放设置（倍速 / 自动连播 / 字幕 / 清晰度 / 弹幕设置）。
struct MobilePlayerShareSheet: View {
    let video: VideoItem
    let detail: VideoInfoData?
    let playback: MobilePlaybackController
    /// 投屏：交给页面去起投屏 sheet。
    var onCast: (() -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    /// 二级页面：清晰度 / 弹幕设置。
    private enum Page: Hashable {
        case quality
        case danmaku
    }

    @State private var page: Page?
    @State private var toast: String?

    /// 倍速档位（规格 §3.1 C：1.0 / 1.25 / 1.5 / 2.0 / 3.0）。
    private let rates: [Double] = [1.0, 1.25, 1.5, 2.0, 3.0]

    var body: some View {
        VStack(spacing: 0) {
            dragBar
            content
        }
        .background(
            Bili.canvas(scheme),
            in: UnevenRoundedRectangle(
                topLeadingRadius: 8,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 8,
                style: .continuous
            )
        )
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Color.black.opacity(0.75), in: Capsule())
                    .padding(.bottom, 16)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - 拖拽条

    private var dragBar: some View {
        Capsule()
            .fill(Bili.ink3(scheme).opacity(0.6))
            .frame(width: 36, height: 4)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .quality:
            qualityPage
        case .danmaku:
            danmakuPage
        case nil:
            rootPage
        }
    }

    // MARK: - 主页

    private var rootPage: some View {
        ScrollView {
            VStack(spacing: 0) {
                channelRow
                    .padding(.top, 8)
                tileRow
                    .padding(.top, 18)
                settingsGroup
                    .padding(.top, 18)
                    .padding(.bottom, 12)
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - 第一排：分享渠道

    private var channelRow: some View {
        HStack(spacing: 60) {
            ShareLink(item: video.pageURL) {
                channelIcon(
                    icon: "square.and.arrow.up",
                    label: PlayerCopy.shareSystem,
                    fill: Bili.blue(scheme),
                    glyphColor: .white
                )
            }
            .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: false))
            .accessibilityLabel(PlayerCopy.shareSystem)

            Button {
                UIPasteboard.general.string = video.pageURL.absoluteString
                showToast(PlayerCopy.shareCopied)
            } label: {
                channelIcon(
                    icon: "link",
                    label: PlayerCopy.shareCopyLink,
                    fill: Bili.canvas(scheme),
                    glyphColor: Bili.ink3(scheme),
                    stroke: true
                )
            }
            .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: false))
            .accessibilityLabel(PlayerCopy.shareCopyLink)
        }
        .padding(.horizontal, 16)
    }

    private func channelIcon(
        icon: String,
        label: String,
        fill: Color,
        glyphColor: Color,
        stroke: Bool = false
    ) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(fill)
                    .frame(width: 40, height: 40)
                    .overlay {
                        if stroke {
                            Circle().strokeBorder(Bili.ink3(scheme).opacity(0.5), lineWidth: 1)
                        }
                    }
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(glyphColor)
            }
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Bili.ink2(scheme))
                .lineLimit(1)
        }
    }

    // MARK: - 第二排：功能磁贴

    private var tileRow: some View {
        HStack(spacing: 60) {
            downloadTile
            watchLaterTile
            castTile
        }
        .padding(.horizontal, 16)
    }

    private var downloadTile: some View {
        Button {
            handleDownloadTap()
        } label: {
            tile(icon: "arrow.down.circle", label: PlayerCopy.tileDownload, isBusy: isDownloading)
        }
        .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
        .accessibilityLabel(PlayerCopy.tileDownload)
    }

    private var watchLaterTile: some View {
        Button {
            Task { await model.addToWatchLater() }
        } label: {
            tile(icon: "clock", label: PlayerCopy.tileWatchLater, isActive: model.watchLaterVideos.contains(video.bvid))
        }
        .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
        .accessibilityLabel(PlayerCopy.tileWatchLater)
    }

    private var castTile: some View {
        Button {
            dismiss()
            onCast?()
        } label: {
            tile(icon: "airplayvideo", label: PlayerCopy.tileCast)
        }
        .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
        .accessibilityLabel(PlayerCopy.tileCast)
    }

    private func tile(icon: String, label: String, isActive: Bool = false, isBusy: Bool = false) -> some View {
        VStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Bili.canvas(scheme))
                    .frame(width: 44, height: 44)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Bili.line(scheme), lineWidth: 0.5)
                    }
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(isActive ? Bili.pink : Bili.ink(scheme))
                }
            }
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Bili.ink2(scheme))
                .lineLimit(1)
        }
    }

    private var downloadJob: DownloadJob? { model.downloadJob(for: video) }
    private var isDownloading: Bool { downloadJob?.isDownloading ?? false }

    private func handleDownloadTap() {
        if let job = downloadJob {
            if job.isCompleted {
                model.showToast(PlayerCopy.tileCached)
            } else if job.isDownloading {
                Task { await model.pauseDownload(job) }
            } else {
                Task { await model.resumeDownload(job) }
            }
            return
        }
        Task { await model.startDownload(for: video, detail: detail) }
    }

    // MARK: - 第三块：播放设置

    private var settingsGroup: some View {
        VStack(spacing: 0) {
            rateRow
            settingDivider
            autoPlayRow
            settingDivider
            subtitleRow
            settingDivider
            qualityRow
            settingDivider
            danmakuRow
        }
        .padding(.horizontal, 16)
        .background(Bili.canvas(scheme))
    }

    private var settingDivider: some View {
        Rectangle()
            .fill(Bili.line(scheme))
            .frame(height: 0.5)
            .padding(.leading, 50)
    }

    private func settingRow<Accessory: View>(
        icon: String,
        title: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Bili.ink(scheme))
                .frame(width: 22, height: 22)
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Bili.ink(scheme))
            Spacer(minLength: 8)
            accessory()
        }
        .frame(height: 48)
        .contentShape(Rectangle())
    }

    /// 倍速行：五个档位排在一行（不折行），项间距 46，当前项 `pink`。
    private var rateRow: some View {
        settingRow(icon: "speedometer", title: PlayerCopy.settingRate) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 46) {
                    ForEach(rates, id: \.self) { rate in
                        Button {
                            playback.setRate(rate)
                        } label: {
                            Text(Self.rateText(rate))
                                .font(.system(size: 15))
                                .foregroundStyle(isCurrentRate(rate) ? Bili.pink : Bili.ink3(scheme))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(Self.rateText(rate)) 倍速")
                        .accessibilityAddTraits(isCurrentRate(rate) ? .isSelected : [])
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
            }
            .frame(maxHeight: 44)
        }
    }

    private func isCurrentRate(_ rate: Double) -> Bool {
        abs(playback.playbackRate - rate) < 0.001
    }

    private static func rateText(_ rate: Double) -> String {
        rate == rate.rounded() ? String(format: "%.0f", rate) : String(format: "%g", rate)
    }

    private var autoPlayRow: some View {
        settingRow(icon: "arrow.triangle.2.circlepath", title: PlayerCopy.settingAutoPlay) {
            Toggle("", isOn: Binding(
                get: { playback.autoplayNext },
                set: { playback.autoplayNext = $0 }
            ))
            .labelsHidden()
            .tint(Bili.pink)
            .scaleEffect(0.75)
            .frame(width: 51, height: 31)
            .accessibilityLabel(PlayerCopy.settingAutoPlay)
            .accessibilityValue(playback.autoplayNext ? "开" : "关")
        }
    }

    private var subtitleRow: some View {
        settingRow(icon: "captions.bubble", title: PlayerCopy.settingSubtitle) {
            Toggle("", isOn: Binding(
                get: { playback.selectedSubtitle != nil },
                set: { on in
                    Task {
                        if on {
                            if let first = playback.subtitles.first {
                                await playback.loadSubtitle(first)
                            }
                        } else {
                            await playback.loadSubtitle(nil)
                        }
                    }
                }
            ))
            .labelsHidden()
            .tint(Bili.pink)
            .scaleEffect(0.75)
            .frame(width: 51, height: 31)
            .disabled(playback.subtitles.isEmpty)
            .opacity(playback.subtitles.isEmpty ? 0.35 : 1)
            .accessibilityLabel(PlayerCopy.settingSubtitle)
            .accessibilityValue(playback.selectedSubtitle != nil ? "开" : "关")
        }
    }

    private var qualityRow: some View {
        Button {
            page = .quality
        } label: {
            settingRow(icon: "rectangle.inset.filled", title: PlayerCopy.settingQuality) {
                HStack(spacing: 4) {
                    Text(qualitySummary)
                        .font(.system(size: 13))
                        .foregroundStyle(Bili.ink3(scheme))
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundStyle(Bili.ink3(scheme))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlayerCopy.settingQuality)
    }

    private var qualitySummary: String {
        if let label = playback.localQualityLabel { return label }
        if let selected = playback.selectedQuality { return selected.displayLabel }
        if let first = playback.qualities.first { return first.displayLabel }
        return "自动"
    }

    private var danmakuRow: some View {
        Button {
            page = .danmaku
        } label: {
            settingRow(icon: "text.bubble", title: PlayerCopy.settingDanmaku) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundStyle(Bili.ink3(scheme))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlayerCopy.settingDanmaku)
    }

    // MARK: - 二级页：清晰度

    private var qualityPage: some View {
        VStack(spacing: 0) {
            subpageHeader(PlayerCopy.settingQuality)
            ScrollView {
                VStack(spacing: 0) {
                    if playback.qualities.isEmpty {
                        Text("暂无可用清晰度")
                            .font(.system(size: 13))
                            .foregroundStyle(Bili.ink3(scheme))
                            .frame(maxWidth: .infinity)
                            .frame(height: 96)
                    } else {
                        ForEach(playback.qualities) { quality in
                            Button {
                                Task { await playback.switchQuality(quality) }
                            } label: {
                                HStack {
                                    Text(quality.displayLabel)
                                        .font(.system(size: 15))
                                        .foregroundStyle(Bili.ink(scheme))
                                    Spacer()
                                    if playback.selectedQuality?.id == quality.id {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 14))
                                            .foregroundStyle(Bili.pink)
                                    }
                                }
                                .frame(height: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Rectangle()
                                .fill(Bili.line(scheme))
                                .frame(height: 0.5)
                                .padding(.leading, 16)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - 二级页：弹幕设置

    private var danmakuPage: some View {
        VStack(spacing: 0) {
            subpageHeader(PlayerCopy.settingDanmaku)
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Text("显示弹幕")
                            .font(.system(size: 15))
                            .foregroundStyle(Bili.ink(scheme))
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { playback.danmakuEnabled },
                            set: { playback.danmakuEnabled = $0 }
                        ))
                        .labelsHidden()
                        .tint(Bili.pink)
                        .scaleEffect(0.75)
                        .frame(width: 51, height: 31)
                        .accessibilityLabel("显示弹幕")
                        .accessibilityValue(playback.danmakuEnabled ? "开" : "关")
                    }
                    .frame(height: 48)

                    sliderRow(
                        title: "不透明度",
                        value: Binding(get: { playback.danmakuOpacity }, set: { playback.danmakuOpacity = $0 }),
                        range: 0.2...1.0
                    ) {
                        "\(Int((playback.danmakuOpacity * 100).rounded()))%"
                    }
                    sliderRow(
                        title: "滚动速度",
                        value: Binding(get: { playback.danmakuSpeed }, set: { playback.danmakuSpeed = $0 }),
                        range: 0.5...2.0
                    ) {
                        String(format: "%.1fx", playback.danmakuSpeed)
                    }
                    sliderRow(
                        title: "字号",
                        value: Binding(get: { playback.danmakuFontScale }, set: { playback.danmakuFontScale = $0 }),
                        range: 0.6...1.6
                    ) {
                        "\(Int((playback.danmakuFontScale * 100).rounded()))%"
                    }

                    TextField("屏蔽词，用逗号分隔", text: Binding(
                        get: { playback.danmakuBlockWords },
                        set: { playback.danmakuBlockWords = $0 }
                    ))
                    .font(.system(size: 15))
                    .foregroundStyle(Bili.ink(scheme))
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(Bili.canvasAlt(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func subpageHeader(_ title: String) -> some View {
        HStack(spacing: 8) {
            Button {
                page = nil
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Bili.ink(scheme))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Bili.ink(scheme))

            Spacer(minLength: 0)
        }
        .frame(height: 44)
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        text: () -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundStyle(Bili.ink(scheme))
                Spacer()
                Text(text())
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Bili.ink3(scheme))
            }
            Slider(value: value, in: range)
            .tint(Bili.pink)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Toast

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeIn(duration: 0.25)) { toast = nil }
        }
    }
}
