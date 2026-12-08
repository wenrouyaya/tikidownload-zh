import Foundation

// DropDrive API: https://dropdrive.rip/api-docs
// Control requests are authenticated; data requests must not carry account tokens.
struct DropDriveError: LocalizedError {
    let message: String
    let status: Int?
    let retryAfter: TimeInterval?
    init(_ message: String, status: Int? = nil, retryAfter: TimeInterval? = nil) {
        self.message = message; self.status = status; self.retryAfter = retryAfter
    }
    var errorDescription: String? { message }
}

private final class DropDriveTransferDelegate: NSObject, URLSessionTaskDelegate {
    let progress: (Int64) -> Void
    init(_ progress: @escaping (Int64) -> Void = { _ in }) { self.progress = progress }
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didSendBodyData bytesSent: Int64, totalBytesSent: Int64,
                    totalBytesExpectedToSend: Int64) {
        progress(totalBytesSent)
    }
    // Do not forward account credentials or signed PUT requests through redirects.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

final class DropDriveUploadClient {
    private static let base = URL(string: "https://dropdrive.rip")!
    private let apiSession: URLSession
    private let dataSession: URLSession
    private let temporaryDirectory: URL

    init(configuration: URLSessionConfiguration? = nil, temporaryDirectory: URL? = nil) {
        self.temporaryDirectory = temporaryDirectory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("DropDriveParts", isDirectory: true)
        let api = configuration ?? URLSessionConfiguration.ephemeral
        api.httpAdditionalHeaders = nil
        api.httpShouldSetCookies = false
        api.httpCookieStorage = nil
        api.urlCredentialStorage = nil
        api.timeoutIntervalForRequest = 60
        api.timeoutIntervalForResource = 300
        apiSession = URLSession(configuration: api, delegate: DropDriveTransferDelegate(), delegateQueue: nil)
        let data = configuration ?? URLSessionConfiguration.ephemeral
        data.httpAdditionalHeaders = nil
        data.httpShouldSetCookies = false
        data.httpCookieStorage = nil
        data.urlCredentialStorage = nil
        data.timeoutIntervalForRequest = 120
        data.timeoutIntervalForResource = 7 * 24 * 3600
        dataSession = URLSession(configuration: data, delegate: DropDriveTransferDelegate(), delegateQueue: nil)
    }

    deinit { apiSession.invalidateAndCancel(); dataSession.invalidateAndCancel() }

    private func retryAfter(_ response: HTTPURLResponse) -> TimeInterval? {
        guard let value = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
        if let seconds = Double(value), seconds.isFinite { return max(0, seconds) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss z"
        return f.date(from: value).map { max(0, $0.timeIntervalSinceNow) }
    }

    private func check(_ response: URLResponse, phase: String) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else { throw DropDriveError("DropDrive: respuesta inválida (\(phase)).") }
        guard (200..<300).contains(http.statusCode) else {
            let detail = http.statusCode == 401 ? "账户令牌无效。" : "HTTP \(http.statusCode)"
            throw DropDriveError("DropDrive: \(detail) (\(phase)).", status: http.statusCode, retryAfter: retryAfter(http))
        }
        return http
    }

