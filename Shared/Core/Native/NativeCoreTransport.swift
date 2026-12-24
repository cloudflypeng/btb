import Foundation
import os

/// The transport the app uses: the native Swift core first, the embedded Go
/// core for everything the native core does not cover yet.
///
/// The native core answers the read-only calls straight from the device, so
/// the app no longer pays for a JSON-RPC round trip through the embedded
/// framework. Requests that need the app signature, gRPC, a live socket or a
/// download stream fall through to the embedded core.
final class NativeCoreTransport: CoreTransport, @unchecked Sendable {
    private static let log = Logger(subsystem: "com.cloudflypeng.btb.mobile", category: "core")

    private let native: BiliNativeService?
    private let fallback: any CoreTransport

    init(fallback: any CoreTransport, native: BiliNativeService?) {
        self.fallback = fallback
        self.native = native
    }

    /// Builds the transport for the app's data directory.
    static func make(fallback: any CoreTransport, dataDirectory: URL) -> NativeCoreTransport {
        let store = BiliCredentialStore(dataDirectory: dataDirectory)
        let client = BiliClient(credentials: store, dataDirectory: dataDirectory)
        let service = BiliNativeService(client: client, credentials: store)
        return NativeCoreTransport(fallback: fallback, native: service)
    }

    func start() async throws {
        try await fallback.start()
        await native?.prepare()
    }

    func stop() async {
        await fallback.stop()
    }

    nonisolated func events() -> AsyncStream<CoreEvent> {
        fallback.events()
    }

    func call(_ method: String, params: [String: JSONValue]) async throws -> JSONValue {
        if let native, BiliNativeService.supports(method) {
            let started = Date()
            do {
                let value = try await native.run(method, params)
                Self.log.info("core call native=\(method, privacy: .public) ms=\(Int(Date().timeIntervalSince(started) * 1000))")
                return value
            } catch BiliNativeError.needsEmbeddedCore {
                // This call needs the embedded core: continue below.
                Self.log.info("core call fallback=\(method, privacy: .public)")
            }
        }
        return try await fallback.call(method, params: params)
    }

    /// A request that reaches the embedded core cannot be cancelled; the
    /// native one can.
    nonisolated var supportsCallCancellation: Bool { false }
}
