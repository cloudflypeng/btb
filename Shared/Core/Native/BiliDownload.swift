import Foundation
import Network
import Security

// MARK: - Native event hub

/// The event stream of the native core's background work (downloads).
///
/// The transport merges it with the embedded core's stream, so the app sees
/// `download.progress` / `download.completed` / `download.failed` no matter
/// which core produced them.
actor BiliNativeEventHub {
    static let shared = BiliNativeEventHub()

    private var continuations: [UUID: AsyncStream<CoreEvent>.Continuation] = [:]
    private var seq: UInt64 = 0

    func events() -> AsyncStream<CoreEvent> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<CoreEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(1024)
        )
        continuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.drop(id) }
        }
        return stream
    }

    private func drop(_ id: UUID) {
        continuations.removeValue(forKey: id)
    }

    func emit(_ topic: String, _ data: JSONValue) {
        seq += 1
        let event = CoreEvent(
            topic: topic,
            seq: seq,
            timestamp: Int64(Date().timeIntervalSince1970 * 1000),
            data: data
        )
        for continuation in continuations.values {
            continuation.yield(event)
        }
    }
}

// MARK: - Job model

/// The persisted, user-facing state of one download (mirror of `download.Job`).
struct BiliDownloadJob: Codable, Sendable {
    var id: String
    var bvid: String
    var cid: Int64
    var title: String
    var cover: String
    var owner: String
    var qn: Int
    var codec: String
    var audioID: Int
    var durationMS: Int64
    var status: String
    var error: String?
    var downloadedBytes: Int64
    var totalBytes: Int64
    var videoID: Int
    var videoCodecID: Int
    var videoBytes: Int64
    var audioStreamID: Int
    var audioBytes: Int64
    var hasAudio: Bool
    var createdAt: Int64
    var updatedAt: Int64
    var finishedAt: Int64

    enum CodingKeys: String, CodingKey {
        case id, bvid, cid, title, cover, owner, qn, codec, status, error
        case audioID = "audio_id"
        case durationMS = "duration_ms"
        case downloadedBytes = "downloaded_bytes"
        case totalBytes = "total_bytes"
        case videoID = "video_id"
        case videoCodecID = "video_codec_id"
        case videoBytes = "video_bytes"
        case audioStreamID = "audio_stream_id"
        case audioBytes = "audio_bytes"
        case hasAudio = "has_audio"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case finishedAt = "finished_at"
    }

    init(
        id: String,
        bvid: String,
        cid: Int64,
        title: String,
        cover: String,
        owner: String,
        qn: Int,
        codec: String,
        audioID: Int,
        durationMS: Int64,
        status: String,
        error: String?,
        downloadedBytes: Int64,
        totalBytes: Int64,
        videoID: Int,
        videoCodecID: Int,
        videoBytes: Int64,
        audioStreamID: Int,
        audioBytes: Int64,
        hasAudio: Bool,
        createdAt: Int64,
        updatedAt: Int64,
        finishedAt: Int64
    ) {
        self.id = id
        self.bvid = bvid
        self.cid = cid
        self.title = title
        self.cover = cover
        self.owner = owner
        self.qn = qn
        self.codec = codec
        self.audioID = audioID
        self.durationMS = durationMS
        self.status = status
        self.error = error
        self.downloadedBytes = downloadedBytes
        self.totalBytes = totalBytes
        self.videoID = videoID
        self.videoCodecID = videoCodecID
        self.videoBytes = videoBytes
        self.audioStreamID = audioStreamID
        self.audioBytes = audioBytes
        self.hasAudio = hasAudio
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.finishedAt = finishedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        bvid = try c.decodeIfPresent(String.self, forKey: .bvid) ?? ""
        cid = try c.decodeIfPresent(Int64.self, forKey: .cid) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        cover = try c.decodeIfPresent(String.self, forKey: .cover) ?? ""
        owner = try c.decodeIfPresent(String.self, forKey: .owner) ?? ""
        qn = try c.decodeIfPresent(Int.self, forKey: .qn) ?? 0
        codec = try c.decodeIfPresent(String.self, forKey: .codec) ?? ""
        audioID = try c.decodeIfPresent(Int.self, forKey: .audioID) ?? 0
        durationMS = try c.decodeIfPresent(Int64.self, forKey: .durationMS) ?? 0
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        error = try c.decodeIfPresent(String.self, forKey: .error)
        downloadedBytes = try c.decodeIfPresent(Int64.self, forKey: .downloadedBytes) ?? 0
        totalBytes = try c.decodeIfPresent(Int64.self, forKey: .totalBytes) ?? 0
        videoID = try c.decodeIfPresent(Int.self, forKey: .videoID) ?? 0
        videoCodecID = try c.decodeIfPresent(Int.self, forKey: .videoCodecID) ?? 0
        videoBytes = try c.decodeIfPresent(Int64.self, forKey: .videoBytes) ?? 0
        audioStreamID = try c.decodeIfPresent(Int.self, forKey: .audioStreamID) ?? 0
        audioBytes = try c.decodeIfPresent(Int64.self, forKey: .audioBytes) ?? 0
        hasAudio = try c.decodeIfPresent(Bool.self, forKey: .hasAudio) ?? false
        createdAt = try c.decodeIfPresent(Int64.self, forKey: .createdAt) ?? 0
        updatedAt = try c.decodeIfPresent(Int64.self, forKey: .updatedAt) ?? 0
        finishedAt = try c.decodeIfPresent(Int64.self, forKey: .finishedAt) ?? 0
    }
}

/// The parameters `download.start` accepts.
struct BiliDownloadSpec: Sendable {
    var bvid: String
    var cid: Int64
    var title: String
    var cover: String
    var owner: String
    var qn: Int
    var codec: String
    var audioID: Int
    var durationMS: Int64
}

/// The resolved media of one job: the tracks, their total sizes and the
/// generated local playlists.
struct BiliDownloadMedia: Sendable {
    let video: BiliStreamTrack
    let videoTotal: Int64
    let audio: BiliStreamTrack?
    let audioTotal: Int64
    let masterPlaylist: String
    let videoPlaylist: String
    let audioPlaylist: String
}

// MARK: - Progress delegate