    private func api(_ path: String, token: String, body: [String: Any]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "/" + path, relativeTo: Self.base)!.absoluteURL)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await apiSession.data(for: request)
        _ = try check(response, phase: path)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["error"] == nil, (json["success"] as? Bool) != false else {
            throw DropDriveError("DropDrive rechazó la operación (\(path)).")
        }
        return json
    }

    private func safeURL(_ raw: String?) throws -> URL {
        guard let raw, let url = URL(string: raw), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else {
            throw DropDriveError("DropDrive 返回了无效的 HTTPS 地址。")
        }
        return url
    }

    private func integer(_ value: Any?) -> Int64? {
        (value as? NSNumber)?.int64Value
    }

    private func partCount(size: Int64, partSize: Int64) -> Int64 {
        size / partSize + (size % partSize == 0 ? 0 : 1)
    }

    // Only one temporary part is created. Never load an entire large file in RAM.
    private func createPart(source: URL, destination: URL, offset: Int64, length: Int64) throws {
        guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: destination.deletingLastPathComponent().path),
              let free = (attrs[.systemFreeSize] as? NSNumber)?.int64Value,
              free >= 512 * 1024 * 1024, length <= free - 512 * 1024 * 1024 else {
            throw DropDriveError("空间不足，无法准备下一个分片。")
        }
        try? FileManager.default.removeItem(at: destination)
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else { throw URLError(.cannotCreateFile) }
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        var coordinationError: NSError?
        var readError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { coordinatedURL in
            do {
                let input = try FileHandle(forReadingFrom: coordinatedURL)
                defer { try? input.close() }
                try input.seek(toOffset: UInt64(offset))
                var remaining = length
                while remaining > 0 {
                    try Task.checkCancellation()
                    guard let data = try input.read(upToCount: Int(min(remaining, 1024 * 1024))), !data.isEmpty else {
                        throw DropDriveError("读取过程中原始文件发生变化或不完整。")
                    }
                    try output.write(contentsOf: data)
                    remaining -= Int64(data.count)
                }
                try output.synchronize()
            } catch { readError = error }
        }
        if let coordinationError { throw coordinationError }
        if let readError { throw readError }
    }

    private func sendPart(url: URL, file: URL, method: String, storage: Bool,
                          progress: @escaping (Int64) -> Void) async throws -> HTTPURLResponse {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpShouldHandleCookies = false
        if storage { request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type") }
        let (_, response) = try await dataSession.upload(for: request, fromFile: file,
                                                         delegate: DropDriveTransferDelegate(progress))
        return try check(response, phase: "分片上传")
    }

    private func retryable(_ error: Error) -> Bool {
        if let e = error as? DropDriveError, let status = e.status {
            return status == 408 || status == 429 || (500...599).contains(status)
        }
        let e = error as NSError
        return e.domain == NSURLErrorDomain && [NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost,
            NSURLErrorNotConnectedToInternet, NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost,
            NSURLErrorDNSLookupFailed].contains(e.code)
    }

    private func retry<T>(retryForbidden: Bool = false, _ operation: () async throws -> T) async throws -> T {
        for attempt in 0..<4 {
            try Task.checkCancellation()
            do { return try await operation() }
            catch {
                guard attempt < 3, retryable(error) || (retryForbidden && (error as? DropDriveError)?.status == 403) else { throw error }
                let server = (error as? DropDriveError)?.retryAfter ?? 0
                // Do not silently shorten a long server-imposed wait.
                if server > 3600 { throw error }
                let delay = max(server, Double(1 << attempt))
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        throw DropDriveError("DropDrive: límite de reintentos.")
    }

    func upload(source: URL, name: String, size: Int64, token: String,
                progress: @escaping (Int64) -> Void) async throws -> URL {
        guard token.count == 16, token.utf8.count == 16,
              !token.contains(where: { $0.isWhitespace || $0.isNewline }), size > 0 else {
            throw DropDriveError("需要你 16 位字符的 DropDrive 账户令牌，以及一个非空文件。")
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: source.path)
        let stagedSize = (attributes[.size] as? NSNumber)?.int64Value
        guard stagedSize == size else { throw DropDriveError("临时文件大小不符合预期。") }
        let config = try await retry { try await self.api("api/config", token: token) }
        if let limit = config["maxFileSizeGB"] as? NSNumber,
           limit.doubleValue > 0, Double(size) > limit.doubleValue * 1024 * 1024 * 1024 {
            throw DropDriveError("文件超出 DropDrive 当前限制。")
        }
        let configured = integer(config["chunkSize"]) ?? 100_000_000
        guard configured > 0 else { throw DropDriveError("分片大小无效。") }
        let initBody: [String: Any] = ["fileName": name, "fileSize": size,
                                      "totalChunks": partCount(size: size, partSize: configured)]
        // Initialization is not documented as idempotent.
        let info = try await api("api/upload/init", token: token, body: initBody)
        guard let id = info["sessionId"] as? String, !id.isEmpty else { throw DropDriveError("DropDrive 未返回会话。") }
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        var directoryValues = URLResourceValues(); directoryValues.isExcludedFromBackup = true
        var mutableTemporaryDirectory = temporaryDirectory
        try? mutableTemporaryDirectory.setResourceValues(directoryValues)
        let partFile = temporaryDirectory.appendingPathComponent(UUID().uuidString + ".dropdrive-part")
        defer { try? FileManager.default.removeItem(at: partFile) }

        if info["uploadBackend"] as? String == "s3" {
            guard let uploadToken = info["uploadToken"] as? String, !uploadToken.isEmpty else {
                throw DropDriveError("DropDrive 未返回上传令牌。")
            }
            let sessionBody: [String: Any] = ["sessionId": id, "uploadToken": uploadToken]
            var completionAttempted = false
            // Keep the S3 session alive even during long direct PUTs.
            let heartbeat = Task {
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 30_000_000_000) } catch { break }
                    if Task.isCancelled { break }
                    _ = try? await self.api("api/upload/s3-heartbeat", token: token, body: sessionBody)
                }
            }
            defer { heartbeat.cancel() }
            do {
                let single = info["uploadMode"] as? String == "single"
                let partSize = single ? size : (integer(info["partSize"]) ?? 0)
                let count = single ? 1 : (integer(info["partCount"]) ?? 0)
                guard partSize > 0, count > 0, count <= 10_000,
                      count == partCount(size: size, partSize: partSize) else {
                    throw DropDriveError("S3 配置不兼容。")
                }
                var entries: [[String: Any]] = []
                var offset: Int64 = 0
                for number in 1...count {
                    try Task.checkCancellation()
                    let length = min(partSize, size - offset)
                    let file: URL
                    if single { file = source }
                    else { try createPart(source: source, destination: partFile, offset: offset, length: length); file = partFile }
                    let start = offset
                    var firstAttempt = true
                    let tag: String = try await retry(retryForbidden: true) {
                        try Task.checkCancellation()
                        progress(start)
                        let url: URL
                        if single && firstAttempt {
                            url = try self.safeURL(info["uploadUrl"] as? String)
                        } else {
                            var body = sessionBody; body["partNumber"] = number
                            let signed = try await self.api("api/upload/s3-part", token: token, body: body)
                            url = try self.safeURL(signed["url"] as? String)
                        }
                        firstAttempt = false
                        let response = try await self.sendPart(url: url, file: file, method: "PUT", storage: false) { sent in
                            progress(start + min(length, max(0, sent)))
                        }
                        guard let etag = response.value(forHTTPHeaderField: "ETag"), !etag.isEmpty else {
                            throw DropDriveError("S3 未返回分片的 ETag。")
                        }
                        return etag
                    }
                    entries.append(["PartNumber": number, "ETag": tag])
                    offset += length; progress(offset)
                    if !single { try? FileManager.default.removeItem(at: partFile) }
                }
                var completion = sessionBody; completion["parts"] = entries
                completionAttempted = true
                let result = try await retry { try await self.api("api/upload/s3-complete", token: token, body: completion) }
                guard result["complete"] as? Bool == true else { throw DropDriveError("DropDrive 未确认 S3 存储。") }
                heartbeat.cancel()
                return try await publish(sessionBody, token: token)
            } catch {
                heartbeat.cancel()
                // Abort only an unfinished S3 transfer, never a published object.
                if !completionAttempted {
                    let cleanup = Task.detached { [self] in
                        _ = try? await self.api("api/upload/s3-abort", token: token, body: sessionBody)
                    }
                    await cleanup.value
                }
                throw error
            }
        }

        let server = try safeURL(info["storageServerUrl"] as? String)
        let chunk = integer(info["chunkSize"]) ?? configured
        guard chunk > 0, chunk == configured else {
            throw DropDriveError("节点分片大小与配置不一致；请重试。")
        }
        let count = partCount(size: size, partSize: chunk)
        var offset: Int64 = 0
        for index in 0..<count {
            try Task.checkCancellation()
            let length = min(chunk, size - offset)
            let file: URL
            if count == 1 { file = source }
            else { try createPart(source: source, destination: partFile, offset: offset, length: length); file = partFile }
            let start = offset
            let endpoint = server.appendingPathComponent("files").appendingPathComponent(id).appendingPathComponent(String(index))
            guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else { throw DropDriveError("Nodo inválido.") }
            if index == count - 1 { components.queryItems = [URLQueryItem(name: "last", value: "1")] }
            guard let url = components.url else { throw DropDriveError("Nodo inválido.") }
            // Storage-node requests are not guaranteed idempotent; never replay blindly.
            _ = try await sendPart(url: url, file: file, method: "POST", storage: true) { sent in
                progress(start + min(length, max(0, sent)))
            }
            offset += length; progress(offset)
            if count > 1 { try? FileManager.default.removeItem(at: partFile) }
        }
        return try await publish(["sessionId": id], token: token)
    }

    private func publish(_ body: [String: Any], token: String) async throws -> URL {
        let result = try await retry { try await self.api("api/upload/complete", token: token, body: body) }
        if let raw = result["downloadUrl"] as? String,
           let url = URL(string: raw, relativeTo: Self.base)?.absoluteURL,
           url.scheme == "https", url.host?.lowercased() == "dropdrive.rip",
           url.user == nil, url.password == nil, url.path.hasPrefix("/d/") { return url }
        if let code = result["shortCode"] as? String,
           code.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil {
            return Self.base.appendingPathComponent("d").appendingPathComponent(code)
        }
        throw DropDriveError("DropDrive 未返回有效的下载链接。")
    }
}
