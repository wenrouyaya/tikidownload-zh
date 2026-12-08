import Foundation

/// A bounded-memory multipart body for GoFile. The file is read from its original
/// security-scoped URL; only the MIME prefix and suffix are held in memory.
struct TikiGoFileMultipartBody {
    let fileURL: URL
    let prefix: Data
    let suffix: Data
    let contentLength: Int64

    init?(fileURL: URL, fileName: String, fileSize: Int64, boundary: String) {
        guard fileSize > 0 else { return nil }
        let safeName = fileName
            .replacingOccurrences(of: "\r", with: "_")
            .replacingOccurrences(of: "\n", with: "_")
            .replacingOccurrences(of: "\"", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
        let head = "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\nContent-Type: application/octet-stream\r\n\r\n"
        let tail = "\r\n--\(boundary)--\r\n"
        self.fileURL = fileURL
        self.prefix = Data(head.utf8)
        self.suffix = Data(tail.utf8)
        self.contentLength = Int64(self.prefix.count) + fileSize + Int64(self.suffix.count)
    }

    func makeStream() -> InputStream? {
        guard let fileStream = InputStream(url: fileURL) else { return nil }
        return TikiMultipartFileInputStream(streams: [InputStream(data: prefix), fileStream, InputStream(data: suffix)])
    }
}

/// Reads several streams sequentially. It never materializes the selected file
/// into Data and therefore uses only a small fixed amount of memory.
final class TikiMultipartFileInputStream: InputStream {
    private let streams: [InputStream]
    private var currentIndex = 0
    private var didOpen = false
    private var didClose = false

    init(streams: [InputStream]) {
        self.streams = streams
        super.init(data: Data())
    }

    override func open() {
        guard !didOpen, !didClose else { return }
        didOpen = true
        if !streams.isEmpty { streams[0].open() }
    }

    override func close() {
        guard !didClose else { return }
        didClose = true
        streams.forEach { $0.close() }
    }

    override var hasBytesAvailable: Bool {
        !didClose && currentIndex < streams.count
    }

    override var streamStatus: Stream.Status {
        if didClose { return .closed }
        if !didOpen { return .notOpen }
        return currentIndex >= streams.count ? .atEnd : .open
    }

    override var streamError: Error? {
        currentIndex < streams.count ? streams[currentIndex].streamError : nil
    }

    override func read(_ buffer: UnsafeMutablePointer<UInt8>, maxLength len: Int) -> Int {
        guard didOpen, !didClose, len > 0 else { return -1 }
        while currentIndex < streams.count {
            let count = streams[currentIndex].read(buffer, maxLength: len)
            if count > 0 { return count }
            if count < 0 { return -1 }
            streams[currentIndex].close()
            currentIndex += 1
            if currentIndex < streams.count { streams[currentIndex].open() }
        }
        return 0
    }
}