/// Reports the bytes a `URLSessionDownloadTask` has written so the job can
/// publish throttled `download.progress` events.
private final class BiliDownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64) -> Void

    init(onProgress: @escaping @Sendable (Int64) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The async `download(for:)` API hands the finished file back to the
        // caller, so nothing to do here.
    }
}

// MARK: - Manager

/// The on-device download manager (mirror of `bbcore/internal/download`).
///
/// A job resolves its DASH streams once through the native client, stores the
/// fMP4 files and generated HLS playlists under its own directory, and can be
/// paused, resumed and removed without losing progress. Files are fetched with
/// `URLSession` download tasks; the local playlists are served by
/// `BiliDownloadGateway`.
actor BiliDownloadManager {
    private let client: BiliClient
    let directory: URL

    private var jobs: [String: BiliDownloadJob] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    private var lastEmit: [String: Date] = [:]
    private var loaded = false

    private var concurrency = 1
    private var limitBytesPerSec: Int64 = 0

    private var slotsInUse = 0
    private var slotWaiters: [(id: UUID, continuation: CheckedContinuation<Bool, Never>)] = []

    private let indexSize = 64 * 1024
    private let fetchAttempts = 3

    init(client: BiliClient, directory: URL) {
        self.client = client
        self.directory = directory
    }

    // MARK: Lifecycle

    private func prepareIfNeeded() {
        guard !loaded else { return }
        loaded = true
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let data = try? Data(contentsOf: indexURL),
              let payload = try? JSONDecoder().decode(PersistedJobs.self, from: data) else {
            return
        }
        for var job in payload.jobs {
            guard Self.validID(job.id), !job.bvid.isEmpty else { continue }
            switch job.status {
            case "queued", "downloading":
                job.status = "paused"
            case "completed":
                if Self.fileSize(jobDirectory(job.id).appendingPathComponent("master.m3u8")) == 0 {
                    job.status = "failed"
                    job.error = "downloaded files are missing"
                }
            default:
                break
            }
            refreshProgress(&job)
            jobs[job.id] = job
        }
    }

    private func refreshProgress(_ job: inout BiliDownloadJob) {
        var downloaded = onDiskBytes(job.id)
        if job.totalBytes > 0 && downloaded > job.totalBytes {
            downloaded = job.totalBytes
        }
        job.downloadedBytes = downloaded
        if job.status == "completed", job.totalBytes > 0, downloaded < job.totalBytes {
            job.status = "failed"
            job.error = "downloaded files are incomplete"
        }
    }

    private var indexURL: URL {
        directory.appendingPathComponent("jobs.json", isDirectory: false)
    }

    private func persist() {
        let payload = PersistedJobs(jobs: sortedJobs())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        let url = indexURL
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private func sortedJobs() -> [BiliDownloadJob] {
        jobs.values.sorted { lhs, rhs in
            if lhs.createdAt == rhs.createdAt { return lhs.id > rhs.id }
            return lhs.createdAt > rhs.createdAt
        }
    }

    private func jobDirectory(_ id: String) -> URL {
        directory.appendingPathComponent(id, isDirectory: true)
    }

    private func onDiskBytes(_ id: String) -> Int64 {
        Self.fileSize(jobDirectory(id).appendingPathComponent("video.mp4"))
            + Self.fileSize(jobDirectory(id).appendingPathComponent("audio.mp4"))
    }

    // MARK: Public API

    /// `Manager.Start`: queues a download; repeating the same request returns
    /// the existing job.
    func start(_ spec: BiliDownloadSpec) throws -> BiliDownloadJob {
        prepareIfNeeded()
        let bvid = spec.bvid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bvid.isEmpty else {
            throw BiliNativeError.transport("bvid is required")
        }
        guard spec.cid > 0 else {
            throw BiliNativeError.transport("cid is required")
        }
        let qn = spec.qn <= 0 ? 80 : spec.qn
        let codec = spec.codec.isEmpty ? "hevc" : spec.codec
        for job in jobs.values where job.bvid == bvid && job.cid == spec.cid
            && job.qn == qn && job.codec == codec && job.status != "failed" {
            return job
        }
        var title = spec.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { title = bvid }
        let now = Self.nowMs()
        let job = BiliDownloadJob(
            id: try Self.newID(),
            bvid: bvid,
            cid: spec.cid,
            title: title,
            cover: spec.cover,
            owner: spec.owner,
            qn: qn,
            codec: codec,
            audioID: spec.audioID,
            durationMS: spec.durationMS,
            status: "queued",
            error: nil,
            downloadedBytes: 0,
            totalBytes: 0,
            videoID: 0,
            videoCodecID: 0,
            videoBytes: 0,
            audioStreamID: 0,
            audioBytes: 0,
            hasAudio: false,
            createdAt: now,
            updatedAt: now,
            finishedAt: 0
        )
        jobs[job.id] = job
        persist()
        launch(job.id)
        return job
    }

    /// `Manager.Get`.
    func job(_ id: String) -> BiliDownloadJob? {
        prepareIfNeeded()
        return jobs[id]
    }

    /// `Manager.List` + the `download.list` envelope.
    func listView() async -> JSONValue {
        prepareIfNeeded()
        let sorted = sortedJobs()
        var items: [JSONValue] = []
        var summary: [String: Int64] = [
            "total": Int64(sorted.count),
            "queued": 0,
            "downloading": 0,
            "paused": 0,
            "completed": 0,
            "failed": 0,
        ]
        var usedBytes: Int64 = 0
        for job in sorted {
            items.append(await view(job))
            if summary[job.status] != nil {
                summary[job.status, default: 0] += 1
            }
            usedBytes += job.downloadedBytes
        }
        let (free, capacity) = Self.diskSpace(directory)
        var summaryValue: [String: JSONValue] = [:]
        for (key, value) in summary {
            summaryValue[key] = .integer(value)
        }
        return .object([
            "items": .array(items),
            "summary": .object(summaryValue),
            "used_bytes": .integer(usedBytes),
            "free_bytes": .integer(free),
            "disk_bytes": .integer(capacity),
        ])
    }

    /// `Manager.Pause`.
    func pause(_ id: String) throws -> BiliDownloadJob {
        prepareIfNeeded()
        guard var job = jobs[id] else {
            throw BiliNativeError.transport("download not found")
        }
        switch job.status {
        case "queued", "downloading":
            job.status = "paused"
            job.updatedAt = Self.nowMs()
            jobs[id] = job
            persist()
            tasks[id]?.cancel()
        default:
            break
        }
        return job
    }

    /// `Manager.Resume`.
    func resume(_ id: String) throws -> BiliDownloadJob {
        prepareIfNeeded()
        guard var job = jobs[id] else {
            throw BiliNativeError.transport("download not found")
        }
        switch job.status {
        case "paused", "failed":
            job.status = "queued"
            job.error = nil
            job.finishedAt = 0
            job.updatedAt = Self.nowMs()
            jobs[id] = job
            persist()
            launch(id)
        default:
            break
        }
        return job
    }

    /// `Manager.Remove`: cancels the job and deletes its files.
    func remove(_ id: String) throws {
        prepareIfNeeded()
        guard jobs[id] != nil else {
            throw BiliNativeError.transport("download not found")
        }
        tasks[id]?.cancel()
        jobs.removeValue(forKey: id)
        lastEmit.removeValue(forKey: id)
        persist()
        let dir = jobDirectory(id)
        do {
            if FileManager.default.fileExists(atPath: dir.path) {
                try FileManager.default.removeItem(at: dir)
            }
        } catch {
            throw BiliNativeError.transport("remove download files: \(error.localizedDescription)")
        }
    }

    /// `download.config`: the current concurrency, rate limit and directory.
    func setConfig(concurrency newConcurrency: Int64?, limitKbps: Int64?) {
        prepareIfNeeded()
        if let newConcurrency {
            concurrency = min(max(Int(newConcurrency), 1), 8)
            drainSlots()
        }
        if let limitKbps {
            let kbps = max(limitKbps, 0)
            limitBytesPerSec = kbps * 1024
        }
    }

    func configView() -> JSONValue {
        .object([
            "concurrency": .integer(Int64(concurrency)),
            "limit_kbps": .integer(limitBytesPerSec / 1024),
            "download_dir": .string(directory.path),
        ])
    }

    /// The wire shape of one job, with `master_url` when it completed.
    func view(_ job: BiliDownloadJob) async -> JSONValue {
        var object = Self.jobObject(job)
        if job.status == "completed" {
            if let master = try? await BiliDownloadGateway.shared.masterURL(jobID: job.id, directory: directory) {
                object["master_url"] = .string(master)
            }
        }
        return .object(object)
    }

    func view(jobID id: String) async throws -> JSONValue {
        prepareIfNeeded()
        guard let job = jobs[id] else {
            throw BiliNativeError.transport("download not found")
        }
        return await view(job)
    }

    /// `download.url`: the local HLS URL of a completed download.
    func urlView(_ id: String) async throws -> JSONValue {
        prepareIfNeeded()
        guard let job = jobs[id] else {
            throw BiliNativeError.transport("download not found")
        }
        guard job.status == "completed" else {
            throw BiliNativeError.transport("download is not complete")
        }
        let master = try await BiliDownloadGateway.shared.masterURL(jobID: job.id, directory: directory)
        return .object([
            "master_url": .string(master),
            "duration_ms": .integer(job.durationMS),
        ])
    }

    private static func jobObject(_ job: BiliDownloadJob) -> [String: JSONValue] {
        var out: [String: JSONValue] = [
            "id": .string(job.id),
            "bvid": .string(job.bvid),
            "cid": .integer(job.cid),
            "title": .string(job.title),
            "cover": .string(job.cover),
            "owner": .string(job.owner),
            "qn": .integer(Int64(job.qn)),
            "codec": .string(job.codec),
            "audio_id": .integer(Int64(job.audioID)),
            "duration_ms": .integer(job.durationMS),
            "status": .string(job.status),
            "downloaded_bytes": .integer(job.downloadedBytes),
            "total_bytes": .integer(job.totalBytes),
            "has_audio": .bool(job.hasAudio),
            "created_at": .integer(job.createdAt),
            "updated_at": .integer(job.updatedAt),
        ]
        if let error = job.error, !error.isEmpty {
            out["error"] = .string(error)
        }
        if job.videoID != 0 { out["video_id"] = .integer(Int64(job.videoID)) }
        if job.videoCodecID != 0 { out["video_codec_id"] = .integer(Int64(job.videoCodecID)) }
        if job.videoBytes != 0 { out["video_bytes"] = .integer(job.videoBytes) }
        if job.audioStreamID != 0 { out["audio_stream_id"] = .integer(Int64(job.audioStreamID)) }
        if job.audioBytes != 0 { out["audio_bytes"] = .integer(job.audioBytes) }
        if job.finishedAt != 0 { out["finished_at"] = .integer(job.finishedAt) }
        return out
    }

    // MARK: Scheduling

    private func launch(_ id: String) {
        if tasks[id] != nil { return }
        tasks[id] = Task { [weak self] in
            await self?.execute(id)
        }
    }

    private func acquireSlot() async -> Bool {
        if slotsInUse < concurrency {
            slotsInUse += 1
            return true
        }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                if Task.isCancelled {
                    continuation.resume(returning: false)
                    return
                }
                slotWaiters.append((id: id, continuation: continuation))
            }
        } onCancel: {
            Task { await self.cancelWaiter(id) }
        }
    }

    private func cancelWaiter(_ id: UUID) {
        guard let index = slotWaiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = slotWaiters.remove(at: index)
        waiter.continuation.resume(returning: false)
    }

    private func releaseSlot() {
        if let waiter = slotWaiters.first {
            slotWaiters.removeFirst()
            waiter.continuation.resume(returning: true)
        } else {
            slotsInUse = max(0, slotsInUse - 1)
        }
    }

    /// Raises the concurrency limit: runnable waiters get the new slots.
    private func drainSlots() {
        while slotsInUse < concurrency, !slotWaiters.isEmpty {
            let waiter = slotWaiters.removeFirst()
            slotsInUse += 1
            waiter.continuation.resume(returning: true)
        }
    }

    private func execute(_ id: String) async {
        defer {
            tasks[id] = nil
            // A resume that arrived while this task was winding down asks for
            // another run.
            if jobs[id]?.status == "queued" {
                launch(id)
            }
        }
        guard var job = jobs[id], job.status == "queued" else { return }
        job.status = "downloading"
        job.error = nil
        job.updatedAt = Self.nowMs()
        jobs[id] = job
        persist()
        await emit("download.progress", job)

        let acquired = await acquireSlot()
        guard acquired else { return }
        defer { releaseSlot() }
        // A pause or remove that landed while waiting for a slot wins.
        guard jobs[id]?.status == "downloading" else { return }

        do {
            try await runJob(id)
        } catch is CancellationError {
            finishCancelled(id)
        } catch {
            if Task.isCancelled || jobs[id]?.status == "paused" {
                finishCancelled(id)
            } else {
                finishFailed(id, message: error.localizedDescription)
            }
        }
    }

    private func runJob(_ id: String) async throws {
        guard let job = jobs[id] else { return }
        let media = try await resolve(job)
        try Task.checkCancellation()

        let dir = jobDirectory(id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard var current = jobs[id] else { return }
        current.videoID = media.video.source.id
        current.videoCodecID = media.video.source.codecID
        current.videoBytes = media.videoTotal
        current.hasAudio = media.audio != nil
        if let audio = media.audio {
            current.audioStreamID = audio.source.id
            current.audioBytes = media.audioTotal
        } else {
            current.audioStreamID = 0
            current.audioBytes = 0
        }
        current.totalBytes = media.videoTotal + media.audioTotal
        current.downloadedBytes = min(onDiskBytes(id), current.totalBytes)
        current.updatedAt = Self.nowMs()
        jobs[id] = current
        persist()
        await emit("download.progress", current)

        try writeAtomically(dir.appendingPathComponent("master.m3u8"), Data(media.masterPlaylist.utf8))
        try writeAtomically(dir.appendingPathComponent("video.m3u8"), Data(media.videoPlaylist.utf8))
        try writeAtomically(dir.appendingPathComponent("video-init.mp4"), media.video.initData)
        if let audio = media.audio {
            try writeAtomically(dir.appendingPathComponent("audio.m3u8"), Data(media.audioPlaylist.utf8))
            try writeAtomically(dir.appendingPathComponent("audio-init.mp4"), audio.initData)
        }

        try await fetchTrack(
            id: id,
            track: media.video,
            totalSize: media.videoTotal,
            fileName: "video.mp4",
            base: 0
        )
        if let audio = media.audio {
            try await fetchTrack(
                id: id,
                track: audio,
                totalSize: media.audioTotal,
                fileName: "audio.mp4",
                base: media.videoTotal
            )
        }
        complete(id)
    }

    // MARK: Resolution (mirror of service.resolveDownload)

    private func resolve(_ job: BiliDownloadJob) async throws -> BiliDownloadMedia {
        let query: [String: [String]] = [
            "bvid": [job.bvid],
            "cid": [String(job.cid)],
            "qn": [String(job.qn)],
            "fnval": ["4048"],
            "fourk": ["1"],
            "fnver": ["0"],
            "voice_balance": ["0"],
            "gaia_source": ["pre-load"],
            "isGaiaAvoided": ["true"],
            "web_location": ["1315873"],
            "try_look": ["1"],
            "dm_img_list": ["[]"],
            "dm_img_str": [BiliNativeService.randomBase64(16)],
            "dm_cover_img_str": [BiliNativeService.randomBase64(32)],
            "dm_img_inter": ["{\"ds\":[],\"wh\":[0,0,0],\"of\":[0,0,0]}"],
        ]
        let result = try await client.call(endpoint: "ugcUrl", method: "GET", query: query)
        let payload: BiliPlayURLPayload
        do {
            payload = try JSONDecoder().decode(BiliPlayURLPayload.self, from: JSONEncoder().encode(result))
        } catch {
            throw BiliNativeError.transport("decode playurl response: \(error.localizedDescription)")
        }
        guard payload.code == 0 else {
            throw BiliNativeError.transport("playurl: \(payload.message) (code \(payload.code))")
        }
        guard let dash = payload.data?.dash else {
            throw BiliNativeError.transport("playurl returned no DASH streams")
        }
        let codec = job.codec.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let video = biliChooseVideoStream(dash.video ?? [], qn: Int64(job.qn), codec: codec) else {
            throw BiliNativeError.transport("no byte-range \(codec) video streams available at quality \(job.qn)")
        }
        let audio = biliChooseAudioStream(dash.audio ?? [], audioID: Int64(job.audioID))

        let upstream = BiliStreamUpstream.shared
        let videoInit = try await fetchRange(upstream, track: "video", kind: "init", urls: video.urls, start: video.initStart, end: video.initEnd)
        let videoIndex = try await fetchRange(upstream, track: "video", kind: "index", urls: video.urls, start: video.indexStart, end: video.indexEnd)
        let videoSegments: [BiliHLSegment]
        do {
            videoSegments = try biliParseSIDX(videoIndex, indexStart: video.indexStart)
        } catch {
            throw BiliNativeError.transport("parse video index: \(error.localizedDescription)")
        }
        let videoTrack = BiliStreamTrack(source: video, initData: videoInit, segments: videoSegments)
        let videoTotal = Self.trackTotalSize(videoSegments, ends: video.initEnd, video.indexEnd)
        let videoPlaylist = try biliMediaPlaylist(videoSegments, mediaName: "video.mp4", initName: "video-init.mp4")

        var audioTrack: BiliStreamTrack?
        var audioTotal: Int64 = 0
        var audioPlaylist = ""
        if let audio {
            let audioInit = try await fetchRange(upstream, track: "audio", kind: "init", urls: audio.urls, start: audio.initStart, end: audio.initEnd)
            let audioIndex = try await fetchRange(upstream, track: "audio", kind: "index", urls: audio.urls, start: audio.indexStart, end: audio.indexEnd)
            let audioSegments: [BiliHLSegment]
            do {
                audioSegments = try biliParseSIDX(audioIndex, indexStart: audio.indexStart)
            } catch {
                throw BiliNativeError.transport("parse audio index: \(error.localizedDescription)")
            }
            audioTrack = BiliStreamTrack(source: audio, initData: audioInit, segments: audioSegments)
            audioTotal = Self.trackTotalSize(audioSegments, ends: audio.initEnd, audio.indexEnd)
            audioPlaylist = try biliMediaPlaylist(audioSegments, mediaName: "audio.mp4", initName: "audio-init.mp4")
        }

        guard videoTotal > 0 else {
            throw BiliNativeError.transport("resolved video stream has no size")
        }
        if audioTrack != nil, audioTotal <= 0 {
            throw BiliNativeError.transport("resolved audio stream has no size")
        }
        return BiliDownloadMedia(
            video: videoTrack,
            videoTotal: videoTotal,
            audio: audioTrack,
            audioTotal: audioTotal,
            masterPlaylist: biliMasterPlaylist(videoTrack, audio: audioTrack),
            videoPlaylist: videoPlaylist,
            audioPlaylist: audioPlaylist
        )
    }

    private func fetchRange(
        _ upstream: BiliStreamUpstream,
        track: String,
        kind: String,
        urls: [String],
        start: Int64,
        end: Int64
    ) async throws -> Data {
        do {
            return try await upstream.fetchRange(urls: urls, start: start, end: end)
        } catch {
            throw BiliNativeError.transport("fetch \(track) \(kind): \(error.localizedDescription)")
        }
    }

    static func trackTotalSize(_ segments: [BiliHLSegment], ends: Int64...) -> Int64 {
        var total: Int64 = 0
        for end in ends where end + 1 > total {
            total = end + 1
        }
        for segment in segments {
            let end = segment.offset + segment.size
            if end > total { total = end }
        }
        return total
    }

    // MARK: File transfers

    private func fetchTrack(
        id: String,
        track: BiliStreamTrack,
        totalSize: Int64,
        fileName: String,
        base: Int64
    ) async throws {
        guard !track.source.urls.isEmpty else {
            throw BiliNativeError.transport("no upstream URL")
        }
        let path = jobDirectory(id).appendingPathComponent(fileName)
        var offset = Self.fileSize(path)
        if offset > totalSize {
            try? FileManager.default.removeItem(at: path)
            offset = 0
        }
        if offset >= totalSize {
            reportProgress(id, downloaded: base + offset, force: true)
            return
        }
        if !FileManager.default.fileExists(atPath: path.path) {
            FileManager.default.createFile(atPath: path.path, contents: nil)
        }

        var lastError: Error?
        for attempt in 0..<fetchAttempts {
            try Task.checkCancellation()
            do {
                try await fetchFromURLs(id: id, track: track, path: path, totalSize: totalSize, offset: &offset, base: base)
                reportProgress(id, downloaded: base + offset, force: true)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                if Task.isCancelled { throw CancellationError() }
                try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 2_000_000_000)
            }
        }
        throw lastError ?? BiliNativeError.transport("no upstream URL")
    }

    private func fetchFromURLs(
        id: String,
        track: BiliStreamTrack,
        path: URL,
        totalSize: Int64,
        offset: inout Int64,
        base: Int64
    ) async throws {
        var lastError: Error?
        for rawURL in track.source.urls {
            try Task.checkCancellation()
            do {
                try await fetchFromURL(
                    id: id,
                    rawURL: rawURL,
                    path: path,
                    totalSize: totalSize,
                    offset: &offset,
                    base: base
                )
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if Task.isCancelled { throw CancellationError() }
                lastError = error
            }
        }
        throw lastError ?? BiliNativeError.transport("no upstream URL")
    }

    private func fetchFromURL(
        id: String,
        rawURL: String,
        path: URL,
        totalSize: Int64,
        offset: inout Int64,
        base: Int64
    ) async throws {
        guard let url = URL(string: rawURL) else {
            throw BiliNativeError.transport("invalid upstream URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        BiliStreamUpstream.applyHeaders(to: &request)
        let startOffset = offset
        if startOffset > 0 {
            request.setValue("bytes=\(startOffset)-", forHTTPHeaderField: "Range")
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60 * 60
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 4

        let reportedBase = base + startOffset
        let delegate = BiliDownloadProgressDelegate { [weak self] written in
            guard let self else { return }
            Task { await self.reportProgress(id, downloaded: reportedBase + written, force: false) }
        }
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let started = Date()
        let temporaryURL: URL
        let response: URLResponse
        do {
            (temporaryURL, response) = try await session.download(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw error
        }
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw BiliNativeError.transport("invalid upstream response")
        }
        var transferred: Int64 = 0
        switch http.statusCode {
        case 206:
            transferred = try Self.appendFile(temporary: temporaryURL, to: path, offset: startOffset)
            offset = startOffset + transferred
        case 200 where startOffset == 0:
            try Self.replaceFile(temporary: temporaryURL, to: path)
            transferred = Self.fileSize(path)
            offset = transferred
        case 200:
            // The server ignored Range; keep the file consistent by restarting.
            try Self.replaceFile(temporary: temporaryURL, to: path)
            transferred = Self.fileSize(path)
            offset = transferred
            reportProgress(id, downloaded: base + offset, force: true)
        case 416 where startOffset >= totalSize:
            return
        default:
            throw BiliNativeError.transport("upstream returned \(http.statusCode)")
        }
        if totalSize > 0 && offset < totalSize {
            throw BiliNativeError.transport("short download: got \(offset) of \(totalSize) bytes")
        }
        try await throttleIfNeeded(transferred: transferred, started: started)
    }

    /// Slows a finished transfer down to the configured rate limit. The rate
    /// is applied as a delay after the transfer so a limit change takes effect
    /// on the next request without cancelling anything.
    private func throttleIfNeeded(transferred: Int64, started: Date) async throws {
        let rate = limitBytesPerSec
        guard rate > 0, transferred > 0 else { return }
        let expected = Double(transferred) / Double(rate)
        let elapsed = Date().timeIntervalSince(started)
        let remaining = expected - elapsed
        if remaining > 0 {
            let nanos = UInt64(min(remaining, 60) * 1_000_000_000)
            try await Task.sleep(nanoseconds: nanos)
        }
    }

    private static func appendFile(temporary: URL, to destination: URL, offset: Int64) throws -> Int64 {
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(max(0, offset)))
        let source = try FileHandle(forReadingFrom: temporary)
        defer { try? source.close() }
        var written: Int64 = 0
        while true {
            let chunk = try source.read(upToCount: 256 * 1024) ?? Data()
            if chunk.isEmpty { break }
            try handle.write(contentsOf: chunk)
            written += Int64(chunk.count)
        }
        return written
    }

    private static func replaceFile(temporary: URL, to destination: URL) throws {
        let manager = FileManager.default
        if manager.fileExists(atPath: destination.path) {
            try manager.removeItem(at: destination)
        }
        try manager.moveItem(at: temporary, to: destination)
    }

    private func writeAtomically(_ url: URL, _ data: Data) throws {
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw BiliNativeError.transport("write \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    // MARK: State transitions

    func reportProgress(_ id: String, downloaded: Int64, force: Bool) {
        guard var job = jobs[id], job.status == "downloading" else { return }
        let clamped = job.totalBytes > 0 ? min(downloaded, job.totalBytes) : downloaded
        if job.downloadedBytes == clamped && !force { return }
        job.downloadedBytes = max(0, clamped)
        job.updatedAt = Self.nowMs()
        jobs[id] = job
        let now = Date()
        let shouldEmit = force || now.timeIntervalSince(lastEmit[id] ?? .distantPast) >= 1
        guard shouldEmit else { return }
        lastEmit[id] = now
        persist()
        Task { await emit("download.progress", job) }
    }

    private func finishCancelled(_ id: String) {
        guard var job = jobs[id], job.status != "completed" else { return }
        if job.status == "downloading" {
            job.status = "paused"
            job.updatedAt = Self.nowMs()
            jobs[id] = job
            persist()
            Task { await emit("download.progress", job) }
        }
    }

    private func finishFailed(_ id: String, message: String) {
        guard var job = jobs[id], job.status != "completed" else { return }
        // A resume that arrived while the failing task was winding down asks
        // for another run: keep it queued.
        if job.status == "queued" { return }
        job.status = "failed"
        job.error = message
        job.updatedAt = Self.nowMs()
        jobs[id] = job
        persist()
        Task { await emit("download.failed", job) }
    }

    private func complete(_ id: String) {
        guard var job = jobs[id], job.status != "completed" else { return }
        let now = Self.nowMs()
        job.status = "completed"
        job.error = nil
        job.downloadedBytes = job.totalBytes
        job.finishedAt = now
        job.updatedAt = now
        jobs[id] = job
        persist()
        Task { await emit("download.completed", job) }
    }

    private func emit(_ topic: String, _ job: BiliDownloadJob) async {
        await BiliNativeEventHub.shared.emit(topic, .object(Self.jobObject(job)))
    }

    // MARK: Helpers

    static func fileSize(_ url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard let type = attributes?[.type] as? FileAttributeType, type == .typeRegular else { return 0 }
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func diskSpace(_ dir: URL) -> (free: Int64, total: Int64) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let attributes = try? FileManager.default.attributesOfFileSystem(forPath: dir.path) else {
            return (0, 0)
        }
        let free = (attributes[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        let total = (attributes[.systemSize] as? NSNumber)?.int64Value ?? 0
        return (free, total)
    }

    private static func newID() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 8)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255) }
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func validID(_ id: String) -> Bool {
        guard id.count == 16 else { return false }
        return id.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }
}

private struct PersistedJobs: Codable {
    let jobs: [BiliDownloadJob]
}

// MARK: - Local HLS gateway

/// Serves the downloaded playlists and fMP4 files over loopback HTTP so
/// `AVPlayer` can play a completed download (`/d/<id>/master.m3u8`).
///
/// The playlists use `EXT-X-BYTERANGE` offsets into `video.mp4` / `audio.mp4`
/// (which hold the source bytes from offset 0), so the file responses honour
/// single `Range` requests with 206 answers.
actor BiliDownloadGateway {
    static let shared = BiliDownloadGateway()

    private static let queue = DispatchQueue(label: "com.cloudflypeng.btb.download.gateway")
    private static let allowedFiles: Set<String> = [
        "master.m3u8", "video.m3u8", "audio.m3u8",
        "video-init.mp4", "audio-init.mp4", "video.mp4", "audio.mp4",
    ]
    private static let hlsContentType = "application/vnd.apple.mpegurl"

    private var listener: NWListener?
    private var listenerTask: Task<NWListener, Error>?
    private var baseURL = ""
    private var directory: URL?

    /// The local HLS URL of a completed download, opening the listener lazily.
    func masterURL(jobID: String, directory: URL) async throws -> String {
        self.directory = directory
        let base = try await ensureStarted()
        return base + "/d/" + jobID + "/master.m3u8"
    }

    private func ensureStarted() async throws -> String {
        if listener != nil, !baseURL.isEmpty { return baseURL }
        // Two callers can race here; share one listener creation so no
        // loopback port is leaked.
        if listenerTask == nil {
            listenerTask = makeListener()
        }
        guard let task = listenerTask else {
            throw BiliNativeError.transport("download gateway is unavailable")
        }
        do {
            let ready = try await task.value
            guard let port = ready.port else {
                throw BiliNativeError.transport("download gateway has no port")
            }
            listener = ready
            baseURL = "http://127.0.0.1:\(port.rawValue)"
            listenerTask = nil
            return baseURL
        } catch {
            listenerTask = nil
            throw error
        }
    }

    private nonisolated func makeListener() -> Task<NWListener, Error> {
        Task.detached { () -> NWListener in
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
                host: NWEndpoint.Host("127.0.0.1"),
                port: NWEndpoint.Port(rawValue: 0)!
            )
            let box = BiliGatewayReadyBox()
            let newListener: NWListener
            do {
                newListener = try NWListener(using: parameters)
            } catch {
                throw BiliNativeError.transport("start download gateway: \(error.localizedDescription)")
            }
            newListener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    box.resolve(.success(newListener))
                case .failed(let error):
                    box.resolve(.failure(error))
                case .cancelled:
                    box.resolve(.failure(BiliNativeError.transport("download gateway cancelled")))
                default:
                    break
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                guard let self else {
                    connection.cancel()
                    return
                }
                self.accept(connection)
            }
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<NWListener, Error>) in
                box.setContinuation(continuation)
                newListener.start(queue: Self.queue)
            }
        }
    }

    private nonisolated func accept(_ connection: NWConnection) {
        connection.start(queue: Self.queue)
        Self.readHead(on: connection, buffer: Data(), gateway: self)
    }

    private nonisolated static func readHead(on connection: NWConnection, buffer: Data, gateway: BiliDownloadGateway) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [gateway] content, _, isComplete, error in
            guard error == nil else {
                connection.cancel()
                return
            }
            var next = buffer
            if let content { next.append(content) }
            let separator = Data("\r\n\r\n".utf8)
            guard let range = next.range(of: separator) else {
                if next.count > 64 * 1024 || isComplete {
                    connection.cancel()
                } else {
                    readHead(on: connection, buffer: next, gateway: gateway)
                }
                return
            }
            guard let head = String(data: next[next.startIndex..<range.lowerBound], encoding: .utf8) else {
                connection.cancel()
                return
            }
            let request = BiliDownloadRequest(head: head)
            Task { [weak gateway] in
                guard let gateway else {
                    connection.cancel()
                    return
                }
                await gateway.serve(request, on: connection)
            }
        }
    }

    private func serve(_ request: BiliDownloadRequest, on connection: NWConnection) async {
        let headOnly = request.method == "HEAD"
        guard request.method == "GET" || request.method == "HEAD" else {
            await Self.writeStatus(405, reason: "Method Not Allowed", message: "method not allowed", headOnly: headOnly, on: connection)
            return
        }
        let parts = request.path
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "d", let dir = directory else {
            await Self.writeStatus(404, reason: "Not Found", message: "404 page not found", headOnly: headOnly, on: connection)
            return
        }
        let id = String(parts[1])
        let name = String(parts[2])
        guard BiliDownloadManager.validID(id), Self.allowedFiles.contains(name) else {
            await Self.writeStatus(404, reason: "Not Found", message: "404 page not found", headOnly: headOnly, on: connection)
            return
        }
        let fileURL = dir
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(name, isDirectory: false)
        guard let size = Self.fileSize(fileURL), size > 0 || name.hasSuffix(".m3u8") else {
            await Self.writeStatus(404, reason: "Not Found", message: "404 page not found", headOnly: headOnly, on: connection)
            return
        }
        if name.hasSuffix(".m3u8") {
            guard let data = try? Data(contentsOf: fileURL) else {
                await Self.writeStatus(404, reason: "Not Found", message: "404 page not found", headOnly: headOnly, on: connection)
                return
            }
            await Self.write(data: data, contentType: Self.hlsContentType, headOnly: headOnly, on: connection)
            return
        }

        var start: Int64 = 0
        var end = max(0, size - 1)
        var status = 200
        var reason = "OK"
        var headers: [(String, String)] = [
            ("Content-Type", "video/mp4"),
            ("Accept-Ranges", "bytes"),
            ("Cache-Control", "no-store"),
        ]
        if let rawRange = request.headers["range"] {
            guard let parsed = Self.parseRange(rawRange, size: size) else {
                headers.append(("Content-Range", "bytes */\(size)"))
                await Self.writeStatus(416, reason: "Range Not Satisfiable", message: "range not satisfiable", headOnly: headOnly, on: connection)
                return
            }
            if parsed.start >= size {
                await Self.writeStatus(416, reason: "Range Not Satisfiable", message: "range not satisfiable", headOnly: headOnly, on: connection)
                return
            }
            start = parsed.start
            end = min(parsed.end ?? (size - 1), size - 1)
            status = 206
            reason = "Partial Content"
            headers.append(("Content-Range", "bytes \(start)-\(end)/\(size)"))
        }
        let length = max(0, end - start + 1)
        headers.append(("Content-Length", String(length)))
        headers.append(("Connection", "close"))
        await Self.writeFile(url: fileURL, offset: start, length: length, status: status, reason: reason, headers: headers, headOnly: headOnly, on: connection)
    }

    private nonisolated static func parseRange(_ raw: String, size: Int64) -> (start: Int64, end: Int64?)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("bytes=") else { return nil }
        let spec = trimmed.dropFirst("bytes=".count).split(separator: ",").first.map(String.init) ?? ""
        let bounds = spec.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard bounds.count == 2 else { return nil }
        if bounds[0].isEmpty {
            // suffix range: last N bytes
            guard let suffix = Int64(bounds[1]), suffix > 0 else { return nil }
            let start = max(0, size - suffix)
            return (start, size - 1)
        }
        guard let start = Int64(bounds[0]) else { return nil }
        if bounds[1].isEmpty { return (start, nil) }
        guard let end = Int64(bounds[1]) else { return nil }
        return (start, end)
    }

    private nonisolated static func fileSize(_ url: URL) -> Int64? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            return nil
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    private nonisolated static func write(data: Data, contentType: String, headOnly: Bool, on connection: NWConnection) async {
        var head = "HTTP/1.1 200 OK\r\n"
        head += "Content-Type: \(contentType)\r\n"
        head += "Cache-Control: no-store\r\n"
        head += "Content-Length: \(data.count)\r\n"
        head += "Connection: close\r\n\r\n"
        var payload = Data(head.utf8)
        if !headOnly { payload.append(data) }
        await send(payload, on: connection, closeAfter: true)
    }

    private nonisolated static func writeFile(
        url: URL,
        offset: Int64,
        length: Int64,
        status: Int,
        reason: String,
        headers: [(String, String)],
        headOnly: Bool,
        on connection: NWConnection
    ) async {
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        for (name, value) in headers {
            head += "\(name): \(value)\r\n"
        }
        head += "\r\n"
        guard !headOnly, let handle = try? FileHandle(forReadingFrom: url) else {
            await send(Data(head.utf8), on: connection, closeAfter: true)
            return
        }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: UInt64(max(0, offset)))) != nil else {
            await send(Data(head.utf8), on: connection, closeAfter: true)
            return
        }
        guard await send(Data(head.utf8), on: connection, closeAfter: false) else {
            connection.cancel()
            return
        }
        var remaining = length
        while remaining > 0 {
            let want = Int(min(remaining, 256 * 1024))
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: want)
            } catch {
                break
            }
            guard let chunk, !chunk.isEmpty else { break }
            let ok = await send(chunk, on: connection, closeAfter: false)
            if !ok { break }
            remaining -= Int64(chunk.count)
        }
        connection.cancel()
    }

    private nonisolated static func writeStatus(
        _ status: Int,
        reason: String,
        message: String,
        headOnly: Bool,
        on connection: NWConnection
    ) async {
        let body = Data((message + "\n").utf8)
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        head += "Content-Type: text/plain; charset=utf-8\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Connection: close\r\n\r\n"
        var payload = Data(head.utf8)
        if !headOnly { payload.append(body) }
        await send(payload, on: connection, closeAfter: true)
    }

    @discardableResult
    private nonisolated static func send(_ data: Data, on connection: NWConnection, closeAfter: Bool) async -> Bool {
        let chunkSize = 256 * 1024
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            let chunk = data[offset..<end]
            let sent = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                connection.send(content: chunk, completion: .contentProcessed { error in
                    continuation.resume(returning: error == nil)
                })
            }
            if !sent { return false }
            offset = end
        }
        if closeAfter { connection.cancel() }
        return true
    }
}

