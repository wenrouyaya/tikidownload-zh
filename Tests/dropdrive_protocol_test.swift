// Run on macOS 12+:
// swiftc TikiDownload/DropDriveUpload.swift Tests/dropdrive_protocol_test.swift -o /tmp/dropdrive_protocol_test
// /tmp/dropdrive_protocol_test
import Foundation

final class DropDriveMock: URLProtocol {
    static let lock = NSLock()
    static var observed: [String] = []
    static var s3 = false
    static var failNode = false
    static let token = "TESTTOKEN1234567"

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let path = url.path
        Self.lock.lock()
        Self.observed.append((request.httpMethod ?? "GET") + " " + path + (url.query.map { "?" + $0 } ?? ""))
        let s3 = Self.s3, failNode = Self.failNode
        Self.lock.unlock()
        var status = 200
        var json: [String: Any] = ["success": true]
        var headers = ["Content-Type": "application/json"]
        if url.host == "dropdrive.rip" {
            assert(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + Self.token)
            switch path {
            case "/api/config": json = ["maxFileSizeGB": 100, "chunkSize": 2]
            case "/api/upload/init":
                if s3 {
                    json = ["uploadBackend": "s3", "sessionId": "session", "uploadToken": "session-secret", "partSize": 2, "partCount": 3, "uploadMode": "multipart"]
                } else {
                    json = ["sessionId": "session", "storageServerUrl": "https://node.example", "chunkSize": 2]
                }
            case "/api/upload/s3-part": json = ["success": true, "url": "https://bucket.example/signed"]
            case "/api/upload/s3-complete": json = ["success": true, "complete": true]
            case "/api/upload/complete": json = ["shortCode": "test-code"]
            case "/api/upload/s3-heartbeat", "/api/upload/s3-abort": break
            default: status = 404
            }
        } else {
            assert(request.value(forHTTPHeaderField: "Authorization") == nil)
            if url.host == "node.example" {
                assert(request.httpMethod == "POST")
                assert(request.value(forHTTPHeaderField: "Content-Type") == "application/octet-stream")
                if failNode { status = 502 }
            } else {
                assert(url.host == "bucket.example" && request.httpMethod == "PUT")
                headers["ETag"] = "\"mock-etag\""
            }
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: json))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main struct DropDriveProtocolTest {
    static func main() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("file")
        try Data([0, 1, 2, 3, 4]).write(to: source)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DropDriveMock.self]
        let partsDirectory = dir.appendingPathComponent("parts", isDirectory: true)
        let client = DropDriveUploadClient(configuration: config, temporaryDirectory: partsDirectory)
        let link = try await client.upload(source: source, name: "test.bin", size: 5, token: DropDriveMock.token) { _ in }
        assert(link.absoluteString == "https://dropdrive.rip/d/test-code")
        assert(FileManager.default.fileExists(atPath: source.path), "The source file must remain untouched after upload.")
        assert(DropDriveMock.observed == ["GET /api/config", "POST /api/upload/init",
            "POST /files/session/0", "POST /files/session/1", "POST /files/session/2?last=1", "POST /api/upload/complete"])
        assert(!FileManager.default.fileExists(atPath: source.path + ".dropdrive-part"))
        assert((try? FileManager.default.contentsOfDirectory(atPath: partsDirectory.path).isEmpty) == true)
        DropDriveMock.observed = []; DropDriveMock.s3 = true
        let s3Link = try await client.upload(source: source, name: "test.bin", size: 5, token: DropDriveMock.token) { _ in }
        assert(s3Link == link)
        assert(DropDriveMock.observed == ["GET /api/config", "POST /api/upload/init",
            "POST /api/upload/s3-part", "PUT /signed", "POST /api/upload/s3-part", "PUT /signed", "POST /api/upload/s3-part", "PUT /signed",
            "POST /api/upload/s3-complete", "POST /api/upload/complete"])
        DropDriveMock.observed = []; DropDriveMock.s3 = false; DropDriveMock.failNode = true
        do {
            _ = try await client.upload(source: source, name: "test.bin", size: 5, token: DropDriveMock.token) { _ in }
            fatalError("Expected ambiguous storage-node failure")
        } catch {
            assert(DropDriveMock.observed == ["GET /api/config", "POST /api/upload/init", "POST /files/session/0"])
            assert(FileManager.default.fileExists(atPath: source.path))
        }
        print("DropDrive protocol mock: OK")
    }
}
