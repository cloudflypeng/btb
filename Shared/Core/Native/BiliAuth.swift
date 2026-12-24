import Foundation
import Security

// MARK: - On-disk state (state.json)

/// One account in the Go core's `state.json`.
///
/// Field names and `omitempty` behaviour mirror `state.Account` in
/// `bbcore/internal/state/state.go`. Empty optional strings are encoded as
/// `nil` so they are omitted exactly like Go's `,omitempty` tags.
private struct BiliAuthAccountRecord: Codable {
    let mid: Int64
    var name: String?
    var avatar: String?
    var cookies: [String: String]
    var accessKey: String?
    var refreshToken: String?
    var buvid: String?
    let addedAt: Int64
    var checkedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case mid, name, avatar, cookies
        case accessKey = "access_key"
        case refreshToken = "refresh_token"
        case buvid
        case addedAt = "added_at"
        case checkedAt = "checked_at"
    }

    init(
        mid: Int64,
        name: String = "",
        avatar: String = "",
        cookies: [String: String] = [:],
        accessKey: String = "",
        refreshToken: String = "",
        buvid: String = "",
        addedAt: Int64,
        checkedAt: Int64 = 0
    ) {
        self.mid = mid
        self.name = name.isEmpty ? nil : name
        self.avatar = avatar.isEmpty ? nil : avatar
        self.cookies = cookies
        self.accessKey = accessKey.isEmpty ? nil : accessKey
        self.refreshToken = refreshToken.isEmpty ? nil : refreshToken
        self.buvid = buvid.isEmpty ? nil : buvid
        self.addedAt = addedAt
        self.checkedAt = checkedAt == 0 ? nil : checkedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mid = try c.decodeIfPresent(Int64.self, forKey: .mid) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name)
        avatar = try c.decodeIfPresent(String.self, forKey: .avatar)
        cookies = try c.decodeIfPresent([String: String].self, forKey: .cookies) ?? [:]
        accessKey = try c.decodeIfPresent(String.self, forKey: .accessKey)
        refreshToken = try c.decodeIfPresent(String.self, forKey: .refreshToken)
        buvid = try c.decodeIfPresent(String.self, forKey: .buvid)
        addedAt = try c.decodeIfPresent(Int64.self, forKey: .addedAt) ?? 0
        checkedAt = try c.decodeIfPresent(Int64.self, forKey: .checkedAt)
    }
}

/// The anonymous (`mid = 0`) cookie jar in `state.json`.
private struct BiliAuthAnonymousState: Codable {
    var cookies: [String: String] = [:]
    var updatedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case cookies
        case updatedAt = "updated_at"
    }

    init(cookies: [String: String] = [:], updatedAt: Int64 = 0) {
        self.cookies = cookies
        self.updatedAt = updatedAt == 0 ? nil : updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cookies = try c.decodeIfPresent([String: String].self, forKey: .cookies) ?? [:]
        updatedAt = try c.decodeIfPresent(Int64.self, forKey: .updatedAt)
    }
}

/// The exact document schema of `state.Data` in the Go core.
private struct BiliAuthStateDocument: Codable {
    var version: Int = 1
    var activeMid: Int64 = 0
    var accounts: [String: BiliAuthAccountRecord] = [:]
    var anonymous: BiliAuthAnonymousState = BiliAuthAnonymousState()

    enum CodingKeys: String, CodingKey {
        case version
        case activeMid = "active_mid"
        case accounts
        case anonymous
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        activeMid = try c.decodeIfPresent(Int64.self, forKey: .activeMid) ?? 0
        accounts = try c.decodeIfPresent([String: BiliAuthAccountRecord].self, forKey: .accounts) ?? [:]
        anonymous = try c.decodeIfPresent(BiliAuthAnonymousState.self, forKey: .anonymous) ?? BiliAuthAnonymousState()
    }
}

