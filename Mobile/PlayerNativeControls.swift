import SwiftUI

/// The Apple-style control layer for the player.
///
/// Layout (design spec `design-player-controls-apple.md`):
/// a top bar (back / subtitles / AirPlay / more), one big play-pause button in
/// the middle, and a bottom line with the time, the speed, the settings and
/// the full-screen button, with the scrubber under it.
///
/// The layer floats over the picture and never takes layout height.
struct PlayerNativeControls: View {
    let playback: MobilePlaybackController
    var isFullscreen: Bool
    /// The frame's shape: a portrait video sits inside the 16:9 canvas with
    /// black bars, and the controls line up with the picture, not the canvas.
    var pictureAspect: CGFloat = 16.0 / 9.0
    var onDismiss: () -> Void
    var onToggleFullscreen: () -> Void
    var onOpenSettings: () -> Void
    var onCast: (() -> Void)?
    var onToggleFill: (() -> Void)?

    @State private var isDragging = false
    @State private var rateToast: String?

    // MARK: - Palette

    // One appearance for every picture: white glyphs, a strong scrim under
    // them, so they read on a bright frame and on the canvas' black bars.
    private var iconColor: Color { .white }
    private var secondaryTextColor: Color { .white.opacity(0.78) }
    private var trackColor: Color { .white.opacity(0.3) }
    private var playedColor: Color { Bili.pink }
    private var buttonFill: Color { .white.opacity(0.18) }
    private var buttonStroke: Color { .white.opacity(0.25) }
    private var buttonShadow: Color { .black.opacity(0.35) }
    private var scrimColor: Color { .black.opacity(0.62) }

    /// A soft black edge keeps the white glyphs readable on a bright frame.
    private var glyphShadow: Color { .black.opacity(0.85) }
    private var glyphShadowRadius: CGFloat { 4 }

    // MARK: - Time

    private var elapsedSeconds: Double {
        playback.isScrubbing ? playback.scrubTime : playback.currentTime
    }

    private var elapsedText: String { Self.clock(elapsedSeconds) }
    private var durationText: String { Self.clock(playback.duration) }

    private static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    private var fraction: Double {
        guard playback.duration > 0 else { return 0 }
        return min(max(elapsedSeconds / playback.duration, 0), 1)
    }

    private var rateLabel: String {
        String(format: "%.2g 倍速", playback.playbackRate)
    }

    private var rates: [Double] { [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0] }

    private var hasSubtitles: Bool { !playback.subtitles.isEmpty }
    private var subtitlesOn: Bool { playback.selectedSubtitle != nil }

    // MARK: - Body

