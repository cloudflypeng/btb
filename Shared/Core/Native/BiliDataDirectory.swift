import Foundation

/// The folder the core keeps its state in: the account cookies, the WBI
/// signing key and the logs.
///
/// The native Swift core and the embedded Go core share it, so both stay
/// logged in with the same account.
enum BiliDataDirectory {
    static func url() throws -> URL {
        #if DEBUG
        let override = ProcessInfo.processInfo.environment["BBCORE_DATA_DIR"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let override, !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        #endif
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support.appendingPathComponent("bbcore", isDirectory: true)
    }

    /// The directory, created if it is missing.
    static func prepared() throws -> URL {
        let directory = try url()
        let manager = FileManager.default
        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        try manager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: attributes
        )
        #if os(iOS)
        try? manager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: directory.path
        )
        #endif
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = directory
        try? mutable.setResourceValues(values)
        return directory
    }
}