private struct BiliDownloadRequest {
    let method: String
    let path: String
    let headers: [String: String]

    init(head: String) {
        let lines = head.split(separator: "\r\n", omittingEmptySubsequences: false)
        var method = "GET"
        var target = "/"
        if let first = lines.first {
            let tokens = first.split(separator: " ")
            if tokens.count >= 2 {
                method = String(tokens[0]).uppercased()
                target = String(tokens[1])
            }
        }
        var parsedHeaders: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            parsedHeaders[name] = value
        }
        if target.contains("://"), let components = URLComponents(string: target) {
            path = components.path
        } else if let question = target.firstIndex(of: "?") {
            path = String(target[..<question]).removingPercentEncoding ?? String(target[..<question])
        } else {
            path = target.removingPercentEncoding ?? target
        }
        self.method = method
        self.headers = parsedHeaders
    }
}

/// Settles the listener-ready continuation exactly once.
private final class BiliGatewayReadyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<NWListener, Error>?

    func setContinuation(_ continuation: CheckedContinuation<NWListener, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func resolve(_ result: Result<NWListener, Error>) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(with: result)
    }
}

// MARK: - Native service RPC handlers

extension BiliNativeService {
    /// `download.start`: queues one download and returns the job view right
    /// away, the way the Go handler does before resolution finishes.
    func downloadStart(_ p: BiliParams) async throws -> JSONValue {
        let bvid = p.string("bvid").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bvid.isEmpty else {
            throw BiliNativeError.transport("bvid is required")
        }
        var cid = p.id("cid") ?? 0
        if cid <= 0 {
            cid = try await resolveDownloadCID(bvid: bvid, page: p.int("page", default: 1))
        }
        let spec = BiliDownloadSpec(
            bvid: bvid,
            cid: cid,
            title: p.string("title"),
            cover: p.string("cover"),
            owner: p.string("owner"),
            qn: Int(p.int("qn", default: 80)),
            codec: p.string("codec", default: "hevc"),
            audioID: Int(p.int("audio_id", default: 0)),
            durationMS: p.int("duration_ms", default: 0)
        )
        let job: BiliDownloadJob
        do {
            job = try await downloads.start(spec)
        } catch let error as BiliNativeError {
            throw error
        } catch {
            throw BiliNativeError.transport(error.localizedDescription)
        }
        return await downloads.view(job)
    }