/// Reads and writes `state.json` next to the Go core.
///
/// Each mutation re-reads the file so cookies written by the Go core (for
/// example the anonymous buvid jar) are never clobbered. Writes go through
/// `state.json.tmp` + atomic replace, matching `Store.saveLocked` in Go.
private actor BiliAuthStateStore {
    let fileURL: URL

    init(dataDirectory: URL) {
        fileURL = dataDirectory.appendingPathComponent("state.json", isDirectory: false)
    }

    func load() -> BiliAuthStateDocument {
        guard let raw = try? Data(contentsOf: fileURL),
              let document = try? JSONDecoder().decode(BiliAuthStateDocument.self, from: raw) else {
            return BiliAuthStateDocument()
        }
        return document
    }

    func save(_ document: BiliAuthStateDocument) throws {
        var document = document
        document.version = 1
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(document)
        let tmpURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent("state.json.tmp", isDirectory: false)
        try data.write(to: tmpURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmpURL.path)
        let manager = FileManager.default
        if manager.fileExists(atPath: fileURL.path) {
            _ = try manager.replaceItemAt(fileURL, withItemAt: tmpURL, backupItemName: nil, options: [])
        } else {
            try manager.moveItem(at: tmpURL, to: fileURL)
        }
    }
}

// MARK: - Login flow

