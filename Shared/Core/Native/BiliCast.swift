import Foundation
import Darwin

// MARK: - Model

/// A DLNA media renderer discovered over SSDP (mirror of `cast.Device`).
struct BiliCastDevice: Sendable {
    var id: String
    var name: String
    var model: String
    var manufacturer: String
    var host: String
    var location: String
    var avTransportURL: String
    var renderingControlURL: String

    /// The wire shape the Go core returns, with the same `omitempty` fields.
    func json() -> JSONValue {
        var out: [String: JSONValue] = [
            "id": .string(id),
            "name": .string(name),
            "host": .string(host),
            "location": .string(location),
            "av_transport_url": .string(avTransportURL),
        ]
        if !model.isEmpty { out["model"] = .string(model) }
        if !manufacturer.isEmpty { out["manufacturer"] = .string(manufacturer) }
        if !renderingControlURL.isEmpty { out["rendering_control_url"] = .string(renderingControlURL) }
        return .object(out)
    }
}

/// One active cast session. Mirrors the fields `cast.status` reports.
struct BiliCastSession: Sendable {
    let device: BiliCastDevice
    let kind: String
    let mode: String
    let title: String
    let sessionID: String
    let playbackURL: String
    let startedAt: Int64
}

/// A DLNA control error, carrying the same text the Go core would produce.
struct BiliCastError: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

// MARK: - DLNA / UPnP

/// Plain UPnP SOAP client and SSDP discovery, mirroring `bbcore/internal/cast`.
///
/// Discovery opens a real UDP socket (unconnected, so multicast replies from
/// any renderer are received), sends an M-SEARCH for MediaRenderers every
/// 700 ms and collects the `LOCATION` headers that answer. Device descriptions
/// are fetched over `URLSession` and the renderer is driven with SOAP actions
/// over `URLSession` as well.
enum BiliCast {
    static let mediaRendererType = "urn:schemas-upnp-org:device:MediaRenderer:1"
    static let avTransportType = "urn:schemas-upnp-org:service:AVTransport:1"
    static let renderingControlType = "urn:schemas-upnp-org:service:RenderingControl:1"
    static let ssdpHost = "239.255.255.250"
    static let ssdpPort: UInt16 = 1900

