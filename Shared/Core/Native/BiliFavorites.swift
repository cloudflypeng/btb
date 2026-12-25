import Foundation

/// The native favourite-folder writes: creating a folder, renaming it and
/// deleting it. They are web form posts, so they go straight from the device
/// instead of through the embedded Go core.
extension BiliNativeService {
    /// Creates a folder.
    func createFavoriteFolder(_ p: BiliParams) async throws -> JSONValue {
        let title = p.string("title")
        guard !title.isEmpty else {
            throw BiliNativeError.transport("title is required")
        }
        return try await endpoint("addFolder", p, method: "POST", form: [
            "title": [title],
            "intro": [p.string("intro", default: "")],
            "privacy": [String(p.int("privacy", default: 0))],
            "cover": [p.string("cover", default: "")],
        ])
    }

    /// Renames a folder or changes its privacy, intro and cover.
    func editFavoriteFolder(_ p: BiliParams) async throws -> JSONValue {
        guard let mediaID = p.id("media_id"), mediaID > 0 else {
            throw BiliNativeError.transport("media_id is required")
        }
        let title = p.string("title")
        guard !title.isEmpty else {
            throw BiliNativeError.transport("title is required")
        }
        return try await endpoint("editFolder", p, method: "POST", form: [
            "media_id": [String(mediaID)],
            "title": [title],
            "intro": [p.string("intro", default: "")],
            "privacy": [String(p.int("privacy", default: 0))],
            "cover": [p.string("cover", default: "")],
        ])
    }

    /// Deletes one or more folders.
    func deleteFavoriteFolders(_ p: BiliParams) async throws -> JSONValue {
        let ids = p.list("media_ids")
        guard !ids.isEmpty else {
            throw BiliNativeError.transport("media_ids is required")
        }
        return try await endpoint("deleteFolder", p, method: "POST", form: [
            "media_ids": [ids],
            "platform": ["web"],
        ])
    }
}
