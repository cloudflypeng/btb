import Foundation

/// Stale-while-revalidate cache for the home feed (plan item A5).
/// The last recommend page is written to disk so the next cold start can render
/// immediately while the network refresh runs.
///
/// The cache carries the time it was written, so a cold start knows how old
/// the content is. Files written before the timestamp existed are read as
/// stale: they are still shown (better than an empty screen), but the app
/// knows it cannot trust them.
enum FeedCache {
    /// How long a cached feed is considered fresh.
    static let ttl: TimeInterval = 600

    private static let maxItems = 30

    private static var file: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("btb-home-feed.json")
    }

    /// One cached feed with the time it was written.
    struct Entry: Codable {
        var savedAt: Date
        var items: [VideoItem]
    }

    /// Whether the entry is older than the TTL (or has no timestamp at all).
    static func isStale(_ entry: Entry) -> Bool {
        Date().timeIntervalSince(entry.savedAt) > ttl
    }

    /// Reads the cached feed. The file is read off the main actor so a cold
    /// start does not block the first frame on disk I/O.
    static func load() async -> [VideoItem] {
        await readEntry()?.items ?? []
    }

    /// Reads the cached feed together with its timestamp.
    static func loadEntry() async -> Entry? {
        await readEntry()
    }

    static func save(_ items: [VideoItem]) {
        let slice = Array(items.prefix(maxItems))
        guard !slice.isEmpty else { return }
        let entry = Entry(savedAt: Date(), items: slice)
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(entry) else { return }
            try? data.write(to: file, options: .atomic)
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: file)
    }

    /// Reads the file. New files hold an `Entry`; files written by an older
    /// build hold a bare array and are read back as stale.
    private static func readEntry() async -> Entry? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        if let entry = try? JSONDecoder().decode(Entry.self, from: data) {
            return entry
        }
        guard let items = try? JSONDecoder().decode([VideoItem].self, from: data) else { return nil }
        guard !items.isEmpty else { return nil }
        return Entry(savedAt: .distantPast, items: items)
    }
}