/// The native login flow, mirroring `bbcore/internal/service/auth.go` and
/// `auth_sms.go`.
///
/// TV QR login and SMS login both use app-signed passport endpoints. The app
/// key lives only in the Go core, so `BiliClient` rejects `sign: "app"` with
/// `BiliNativeError.needsEmbeddedCore` and the app falls back to the embedded
/// Go core for those calls. The full request/save logic is kept here so that
/// the flow works unchanged once app signing is available natively. Account
/// listing, account switching and logout run natively today.
actor BiliAuth {
    private let client: BiliClient
    private let credentials: BiliCredentialStore
    private let state: BiliAuthStateStore

    init(client: BiliClient, credentials: BiliCredentialStore, dataDirectory: URL) {
        self.client = client
        self.credentials = credentials
        state = BiliAuthStateStore(dataDirectory: dataDirectory)
    }

    // MARK: QR login

    /// `auth.qr.generate`: POST `getTVCode` with the anonymous, cookie-less jar.
    func generateQR() async throws -> JSONValue {
        try requireNativeAppSigning("getTVCode")
        // Mirrors `authQRGenerate`: local_id=0, platform=android, mobi_app=android_hd.
        // The empty Cookie / x-bili-mid headers stand in for Go's `noCookies: true`
        // and `account: "anonymous"`.
        return try await client.call(
            endpoint: "getTVCode",
            method: "POST",
            query: [
                "local_id": ["0"],
                "platform": ["android"],
                "mobi_app": ["android_hd"],
            ],
            headers: anonymousHeaders
        )
    }

    /// `auth.qr.poll`: one poll of `qrcodePoll`.
    ///
    /// Non-zero Bilibili codes (86039 waiting, 86101 unscanned, 86090 scanned,
    /// 86038 expired) are returned verbatim so the app drives its own state
    /// machine. On code 0, cookies and tokens are captured and the account is
    /// persisted to `state.json`.
    func pollQR(authCode: String, makeActive: Bool = true) async throws -> JSONValue {
        guard !authCode.isEmpty else {
            throw BiliNativeError.transport("auth_code is required")
        }
        try requireNativeAppSigning("qrcodePoll")
        let biliJSON = try await client.call(
            endpoint: "qrcodePoll",
            method: "POST",
            query: ["auth_code": [authCode], "local_id": ["0"]],
            headers: anonymousHeaders
        )
        guard let root = biliJSON.objectValue, Self.numberField(root, "code") == 0 else {
            return biliJSON
        }
        // Cookie capture: the login payload carries name/value pairs under
        // data.cookie_info.cookies (the equivalent of Set-Cookie headers).
        let data = root["data"]?.objectValue ?? [:]
        let cookies = Self.cookiesFromLoginData(data)
        let accessKey = Self.stringField(data, "access_token")
        let refreshToken = Self.stringField(data, "refresh_token")
        var mid = Self.toInt64(cookies["DedeUserID"] ?? "")
        if mid == 0 {
            mid = Self.numberField(data, "mid")
        }
        guard mid != 0 else {
            throw BiliNativeError.transport("login succeeded but no mid was returned")
        }
        let account = try await saveLogin(
            mid: mid,
            cookies: cookies,
            accessKey: accessKey,
            refreshToken: refreshToken,
            makeActive: makeActive
        )
        return .object([
            "code": .integer(0),
            "message": .string("0"),
            "data": biliJSON,
            "account": account,
        ])
    }

    /// Drives the QR poll cadence (1.5 s, the interval the login views use)
    /// until login succeeds or the QR code expires / fails.
    ///
    /// `auth.qr.poll` is a single poll; this helper is the loop around it.
    /// 86039/86101 mean waiting for scan and 86090 means scanned but not yet
    /// confirmed on the phone, so those codes keep polling; 86038 is expired.
    func pollQRLoop(
        authCode: String,
        makeActive: Bool = true,
        intervalNanoseconds: UInt64 = 1_500_000_000
    ) async throws -> JSONValue {
        guard !authCode.isEmpty else {
            throw BiliNativeError.transport("auth_code is required")
        }
        while true {
            let result = try await pollQR(authCode: authCode, makeActive: makeActive)
            if let root = result.objectValue {
                let code = Self.numberField(root, "code")
                if code == 0 || code == 86038 { return result }
                if code != 86039 && code != 86101 && code != 86090 { return result }
            } else {
                return result
            }
            try await Task.sleep(nanoseconds: intervalNanoseconds)
        }
    }

    // MARK: SMS login

    /// `auth.sms.send`: POST `appSmsCode` with the app-signed form.
    func sendSMS(_ p: BiliParams) async throws -> JSONValue {
        try requireNativeAppSigning("appSmsCode")
        let tel = Self.digitsOnly(p.string("tel"))
        guard tel.count >= 5 else {
            throw BiliNativeError.transport("tel is required")
        }
        var cid = Self.digitsOnly(p.string("cid"))
        if cid.isEmpty { cid = "86" }
        guard let buvid = await credentials.anonymousCookies()?["buvid3"], !buvid.isEmpty else {
            throw BiliNativeError.transport("anonymous buvid is not ready")
        }
        let now = Date()
        let milliseconds = Int64(now.timeIntervalSince1970 * 1000)
        var form: [String: [String]] = [
            "build": ["2001100"],
            "buvid": [buvid],
            "c_locale": ["zh_CN"],
            "channel": ["master"],
            "cid": [cid],
            "disable_rcmd": ["0"],
            "local_id": [buvid],
            "login_session_id": [BiliSigner.md5Hex(buvid + String(milliseconds))],
            "mobi_app": ["android_hd"],
            "platform": ["android"],
            "s_locale": ["zh_CN"],
            "statistics": [BiliConstants.statisticsApp],
            "tel": [tel],
            "ts": [String(Int64(now.timeIntervalSince1970))],
        ]
        for key in ["gee_challenge", "gee_validate", "gee_seccode", "recaptcha_token"] {
            let value = p.string(key)
            if !value.isEmpty {
                form[key] = [value]
            }
        }
        return try await client.call(
            endpoint: "appSmsCode",
            method: "POST",
            form: form,
            headers: anonymousHeaders
        )
    }

    /// `auth.sms.login`: POST `logInByAppSms` with a PKCS#1 v1.5 encrypted
    /// device token, then capture cookies/tokens and persist the account.
    func loginSMS(_ p: BiliParams) async throws -> JSONValue {
        try requireNativeAppSigning("logInByAppSms")
        let tel = Self.digitsOnly(p.string("tel"))
        let code = Self.digitsOnly(p.string("code"))
        let captchaKey = p.string("captcha_key")
        guard tel.count >= 5, !code.isEmpty, !captchaKey.isEmpty else {
            throw BiliNativeError.transport("tel, code and captcha_key are required")
        }
        var cid = Self.digitsOnly(p.string("cid"))
        if cid.isEmpty { cid = "86" }
        guard let buvid = await credentials.anonymousCookies()?["buvid3"], !buvid.isEmpty else {
            throw BiliNativeError.transport("anonymous buvid is not ready")
        }

        let publicKey = try await passportPublicKey()
        let plain = Self.randomASCII(16)
        let encrypted = try Self.encryptPKCS1v15(publicKey, plain: Data(plain.utf8))
        // Go sets dt = url.QueryEscape(base64(encrypted)) and then
        // url.Values.Encode escapes it once more, so the wire value is
        // double percent-encoded. from_url is escaped the same way.
        let dt = BiliSigner.encodeComponent(BiliSigner.encodeComponent(encrypted.base64EncodedString()))
        let deviceID = BiliSigner.md5Hex(Self.randomASCII(24))
        let fromURL = BiliSigner.encodeComponent(BiliSigner.encodeComponent("bilibili://user_center/mine"))

        let form: [String: [String]] = [
            "bili_local_id": [deviceID],
            "build": ["2001100"],
            "buvid": [buvid],
            "c_locale": ["zh_CN"],
            "captcha_key": [captchaKey],
            "channel": ["master"],
            "cid": [cid],
            "code": [code],
            "device": ["phone"],
            "device_id": [deviceID],
            "device_name": ["vivo"],
            "device_platform": ["Android14vivo"],
            "disable_rcmd": ["0"],
            "dt": [dt],
            "from_pv": ["main.my-information.my-login.0.click"],
            "from_url": [fromURL],
            "local_id": [buvid],
            "mobi_app": ["android_hd"],
            "platform": ["android"],
            "s_locale": ["zh_CN"],
            "statistics": [BiliConstants.statisticsApp],
            "tel": [tel],
        ]
        let biliJSON = try await client.call(
            endpoint: "logInByAppSms",
            method: "POST",
            form: form,
            headers: anonymousHeaders
        )
        guard let root = biliJSON.objectValue, Self.numberField(root, "code") == 0 else {
            return biliJSON
        }
        let data = root["data"]?.objectValue ?? [:]
        let tokenInfo = data["token_info"]?.objectValue ?? [:]
        let cookies = Self.cookiesFromLoginData(data)
        var mid = Self.toInt64(cookies["DedeUserID"] ?? "")
        if mid == 0 {
            mid = Self.numberField(tokenInfo, "mid")
        }
        guard mid != 0 else {
            throw BiliNativeError.transport("login succeeded but no mid was returned")
        }
        let account = try await saveLogin(
            mid: mid,
            cookies: cookies,
            accessKey: Self.stringField(tokenInfo, "access_token"),
            refreshToken: Self.stringField(tokenInfo, "refresh_token"),
            makeActive: p.bool("make_active", default: true)
        )
        return .object([
            "code": .integer(0),
            "message": .string("0"),
            "data": biliJSON,
            "account": account,
        ])
    }

    /// GET `getWebKey` and decode the PEM RSA public key used for `dt`.
    private func passportPublicKey() async throws -> SecKey {
        let result = try await client.call(endpoint: "getWebKey", method: "GET")
        guard let root = result.objectValue else {
            throw BiliNativeError.transport("fetch passport key: invalid response")
        }
        guard Self.numberField(root, "code") == 0 else {
            throw BiliNativeError.transport("fetch passport key: \(Self.stringField(root, "message"))")
        }
        let key = Self.stringField(root["data"]?.objectValue ?? [:], "key")
        guard let der = Self.pemDER(key) else {
            throw BiliNativeError.transport("passport key is not PEM")
        }
        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass: kSecAttrKeyClassPublic,
        ]
        if let publicKey = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil) {
            return publicKey
        }
        // PKCS#1 RSAPublicKey: wrap it in a SubjectPublicKeyInfo structure.
        let wrapped = Self.spkiWrap(der)
        guard let publicKey = SecKeyCreateWithData(wrapped as CFData, attributes as CFDictionary, nil) else {
            throw BiliNativeError.transport("parse passport key")
        }
        return publicKey
    }

    // MARK: Accounts and logout

    /// `auth.accounts`: all stored accounts sorted by `added_at`, with `active`.
    func accounts() async throws -> JSONValue {
        let document = await state.load()
        let sorted = document.accounts.values.sorted { $0.addedAt < $1.addedAt }
        let views: [JSONValue] = sorted.map { account in
            var view = Self.accountView(account).objectValue ?? [:]
            view["active"] = .bool(account.mid == document.activeMid)
            return .object(view)
        }
        return .object([
            "active_mid": .integer(document.activeMid),
            "accounts": .array(views),
        ])
    }

    /// `auth.account.use`: switch `active_mid` in `state.json`.
    func useAccount(mid: Int64) async throws -> JSONValue {
        guard mid > 0 else {
            throw BiliNativeError.transport("mid is required")
        }
        var document = await state.load()
        guard document.accounts[String(mid)] != nil else {
            throw BiliNativeError.transport("account \(mid) not found")
        }
        document.activeMid = mid
        try await state.save(document)
        return .object(["active_mid": .integer(mid)])
    }

    /// `auth.logout`: best-effort upstream exit, then delete the account from
    /// `state.json` (falling back to anonymous if it was active).
    func logout(account ref: String = "") async throws -> JSONValue {
        let document = await state.load()
        let account = try Self.resolveAccount(document, ref)
        let csrf = account.cookies["bili_jct"] ?? ""
        if !csrf.isEmpty {
            var jar = account.cookies
            if let buvid = account.buvid, jar["buvid3"] == nil {
                jar["buvid3"] = buvid
            }
            if let anonymous = await credentials.anonymousCookies() {
                for (name, value) in anonymous where jar[name] == nil {
                    jar[name] = value
                }
            }
            // Like the Go handler, upstream failures do not block the local
            // removal. `logout` is sign: "none", so it can run natively.
            _ = try? await client.call(
                endpoint: "logout",
                method: "POST",
                form: ["biliCSRF": [csrf]],
                headers: Self.accountHeaders(cookies: jar, mid: account.mid)
            )
        }
        var updated = await state.load()
        updated.accounts.removeValue(forKey: String(account.mid))
        if updated.activeMid == account.mid {
            updated.activeMid = 0
        }
        try await state.save(updated)
        return .object([
            "removed": .integer(account.mid),
            "active_mid": .integer(updated.activeMid),
        ])
    }

    // MARK: - saveLogin

    /// Mirrors `Service.saveLogin`: fetch the profile for name/avatar, preserve
    /// `added_at` and any existing `access_key`, upsert and optionally activate.
    private func saveLogin(
        mid: Int64,
        cookies: [String: String],
        accessKey: String,
        refreshToken: String,
        makeActive: Bool
    ) async throws -> JSONValue {
        let document = await state.load()
        let key = String(mid)
        let existing = document.accounts[key]
        let now = Int64(Date().timeIntervalSince1970)
        let addedAt = (existing?.addedAt ?? 0) != 0 ? (existing?.addedAt ?? now) : now
        var resolvedAccessKey = accessKey
        var resolvedRefreshToken = refreshToken
        if resolvedAccessKey.isEmpty, let existing {
            resolvedAccessKey = existing.accessKey ?? ""
            if resolvedRefreshToken.isEmpty {
                resolvedRefreshToken = existing.refreshToken ?? ""
            }
        }
        var buvid = cookies["buvid3"] ?? ""
        if buvid.isEmpty {
            buvid = await credentials.anonymousCookies()?["buvid3"] ?? ""
        }
        // Fetch nav with the freshly captured cookies, before the upsert.
        let profile = await fetchProfile(cookies: cookies, mid: mid)
        let record = BiliAuthAccountRecord(
            mid: mid,
            name: Self.stringField(profile, "uname"),
            avatar: Self.stringField(profile, "face"),
            cookies: cookies,
            accessKey: resolvedAccessKey,
            refreshToken: resolvedRefreshToken,
            buvid: buvid,
            addedAt: addedAt,
            checkedAt: now
        )
        var updated = await state.load()
        updated.accounts[key] = record
        if makeActive {
            updated.activeMid = mid
        }
        try await state.save(updated)
        return Self.accountView(record)
    }

    private func fetchProfile(cookies: [String: String], mid: Int64) async -> [String: JSONValue] {
        var jar = cookies
        if let anonymous = await credentials.anonymousCookies() {
            for (name, value) in anonymous where jar[name] == nil {
                jar[name] = value
            }
        }
        let result = try? await client.callRaw(
            base: "api",
            path: BiliConstants.navPath,
            method: "GET",
            headers: Self.accountHeaders(cookies: jar, mid: mid)
        )
        guard let root = result?.objectValue, Self.numberField(root, "code") == 0 else {
            return [:]
        }
        return root["data"]?.objectValue ?? [:]
    }

    /// The exact `accountView` shape the Go handlers return.
    private static func accountView(_ account: BiliAuthAccountRecord) -> JSONValue {
        .object([
            "mid": .integer(account.mid),
            "name": .string(account.name ?? ""),
            "avatar": .string(account.avatar ?? ""),
            "added_at": .integer(account.addedAt),
            "checked_at": .integer(account.checkedAt ?? 0),
            "has_access_key": .bool(!(account.accessKey ?? "").isEmpty),
            "cookies": .integer(Int64(account.cookies.count)),
        ])
    }

    private static func resolveAccount(
        _ document: BiliAuthStateDocument,
        _ ref: String
    ) throws -> BiliAuthAccountRecord {
        let trimmed = ref.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()
        if lowered.isEmpty || lowered == "active" {
            guard document.activeMid != 0,
                  let account = document.accounts[String(document.activeMid)] else {
                throw BiliNativeError.transport("no active account is logged in")
            }
            return account
        }
        guard let mid = Int64(trimmed) else {
            throw BiliNativeError.transport("unknown account \(ref)")
        }
        guard let account = document.accounts[String(mid)] else {
            throw BiliNativeError.transport("account \(mid) not found")
        }
        return account
    }

    /// Suppresses the active account's cookies/headers on anonymous login calls.
    private var anonymousHeaders: [String: String] {
        ["Cookie": "", "x-bili-mid": ""]
    }

    /// App signing needs the app key that only the Go core carries.
    private func requireNativeAppSigning(_ endpoint: String) throws {
        if BiliEndpointRegistry.all[endpoint]?.sign == "app" {
            throw BiliNativeError.needsEmbeddedCore("接口 \(endpoint) 需要 app 签名")
        }
    }

    // MARK: - Helpers

    private static func cookiesFromLoginData(_ data: [String: JSONValue]) -> [String: String] {
        var out: [String: String] = [:]
        let info = data["cookie_info"]?.objectValue ?? [:]
        let list = info["cookies"]?.arrayValue ?? []
        for item in list {
            guard let cookie = item.objectValue else { continue }
            let name = stringField(cookie, "name")
            if name.isEmpty { continue }
            out[name] = stringField(cookie, "value")
        }
        return out
    }

    private static func cookieHeader(_ cookies: [String: String]) -> String {
        cookies.keys.sorted().map { "\($0)=\(cookies[$0] ?? "")" }.joined(separator: "; ")
    }

    /// Overrides the active account's Cookie / x-bili-mid headers on requests
    /// that need a specific account's jar (logout, profile fetch).
    private static func accountHeaders(cookies: [String: String], mid: Int64) -> [String: String] {
        var headers: [String: String] = [:]
        headers["Cookie"] = cookieHeader(cookies)
        headers["x-bili-mid"] = String(mid)
        return headers
    }

    private static func digitsOnly(_ value: String) -> String {
        value.filter { $0 >= "0" && $0 <= "9" }
    }

    private static func stringField(_ map: [String: JSONValue], _ key: String) -> String {
        guard let value = map[key] else { return "" }
        switch value {
        case .null:
            return ""
        case .bool(let flag):
            return flag ? "true" : "false"
        case .integer(let number):
            return String(number)
        case .number(let number):
            return BiliParams.format(number)
        case .string(let text):
            return text
        case .array, .object:
            return BiliParams.scalarString(value)
        }
    }

    private static func numberField(_ map: [String: JSONValue], _ key: String) -> Int64 {
        guard let value = map[key] else { return 0 }
        switch value {
        case .integer(let number):
            return number
        case .number(let number):
            return Int64(number)
        case .string(let text):
            return Int64(text.trimmingCharacters(in: .whitespaces)) ?? 0
        default:
            return 0
        }
    }

    private static func toInt64(_ text: String?) -> Int64 {
        guard let text else { return 0 }
        return Int64(text.trimmingCharacters(in: .whitespaces)) ?? 0
    }

    private static func randomASCII(_ count: Int) -> String {
        let charset = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".utf8)
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            return (0..<count).map { _ in
                String(UnicodeScalar(charset[Int.random(in: 0..<charset.count)]))
            }.joined()
        }
        return String(bytes.map { charset[Int($0) % charset.count] }.map { Character(UnicodeScalar($0)) })
    }

    private static func pemDER(_ pem: String) -> Data? {
        let lines = pem
            .replacingOccurrences(of: "\r", with: "")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("-----") }
        let base64 = lines.joined()
        guard !base64.isEmpty else { return nil }
        return Data(base64Encoded: base64)
    }

    /// Wraps PKCS#1 RSAPublicKey DER in a SubjectPublicKeyInfo container.
    private static func spkiWrap(_ pkcs1: Data) -> Data {
        let algorithm: [UInt8] = [
            0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
            0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00,
        ]
        var bitString: [UInt8] = [0x03]
        bitString.append(contentsOf: derLength(pkcs1.count + 1))
        bitString.append(0x00)
        bitString.append(contentsOf: pkcs1)
        var sequence: [UInt8] = [0x30]
        sequence.append(contentsOf: derLength(algorithm.count + bitString.count))
        sequence.append(contentsOf: algorithm)
        sequence.append(contentsOf: bitString)
        return Data(sequence)
    }

    private static func derLength(_ length: Int) -> [UInt8] {
        if length < 0x80 { return [UInt8(length)] }
        var bytes: [UInt8] = []
        var remaining = length
        while remaining > 0 {
            bytes.insert(UInt8(remaining & 0xff), at: 0)
            remaining >>= 8
        }
        return [UInt8(0x80 | bytes.count)] + bytes
    }

    private static func encryptPKCS1v15(_ key: SecKey, plain: Data) throws -> Data {
        var error: Unmanaged<CFError>?
        guard let cipher = SecKeyCreateEncryptedData(
            key,
            .rsaEncryptionPKCS1,
            plain as CFData,
            &error
        ) else {
            throw BiliNativeError.transport("encrypt device token")
        }
        return cipher as Data
    }
}

