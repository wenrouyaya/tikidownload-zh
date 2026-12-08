import ActivityKit
import Foundation

struct TikiDownloadAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var progress: Double
        var receivedBytes: Int64
        var expectedBytes: Int64
        var speedBytesPerSecond: Double
        var etaSeconds: Int
        var threads: Int
        var status: String
    }
    var fileName: String
    var downloadID: String
}