    /// `URLSession` has no IP-literal restriction, but it must not send
    /// cookies or cache descriptions.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: configuration)
    }()

    // MARK: Discover

    /// `cast.Discover`: sends an SSDP M-SEARCH and returns the renderers whose
    /// description exposes an AVTransport service, deduplicated by UDN.
    static func discover(timeout: TimeInterval) async throws -> [BiliCastDevice] {
        let budget = timeout > 0 ? timeout : 3
        let locations = try await ssdpLocations(timeout: budget)
        if locations.isEmpty { return [] }
        return await fetchDevices(locations: locations)
    }

    /// `ssdpLocation`: the first `LOCATION:` header of an SSDP reply.
    static func ssdpLocation(_ message: String) -> String? {
        // In Swift "\r\n" is one grapheme cluster, so splitting a String on
        // "\n" would not see CRLF line ends: normalize first.
        let normalized = message.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let colon = rawLine.firstIndex(of: ":") else { continue }
            let key = rawLine[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
            guard key.lowercased() == "location" else { continue }
            let value = rawLine[rawLine.index(after: colon)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { return value }
        }
        return nil
    }

    /// The blocking socket part of discovery, run off the cooperative pool.
    private static func ssdpLocations(timeout: TimeInterval) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try searchSSDP(timeout: timeout))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func searchSSDP(timeout: TimeInterval) throws -> [String] {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else {
            throw BiliNativeError.transport("open SSDP socket: \(String(cString: strerror(errno)))")
        }
        defer { close(fd) }

        var local = sockaddr_in()
        local.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        local.sin_family = sa_family_t(AF_INET)
        local.sin_port = 0
        local.sin_addr = in_addr(s_addr: INADDR_ANY)
        let bound = withUnsafePointer(to: &local) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(fd, address, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else {
            throw BiliNativeError.transport("bind SSDP socket: \(String(cString: strerror(errno)))")
        }

        var target = sockaddr_in()
        target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = ssdpPort.bigEndian
        target.sin_addr = in_addr(s_addr: inet_addr(ssdpHost))

        let request = [
            "M-SEARCH * HTTP/1.1",
            "HOST: \(ssdpHost):\(ssdpPort)",
            "MAN: \"ssdp:discover\"",
            "MX: 3",
            "ST: \(mediaRendererType)",
            "", "",
        ].joined(separator: "\r\n")
        let datagram = Array(request.utf8)

        let deadline = Date().addingTimeInterval(timeout)
        var nextSend = Date.distantPast
        var seen = Set<String>()
        var locations: [String] = []
        var buffer = [UInt8](repeating: 0, count: 4096)

        while Date() < deadline {
            if Date() >= nextSend {
                _ = withUnsafePointer(to: &target) { pointer -> Int in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                        sendto(fd, datagram, datagram.count, 0, address, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
                nextSend = Date().addingTimeInterval(0.7)
            }
            let remaining = max(0, min(250, deadline.timeIntervalSinceNow * 1000))
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, Int32(remaining))
            guard ready > 0 else { continue }
            let received = recv(fd, &buffer, buffer.count, 0)
            guard received > 0 else { continue }
            let message = String(decoding: buffer[0..<received], as: UTF8.self)
            if let location = ssdpLocation(message), seen.insert(location).inserted {
                locations.append(location)
            }
        }
        return locations
    }

    private static func fetchDevices(locations: [String]) async -> [BiliCastDevice] {
        var fetched: [BiliCastDevice] = []
        await withTaskGroup(of: BiliCastDevice?.self) { group in
            for location in locations {
                group.addTask {
                    try? await fetchDevice(location: location)
                }
            }
            for await device in group {
                if let device { fetched.append(device) }
            }
        }

        // Duplicate UDNs collapse into one device; the first to answer keeps
        // its control URL, the richer description wins for name/model.
        var order: [String] = []
        var byID: [String: BiliCastDevice] = [:]
        for device in fetched {
            if var existing = byID[device.id] {
                if device.name.count > existing.name.count {
                    existing.name = device.name
                }
                if existing.model.isEmpty {
                    existing.model = device.model
                }
                byID[device.id] = existing
                continue
            }
            byID[device.id] = device
            order.append(device.id)
        }

        let devices = order.compactMap { byID[$0] }
        return devices.sorted { lhs, rhs in
            let lip = isBilibili(lhs)
            let rip = isBilibili(rhs)
            if lip != rip { return lip }
            return lhs.name < rhs.name
        }
    }

    private static func isBilibili(_ device: BiliCastDevice) -> Bool {
        let combined = (device.model + " " + device.name).lowercased()
        return combined.contains("bilibili")
            || device.manufacturer.contains("Bilibili")
            || device.name.contains("小电视")
    }

    private static func fetchDevice(location: String) async throws -> BiliCastDevice {
        guard let url = URL(string: location) else {
            throw BiliCastError("invalid description URL \(location)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw BiliCastError("description \(location) returned an invalid response")
        }
        guard http.statusCode == 200 else {
            throw BiliCastError("description \(location) returned \(http.statusCode)")
        }
        return try parseDescription(location: location, data: data.prefix(512 << 10))
    }

    /// `parseDescription`: turns one device description document into a
    /// renderer when it is a MediaRenderer exposing AVTransport.
    static func parseDescription(location: String, data: Data) throws -> BiliCastDevice {
        let parser = BiliDescriptionParser()
        let document = XMLParser(data: data)
        document.delegate = parser
        document.shouldProcessNamespaces = false
        document.shouldResolveExternalEntities = false
        guard document.parse(), let parsed = parser.parsed else {
            throw BiliCastError("decode device description: \(parser.errorText ?? "invalid XML")")
        }
        guard parsed.deviceType.contains("MediaRenderer") else {
            throw BiliCastError("device \"\(parsed.friendlyName)\" is not a media renderer")
        }

        var base = location
        let urlBase = parsed.urlBase.trimmingCharacters(in: .whitespacesAndNewlines)
        if !urlBase.isEmpty { base = urlBase }

        var controlURL = ""
        var renderingURL = ""
        for service in parsed.services {
            if service.serviceType.hasPrefix(avTransportType) {
                if controlURL.isEmpty {
                    controlURL = resolveURL(base: base, location: location, raw: service.controlURL)
                }
            } else if service.serviceType.hasPrefix(renderingControlType) {
                if renderingURL.isEmpty {
                    renderingURL = resolveURL(base: base, location: location, raw: service.controlURL)
                }
            }
        }
        guard !controlURL.isEmpty else {
            throw BiliCastError("device \"\(parsed.friendlyName)\" has no AVTransport service")
        }

        guard let parsedLocation = URL(string: location) else {
            throw BiliCastError("invalid description URL \(location)")
        }
        var id = parsed.udn.trimmingCharacters(in: .whitespacesAndNewlines)
        if id.isEmpty { id = location }
        var name = parsed.friendlyName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = parsedLocation.host ?? "" }
        let model = firstNonEmpty(parsed.modelDescription, parsed.modelName)
        return BiliCastDevice(
            id: id,
            name: name,
            model: model,
            manufacturer: parsed.manufacturer.trimmingCharacters(in: .whitespacesAndNewlines),
            host: parsedLocation.host ?? "",
            location: location,
            avTransportURL: controlURL,
            renderingControlURL: renderingURL
        )
    }

    /// `resolveURL`: resolves a service control URL against `URLBase` (or the
    /// description URL) the way Go's `url.ResolveReference` does.
    static func resolveURL(base: String, location: String, raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard let relative = URL(string: trimmed) else { return "" }
        if relative.scheme != nil {
            return relative.absoluteString
        }
        var baseText = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if baseText.isEmpty { baseText = location }
        guard var components = URLComponents(string: baseText) else {
            guard let fallback = URL(string: location), var fallbackComponents = URLComponents(url: fallback, resolvingAgainstBaseURL: false) else {
                return ""
            }
            if !fallbackComponents.path.hasSuffix("/") && !fallbackComponents.path.isEmpty {
                fallbackComponents.path += "/"
            }
            guard let resolved = fallbackComponents.url else { return "" }
            return URL(string: trimmed, relativeTo: resolved)?.absoluteString ?? ""
        }
        if !components.path.hasSuffix("/") && !components.path.isEmpty {
            components.path += "/"
        }
        guard let resolvedBase = components.url else { return "" }
        return URL(string: trimmed, relativeTo: resolvedBase)?.absoluteString ?? ""
    }

    private static func firstNonEmpty(_ values: String...) -> String {
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }

    // MARK: DIDL-Lite metadata

    /// `cast.VideoMetadata`: the DIDL-Lite document renderers expect next to a
    /// media URL.
    static func videoMetadata(title rawTitle: String, mediaURL: String, mimeType rawMime: String) -> String {
        var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { title = "视频" }
        var mimeType = rawMime.trimmingCharacters(in: .whitespacesAndNewlines)
        if mimeType.isEmpty { mimeType = "application/vnd.apple.mpegurl" }
        var builder = ""
        builder += "<DIDL-Lite xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\" "
        builder += "xmlns:dc=\"http://purl.org/dc/elements/1.1/\" "
        builder += "xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\">"
        builder += "<item id=\"0\" parentID=\"-1\" restricted=\"1\">"
        builder += "<dc:title>\(escapeXML(title))</dc:title>"
        builder += "<upnp:class>object.item.videoItem</upnp:class>"
        builder += "<res protocolInfo=\"http-get:*:\(escapeXML(mimeType)):*\">"
        builder += escapeXML(mediaURL)
        builder += "</res></item></DIDL-Lite>"
        return builder
    }

    /// `xml.EscapeText`: the five XML entries plus the whitespace control
    /// characters Go escapes as numeric references.
    static func escapeXML(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&#34;"
            case "'": out += "&#39;"
            case "\t": out += "&#x9;"
            case "\n": out += "&#xA;"
            case "\r": out += "&#xD;"
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    // MARK: AVTransport control

    /// `cast.SetAVTransportURI`: points the renderer at a media URL.
    static func setAVTransportURI(controlURL: String, mediaURL: String, metadata: String) async throws {
        let body = "<InstanceID>0</InstanceID><CurrentURI>\(escapeXML(mediaURL))</CurrentURI>"
            + "<CurrentURIMetaData>\(escapeXML(metadata))</CurrentURIMetaData>"
        _ = try await soapAction(controlURL: controlURL, serviceType: avTransportType, action: "SetAVTransportURI", body: body)
    }

    /// `cast.Play`.
    static func play(controlURL: String) async throws {
        _ = try await soapAction(
            controlURL: controlURL,
            serviceType: avTransportType,
            action: "Play",
            body: "<InstanceID>0</InstanceID><Speed>1</Speed>"
        )
    }

    /// `cast.Pause`.
    static func pause(controlURL: String) async throws {
        _ = try await soapAction(
            controlURL: controlURL,
            serviceType: avTransportType,
            action: "Pause",
            body: "<InstanceID>0</InstanceID>"
        )
    }

    /// `cast.Stop`.
    static func stop(controlURL: String) async throws {
        _ = try await soapAction(
            controlURL: controlURL,
            serviceType: avTransportType,
            action: "Stop",
            body: "<InstanceID>0</InstanceID>"
        )
    }

    /// `cast.Seek`: moves playback to an absolute position in REL_TIME.
    static func seek(controlURL: String, position: TimeInterval) async throws {
        let clamped = max(0, position)
        _ = try await soapAction(
            controlURL: controlURL,
            serviceType: avTransportType,
            action: "Seek",
            body: "<InstanceID>0</InstanceID><Unit>REL_TIME</Unit><Target>\(formatSeekTime(clamped))</Target>"
        )
    }

    /// `cast.TransportInfo`: the transport state (`PLAYING`, `STOPPED`, …) and
    /// status (`OK` or `ERROR_OCCURRED`).
    static func transportInfo(controlURL: String) async throws -> (state: String, status: String) {
        let payload = try await soapAction(
            controlURL: controlURL,
            serviceType: avTransportType,
            action: "GetTransportInfo",
            body: "<InstanceID>0</InstanceID>"
        )
        return (
            state: xmlField(payload, name: "CurrentTransportState"),
            status: xmlField(payload, name: "CurrentTransportStatus")
        )
    }

    /// `formatSeekTime`: `HH:MM:SS`.
    static func formatSeekTime(_ position: TimeInterval) -> String {
        let total = max(0, Int64(position))
        return String(format: "%02d:%02d:%02d", total / 3600, total % 3600 / 60, total % 60)
    }

    /// `soapAction`: posts one SOAP envelope and turns a non-200 answer into
    /// the same `action failed: description (code N)` text the Go core uses.
    static func soapAction(
        controlURL: String,
        serviceType: String,
        action: String,
        body: String,
        timeout: TimeInterval = 8
    ) async throws -> Data {
        let trimmed = controlURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw BiliCastError("renderer control URL is empty")
        }
        guard let url = URL(string: trimmed) else {
            throw BiliCastError("invalid control URL: \(trimmed)")
        }
        var envelope = "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
        envelope += "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" "
        envelope += "s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body>"
        envelope += "<u:\(action) xmlns:u=\"\(serviceType)\">"
        envelope += body
        envelope += "</u:\(action)></s:Body></s:Envelope>"

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data(envelope.utf8)
        request.timeoutInterval = timeout
        request.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        request.setValue("\"\(serviceType)#\(action)\"", forHTTPHeaderField: "SOAPAction")
        request.setValue("BTB/1.0 UPnP/1.0 DLNADOC/1.50", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw BiliCastError("\(action) returned an invalid response")
        }
        let payload = data.prefix(256 << 10)
        guard http.statusCode == 200 else {
            let code = xmlField(Data(payload), name: "errorCode")
            let description = xmlField(Data(payload), name: "errorDescription")
            if !code.isEmpty {
                throw BiliCastError("\(action) failed: \(description) (code \(code))")
            }
            throw BiliCastError("\(action) returned \(http.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: http.statusCode))")
        }
        return Data(payload)
    }

    /// `xmlField`: the trimmed text of the first element with the given local
    /// name, regardless of namespace prefix.
    static func xmlField(_ data: Data, name: String) -> String {
        let collector = BiliXMLFieldCollector(target: name)
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        // A match aborts parsing, so `parse()` answers false even though the
        // value was collected.
        _ = parser.parse()
        return collector.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - XML parsing

/// The subset of a UPnP device description the cast code needs.
private struct BiliDescriptionDocument {
    var urlBase = ""
    var deviceType = ""
    var friendlyName = ""
    var manufacturer = ""
    var modelName = ""
    var modelDescription = ""
    var udn = ""
    var services: [(serviceType: String, controlURL: String)] = []
}

private final class BiliDescriptionParser: NSObject, XMLParserDelegate {
    var parsed: BiliDescriptionDocument?
    var errorText: String?

    private var document = BiliDescriptionDocument()
    private var path: [String] = []
    private var currentService: (serviceType: String, controlURL: String)?
    private var text = ""
    private var captureDepth: Int?

    private static func localName(_ name: String) -> String {
        if let colon = name.lastIndex(of: ":") {
            return String(name[name.index(after: colon)...])
        }
        return name
    }

    private var currentPath: String {
        path.map(Self.localName).joined(separator: "/")
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        path.append(elementName)
        if captureDepth != nil {
            // Nested markup inside a captured field is rare; keep its text.
            return
        }
        if currentPath == "root/device/serviceList/service" {
            currentService = (serviceType: "", controlURL: "")
        }
        switch currentPath {
        case "root/URLBase",
             "root/device/deviceType",
             "root/device/friendlyName",
             "root/device/manufacturer",
             "root/device/modelName",
             "root/device/modelDescription",
             "root/device/UDN",
             "root/device/serviceList/service/serviceType",
             "root/device/serviceList/service/controlURL":
            captureDepth = path.count
            text = ""
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard captureDepth != nil else { return }
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard captureDepth != nil, let decoded = String(data: CDATABlock, encoding: .utf8) else { return }
        text += decoded
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let finished = currentPath
        defer { path.removeLast() }
        if let depth = captureDepth, path.count == depth, finished.hasPrefix("root/") {
            captureDepth = nil
            let value = text
            text = ""
            switch finished {
            case "root/URLBase":
                document.urlBase = value
            case "root/device/deviceType":
                document.deviceType = value
            case "root/device/friendlyName":
                document.friendlyName = value
            case "root/device/manufacturer":
                document.manufacturer = value
            case "root/device/modelName":
                document.modelName = value
            case "root/device/modelDescription":
                document.modelDescription = value
            case "root/device/UDN":
                document.udn = value
            case "root/device/serviceList/service/serviceType":
                currentService?.serviceType = value.trimmingCharacters(in: .whitespacesAndNewlines)
            case "root/device/serviceList/service/controlURL":
                currentService?.controlURL = value.trimmingCharacters(in: .whitespacesAndNewlines)
            default:
                break
            }
            return
        }
        if finished == "root/device/serviceList/service", let service = currentService {
            document.services.append(service)
            currentService = nil
        }
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        errorText = parseError.localizedDescription
    }

    func parserDidEndDocument(_ parser: XMLParser) {
        parsed = document
    }
}

/// `xmlField`: stops at the first element with the target local name.
private final class BiliXMLFieldCollector: NSObject, XMLParserDelegate {
    private let target: String
    private var depth = 0
    private var capturing = false
    private var done = false
    var value = ""

    init(target: String) {
        self.target = target
    }

    private static func localName(_ name: String) -> String {
        if let colon = name.lastIndex(of: ":") {
            return String(name[name.index(after: colon)...])
        }
        return name
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if done { return }
        if capturing {
            depth += 1
            return
        }
        guard Self.localName(elementName) == target else { return }
        capturing = true
        depth = 1
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturing { value += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard capturing, !done else { return }
        depth -= 1
        if depth <= 0 {
            capturing = false
            done = true
            parser.abortParsing()
        }
    }
}

// MARK: - Control URL validation

/// `lanControlURL`: accepts only renderer control endpoints on private,
/// link-local or CGNAT addresses so `cast.play` cannot become an arbitrary
/// HTTP POST client.
enum BiliCastControlURL {
    struct Validated {
        let url: URL
        let host: String
    }

    static func validate(_ raw: String) throws -> Validated {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URLComponents(string: trimmed), let url = parsed.url else {
            throw BiliNativeError.transport("invalid control URL: malformed URL")
        }
        let scheme = (parsed.scheme ?? "").lowercased()
        guard scheme == "http" || scheme == "https" else {
            throw BiliNativeError.transport("control URL must be http or https")
        }
        guard let host = parsed.host, !host.isEmpty else {
            throw BiliNativeError.transport("control URL host must be an IP address")
        }
        guard let address = IPv4Address(host) else {
            // IPv6 literals: only private (fc00::/7) and link-local (fe80::/10).
            if let v6 = IPv6Bytes(host) {
                guard isPrivateIPv6(v6) || isLinkLocalIPv6(v6) else {
                    throw BiliNativeError.transport("control URL host must be on the local network")
                }
                return Validated(url: url, host: host)
            }
            throw BiliNativeError.transport("control URL host must be an IP address")
        }
        guard isAllowedIPv4(address) else {
            throw BiliNativeError.transport("control URL host must be on the local network")
        }
        return Validated(url: url, host: host)
    }

    private struct IPv4Address {
        let octets: (UInt8, UInt8, UInt8, UInt8)

        init?(_ text: String) {
            let parts = text.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 4 else { return nil }
            var values: [UInt8] = []
            for part in parts {
                guard let value = UInt8(part), part.allSatisfy({ $0.isNumber }) else { return nil }
                values.append(value)
            }
            octets = (values[0], values[1], values[2], values[3])
        }
    }

    private static func isAllowedIPv4(_ address: IPv4Address) -> Bool {
        let a = address.octets.0
        let b = address.octets.1
        // loopback, unspecified, multicast and the 224.0.0.0/4 multicast range
        if a == 0 || a == 127 || a >= 224 { return false }
        if a == 10 { return true }                       // 10.0.0.0/8
        if a == 172 && (16...31).contains(b) { return true } // 172.16.0.0/12
        if a == 192 && b == 168 { return true }          // 192.168.0.0/16
        if a == 169 && b == 254 { return true }          // 169.254.0.0/16
        if a == 100 && (b & 0xc0) == 64 { return true }  // 100.64.0.0/10 CGNAT
        return false
    }

    private static func IPv6Bytes(_ text: String) -> [UInt8]? {
        let host = text.hasPrefix("[") && text.hasSuffix("]")
            ? String(text.dropFirst().dropLast())
            : text
        guard host.contains(":"), !host.contains("%") else { return nil }
        var address = in6_addr()
        guard inet_pton(AF_INET6, host, &address) == 1 else { return nil }
        return withUnsafeBytes(of: &address) { Array($0) }
    }

    private static func isPrivateIPv6(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 16 else { return false }
        return (bytes[0] & 0xfe) == 0xfc // fc00::/7
    }

    private static func isLinkLocalIPv6(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 16 else { return false }
        return bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80 // fe80::/10
    }
}

// MARK: - Native service RPC handlers

extension BiliNativeService {
    /// `cast.discover`: SSDP discovery for DLNA renderers.
    func castDiscover(_ p: BiliParams) async throws -> JSONValue {
        var timeoutMs = p.int("timeout_ms", default: 3000)
        if timeoutMs < 800 { timeoutMs = 800 }
        if timeoutMs > 8000 { timeoutMs = 8000 }
        do {
            let devices = try await BiliCast.discover(timeout: Double(timeoutMs) / 1000)
            return .object(["devices": .array(devices.map { $0.json() })])
        } catch let error as BiliNativeError {
            throw error
        } catch {
            throw BiliNativeError.transport("discover cast devices: \(error.localizedDescription)")
        }
    }

    /// `cast.play`: casts UGC videos straight to a renderer. PGC episodes,
    /// live rooms and proxy mode need the Go core's LAN stream gateway, so they
    /// raise `needsEmbeddedCore` and the transport hands them to the embedded
    /// core.
    func castPlay(_ p: BiliParams) async throws -> JSONValue {
        let controlURL = p.string("control_url").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !controlURL.isEmpty else {
            throw BiliNativeError.transport("control_url is required")
        }
        let validated: BiliCastControlURL.Validated
        do {
            validated = try BiliCastControlURL.validate(controlURL)
        } catch {
            throw BiliNativeError.transport(error.localizedDescription)
        }
        let host = validated.host

        let bvid = p.string("bvid").trimmingCharacters(in: .whitespacesAndNewlines)
        let roomID = p.id("room_id") ?? 0
        let seasonID = p.id("season_id") ?? 0
        let epID = p.id("ep_id") ?? 0
        let kind: String
        if roomID > 0 {
            kind = "live"
        } else if !bvid.isEmpty {
            kind = "video"
        } else if seasonID > 0 || epID > 0 {
            kind = "pgc"
        } else {
            throw BiliNativeError.transport("bvid, season_id, ep_id or room_id is required")
        }

        var mode = p.string("mode").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if mode != "proxy" && mode != "direct" { mode = "auto" }
        var title = p.string("title").trimmingCharacters(in: .whitespacesAndNewlines)

        if kind != "video" {
            if mode == "direct" {
                throw BiliNativeError.transport("direct casting only supports UGC videos")
            }
            // PGC and live play through the Go core's LAN stream gateway.
            throw BiliNativeError.needsEmbeddedCore("cast.play \(kind) 需要内嵌核心的流网关")
        }
        if mode == "proxy" {
            throw BiliNativeError.needsEmbeddedCore("cast.play proxy 模式需要内嵌核心的流网关")
        }

        // A new cast replaces the old one; stop it first so a failure never
        // leaves an orphaned renderer playing.
        await clearNativeCastSession(remote: true)

        let mediaURL: String
        do {
            mediaURL = try await resolveDirectCastURL(p, bvid: bvid)
        } catch let error as BiliNativeError {
            throw error
        } catch {
            // Auto mode leaves proxy resolution to the embedded core.
            if mode == "direct" {
                throw error
            }
            throw BiliNativeError.needsEmbeddedCore("cast.play 直链解析失败: \(error.localizedDescription)")
        }
        if title.isEmpty { title = "B站视频" }

        let deviceID = p.string("device_id").trimmingCharacters(in: .whitespacesAndNewlines)
        var deviceName = p.string("device_name").trimmingCharacters(in: .whitespacesAndNewlines)
        if deviceName.isEmpty { deviceName = host }
        let device = BiliCastDevice(
            id: deviceID,
            name: deviceName,
            model: "",
            manufacturer: "",
            host: host,
            location: "",
            avTransportURL: controlURL,
            renderingControlURL: ""
        )

        let metadata = BiliCast.videoMetadata(title: title, mediaURL: mediaURL, mimeType: "video/mp4")
        do {
            try await BiliCast.setAVTransportURI(controlURL: controlURL, mediaURL: mediaURL, metadata: metadata)
        } catch {
            throw BiliNativeError.transport("电视拒绝播放: \(error.localizedDescription)")
        }
        let position = p.int("position_ms", default: 0)
        if position > 1000 {
            _ = try? await BiliCast.seek(controlURL: controlURL, position: TimeInterval(position) / 1000)
        }
        do {
            try await BiliCast.play(controlURL: controlURL)
        } catch {
            _ = try? await BiliCast.stop(controlURL: controlURL)
            throw BiliNativeError.transport("电视无法开始播放: \(error.localizedDescription)")
        }

        let startedAt = Int64(Date().timeIntervalSince1970)
        let session = BiliCastSession(
            device: device,
            kind: kind,
            mode: "direct",
            title: title,
            sessionID: "",
            playbackURL: mediaURL,
            startedAt: startedAt
        )
        activeCastSession = session

        return .object([
            "playing": .bool(true),
            "mode": .string("direct"),
            "kind": .string(kind),
            "title": .string(title),
            "device": device.json(),
            "started_at": .integer(startedAt),
        ])
    }

    /// `cast.stop`: halts the renderer driven by the native core. When the
    /// active session belongs to the embedded core (proxy mode), the call goes
    /// back to Go.
    func castStop(_ p: BiliParams) async throws -> JSONValue {
        guard let previous = activeCastSession else {
            throw BiliNativeError.needsEmbeddedCore("cast.stop 没有本地投屏会话，交由内嵌核心处理")
        }
        activeCastSession = nil
        _ = try? await BiliCast.stop(controlURL: previous.device.avTransportURL)
        return .object(["stopped": .bool(true)])
    }

    /// `cast.status`: describes the native cast session, or defers to the
    /// embedded core when the session was started there.
    func castStatus(_ p: BiliParams) async throws -> JSONValue {
        guard let active = activeCastSession else {
            throw BiliNativeError.needsEmbeddedCore("cast.status 没有本地投屏会话，交由内嵌核心处理")
        }
        return .object([
            "active": .bool(true),
            "mode": .string(active.mode),
            "kind": .string(active.kind),
            "title": .string(active.title),
            "device": active.device.json(),
            "started_at": .integer(active.startedAt),
        ])
    }

    /// `clearCastSession(remote:)` from the Go service: drops the native
    /// session and asks the renderer to stop.
    @discardableResult
    func clearNativeCastSession(remote: Bool) async -> BiliCastSession? {
        let previous = activeCastSession
        activeCastSession = nil
        guard let previous, remote else { return previous }
        _ = try? await BiliCast.stop(controlURL: previous.device.avTransportURL)
        return previous
    }

    /// `startCastDirect`: resolves a UGC html5 play URL the renderer can pull
    /// on its own (a plain MP4 `durl`, no Referer needed).
    private func resolveDirectCastURL(_ p: BiliParams, bvid: String) async throws -> String {
        var cid = p.id("cid") ?? 0
        if cid <= 0 {
            cid = try await resolveCastCID(bvid: bvid, page: p.int("page", default: 1))
        }
        let query: [String: [String]] = [
            "bvid": [bvid],
            "cid": [String(cid)],
            "qn": [String(p.int("qn", default: 80))],
            "fnval": ["1"],
            "fnver": ["0"],
            "fourk": ["1"],
            "platform": ["html5"],
            "high_quality": ["1"],
            "try_look": ["1"],
        ]
        let result = try await client.call(endpoint: "ugcUrl", method: "GET", query: query)
        let payload: BiliCastDurlPayload
        do {
            payload = try JSONDecoder().decode(BiliCastDurlPayload.self, from: JSONEncoder().encode(result))
        } catch {
            throw BiliNativeError.transport("decode cast playurl: \(error.localizedDescription)")
        }
        guard payload.code == 0, let first = payload.data?.durl.first else {
            let message = payload.message.isEmpty ? "该视频没有可用的直链" : payload.message
            throw BiliNativeError.transport("\(message) (code \(payload.code))")
        }
        let media = first.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !media.isEmpty else {
            throw BiliNativeError.transport("该视频没有可用的直链 (code \(payload.code))")
        }
        return media
    }

    /// `resolveStreamCID`: the cid of one page of a video.
    private func resolveCastCID(bvid: String, page: Int64) async throws -> Int64 {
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

/// The `durl` subset of a `platform=html5` playurl response.
private struct BiliCastDurlPayload: Decodable {
    let code: Int
    let message: String
    let data: Data?

    struct Data: Decodable {
        let durl: [Item]
    }

    struct Item: Decodable {
        let url: String
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try container.decodeIfPresent(Int.self, forKey: .code) ?? 0
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        data = try container.decodeIfPresent(Data.self, forKey: .data)
    }

    enum CodingKeys: String, CodingKey {
        case code, message, data
    }
}
