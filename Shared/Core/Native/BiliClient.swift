import Foundation

/// The errors the native core raises.
enum BiliNativeError: LocalizedError {
    /// The request needs the app key, which only the Go core has: the caller
    /// falls back to the embedded core for it.
    case needsEmbeddedCore(String)
    /// The upstream answered with a transport failure.
    case transport(String)
    /// The upstream answered with a status the app cannot use.
    case http(Int)
    /// The response body was not JSON.
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .needsEmbeddedCore(let message):
            return message
        case .transport(let message):
            return message
        case .http(let status):
            return "接口返回 \(status)"
        case .invalidResponse:
            return "接口返回了无法识别的内容"
        }
    }
}

/// One outgoing request.
struct BiliRequestSpec {
    var base: String = "api"
    var path: String
    var method: String = "GET"
    var query: [String: [String]] = [:]
    var form: [String: [String]]?
    var json: JSONValue?
    var headers: [String: String] = [:]
    var sign: String = "none"
}

/// The native Bilibili HTTP client.
///
/// It replaces the Go core for the request path: one `URLSession` call per
/// request, signed and with the right headers, instead of a JSON-RPC round
/// trip through the embedded framework.
actor BiliClient {
    private let credentials: BiliCredentialStore
    private let dataDirectory: URL
    private let session: URLSession

    private var mixinKey: String = ""
    private var mixinDay: String = ""
    private var mixinFetch: Task<String, Error>?

    init(credentials: BiliCredentialStore, dataDirectory: URL) {
        self.credentials = credentials
        self.dataDirectory = dataDirectory

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 20
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 8
        session = URLSession(configuration: configuration)
    }

    /// Prepares the client: it fetches the WBI signing key once so the first
    /// request is signed.
    func prepare() async {
        _ = try? await signingKey()
    }

    /// Calls one endpoint from the registry and returns the decoded body.
    func call(
        endpoint name: String,
        method: String = "GET",
        query: [String: [String]] = [:],
        form: [String: [String]]? = nil,
        json: JSONValue? = nil,
        headers: [String: String] = [:],
        sign overrideSign: String? = nil
    ) async throws -> JSONValue {
        guard let endpoint = BiliEndpointRegistry.all[name] else {
            throw BiliNativeError.transport("未知接口 \(name)")
        }
        var spec = BiliRequestSpec(path: "")
        spec.base = endpoint.base
        spec.path = endpoint.path
        spec.method = method
        spec.query = query
        spec.form = form
        spec.json = json
        spec.headers = headers
        spec.sign = overrideSign ?? endpoint.sign
        return try await perform(spec)
    }

    /// Calls a path that is not in the registry.
    func callRaw(
        base: String = "api",
        path: String,
        method: String = "GET",
        query: [String: [String]] = [:],
        headers: [String: String] = [:],
        sign: String = "none"
    ) async throws -> JSONValue {
        var spec = BiliRequestSpec(path: "")
        spec.base = base
        spec.path = path
        spec.method = method
        spec.query = query
        spec.headers = headers
        spec.sign = sign
        return try await perform(spec)
    }

    private func perform(_ spec: BiliRequestSpec) async throws -> JSONValue {
        let credential = await credentials.active()
        var queryValues = spec.query
        var formValues = spec.form

        switch spec.sign {
        case "wbi":
            let mixin = try await signingKey()
            BiliSigner.wbiSign(&queryValues, mixin: mixin)
        case "app":
            // The app endpoints sign the form when there is one, the query
            // otherwise; the access key rides along for a signed-in account.
            var carrier = formValues ?? queryValues
            if credential.loggedIn, !credential.accessKey.isEmpty {
                carrier["access_key"] = [credential.accessKey]
            }
            BiliSigner.appSign(&carrier)
            if formValues != nil {
                formValues = carrier
            } else {
                queryValues = carrier
            }
        default:
            break
        }

        if let form = formValues,
           spec.method.uppercased() == "POST",
           credential.loggedIn,
           spec.base != "app",
           spec.base != "passport",
           form["csrf"] == nil,
           !credential.csrf.isEmpty {
            formValues = form
            formValues?["csrf"] = [credential.csrf]
        }
        var formValues = spec.form
        if let form = formValues,
           spec.method.uppercased() == "POST",
           credential.loggedIn,
           spec.base != "app",
           spec.base != "passport",
           form["csrf"] == nil,
           !credential.csrf.isEmpty {
            formValues = form
            formValues?["csrf"] = [credential.csrf]
        }

        var request = URLRequest(url: try Self.buildURL(spec: spec, query: queryValues))
        request.httpMethod = spec.method.uppercased()

        if let form = formValues {
            request.httpBody = Data(BiliSigner.queryString(form).utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        } else if let json = spec.json {
            request.httpBody = try JSONEncoder().encode(json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        applyHeaders(to: &request, base: spec.base, credential: credential, headers: spec.headers)

        var attempt = 0
        let maxAttempts = request.httpMethod == "GET" ? 3 : 1
        while true {
            attempt += 1
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw BiliNativeError.invalidResponse
                }
                let value = Self.decode(data)
                if attempt < maxAttempts, Self.isRetryable(status: http.statusCode, body: value) {
                    try await Self.backoff(attempt: attempt)
                    continue
                }
                if http.statusCode >= 400 {
                    throw BiliNativeError.http(http.statusCode)
                }
                if let value {
                    return value
                }
                return .object([
                    "status": .integer(Int64(http.statusCode)),
                    "content_type": .string(http.value(forHTTPHeaderField: "Content-Type") ?? ""),
                    "body_base64": .string(data.base64EncodedString()),
                ])
            } catch let error as BiliNativeError {
                throw error
            } catch {
                if attempt < maxAttempts {
                    try await Self.backoff(attempt: attempt)
                    continue
                }
                throw BiliNativeError.transport(error.localizedDescription)
            }
        }
    }

    // MARK: - Headers

    private func applyHeaders(
        to request: inout URLRequest,
        base: String,
        credential: BiliCredential,
        headers: [String: String]
    ) {
        let family = BiliHeaderFamily.forBase(base)
        switch family {
        case .app:
            request.setValue(BiliConstants.userAgentApp, forHTTPHeaderField: "User-Agent")
        case .web:
            request.setValue(BiliConstants.userAgentWeb, forHTTPHeaderField: "User-Agent")
            request.setValue(BiliConstants.webOrigin, forHTTPHeaderField: "Origin")
            request.setValue(BiliConstants.webReferer, forHTTPHeaderField: "Referer")
        case .live:
            request.setValue(BiliConstants.userAgentWeb, forHTTPHeaderField: "User-Agent")
            request.setValue(BiliConstants.liveOrigin, forHTTPHeaderField: "Origin")
            request.setValue(BiliConstants.liveReferer, forHTTPHeaderField: "Referer")
        case .other:
            request.setValue(BiliConstants.userAgentWeb, forHTTPHeaderField: "User-Agent")
        }

        request.setValue("prod", forHTTPHeaderField: "env")
        request.setValue("android64", forHTTPHeaderField: "app-key")
        request.setValue("sh001", forHTTPHeaderField: "x-bili-aurora-zone")
        if credential.loggedIn {
            request.setValue(String(credential.mid), forHTTPHeaderField: "x-bili-mid")
        }
        if base != "app", !credential.cookies.isEmpty {
            request.setValue(credential.cookieHeader, forHTTPHeaderField: "Cookie")
        }

        // Per-endpoint headers are applied last, so they win over the family
        // defaults.
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
    }

    // MARK: - WBI key

    private func signingKey() async throws -> String {
        let today = Self.dayString(Date())
        if !mixinKey.isEmpty, mixinDay == today {
            return mixinKey
        }
        if let cached = Self.loadCachedKey(dataDirectory: dataDirectory), cached.day == today {
            mixinKey = cached.mixin
            mixinDay = today
            return mixinKey
        }
        if let fetch = mixinFetch {
            return try await fetch.value
        }
        let task = Task<String, Error> { [weak self] in
            guard let self else { throw BiliNativeError.transport("核心已释放") }
            let mixin = try await self.fetchSigningKey()
            await self.storeSigningKey(mixin)
            return mixin
        }
        mixinFetch = task
        defer { mixinFetch = nil }
        return try await task.value
    }

    private func fetchSigningKey() async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.bilibili.com\(BiliConstants.navPath)")!)
        request.httpMethod = "GET"
        applyHeaders(to: &request, base: "api", credential: BiliCredential(), headers: [:])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let root = Self.decode(data),
              case .object(let map) = root,
              case .object(let payload)? = map["data"],
              case .object(let images)? = payload["wbi_img"],
              let imageURL = images["img_url"]?.stringValue,
              let subURL = images["sub_url"]?.stringValue else {
            throw BiliNativeError.transport("获取 WBI 签名密钥失败")
        }
        let mixin = BiliSigner.mixinKey(
            BiliSigner.fileBase(imageURL) + BiliSigner.fileBase(subURL)
        )
        guard !mixin.isEmpty else {
            throw BiliNativeError.transport("WBI 签名密钥无效")
        }
        return mixin
    }

    private func storeSigningKey(_ mixin: String) {
        mixinKey = mixin
        mixinDay = Self.dayString(Date())
        let payload: [String: String] = ["day": mixinDay, "mixin": mixin]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        try? data.write(to: dataDirectory.appendingPathComponent("wbi-swift.json"), options: .atomic)
    }

    private static func loadCachedKey(dataDirectory: URL) -> (day: String, mixin: String)? {
        let url = dataDirectory.appendingPathComponent("wbi-swift.json")
        guard let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let day = raw["day"], let mixin = raw["mixin"], !mixin.isEmpty else {
            return nil
        }
        return (day, mixin)
    }

    private static func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    // MARK: - Helpers

    private static func buildURL(spec: BiliRequestSpec, query: [String: [String]]) throws -> URL {
        var raw = spec.path
        if !raw.hasPrefix("http://"), !raw.hasPrefix("https://") {
            let base = BiliBase.url(for: spec.base)
            raw = base.hasSuffix("/") ? String(base.dropLast()) + spec.path : base + spec.path
        }
        guard var components = URLComponents(string: raw) else {
            throw BiliNativeError.transport("接口地址无效")
        }
        var items: [URLQueryItem] = components.queryItems ?? []
        for key in query.keys.sorted() {
            for value in query[key] ?? [] {
                items.append(URLQueryItem(name: key, value: value))
            }
        }
        components.queryItems = items
        guard let url = components.url else {
            throw BiliNativeError.transport("接口地址无效")
        }
        return url
    }

    private static func decode(_ data: Data) -> JSONValue? {
        guard !data.isEmpty else { return nil }
        return try? JSONDecoder().decode(JSONValue.self, from: data)
    }

    private static func isRetryable(status: Int, body: JSONValue?) -> Bool {
        if status == 412 || status >= 500 {
            return true
        }
        if case .object(let map) = body,
           case .integer(let code)? = map["code"],
           code == -352 || code == -403 {
            return true
        }
        return false
    }

    private static func backoff(attempt: Int) async throws {
        let base = UInt64(300_000_000 * (1 << (attempt - 1)))
        let jitter = Double.random(in: 0.5...1.0)
        let delay = UInt64(Double(base) * jitter)
        try await Task.sleep(nanoseconds: min(delay, 2_000_000_000))
    }
}