    /// `download.list`: jobs newest first plus disk usage.
    func downloadList(_ p: BiliParams) async throws -> JSONValue {
        await downloads.listView()
    }

    /// `download.status`: one job by id.
    func downloadStatus(_ p: BiliParams) async throws -> JSONValue {
        let id = try downloadParamID(p)
        return try await downloads.view(jobID: id)
    }

    /// `download.pause`.
    func downloadPause(_ p: BiliParams) async throws -> JSONValue {
        let id = try downloadParamID(p)
        let job = try await downloads.pause(id)
        return await downloads.view(job)
    }

    /// `download.resume`.
    func downloadResume(_ p: BiliParams) async throws -> JSONValue {
        let id = try downloadParamID(p)
        let job = try await downloads.resume(id)
        return await downloads.view(job)
    }

    /// `download.remove`.
    func downloadRemove(_ p: BiliParams) async throws -> JSONValue {
        let id = try downloadParamID(p)
        try await downloads.remove(id)
        return .object(["removed": .bool(true)])
    }

    /// `download.url`: the local HLS URL of a completed download.
    func downloadURL(_ p: BiliParams) async throws -> JSONValue {
        let id = try downloadParamID(p)
        return try await downloads.urlView(id)
    }

    /// `download.config`: reads and updates the concurrency and rate limit.
    func downloadConfig(_ p: BiliParams) async throws -> JSONValue {
        let concurrency: Int64? = p.has("concurrency") ? p.int("concurrency", default: 1) : nil
        let limit: Int64? = p.has("limit_kbps") ? max(p.int("limit_kbps", default: 0), 0) : nil
        await downloads.setConfig(concurrency: concurrency, limitKbps: limit)
        return await downloads.configView()
    }

