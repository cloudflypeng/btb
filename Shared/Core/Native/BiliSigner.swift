import CryptoKit
import Foundation

/// The signing helpers the Bilibili web API needs.
enum BiliSigner {
    /// Percent-encoding that matches the Dart client's `encodeURIComponent`:
    /// unreserved characters plus `!~*'()` stay literal.
    static func encodeComponent(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.count)
        for byte in Array(value.utf8) {
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"),
                 UInt8(ascii: "A")...UInt8(ascii: "Z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"):
                out.append(Character(UnicodeScalar(byte)))
            case UInt8(ascii: "-"), UInt8(ascii: "_"), UInt8(ascii: "."),
                 UInt8(ascii: "!"), UInt8(ascii: "~"), UInt8(ascii: "*"),
                 UInt8(ascii: "'"), UInt8(ascii: "("), UInt8(ascii: ")"):
                out.append(Character(UnicodeScalar(byte)))
            default:
                out.append("%")
                out.append(hexDigit(byte >> 4))
                out.append(hexDigit(byte & 0x0F))
            }
        }
        return out
    }

    private static func hexDigit(_ value: UInt8) -> Character {
        let digits = Array("0123456789ABCDEF")
        return digits[Int(value)]
    }

    /// Renders query parameters the way the signing code expects: keys
    /// sorted, values in insertion order.
    static func queryString(_ values: [String: [String]]) -> String {
        var parts: [String] = []
        for key in values.keys.sorted() {
            for value in values[key] ?? [] {
                parts.append("\(encodeComponent(key))=\(encodeComponent(value))")
            }
        }
        return parts.joined(separator: "&")
    }

    /// The daily mixin key built from the two WBI key file names.
    static func mixinKey(_ raw: String) -> String {
        let characters = Array(raw)
        var out = ""
        out.reserveCapacity(BiliConstants.mixinKeyTable.count)
        for index in BiliConstants.mixinKeyTable {
            guard index < characters.count else { return "" }
            out.append(characters[index])
        }
        return out
    }

    /// Adds `wts` and `w_rid` to a query, signing it with the mixin key.
    static func wbiSign(_ values: inout [String: [String]], mixin: String, date: Date = Date()) {
        values["wts"] = [String(Int(date.timeIntervalSince1970))]
        let filtered = values.filter { $0.key != "w_rid" }
        var parts: [String] = []
        for key in filtered.keys.sorted() {
            for value in filtered[key] ?? [] {
                let cleaned = value
                    .replacingOccurrences(of: "!", with: "")
                    .replacingOccurrences(of: "'", with: "")
                    .replacingOccurrences(of: "(", with: "")
                    .replacingOccurrences(of: ")", with: "")
                    .replacingOccurrences(of: "*", with: "")
                parts.append("\(encodeComponent(key))=\(encodeComponent(cleaned))")
            }
        }
        let payload = parts.joined(separator: "&") + mixin
        values["w_rid"] = [md5Hex(payload)]
    }

    /// Adds the app signature: `appkey`, `ts` and the `sign` digest, the
    /// way the app endpoints expect it.
    static func appSign(_ values: inout [String: [String]], date: Date = Date()) {
        values["appkey"] = [BiliAppKey.key]
        values["ts"] = [String(Int(date.timeIntervalSince1970))]
        values.removeValue(forKey: "sign")
        var parts: [String] = []
        for key in values.keys.sorted() {
            for value in values[key] ?? [] {
                parts.append("\(encodeComponent(key))=\(encodeComponent(value))")
            }
        }
        values["sign"] = [md5Hex(parts.joined(separator: "&") + BiliAppKey.secret)]
    }

    /// The MD5 of a string, lowercase hex.
    static func md5Hex(_ value: String) -> String {
        Insecure.MD5.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    /// The file name without directory and extension, as the WBI key URLs
    /// carry it.
    static func fileBase(_ raw: String) -> String {
        var name = raw
        if let index = name.lastIndex(where: { $0 == "/" || $0 == "\\" }) {
            name = String(name[name.index(after: index)...])
        }
        if let index = name.firstIndex(of: "?") {
            name = String(name[..<index])
        }
        if let index = name.lastIndex(of: ".") {
            name = String(name[..<index])
        }
        return name
    }
}
