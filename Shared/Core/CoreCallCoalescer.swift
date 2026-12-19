import Foundation

/// Coalesces identical concurrent core calls.
///
/// The app asks bbcore the same thing from several places at once: the home
/// feed and the hot list both want a page of videos, the ranking tab and a
/// running search can ask for the same endpoint, and a tab switch can fire
/// the same request twice before the first one answered. Each of those would
/// otherwise become its own round trip to the Go service.
///
/// A call is identified by its method plus its params (encoded with sorted
/// keys so the key is stable). The first caller of a given key starts the
/// underlying request; every concurrent caller with the same key waits for
/// that one request instead of starting its own.
///
/// A request can also be **voided** (see `invalidate`). Voiding is what a
/// retry needs: the attempt that is still running must not deliver its late
/// result onto the new feed, and the retry must not pile a second identical
/// request on top of the running one.
actor CoreCallCoalescer {
    static let shared = CoreCallCoalescer()

    /// A request that is running right now, plus the number of callers
    /// waiting for it.
    private struct Pending {
        var task: Task<JSONValue, Error>
        var waiters: Int
        /// Whether the transport can cancel a call that already reached the
        /// Go service. When it cannot, the request keeps running and only its
        /// result is voided.
        var cancellable: Bool
    }

    private var inFlight: [String: Pending] = [:]
    /// Bumped every time a request is voided. A caller that comes back with
    /// an old generation knows its result is stale and drops it.
    private var generations: [String: UInt64] = [:]

    /// Runs `transport.call(method, params:)`, sharing the underlying request
    /// with every concurrent caller that asks for the same thing.
    func call(
        _ transport: CoreTransport,
        method: String,
        params: [String: JSONValue]
    ) async throws -> JSONValue {
        let key = Self.key(method: method, params: params)
        let generation = generations[key] ?? 0

        let pending: Pending
        if var existing = inFlight[key] {
            existing.waiters += 1
            inFlight[key] = existing
            pending = existing
        } else {
            let task = Task<JSONValue, Error>.detached(priority: .userInitiated) {
                try await transport.call(method, params: params)
            }
            pending = Pending(
                task: task,
                waiters: 1,
                cancellable: transport.supportsCallCancellation
            )
            inFlight[key] = pending
        }
        defer { release(key: key, task: pending.task) }

        let value = try await pending.task.value
        guard (generations[key] ?? 0) == generation else {
            // The request was voided while it was running: its result is
            // stale and must not reach the caller.
            throw CoreCallCoalescerError.invalidated
        }
        return value
    }

    /// Voids the request for one exact call: a running attempt is dropped
    /// (and cancelled when the transport can cancel), its late result is
    /// discarded, and the next caller starts a fresh attempt.
    func invalidate(method: String, params: [String: JSONValue]) {
        void(key: Self.key(method: method, params: params))
    }

    /// Voids every running request for a method.
    func invalidate(method: String) {
        let prefix = method + "|"
        for key in inFlight.keys where key.hasPrefix(prefix) {
            void(key: key)
        }
    }

    /// Drops a running request and marks its result as stale.
    private func void(key: String) {
        guard let pending = inFlight.removeValue(forKey: key) else { return }
        generations[key, default: 0] += 1
        // A transport that cannot cancel a call that already reached the Go
        // service keeps running; the generation bump is what makes sure its
        // result is thrown away instead of shown.
        if pending.cancellable {
            pending.task.cancel()
        }
    }

    /// One caller is done with the request.
    private func release(key: String, task: Task<JSONValue, Error>) {
        guard var pending = inFlight[key], pending.task == task else { return }
        pending.waiters -= 1
        if pending.waiters <= 0 {
            inFlight[key] = nil
        } else {
            inFlight[key] = pending
        }
    }

    /// A stable identity for a request: the method plus the params, with the
    /// param keys sorted so the same request always hashes to the same key.
    static func key(method: String, params: [String: JSONValue]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let parts = params.keys.sorted().compactMap { name -> String? in
            guard let value = params[name],
                  let data = try? encoder.encode(value) else { return nil }
            return "\(name)=\(String(decoding: data, as: UTF8.self))"
        }
        return method + "|" + parts.joined(separator: "&")
    }
}

/// A request that was voided while it was running.
enum CoreCallCoalescerError: Error {
    case invalidated
}

extension CoreTransport {
    /// The core call every request path should use: identical concurrent
    /// requests share one round trip to bbcore.
    func coalescedCall(_ method: String, params: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await CoreCallCoalescer.shared.call(self, method: method, params: params)
    }

    /// Voids the running request for this exact call, so a retry starts from
    /// scratch instead of joining the attempt that is already on its way.
    func invalidateCoalescedCall(_ method: String, params: [String: JSONValue] = [:]) async {
        await CoreCallCoalescer.shared.invalidate(method: method, params: params)
    }

    /// Voids every running request for a method, so a new load of that kind
    /// starts from scratch instead of joining the attempt already on its way.
    func invalidateCoalescedCalls(method: String) async {
        await CoreCallCoalescer.shared.invalidate(method: method)
    }
}

extension CoreTransport {
    /// Whether the transport can cancel a call that is already running.
    /// Transports that cannot (the embedded one hands the call to the Go
    /// service, which has no cancel) only ever have their result voided.
    var supportsCallCancellation: Bool { false }
}
