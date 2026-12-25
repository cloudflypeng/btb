import Foundation

/// The parameter helpers the native core uses to read the caller's params.
///
/// They mirror the Go core's `jsonrpc.Params`: a number may arrive as a
/// number or as a string, and a missing key falls back to a default.
struct BiliParams {
    let raw: [String: JSONValue]

    init(_ raw: [String: JSONValue]) {
        self.raw = raw
    }

    func has(_ key: String) -> Bool {
        raw[key] != nil
    }

    /// The value as text, the way the Go core renders a scalar.
    func string(_ key: String, default fallback: String = "") -> String {
        guard let value = raw[key] else { return fallback }
        switch value {
        case .null:
            return fallback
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

    /// The value as an integer id (mid, aid, cid, room id).
    func id(_ key: String) -> Int64? {
        guard let value = raw[key] else { return nil }
        switch value {
        case .integer(let number):
            return number
        case .number(let number):
            return Int64(number)
        case .string(let text):
            return Int64(text.trimmingCharacters(in: .whitespaces))
        default:
            return nil
        }
    }

    func int(_ key: String, default fallback: Int64) -> Int64 {
        id(key) ?? fallback
    }

    func bool(_ key: String, default fallback: Bool) -> Bool {
        guard let value = raw[key] else { return fallback }
        switch value {
        case .bool(let flag):
            return flag
        case .integer(let number):
            return number != 0
        case .number(let number):
            return number != 0
        case .string(let text):
            switch text.lowercased() {
            case "true", "1", "yes":
                return true
            case "false", "0", "no":
                return false
            default:
                return fallback
            }
        default:
            return fallback
        }
    }

    /// The value as a comma separated list, the way the Go core's `joinList`
    /// renders one: a string passes through, an array joins its items.
    func list(_ key: String) -> String {
        guard let value = raw[key] else { return "" }
        switch value {
        case .array(let items):
            return items
                .map { BiliParams.scalarString($0) }
                .filter { !$0.isEmpty }
                .joined(separator: ",")
        case .null:
            return ""
        default:
            return BiliParams.scalarString(value)
        }
    }

    /// The value as an object.
    func object(_ key: String) -> [String: JSONValue]? {
        if case .object(let map) = raw[key] { return map }
        return nil
    }

    /// The value as a query dictionary; array values become repeated keys.
    func query(_ key: String) -> [String: [String]]? {
        guard let map = object(key) else { return nil }
        var out: [String: [String]] = [:]
        for (name, value) in map {
            switch value {
            case .null:
                continue
            case .array(let items):
                out[name, default: []].append(contentsOf: items.map { BiliParams.scalarString($0) })
            default:
                out[name, default: []].append(BiliParams.scalarString(value))
            }
        }
        return out
    }

    /// The value as a header dictionary.
    func headers(_ key: String) -> [String: String]? {
        guard let map = object(key) else { return nil }
        var out: [String: String] = [:]
        for (name, value) in map {
            out[name] = BiliParams.scalarString(value)
        }
        return out
    }

    /// The value as a JSON body.
    func json(_ key: String) -> JSONValue? {
        raw[key]
    }

    static func format(_ number: Double) -> String {
        if number == number.rounded() && abs(number) < 1e15 {
            return String(Int64(number))
        }
        return String(number)
    }

    /// Renders a scalar the way the Go core does.
    static func scalarString(_ value: JSONValue) -> String {
        switch value {
        case .null:
            return ""
        case .bool(let flag):
            return flag ? "true" : "false"
        case .integer(let number):
            return String(number)
        case .number(let number):
            return format(number)
        case .string(let text):
            return text
        case .array, .object:
            guard let data = try? JSONEncoder().encode(value),
                  let text = String(data: data, encoding: .utf8) else {
                return ""
            }
            return text
        }
    }
}
