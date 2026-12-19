import AVKit
import SwiftUI

/// The Apple-style control layer for the player.
///
/// 版面与尺寸的唯一出处是 `design-player-controls-apple.md`（批 B / 批 C 共用）：
/// 顶栏左「返回」、右「投屏（系统 `AVRoutePickerView`）」、右「更多」（字幕与弹幕设置
/// 都在这个系统菜单里）；底行是播放键、倍速、清晰度、全屏；**中央没有 88 圆键**，
/// 只在暂停时显示 72 白色三角。
///
/// 手势行为冻结在 `PlayerGestureOverlay` 里，本文件只负责控件的视觉与命中区。
struct PlayerNativeControls: View {
    let playback: MobilePlaybackController
    var isFullscreen: Bool
    /// 画面最亮处的亮度（0…1）：决定渐变兜底用 35% 还是 15% 黑。
    var pictureBrightness: Double = 0
    /// The frame's shape: a portrait video sits inside the 16:9 canvas with
    /// black bars, and the controls line up with the picture, not the canvas.
    var pictureAspect: CGFloat = 16.0 / 9.0
    var onDismiss: () -> Void
    var onToggleFullscreen: () -> Void
    /// 「播放设置 · 分享」弹层（信息区操作栏的「分享」也调起它）。
    var onOpenShareSheet: () -> Void
    /// 自家 DLNA 投屏（系统 AirPlay 之外的路径）。
    var onCast: (() -> Void)?
    var onToggleFill: (() -> Void)?

    @State private var isDragging = false
    @State private var rateToast: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Palette（深色毛玻璃 + 白图标）

    private var iconColor: Color { .white }
    private var secondaryTextColor: Color { .white.opacity(0.78) }
    private var trackColor: Color { .white.opacity(0.3) }
    /// 已播部分也是白色（规格 §2：未播白 30%，已播白）。
    private var playedColor: Color { .white }
    /// 渐变兜底：画面偏亮时白图标看不清，顶部 / 底部各叠一层黑（设计规格）。
    ///
    /// 强度随画面最亮处自适应：>0.6 用 35% 黑，否则 15% 黑——
    /// 这样最暗的部分不会被压死。
    private var scrimStrength: Double { pictureBrightness > 0.6 ? 0.35 : 0.15 }
    private var scrimColor: Color { .black.opacity(scrimStrength) }

    // MARK: - Time

    private var elapsedSeconds: Double {
        playback.isScrubbing ? playback.scrubTime : playback.currentTime
    }

    /// 进度条两侧的时间：`meta` 12/16 等宽数字，格式 `01:23` / `04:55`。
    private var elapsedText: String { MobileFormat.clock(elapsedSeconds) }
    private var durationText: String { MobileFormat.clock(playback.duration) }

    private var fraction: Double {
        guard playback.duration > 0 else { return 0 }
        return min(max(elapsedSeconds / playback.duration, 0), 1)
    }

    private var rateLabel: String {
        Self.rateText(playback.playbackRate)
    }

    private var rates: [Double] { [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0] }

    private var hasSubtitles: Bool { !playback.subtitles.isEmpty }
    private var subtitlesOn: Bool { playback.selectedSubtitle != nil }

    /// 清晰度入口的文字：`1080P`（规格 §2：清晰度显示「1080P」）。
    private var qualityLabel: String {
        if let label = playback.localQualityLabel { return label }
        if let selected = playback.selectedQuality { return Self.qualityText(selected) }
        if let first = playback.qualities.first { return Self.qualityText(first) }
        return "自动"
    }

