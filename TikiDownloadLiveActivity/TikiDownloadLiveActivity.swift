import ActivityKit
import WidgetKit
import SwiftUI

@main
struct TikiDownloadLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        TikiDownloadLiveActivityWidget()
    }
}

struct DownloadRing: View {
    let progress: Double
    var body: some View {
        ZStack {
            Circle().stroke(Color.cyan.opacity(0.20), lineWidth: 3)
            Circle().trim(from: 0, to: min(1, max(0, progress)))
                .stroke(Color.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "arrow.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(.cyan)
        }.padding(2)
    }
}

struct TikiDownloadLiveActivityWidget: Widget {
    private static func speed(_ bytes: Double) -> String {
        if bytes >= 1_000_000 { return String(format: "%.1f MB/s", bytes / 1_000_000) }
        return String(format: "%.0f KB/s", max(0, bytes) / 1_000)
    }

    private static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 { return "\(h) h \(m) min" }
        if m > 0 { return "\(m) min \(s) s" }
        return "\(s) s"
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TikiDownloadAttributes.self) { context in
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    DownloadRing(progress: context.state.progress).frame(width: 42, height: 42)
                    Text(context.attributes.fileName).font(.headline).lineLimit(1)
                    Spacer()
                    Text(String(format: "%.2f%%", context.state.progress * 100)).font(.headline).monospacedDigit()
                }
                ProgressView(value: min(1, max(0, context.state.progress)))
                    .progressViewStyle(.linear)
                    .tint(.cyan)
                    .frame(height: 8)
                    .scaleEffect(x: 1, y: 1.7, anchor: .center)
                HStack {
                    Text("\(ByteCountFormatter.string(fromByteCount: context.state.receivedBytes, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: context.state.expectedBytes, countStyle: .file))")
                    Spacer()
                    Text(String(format: "%.1f MB/s", context.state.speedBytesPerSecond / 1_000_000))
                }
                .font(.caption2).foregroundStyle(.secondary)
                HStack {
                    Label(context.state.status, systemImage: "arrow.down.circle")
                    Spacer()
                    Text("\(context.state.threads) hilos")
                }
                .font(.caption2)
                HStack {
                    Text(context.state.etaSeconds > 0 ? "Quedan " + Self.duration(context.state.etaSeconds) : "Calculando tiempo")
                    Spacer()
                    Text(context.state.expectedBytes > 0 ? String(format: "%.2f%%", context.state.progress * 100) : "Tamaño desconocido")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.85))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    DownloadRing(progress: context.state.progress)
                        .frame(width: 28, height: 28)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(String(format: "%.2f%%", context.state.progress * 100))
                        .font(.caption.weight(.semibold)).monospacedDigit()
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        Text(context.attributes.fileName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1).truncationMode(.middle)
                        HStack(spacing: 8) {
                            Text(Self.speed(context.state.speedBytesPerSecond))
                            Text("·")
                            Text("\(context.state.threads) hilos")
                        }
                        .font(.caption2).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(.secondary)
                        ProgressView(value: min(1, max(0, context.state.progress)))
                            .progressViewStyle(.linear).tint(.cyan)
                            .padding(.horizontal, 12)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
                }
            } compactLeading: {
                DownloadRing(progress: context.state.progress).frame(width: 24, height: 24)
            } compactTrailing: {
                Text("\(Int(context.state.progress * 100))%")
            } minimal: {
                DownloadRing(progress: context.state.progress).frame(width: 24, height: 24)
            }
            .keylineTint(.cyan)
        }
    }
}
