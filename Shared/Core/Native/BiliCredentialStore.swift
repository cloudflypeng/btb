import Foundation

/// The login state the native core sends with its requests.
///
/// The cookies live in the same file the Go core writes (`state.json` in the
/// shared data directory), so both cores stay logged in with the same
/// account and no second copy of the credentials is kept.
struct BiliCredential: Sendable {
    var loggedIn: Bool = false
    var mid: Int64 = 0
    var name: String = ""
    var accessKey: String = ""
    var cookies: [String: String] = [:]

    /// The web CSRF token (`bili_jct`).
    var csrf: String { cookies["bili_jct"] ?? "" }

    /// The device id (`buvid3`).
    var buvid: String { cookies["buvid3"] ?? "" }

    /// The `Cookie` header value, with the cookie names in a stable order.
    var cookieHeader: String {
        cookies.keys.sorted().map { "\($0)=\(cookies[$0] ?? "")" }.joined(separator: "; ")
    }
}

/// Reads the account state the Go core persists.
actor BiliCredentialStore {
    private let fileURL: URL
    private var cached: BiliCredential?
    private var cachedModified: Date?

    init(dataDirectory: URL) {
        fileURL = dataDirectory.appendingPathComponent("state.json", isDirectory: false)
    }

    /// The account the app is currently using, with the anonymous cookies
    /// filled in for the cookies it does not have.
    func active() -> BiliCredential {
        reloadIfChanged()
        guard var credential = cached else { return BiliCredential() }
        if let anonymous = anonymousCookies() {
            for (name, value) in anonymous where credential.cookies[name] == nil {
                credential.cookies[name] = value
            }
        }
        return credential
    }

    /// The anonymous cookie jar (the buvid cookies).
    func anonymousCookies() -> [String: String]? {
        guard let raw = readState() else { return nil }
        guard let anonymous = raw["anonymous"] as? [String: Any],
              let cookies = anonymous["cookies"] as? [String: String] else {
            return nil
        }
        return cookies
    }

    private func reloadIfChanged() {
        let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let modified = attributes?[.modificationDate] as? Date
        if let cached, let cachedModified, modified == cachedModified {
            return
        }
        cached = Self.loadCredential(from: readState())
        cachedModified = modified
    }

    private func readState() -> [String: Any]? {
        guard let data = try? Data(contentsOf: fileURL),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return raw
    }

    private static func loadCredential(from state: [String: Any]?) -> BiliCredential? {
        guard let state,
              let accounts = state["accounts"] as? [String: Any],
              let activeMid = (state["active_mid"] as? NSNumber)?.int64Value else {
            return nil
        }
        guard let account = accounts[String(activeMid)] as? [String: Any] else {
            return BiliCredential()
        }
        var credential = BiliCredential()
        credential.loggedIn = true
        credential.mid = (account["mid"] as? NSNumber)?.int64Value ?? activeMid
        credential.name = account["name"] as? String ?? ""
        credential.accessKey = account["access_key"] as? String ?? ""
        credential.cookies = account["cookies"] as? [String: String] ?? [:]
        if let buvid = account["buvid"] as? String, !buvid.isEmpty, credential.cookies["buvid3"] == nil {
            credential.cookies["buvid3"] = buvid
        }
        return credential
    }
}