// MARK: - BiliNativeService auth handlers

extension BiliNativeService {
    private func makeBiliAuth() throws -> BiliAuth {
        BiliAuth(
            client: client,
            credentials: credentials,
            dataDirectory: try BiliDataDirectory.prepared()
        )
    }

    func `auth.qr.generate`(_ p: BiliParams) async throws -> JSONValue {
        try await makeBiliAuth().generateQR()
    }

    func `auth.qr.poll`(_ p: BiliParams) async throws -> JSONValue {
        try await makeBiliAuth().pollQR(
            authCode: p.string("auth_code"),
            makeActive: p.bool("make_active", default: true)
        )
    }

    func `auth.sms.send`(_ p: BiliParams) async throws -> JSONValue {
        try await makeBiliAuth().sendSMS(p)
    }

    func `auth.sms.login`(_ p: BiliParams) async throws -> JSONValue {
        try await makeBiliAuth().loginSMS(p)
    }

    func `auth.logout`(_ p: BiliParams) async throws -> JSONValue {
        try await makeBiliAuth().logout(account: p.string("account"))
    }

    func `auth.accounts`(_ p: BiliParams) async throws -> JSONValue {
        try await makeBiliAuth().accounts()
    }

    func `auth.account.use`(_ p: BiliParams) async throws -> JSONValue {
        guard let mid = p.id("mid"), mid > 0 else {
            throw BiliNativeError.transport("mid is required")
        }
        return try await makeBiliAuth().useAccount(mid: mid)
    }

    // Go-style camelCase aliases for the handlers above.
    func authQRGenerate(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.qr.generate`(p)
    }

    func authQRPoll(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.qr.poll`(p)
    }

    func authSMSSend(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.sms.send`(p)
    }

    func authSMSLogin(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.sms.login`(p)
    }

    func authLogout(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.logout`(p)
    }

    func authAccounts(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.accounts`(p)
    }

    func authAccountUse(_ p: BiliParams) async throws -> JSONValue {
        try await self.`auth.account.use`(p)
    }
}
