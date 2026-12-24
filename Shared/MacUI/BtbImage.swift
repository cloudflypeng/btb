import SwiftUI

extension Image {
    init(btbImage: BtbPlatformImage) {
        #if os(macOS)
        self.init(nsImage: btbImage)
        #else
        self.init(uiImage: btbImage)
        #endif
    }
}

// MARK: - Views

struct BtbRemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill
    var placeholderIcon: String? = nil
    var showsLoadingIndicator: Bool = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @State private var image: BtbPlatformImage?
    @State private var failed = false
    @State private var pixels = 0

    var body: some View {
        ZStack {
            Rectangle()
                .fill(AppTheme.chip(scheme))
                .overlay { if image == nil { placeholder } }
            if let image {
                Image(btbImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            }
        }
        .clipped()
        .animation(BtbMotion.snappy, value: image != nil)
        .onGeometryChange(for: Int.self) { proxy in
            Int((max(proxy.size.width, proxy.size.height) * displayScale).rounded(.up))
        } action: { value in
            let bucket = BtbImageCache.bucket(value)
            if bucket != pixels { pixels = bucket }
        }
        .task(id: LoadKey(url: url, pixels: pixels)) { await load() }
        .accessibilityHidden(true)
    }

    private struct LoadKey: Equatable {
        let url: URL?
        let pixels: Int
    }

    @ViewBuilder
    private var placeholder: some View {
        if let placeholderIcon {
            if showsLoadingIndicator && !failed {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: placeholderIcon)
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(AppTheme.tertiary(scheme))
            }
        } else if showsLoadingIndicator && !failed {
            ProgressView()
                .controlSize(.small)
        }
    }

    private func load() async {
        // Wait for the first layout pass so we request the right size.
        guard pixels > 0 else { return }
        failed = false
        guard let url else {
            image = nil
            failed = true
            return
        }
        if let cached = BtbImageCache.shared.image(for: url, pixels: pixels) {
            image = cached
            return
        }
        // Keep a lower-res copy on screen while the right size loads (no flash).
        if image == nil, let any = BtbImageCache.shared.image(for: url) {
            image = any
        }
        let loaded = await BtbImageCache.shared.load(url, pixels: pixels)
        guard !Task.isCancelled else { return }
        if let loaded { image = loaded }
        failed = loaded == nil && image == nil
    }
}

struct BtbAvatar: View {
    let url: URL?
    var size: CGFloat = 32

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        BtbRemoteImage(
            url: url,
            placeholderIcon: "person.crop.circle.fill"
        )
        .frame(width: size, height: size)
        .background(AppTheme.chip(scheme))
        .clipShape(Circle())
        .overlay {
            Circle().strokeBorder(AppTheme.divider(scheme), lineWidth: 0.5)
        }
    }
}

// MARK: - Prefetch (A3)

extension View {
    /// When this card appears, warm the cover cache for the next `lookahead` items
    /// at this card's rendered width. Uniform feeds only need it on the card view.
    func prefetchCovers(
        _ items: [VideoItem],
        after current: VideoItem,
        lookahead: Int = 8
    ) -> some View {
        modifier(CoverPrefetchModifier(items: items, current: current, lookahead: lookahead))
    }
}

private struct CoverPrefetchModifier: ViewModifier {
    let items: [VideoItem]
    let current: VideoItem
    let lookahead: Int

    @Environment(\.displayScale) private var displayScale
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onAppear {
                guard width > 0,
                      let index = items.firstIndex(where: { $0.bvid == current.bvid }) else { return }
                let upcoming = items.dropFirst(index + 1).prefix(lookahead).compactMap(\.coverURL)
                guard !upcoming.isEmpty else { return }
                BtbImageCache.shared.prefetch(Array(upcoming), pixels: Int(width * displayScale))
            }
    }
}
