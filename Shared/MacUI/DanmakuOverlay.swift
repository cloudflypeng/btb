import AVFoundation
import CoreText
import QuartzCore
import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct DanmakuOverlay: View {
    let player: AVPlayer?
    let items: [DanmakuItem]
    let isEnabled: Bool
    let isPlaying: Bool
    var opacity: Double = 0.92
    var speed: Double = 1.0
    var fontScale: Double = 1.0

    var body: some View {
        if isEnabled, !items.isEmpty, let player {
            DanmakuLayerHost(
                player: player,
                items: items,
                isPlaying: isPlaying,
                opacity: opacity,
                speed: speed,
                fontScale: fontScale
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

#if os(iOS)
private struct DanmakuLayerHost: UIViewRepresentable {
    let player: AVPlayer
    let items: [DanmakuItem]
    let isPlaying: Bool
    let opacity: Double
    let speed: Double
    let fontScale: Double

    func makeUIView(context: Context) -> DanmakuDisplayView {
        let view = DanmakuDisplayView()
        view.apply(player: player, items: items, isPlaying: isPlaying, opacity: opacity, speed: speed, fontScale: fontScale)
        return view
    }

    func updateUIView(_ view: DanmakuDisplayView, context: Context) {
        view.apply(player: player, items: items, isPlaying: isPlaying, opacity: opacity, speed: speed, fontScale: fontScale)
    }

    static func dismantleUIView(_ view: DanmakuDisplayView, coordinator: ()) {
        view.stop()
    }
}

#elseif os(macOS)
private struct DanmakuLayerHost: NSViewRepresentable {
    let player: AVPlayer
    let items: [DanmakuItem]
    let isPlaying: Bool
    let opacity: Double
    let speed: Double
    let fontScale: Double

    func makeNSView(context: Context) -> DanmakuDisplayView {
        let view = DanmakuDisplayView()
        view.apply(player: player, items: items, isPlaying: isPlaying, opacity: opacity, speed: speed, fontScale: fontScale)
        return view
    }

    func updateNSView(_ view: DanmakuDisplayView, context: Context) {
        view.apply(player: player, items: items, isPlaying: isPlaying, opacity: opacity, speed: speed, fontScale: fontScale)
    }

    static func dismantleNSView(_ view: DanmakuDisplayView, coordinator: ()) {
        view.stop()
    }
}

#endif