    var body: some View {
        GeometryReader { geo in
            ZStack {
                scrims

                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    centerButton
                    Spacer(minLength: 0)
                    bottomArea
                }
                .padding(.horizontal, sideInset(in: geo.size))
                .padding(.top, isFullscreen ? 6 : 2)
                .padding(.bottom, isFullscreen ? 10 : 6)

            // The scrub HUD sits above the picture, not over the controls.
            if playback.isScrubbing {
                scrubHUD
                    .transition(.opacity)
            }

                if let rateToast {
                    Text(rateToast)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Color.black.opacity(0.75), in: Capsule())
                        // Sits 24pt above the centre button so it never covers it:
                        // half the button (44) + 24 + half the toast (18).
                        .offset(y: -86)
                        .transition(.opacity)
                }
            }
        }
    }

    /// The controls sit on the picture: a portrait video leaves black bars at
    /// the sides of the canvas, and the layer lines up with the picture so no
    /// icon ends up on a bar it cannot be read against.
    private func sideInset(in size: CGSize) -> CGFloat {
        isFullscreen ? 20.0 : 12.0
    }

    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [scrimColor, scrimColor.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: isFullscreen ? 120 : 96)

            Spacer(minLength: 0)

            LinearGradient(
                colors: [scrimColor.opacity(0), scrimColor],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: isFullscreen ? 130 : 108)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 0) {
            Button(action: onDismiss) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(iconColor)
                    .shadow(color: glyphShadow, radius: glyphShadowRadius)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")
            .accessibilityHint("下拉关闭视频")

            Spacer(minLength: 0)

            // The button keeps its place whether or not this video has a
            // subtitle track; without one it is drawn as unavailable.
            Button {
                toggleSubtitles()
            } label: {
                Image(systemName: subtitlesOn ? "captions.bubble.fill" : "captions.bubble")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(hasSubtitles ? iconColor : iconColor.opacity(0.3))
                    .shadow(color: glyphShadow, radius: glyphShadowRadius)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasSubtitles)
            .accessibilityLabel("字幕")
            .accessibilityValue(hasSubtitles ? (subtitlesOn ? "开" : "关") : "不可用")
            .accessibilityHint("开启或关闭字幕")

            if let onCast {
                Button(action: onCast) {
                    Image(systemName: "airplayvideo")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(iconColor)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("投屏")
                .accessibilityHint("投屏到电视")
            }

            moreMenu
        }
    }

    private var moreMenu: some View {
        Menu {
            Button {
                onOpenSettings()
            } label: {
                Label("播放设置", systemImage: "gearshape")
            }
            if hasSubtitles {
                Button {
                    toggleSubtitles()
                } label: {
                    Label(subtitlesOn ? "关闭字幕" : "开启字幕", systemImage: "captions.bubble")
                }
            }
            if let onToggleFill {
                Button {
                    onToggleFill()
                } label: {
                    Label("切换画面填充", systemImage: "arrow.up.left.and.arrow.down.right")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(iconColor)
                .shadow(color: glyphShadow, radius: glyphShadowRadius)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("更多")
    }

    // MARK: - Centre

    private var centerButton: some View {
        Button {
            playback.togglePlayback()
        } label: {
            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(iconColor)
                .frame(width: 88, height: 88)
                .background(buttonFill, in: Circle())
                .overlay {
                    Circle().strokeBorder(buttonStroke, lineWidth: 1)
                }
                .shadow(color: buttonShadow, radius: 18, y: 0)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.94, duration: 0.12))
        .accessibilityLabel(playback.isPlaying ? "暂停" : "播放")
    }

    // MARK: - Bottom

    private var bottomArea: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text("\(elapsedText) / \(durationText)")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(secondaryTextColor)
                    .shadow(color: glyphShadow, radius: glyphShadowRadius)
                    .accessibilityLabel("当前时间 \(elapsedText)，总时长 \(durationText)")

                Spacer(minLength: 0)

                rateMenu

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(iconColor)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("播放设置")

                Button(action: onToggleFullscreen) {
                    Image(systemName: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(iconColor)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全屏")
                .accessibilityHint("进入全屏")
            }

            scrubber
        }
    }

    private var rateMenu: some View {
        Menu {
            ForEach(rates, id: \.self) { rate in
                Button {
                    playback.setRate(rate)
                    showRateToast()
                } label: {
                    if abs(playback.playbackRate - rate) < 0.001 {
                        Label(Self.rateText(rate), systemImage: "checkmark")
                    } else {
                        Text(Self.rateText(rate))
                    }
                }
            }
        } label: {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(iconColor)
                .shadow(color: glyphShadow, radius: glyphShadowRadius)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("倍速")
        .accessibilityValue(rateLabel)
        .accessibilityHint("调整播放速度")
    }

    private static func rateText(_ rate: Double) -> String {
        rate == rate.rounded() ? String(format: "%.0fx", rate) : String(format: "%gx", rate)
    }

    private func showRateToast() {
        withAnimation(.easeOut(duration: 0.2)) {
            rateToast = "\(Self.rateText(playback.playbackRate)) 倍速中"
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            withAnimation(.easeIn(duration: 0.25)) {
                rateToast = nil
            }
        }
    }

    /// The scrubber: a four-point track with a round knob that only shows
    /// while the finger is down.
    private var scrubber: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)
                    .frame(height: 4)

                Capsule()
                    .fill(playedColor)
                    .frame(width: max(geo.size.width * fraction, 0), height: 4)

                Circle()
                    .fill(.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: .white.opacity(0.3), radius: 2)
                    .scaleEffect(isDragging ? 1 : 0)
                    .offset(x: min(max(geo.size.width * fraction - 7, 0), geo.size.width - 14))
            }
            .frame(height: 14)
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
        }
        .frame(height: 14)
        .accessibilityLabel("播放进度")
        .accessibilityValue("\(elapsedText)，共 \(durationText)")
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

    /// The time that follows the finger, above the picture's top edge.
    private var scrubHUD: some View {
        VStack {
            Text(elapsedText)
                .font(.system(size: 22, weight: .medium).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Spacer(minLength: 0)
        }
        .padding(.top, 40)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
