import Foundation

struct DownloadItem: Identifiable, Codable {
    enum State: String, Codable {
        case queued, downloading, paused, verifying, completed, failed
    }

    let id: UUID
    var sourceURL: URL
    var fileName: String
    var state: State
    var progress: Double
    var receivedBytes: Int64
    var expectedBytes: Int64?
    var localFileName: String?
    var errorMessage: String?
    var speedBytesPerSecond: Double?
    var estimatedSecondsRemaining: Int?

    init(url: URL, fileName: String? = nil) {
        id = UUID()
        sourceURL = url
        self.fileName = fileName ?? (url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent)
        state = .queued
        progress = 0
        receivedBytes = 0
        expectedBytes = nil
        localFileName = nil
        errorMessage = nil
        speedBytesPerSecond = nil
        estimatedSecondsRemaining = nil
    }

    var formattedSpeed: String {
        guard let speed = speedBytesPerSecond, speed > 0 else { return "正在计算速度…" }
        return ByteCountFormatter.string(fromByteCount: Int64(speed), countStyle: .file) + "/s"
    }

    var formattedETA: String {
        guard let seconds = estimatedSecondsRemaining else { return "计算时间…" }
        if seconds <= 0 { return "Casi listo" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainingSeconds = seconds % 60
        if hours > 0 { return "Quedan \(hours) h \(minutes) min" }
        if minutes > 0 { return "Quedan \(minutes) min \(remainingSeconds) s" }
        return "Quedan \(remainingSeconds) s"
    }

    var formattedProgress: String {
        guard let expectedBytes, expectedBytes > 0 else { return ByteCountFormatter.string(fromByteCount: receivedBytes, countStyle: .file) }
        return "\(ByteCountFormatter.string(fromByteCount: receivedBytes, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: expectedBytes, countStyle: .file))"
    }
}