    private static func qualityText(_ quality: PlaybackQuality) -> String {
        if let height = quality.height, height > 0 { return "\(height)P" }
        let base = quality.label ?? "自动"
        return base.components(separatedBy: " · ").first ?? base
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geo in
            ZStack {
                scrims

                // 深色毛玻璃：控制层跑在深色外观下，白图标与文字始终压得住
                // （浅色画面上原来的浅色材质会变成一块白板）。
                Rectangle()
                    .fill(.regularMaterial)
                    .allowsHitTesting(false)

                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    pauseTriangle
                    Spacer(minLength: 0)
                    bottomArea
                }
                .padding(.horizontal, sideInset(in: geo.size))
                .padding(.top, isFullscreen ? 6 : 2)
                .padding(.bottom, isFullscreen ? 10 : 6)

                if let rateToast {
                    Text(rateToast)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Color.black.opacity(0.75), in: Capsule())
                        // Sits 24pt above the centre so it never covers the pause triangle.
                        .offset(y: -86)
                        .transition(.opacity)
                }
            }
        }
        // 控制层跑在深色外观下：材质是深色的，菜单也是深色的。
        .environment(\.colorScheme, .dark)
    }

    /// The controls sit on the picture: a portrait video leaves black bars at
    /// the sides of the canvas, and the layer lines up with the picture so no
    /// icon ends up on a bar it cannot be read against.
    private func sideInset(in size: CGSize) -> CGFloat {
        isFullscreen ? 20.0 : 12.0
    }

    /// 顶部 64（盖住顶栏）+ 底部 120（盖住进度条与底行），透明 → 黑。
    /// 强度随画面最亮处自适应（35% / 15%）。
    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [scrimColor, scrimColor.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 64)

            Spacer(minLength: 0)

            LinearGradient(
                colors: [scrimColor.opacity(0), scrimColor],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 120)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Top bar（返回在左；投屏与更多在右）

    private var topBar: some View {
        HStack(spacing: 0) {
            Button(action: onDismiss) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(iconColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")
            .accessibilityHint("下拉关闭视频")

            Spacer(minLength: 0)

            // 投屏：系统原生 `AVRoutePickerView`（规格 §2 / §9）。
            AirPlayRoutePicker()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("投屏")
                .accessibilityHint("投屏到电视")

            moreMenu
        }
    }

    /// 「更多」(⋯)：系统菜单样式（`UIMenu`），字幕开关与弹幕设置都搬进这里（规格 §2.1）。
    private var moreMenu: some View {
        Menu {
            // 字幕（带开关状态）。
            Button {
                toggleSubtitles()
            } label: {
                if subtitlesOn {
                    Label("字幕", systemImage: "checkmark")
                } else {
                    Text("字幕")
                }
            }
            .disabled(!hasSubtitles)

            if hasSubtitles, playback.subtitles.count > 1 {
                Menu("字幕轨道") {
                    ForEach(playback.subtitles) { subtitle in
                        Button {
                            Task { await playback.loadSubtitle(subtitle) }
                        } label: {
                            if playback.selectedSubtitle?.id == subtitle.id {
                                Label(subtitle.displayLabel, systemImage: "checkmark")
                            } else {
                                Text(subtitle.displayLabel)
                            }
                        }
                    }
                    Button("关闭字幕") {
                        Task { await playback.loadSubtitle(nil) }
                    }
                }
            }

            // 弹幕设置（子菜单）。
            Menu("弹幕设置") {
                Button {
                    playback.danmakuEnabled.toggle()
                } label: {
                    if playback.danmakuEnabled {
                        Label("显示弹幕", systemImage: "checkmark")
                    } else {
                        Text("显示弹幕")
                    }
                }

                Menu("透明度") {
                    ForEach(Self.danmakuOpacities, id: \.self) { value in
                        Button {
                            playback.danmakuOpacity = value
                        } label: {
                            if abs(playback.danmakuOpacity - value) < 0.01 {
                                Label("\(Int(value * 100))%", systemImage: "checkmark")
                            } else {
                                Text("\(Int(value * 100))%")
                            }
                        }
                    }
                }

                Menu("字号") {
                    ForEach(Self.danmakuFontScales, id: \.self) { value in
                        Button {
                            playback.danmakuFontScale = value
                        } label: {
                            if abs(playback.danmakuFontScale - value) < 0.01 {
                                Label(Self.fontScaleText(value), systemImage: "checkmark")
                            } else {
                                Text(Self.fontScaleText(value))
                            }
                        }
                    }
                }

                Menu("速度") {
                    ForEach(Self.danmakuSpeeds, id: \.self) { value in
                        Button {
                            playback.danmakuSpeed = value
                        } label: {
                            if abs(playback.danmakuSpeed - value) < 0.01 {
                                Label(Self.speedText(value), systemImage: "checkmark")
                            } else {
                                Text(Self.speedText(value))
                            }
                        }
                    }
                }
            }

            // 播放设置（倍速 / 自动连播 / 清晰度 / 分享）并入本菜单（规格 §2.1）。
            Button {
                onOpenShareSheet()
            } label: {
                Label("播放设置与分享", systemImage: "gearshape")
            }

            if let onCast {
                Button {
                    onCast()
                } label: {
                    Label("投屏", systemImage: "airplayvideo")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("更多")
        .accessibilityHint("字幕与弹幕设置")
    }

    private static let danmakuOpacities: [Double] = [0.25, 0.5, 0.75, 1.0]
    private static let danmakuFontScales: [Double] = [0.6, 0.8, 1.0, 1.2, 1.4, 1.6]
    private static let danmakuSpeeds: [Double] = [0.5, 1.0, 1.5, 2.0]

    private static func fontScaleText(_ value: Double) -> String {
        switch value {
        case ..<0.7: return "小"
        case ..<0.9: return "较小"
        case ..<1.1: return "标准"
        case ..<1.3: return "较大"
        default: return "大"
        }
    }

    private static func speedText(_ value: Double) -> String {
        String(format: "%.1fx", value)
    }

    // MARK: - Centre（没有 88 圆键；只在暂停时显示 72 白色三角）

    private var pauseTriangle: some View {
        Group {
            if !playback.isPlaying {
                Image(systemName: "play.fill")
                    .font(.system(size: 72, weight: .regular))
                    .foregroundStyle(.white.opacity(0.9))
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        // 150ms scale 0.9→1 + 淡入（减弱动态效果时直接出现）。
        .animation(reduceMotion ? nil : MobileMotion.pauseTriangleIn, value: playback.isPlaying)
    }

    // MARK: - Bottom

    private var bottomArea: some View {
        VStack(spacing: 8) {
            scrubber

            HStack(spacing: 0) {
                playButton

                Spacer(minLength: 0)

                rateMenu
                qualityMenu
                fullscreenButton
            }
        }
    }

    /// 播放 / 暂停：底部左，`play.fill` / `pause.fill` 24 白，命中区 44×44。
    private var playButton: some View {
        Button {
            playback.togglePlayback()
            // 播放 / 暂停：选择类触感（规格 §5）。
            MobileHaptics.selection()
        } label: {
            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(iconColor)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playback.isPlaying ? "暂停" : "播放")
    }

    /// 倍速入口：文字「1.0x」，`body` 15/20 Medium 白。
    private var rateMenu: some View {
        Menu {
            ForEach(rates, id: \.self) { rate in
                Button {
                    playback.setRate(rate)
                    showRateToast()
                    MobileHaptics.selection()
                } label: {
                    if abs(playback.playbackRate - rate) < 0.001 {
                        Label(Self.rateText(rate), systemImage: "checkmark")
                    } else {
                        Text(Self.rateText(rate))
                    }
                }
            }
        } label: {
            Text(rateLabel)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("倍速")
        .accessibilityValue(rateLabel)
        .accessibilityHint("调整播放速度")
    }

    /// 清晰度入口：文字「1080P」，`body` 15/20 Medium 白。
    private var qualityMenu: some View {
        Menu {
            if playback.qualities.isEmpty {
                Text("暂无可用清晰度")
            } else {
                ForEach(playback.qualities) { quality in
                    Button {
                        Task { await playback.switchQuality(quality) }
                        MobileHaptics.selection()
                    } label: {
                        if playback.selectedQuality?.id == quality.id {
                            Label(Self.qualityText(quality), systemImage: "checkmark")
                        } else {
                            Text(Self.qualityText(quality))
                        }
                    }
                }
            }
        } label: {
            Text(qualityLabel)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("清晰度")
        .accessibilityValue(qualityLabel)
        .accessibilityHint("切换清晰度")
    }

    private var fullscreenButton: some View {
        Button(action: onToggleFullscreen) {
            Image(systemName: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("全屏")
        .accessibilityHint("进入全屏")
    }

    private static func rateText(_ rate: Double) -> String {
        rate == rate.rounded() ? String(format: "%.0fx", rate) : String(format: "%gx", rate)
    }

    private func showRateToast() {
        withAnimation(reduceMotion ? nil : MobileMotion.hudFade) {
            rateToast = "\(Self.rateText(playback.playbackRate)) 倍速中"
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            withAnimation(reduceMotion ? nil : MobileMotion.fadeOut) {
                rateToast = nil
            }
        }
    }

    /// The scrubber: a four-point track with a round knob that only shows
    /// while the finger is down. 轨道 4 高（拖动时 6），滑块 14 白。
    private var scrubber: some View {
        HStack(spacing: 8) {
            Text(elapsedText)
                .font(.system(size: 12, weight: .regular).monospacedDigit())
                .foregroundStyle(secondaryTextColor)
                .fixedSize()
                .accessibilityHidden(true)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    // 时间气泡：进度条上方 8，高 24，圆角 6，黑 80%（规格 §2 表）。
                    if playback.isScrubbing {
                        Text(elapsedText)
                            .font(.system(size: 12, weight: .regular).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .frame(height: 24)
                            .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .fixedSize()
                            .position(x: knobCentre(in: geo.size.width), y: -20)
                            .transition(.opacity)
                    }

                    Capsule()
                        .fill(trackColor)
                        .frame(height: isDragging ? 6 : 4)

                    Capsule()
                        .fill(playedColor)
                        .frame(width: max(geo.size.width * fraction, 0), height: isDragging ? 6 : 4)

                    Circle()
                        .fill(.white)
                        .frame(width: 14, height: 14)
                        .shadow(color: .white.opacity(0.3), radius: 2)
                        .scaleEffect(isDragging ? 1 : 0)
                        .offset(x: min(max(geo.size.width * fraction - 7, 0), geo.size.width - 14))
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard playback.duration > 0 else { return }
                            if !playback.isScrubbing {
                                playback.isScrubbing = true
                            }
                            isDragging = true
                            let x = min(max(value.location.x, 0), geo.size.width)
                            playback.scrubTime = Double(x / max(geo.size.width, 1)) * playback.duration
                        }
                        .onEnded { _ in
                            isDragging = false
                            playback.finishScrub()
                        }
                )
                // 滑块出现 120ms 缩放 0→1，轨道同时加粗到 6。
                .animation(reduceMotion ? nil : MobileMotion.knobIn, value: isDragging)
            }
            .frame(height: 24)

            Text(durationText)
                .font(.system(size: 12, weight: .regular).monospacedDigit())
                .foregroundStyle(secondaryTextColor)
                .fixedSize()
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("播放进度")
        .accessibilityValue("\(elapsedText) / \(durationText)")
        .accessibilityAdjustableAction { direction in
            guard playback.duration > 0 else { return }
            let step = 5.0
            switch direction {
            case .increment: playback.seekBy(step)
            case .decrement: playback.seekBy(-step)
            default: break
            }
        }
    }

    /// 滑块中心的 x（时间气泡跟着它走）。
    private func knobCentre(in width: CGFloat) -> CGFloat {
        min(max(width * fraction - 7, 0), max(width - 14, 0)) + 7
    }

    private func toggleSubtitles() {
        Task {
            if subtitlesOn {
                await playback.loadSubtitle(nil)
            } else if let first = playback.subtitles.first {
                await playback.loadSubtitle(first)
            }
        }
    }
}

/// 系统原生投屏按钮（`AVRoutePickerView`）：图标 22 白，命中区 44×44。
struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.prioritizesVideoDevices = true
        picker.tintColor = .white
        picker.activeTintColor = .white
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

/// A button that shrinks a little while it is held.
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    var duration: Double = 0.12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: duration), value: configuration.isPressed)
    }
}
