import Foundation

enum MobileCoreTransportFactory {
    static func make() -> any CoreTransport {
#if DEBUG
        let debugEndpoint = ProcessInfo.processInfo.environment["BBCORE_HTTP_URL"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let debugEndpoint, !debugEndpoint.isEmpty {
            return HTTPCoreClient()
        }
#endif
#if canImport(BTBCore)
        // The native Swift core answers the read-only calls straight from the
        // device; the embedded Go core keeps the calls that need the app
        // signature, gRPC, live sockets and downloads.
        if let directory = try? BiliDataDirectory.prepared() {
            return NativeCoreTransport.make(fallback: EmbeddedTransport(), dataDirectory: directory)
        }
        return EmbeddedTransport()
#else
        // The iOS app runs bbcore inside its own process through the BTBCore
        // framework. Without that framework there is no core to talk to, and
        // the HTTP fallback would point at 127.0.0.1:8787 where nothing
        // listens on a device: the app would look alive and never load a
        // single item. Fail loudly instead.
        return UnavailableCoreTransport()
#endif
    }
}

/// Stands in when the iOS build has no BBcore framework. Every call fails
/// with an explicit reason, so the app shows the error instead of pretending
/// to work.
final class UnavailableCoreTransport: CoreTransport, @unchecked Sendable {
    private let message = "缺少 BTBCore 框架，bbcore 无法在 iOS 上运行"

    func start() async throws {
        throw BBCoreError.launchFailed(message)
    }

    func stop() async {}

    func call(_ method: String, params: [String: JSONValue]) async throws -> JSONValue {
        throw BBCoreError.launchFailed(message)
    }

    func events() -> AsyncStream<CoreEvent> {
        AsyncStream { continuation in
            continuation.finish()
        }
    }
}