    private func downloadParamID(_ p: BiliParams) throws -> String {
        let id = p.string("id").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else {
            throw BiliNativeError.transport("id is required")
        }
        return id
    }

    /// `resolveStreamCID`: the cid of one page of a video.
    private func resolveDownloadCID(bvid: String, page: Int64) async throws -> Int64 {
        let result = try await client.call(endpoint: "videoIntro", method: "GET", query: ["bvid": [bvid]])
        let code = BiliNativeService.code(result)
        guard code == 0 else {
            let message = result.objectValue?["message"]?.stringValue ?? ""
            throw BiliNativeError.transport("resolve bvid \(bvid): \(message) (code \(code))")
        }
        guard case .object(let root) = result,
              case .object(let data)? = root["data"] else {
            throw BiliNativeError.transport("resolve bvid \(bvid): no cid in response")
        }
        let pageNo = max(1, Int(page))
        if case .array(let pages)? = data["pages"], pageNo <= pages.count,
           case .object(let pageMap) = pages[pageNo - 1],
           let cid = BiliNativeService.number(pageMap["cid"]), cid > 0 {
            return cid
        }
        if let cid = BiliNativeService.number(data["cid"]), cid > 0 {
            return cid
        }
        throw BiliNativeError.transport("resolve bvid \(bvid): no cid in response")
    }
}
