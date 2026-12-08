import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Darwin
import os

struct TorrentRecord: Identifiable, Codable, Sendable {
    var id: UUID
    var name: String
    var magnet: String?
    var folder: String
    var paused: Bool
}
struct TorrentSnapshot: Sendable {
    var name = ""
    var state: Int32 = 0
    var done: Int64 = 0
    var total: Int64 = 0
    var down: Int32 = 0
    var up: Int32 = 0
    var peers: Int32 = 0
    var seeds: Int32 = 0
    var progress: Double = 0
    var error = ""
    static func failure(_ message: String) -> Self { var s=Self(); s.state=5; s.error=message; return s }
}

enum TorrentPaths {
    static var config: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("TikiTorrent",isDirectory:true)
    }
    static var downloads: URL {
        FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Downloads",isDirectory:true)
            .appendingPathComponent("Torrents",isDirectory:true)
    }
    static func metadata(_ id:UUID) -> URL { config.appendingPathComponent(id.uuidString+".torrent") }
    static func resume(_ id:UUID) -> URL { config.appendingPathComponent(id.uuidString+".resume") }
    static func output(_ record:TorrentRecord) -> URL { downloads.appendingPathComponent(record.folder,isDirectory:true) }
    static func ensure() throws {
        try FileManager.default.createDirectory(at:config,withIntermediateDirectories:true)
        try FileManager.default.createDirectory(at:downloads,withIntermediateDirectories:true)
    }
}

private actor NativeTorrentEngine {
    private var initialized=false
    private var appliedProfile:Int32 = -1
    private var loaded=Set<UUID>()
    private static let capacity=2048
    private func makeError(_ chars:[CChar]) -> NSError {
        NSError(domain:"TikiTorrent",code:1,userInfo:[NSLocalizedDescriptionKey:String(cString:chars)])
    }
    private func start() throws {
        guard !initialized else { return }
        var error=[CChar](repeating:0,count:Self.capacity)
        let ca=Bundle.main.path(forResource:"torrent-cacert",ofType:"pem") ?? ""
        guard td_torrent_start(ca,&error,Self.capacity)==0 else { throw makeError(error) }
        initialized=true
        appliedProfile = -1
    }
    func add(_ record:TorrentRecord) throws {
        guard !loaded.contains(record.id) else { return }
        try TorrentPaths.ensure()
        // Refuse a replaced destination directory, including one redirected through a symlink.
        let output=TorrentPaths.output(record)
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let realRoot=TorrentPaths.downloads.resolvingSymlinksInPath().standardizedFileURL.path
        let realOutput=output.resolvingSymlinksInPath().standardizedFileURL.path
        guard realOutput==realRoot+"/"+record.folder else {
            throw NSError(domain:"TikiTorrent",code:2,userInfo:[NSLocalizedDescriptionKey:"种子目标不安全"])
        }
        try start()
        var error=[CChar](repeating:0,count:Self.capacity)
        let source=record.magnet ?? TorrentPaths.metadata(record.id).path
        let result=td_torrent_add(record.id.uuidString,source,record.magnet==nil ? 0 : 1,
                                  output.path,TorrentPaths.resume(record.id).path,record.paused ? 1 : 0,&error,Self.capacity)
        guard result==0 else { throw makeError(error) }
        loaded.insert(record.id)
    }
    func pause(_ record:TorrentRecord, value:Bool) throws {
        if !loaded.contains(record.id) { try add(record) }
        var error=[CChar](repeating:0,count:Self.capacity)
        guard td_torrent_pause(record.id.uuidString,value ? 1 : 0,&error,Self.capacity)==0 else { throw makeError(error) }
    }
    func remove(_ id:UUID) throws {
        if loaded.contains(id) {
            var error=[CChar](repeating:0,count:Self.capacity)
            guard td_torrent_remove(id.uuidString,&error,Self.capacity)==0 else { throw makeError(error) }
            loaded.remove(id)
            if loaded.isEmpty { initialized=false }
        }
    }
    func checkpoint() { if initialized { td_torrent_tick(1) } }
    func snapshots(_ ids:[UUID], checkpoint:Bool, profile:Int32) -> [UUID:TorrentSnapshot] {
        guard initialized else { return [:] }
        if profile != appliedProfile { td_torrent_profile(profile); appliedProfile=profile }
        td_torrent_tick(checkpoint ? 1 : 0)
        var answer:[UUID:TorrentSnapshot]=[:]
        for id in ids where loaded.contains(id) {
            var raw=TDTorrentStatus()
            var name=[CChar](repeating:0,count:Self.capacity)
            var error=[CChar](repeating:0,count:Self.capacity)
            let result=td_torrent_status(id.uuidString,&raw,&name,Self.capacity,&error,Self.capacity)
            if result != 0 {
                answer[id] = .failure(String(cString:error))
                continue
            }
            answer[id]=TorrentSnapshot(name:String(cString:name),state:raw.state,done:max(0,raw.done),total:max(0,raw.total),
                           down:max(0,raw.down_rate),up:max(0,raw.up_rate),peers:max(0,raw.peers),seeds:max(0,raw.seeds),
                           progress:min(1,max(0,Double(raw.progress_ppm)/1_000_000)),error:String(cString:error))
        }
        return answer
    }
}

@MainActor
final class TorrentCenter: ObservableObject {
    @Published private(set) var records:[TorrentRecord]=[]
    @Published private(set) var snapshots:[UUID:TorrentSnapshot]=[:]
    @Published private(set) var pending=Set<UUID>()
    @Published var message:String?
    @Published var profile:Int = UserDefaults.standard.object(forKey:"td.torrentProfile") as? Int ?? 1 {
        didSet {
            UserDefaults.standard.set(profile,forKey:"td.torrentProfile")
            if oldValue != profile { resetAdaptive() }
        }
    }
    @Published private(set) var adaptiveLevel:Int32 = 1
    @Published private(set) var speedHistory:[Double] = []
    @Published private(set) var averageSpeed:Double = 0
    @Published private(set) var peakSpeed:Double = 0
    private var adaptiveSamples:[Double] = []
    private var adaptiveBaseline:Double?
    private var nextTrial:Double = 0
    private var lastSampleTime:Double = 0
    private var activeIDs=Set<UUID>()

    private var resourceLimited:Bool {
        let info=ProcessInfo.processInfo
        let free=os_proc_available_memory()
        return info.isLowPowerModeEnabled || info.thermalState == .serious ||
            info.thermalState == .critical || (free > 0 && free < 128*1024*1024)
    }
    var effectiveProfile:Int32 {
        if resourceLimited { return 0 }
        if profile==3 {
            return ProcessInfo.processInfo.thermalState == .fair ? 1 : adaptiveLevel
        }
        return Int32(min(2,max(0,profile)))
    }
    private func resetAdaptive() {
        adaptiveLevel=1
        adaptiveSamples.removeAll()
        adaptiveBaseline=nil
        nextTrial=0
    }
    // Compare sustained throughput at Smart and Turbo rather than following
    // individual fluctuations. Changes only apply session settings.
    private func observe(_ values:[UUID:TorrentSnapshot]) {
        let active=values.filter { $0.value.state==1 }
        let ids=Set(active.keys)
        let now=ProcessInfo.processInfo.systemUptime
        if ids != activeIDs || now-lastSampleTime > 5 {
            resetAdaptive()
            activeIDs=ids
        }
        lastSampleTime=now
        let rate=active.values.reduce(0.0) { $0 + Double($1.down) }
        if !active.isEmpty {
            speedHistory.append(rate)
            if speedHistory.count>60 { speedHistory.removeFirst() }
            averageSpeed=speedHistory.reduce(0,+)/Double(speedHistory.count)
            peakSpeed=max(peakSpeed,rate)
        }
        guard profile==3, !active.isEmpty else { return }
        guard !resourceLimited, ProcessInfo.processInfo.thermalState == .nominal else {
            resetAdaptive()
            return
        }
        guard now>=nextTrial else { return }
        if adaptiveLevel==2 && adaptiveBaseline==nil {
            adaptiveLevel=1
            adaptiveSamples.removeAll(keepingCapacity:true)
            return
        }
        // Ignore the first seconds of each trial while connections settle.
        adaptiveSamples.append(rate)
        guard adaptiveSamples.count>=25 else { return }
        let mean=adaptiveSamples.suffix(20).reduce(0,+)/20
        adaptiveSamples.removeAll(keepingCapacity:true)
        if adaptiveLevel==1 {
            adaptiveBaseline=mean
            adaptiveLevel=2
        } else if let baseline=adaptiveBaseline {
            if mean < max(baseline*1.10,baseline+64*1024) {
                adaptiveLevel=1
                nextTrial=now+60
            } else {
                // Keep Turbo only when it helps; periodically retest Smart.
                nextTrial=now+120
                adaptiveBaseline=nil
            }
        } else {
            adaptiveLevel=1
        }
    }
    @Published private(set) var importNotice:String?
    private let engine=NativeTorrentEngine()
    private var started=false
    private var loop:Task<Void,Never>?
    private var lastCheckpoint=Date.distantPast
    private var catalog:URL { TorrentPaths.config.appendingPathComponent("torrents.json") }

    func launch() {
        guard !started else { return }
        started=true
        do {
            try TorrentPaths.ensure()
            if FileManager.default.fileExists(atPath:catalog.path) {
                let data=try Data(contentsOf:catalog)
                records=try JSONDecoder().decode([TorrentRecord].self,from:data)
            }
        } catch { message=error.localizedDescription; return }
        for record in records { load(record) }
        beginPolling()
    }
    private func persist() throws {
        try TorrentPaths.ensure()
        try JSONEncoder().encode(records).write(to:catalog,options:.atomic)
    }
    private func save() { do { try persist() } catch { message=error.localizedDescription } }
    private func folderName(_ name:String,id:UUID)->String {
        let safe=name.components(separatedBy:CharacterSet.alphanumerics.union(.init(charactersIn:" -_.")).inverted)
            .joined(separator:"_").trimmingCharacters(in:.init(charactersIn:". "))
        return String((safe.isEmpty ? "种子":safe).prefix(65))+"-"+String(id.uuidString.prefix(8))
    }
    func importFiles(_ urls:[URL]) {
        launch()
        importNotice = nil
        guard !urls.isEmpty else { message="未收到任何文件"; return }
        var imported=0
        var failures:[String]=[]
        for url in urls {
            guard url.pathExtension.lowercased()=="torrent" else { failures.append(url.lastPathComponent + "：请选择 .torrent 文件"); continue }
            let scoped=url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let id=UUID()
            do {
                let attrs=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey])
                guard attrs.isRegularFile==true, let size=attrs.fileSize, size>0, size<=16*1024*1024 else {
                    throw NSError(domain:"TikiTorrent",code:3,userInfo:[NSLocalizedDescriptionKey:"种子文件无效或元数据超过 16 MiB"])
                }
                try TorrentPaths.ensure()
                // The document picker returns a local copy. Also support security-scoped external URLs.
                var coordinationError:NSError?
                var copyError:Error?
                NSFileCoordinator().coordinate(readingItemAt:url,options:[],error:&coordinationError) { readableURL in
                    do { try FileManager.default.copyItem(at:readableURL,to:TorrentPaths.metadata(id)) }
                    catch { copyError=error }
                }
                if let coordinationError { throw coordinationError }
                if let copyError { throw copyError }
                let name=url.deletingPathExtension().lastPathComponent
                try append(TorrentRecord(id:id,name:name,magnet:nil,folder:folderName(name,id:id),paused:false))
                imported += 1
            } catch {
                try? FileManager.default.removeItem(at:TorrentPaths.metadata(id))
                failures.append(url.lastPathComponent + ": " + error.localizedDescription)
            }
        }
        if imported>0 { importNotice="\(imported) torrent(s) · Importado / Imported" }
        if !failures.isEmpty { message=failures.joined(separator:"\n") }
    }
    func addMagnet(_ value:String) {
        launch()
        let text=value.trimmingCharacters(in:.whitespacesAndNewlines)
        guard text.utf8.count<=65536, let parts=URLComponents(string:text),
              parts.scheme?.lowercased()=="magnet", parts.queryItems?.contains(where:{$0.name=="xt" && ($0.value?.hasPrefix("urn:btih:")==true || $0.value?.hasPrefix("urn:btmh:")==true)})==true else {
            message="磁力链接无效"; return
        }
        let id=UUID(), name=parts.queryItems?.first(where:{$0.name=="dn"})?.value ?? "Magnet"
        do { try append(TorrentRecord(id:id,name:name,magnet:text,folder:folderName(name,id:id),paused:false)) }
        catch { message=error.localizedDescription }
    }
    private func append(_ input:TorrentRecord) throws {
        var record=input
        if self.records.contains(where: { !$0.paused }) && StorageGuard.insufficient(TorrentPaths.downloads) {
            record.paused=true
            message="空间不足：导入的种子已暂停。"
        }
        records.append(record)
        do { try persist() }
        catch { records.removeAll { $0.id==record.id }; throw error }
        load(record)
        beginPolling()
    }
    private func load(_ record:TorrentRecord) {
        guard pending.insert(record.id).inserted else { return }
        Task {
            defer { pending.remove(record.id) }
            do { try await engine.add(record) }
            catch {
                snapshots[record.id] = .failure(error.localizedDescription)
                message=record.name + ": " + error.localizedDescription
            }
        }
    }
    func setPaused(_ record:TorrentRecord,_ paused:Bool) {
        if !paused && StorageGuard.insufficient(TorrentPaths.downloads) {
            message="恢复前请先释放空间。"
            return
        }
        guard pending.insert(record.id).inserted else { return }
        Task {
            defer { pending.remove(record.id) }
            do {
                try await engine.pause(record,value:paused)
                if let index=records.firstIndex(where:{$0.id==record.id}) {
                    records[index].paused=paused; save()
                }
                if paused, var snapshot=snapshots[record.id],snapshot.state != 4 {
                    snapshot.state=3; snapshot.down=0; snapshot.up=0; snapshots[record.id]=snapshot
                }
            } catch { snapshots[record.id] = .failure(error.localizedDescription) }
        }
    }
    func remove(_ record:TorrentRecord) {
        guard pending.insert(record.id).inserted else { return }
        Task {
            defer { pending.remove(record.id) }
            do {
                try await engine.remove(record.id)
                records.removeAll {$0.id==record.id}
                snapshots.removeValue(forKey:record.id)
                try persist()
                try? FileManager.default.removeItem(at:TorrentPaths.metadata(record.id))
                try? FileManager.default.removeItem(at:TorrentPaths.resume(record.id))
                if records.isEmpty { loop?.cancel(); loop=nil }
            } catch { message=error.localizedDescription }
        }
    }
    func checkpoint() { Task { await engine.checkpoint() } }
    private func beginPolling() {
        guard loop==nil,!records.isEmpty else { return }
        loop=Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let checkpoint=Date().timeIntervalSince(self.lastCheckpoint)>=15
                if checkpoint { self.lastCheckpoint=Date() }
                let values=await self.engine.snapshots(self.records.map(\.id),checkpoint:checkpoint,profile:self.effectiveProfile)
                guard !Task.isCancelled else { return }
                var changed=false
                for (id,value) in values where !self.pending.contains(id) {
                    guard let index=self.records.firstIndex(where:{$0.id==id}) else { continue }
                    if !value.name.isEmpty && self.records[index].name != value.name {
                        self.records[index].name=value.name; changed=true
                    }
                    if value.state==4 && !self.records[index].paused { self.records[index].paused=true; changed=true }
                    self.snapshots[id]=value
                }
                if changed { self.save() }
                self.observe(values.filter { !self.pending.contains($0.key) })
                if self.records.contains(where: { !$0.paused }) && StorageGuard.insufficient(TorrentPaths.downloads) {
                    for record in self.records where !record.paused && !self.pending.contains(record.id) {
                        if let value=values[record.id],value.state != 4 && value.state != 5 {
                            self.message="空间不足：种子已暂停。请释放空间后继续。"
                            self.setPaused(record,true)
                        }
                    }
                }
                try? await Task.sleep(nanoseconds:1_000_000_000)
            }
        }
    }
}

// A native document picker with explicit delegate callbacks avoids a SwiftUI
// fileImporter presentation race. Copy mode provides a local readable file.
private struct TorrentDocumentPicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker=UIDocumentPickerViewController(forOpeningContentTypes:[.data],asCopy:true)
        picker.allowsMultipleSelection=true
        picker.delegate=context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {
        context.coordinator.parent=self
    }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent:TorrentDocumentPicker
        init(_ parent:TorrentDocumentPicker) { self.parent=parent }
        func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]) {
            parent.onPick(urls)
        }
        func documentPickerWasCancelled(_ controller:UIDocumentPickerViewController) {
            parent.onCancel()
        }
    }
}

struct TorrentView: View {
    @ObservedObject var center:TorrentCenter
    @EnvironmentObject private var settings:AppSettings
    @State private var magnet=""
    @State private var picker=false
    @State private var removal:TorrentRecord?
    @State private var confirmRemove=false

    private func t(_ es:String,_ en:String)->String { settings.text(es,en) }
    private func bytes(_ count:Int64)->String { ByteCountFormatter.string(fromByteCount:count,countStyle:.file) }
    private func formatETA(_ seconds: Double) -> String {
        let formatter=DateComponentsFormatter()
        formatter.allowedUnits=[.day,.hour,.minute,.second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from:seconds) ?? "—"
    }
    private func state(_ s:TorrentSnapshot)->String {
        switch s.state {
        case 1: return s.down>0 ? t("下载中","下载中") : t("搜索节点","查找节点")
        case 2: return t("正在校验分片","Checking pieces")
        case 3: return t("已暂停","Paused")
        case 4: return t("Completado","Completed")
        case 5: return t("Error","Error")
        case 6: return t("获取元数据中","获取元数据")
        default: return t("En espera","Queued")
        }
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:15) {
                StoragePanel(folder:TorrentPaths.downloads,
                             remaining:center.snapshots.values.filter{$0.state != 4 && $0.total>0}.reduce(Int64(0)){$0 + max(0,$1.total-$1.done)},
                             extra:0, detail:t("种子：直接写入，无需拼接。剩余时间为逻辑估算，不预留物理空间。","种子：直接写入，无需拼接。剩余时间为逻辑估算，不预留空间。"))
                VStack(alignment:.leading,spacing:14) {
                    HStack(spacing:12) {
                        Image(systemName:"network").font(.system(size:28,weight:.medium)).foregroundStyle(settings.accent)
                        VStack(alignment:.leading,spacing:3) {
                            Text("TikiTorrent").font(.title2.bold())
                            Text(t("BitTorrent 下载","BitTorrent 下载")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    Picker(t("性能","Performance"),selection:$center.profile) {
                        Text(t("省电","节能")).tag(0)
                        Text("Smart").tag(1)
                        Text("Turbo").tag(2)
                        Text("Adaptive").tag(3)
                    }.pickerStyle(.segmented)
                    Text(center.effectiveProfile==0 ? t("省电模式已启用 · 最多 60 连接","节能 · 最多 60 连接") : center.effectiveProfile==2 ? t("Turbo · 最多 250 连接","Turbo · 最多 250 连接") : t("智能 · 最多 160 连接","智能 · 最多 160 连接"))
                        .font(.caption).foregroundStyle(.secondary)
                    if center.profile==3 {
                        Label(t("自适应 Turbo · 实时自动调整","自适应 Turbo · 实时自动调整"),systemImage:"sparkles")
                            .font(.caption.bold()).foregroundStyle(settings.accent)
                        Text(t("按时间间隔比较智能与 Turbo；保护电池、温度与内存。不会重启下载。","按时间比较智能与 Turbo；保护电池、温度与内存。不重启下载。"))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    if !center.speedHistory.isEmpty {
                        VStack(alignment:.leading,spacing:6) {
                            Text(t("种子性能 · 会话","种子性能 · 会话")).font(.caption.bold())
                            HStack {
                                Text(t("最近 60 次采样的均值","Last 60 samples")+"  "+bytes(Int64(center.averageSpeed))+"/s")
                                Spacer()
                                Text(t("峰值","Peak")+"  "+bytes(Int64(center.peakSpeed))+"/s")
                            }.font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            GeometryReader { geometry in
                                let samples=center.speedHistory
                                let maxRate=max(1,samples.max() ?? 1)
                                Path { path in
                                    for (index,value) in samples.enumerated() {
                                        let x=geometry.size.width*CGFloat(index)/CGFloat(max(1,samples.count-1))
                                        let y=geometry.size.height*(1-CGFloat(value/maxRate))
                                        if index==0 { path.move(to:CGPoint(x:x,y:y)) }
                                        else { path.addLine(to:CGPoint(x:x,y:y)) }
                                    }
                                }.stroke(settings.accent,style:StrokeStyle(lineWidth:2,lineCap:.round,lineJoin:.round))
                            }.frame(height:42)
                        }.padding(10).background(.thinMaterial,in:RoundedRectangle(cornerRadius:12))
                    }
                    Button { center.message=nil; picker=true } label:{
                        Label(t("导入 .torrent 文件","导入 .torrent"),systemImage:"doc.badge.plus")
                            .font(.headline).frame(maxWidth:.infinity).padding(.vertical,7)
                    }.buttonStyle(.borderedProminent)
                    if let notice=center.importNotice {
                        Label(notice,systemImage:"checkmark.circle.fill").font(.caption).foregroundStyle(.green)
                    }
                    if let error=center.message {
                        Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                    }
                    HStack {
                        TextField(t("粘贴磁力链接","粘贴磁力链"),text:$magnet)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                            .font(.subheadline)
                        Button {
                            let current=magnet; magnet=""; center.addMagnet(current)
                        } label:{ Image(systemName:"arrow.down.circle.fill").font(.title2) }
                        .disabled(magnet.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }.padding(12).background(.thinMaterial,in:RoundedRectangle(cornerRadius:15))
                    Text(t("下载时种子会与其他节点交换分片，完成后停止。离开应用时 iOS 可能挂起引擎。","下载时与其他节点交换分片，完成后停止。iOS 可能在后台挂起引擎。"))
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(17).modifier(GlassSurface(cornerRadius:26,tint:settings.accent.opacity(0.15)))
                HStack {
                    Label(t("DESCARGAS","下载"),systemImage:"arrow.down.circle").font(.caption.bold()).tracking(1)
                    Spacer()
                    Text("\(center.records.count)").font(.caption.monospacedDigit())
                }.foregroundStyle(.secondary)
                if center.records.isEmpty {
                    VStack(spacing:9) {
                        Image(systemName:"tray.and.arrow.down").font(.system(size:35,weight:.light)).foregroundStyle(settings.accent)
                        Text(t("No hay torrents","No torrents yet")).font(.headline)
                        Text(t("从「文件」选择 .torrent，或粘贴磁力链接开始。","从「文件」选 .torrent 或粘贴磁力链。")).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.frame(maxWidth:.infinity).padding(25).modifier(GlassSurface(cornerRadius:23,tint:.white.opacity(0.07)))
                }
                ForEach(center.records) { record in
                    let s=center.snapshots[record.id] ?? TorrentSnapshot()
                    VStack(alignment:.leading,spacing:11) {
                        HStack(alignment:.top,spacing:10) {
                            Image(systemName:s.state==4 ? "checkmark.circle.fill" : "network").font(.title2).foregroundStyle(s.state==4 ? Color.green : settings.accent)
                            VStack(alignment:.leading,spacing:4) {
                                Text(record.name).font(.subheadline.bold()).lineLimit(2)
                                Text(state(s)).font(.caption).foregroundStyle(s.state==5 ? Color.red : Color.secondary)
                            }
                            Spacer(minLength:4)
                            if center.pending.contains(record.id) { ProgressView() }
                            else if s.state != 4 {
                                Button {
                                    center.setPaused(record,s.state != 3 && s.state != 5)
                                } label:{
                                    Image(systemName:(s.state==3 || s.state==5) ? "play.circle.fill" : "pause.circle.fill").font(.title2)
                                }.buttonStyle(.plain)
                            }
                            Menu {
                                ShareLink(item:TorrentPaths.output(record)) { Label(t("共享文件夹","分享目录"),systemImage:"square.and.arrow.up") }
                                Button(role:.destructive) { removal=record; confirmRemove=true } label:{Label(t("从列表移除","从列表移除"),systemImage:"trash")}
                            } label:{Image(systemName:"ellipsis.circle").font(.title2)}.disabled(center.pending.contains(record.id))
                        }
                        if s.total>0 { ProgressView(value:s.progress).tint(settings.accent) }
                        else if s.state==6 || s.state==2 { ProgressView().tint(settings.accent) }
                        HStack {
                            Text(bytes(s.done)+(s.total>0 ? " / "+bytes(s.total):""))
                            Spacer()
                            if s.total>0 { Text(String(format:"%.1f%%",s.progress*100)) }
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if s.total>0 && s.state != 4 {
                            Label(t("剩余","剩余")+": "+bytes(max(0,s.total-s.done)),systemImage:"internaldrive")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        HStack(spacing:8) {
                            Label(bytes(Int64(s.down))+"/s",systemImage:"arrow.down")
                            Label(bytes(Int64(s.up))+"/s",systemImage:"arrow.up")
                            Spacer()
                            Text("\(s.peers) peers · \(s.seeds) seeds")
                        }.font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        if s.down>0 && s.total>s.done {
                            let remaining=Double(s.total-s.done)/Double(s.down)
                            let eta=formatETA(remaining)
                            Label(eta,systemImage:"clock").font(.caption2).foregroundStyle(.secondary)
                        }
                        if !s.error.isEmpty { Text(s.error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
                    }.padding(15).modifier(GlassSurface(cornerRadius:21,tint:.white.opacity(0.08)))
                }
                Label(t("本机 › TikiDownload › Downloads › Torrents","我的 iPhone›TikiDownload›Downloads›Torrents"),systemImage:"folder")
                    .font(.caption2).foregroundStyle(.secondary)
            }.padding(.horizontal,16).padding(.bottom,24)
        }
        .sheet(isPresented:$picker) {
            TorrentDocumentPicker(onPick:{ urls in
                center.importFiles(urls)
                picker=false
            },onCancel:{ picker=false })
        }
        .alert(t("Quitar torrent","移除种子"),isPresented:$confirmRemove) {
            Button(t("取消","Cancel"),role:.cancel){}
            Button(t("移除","Remove"),role:.destructive){ if let removal { center.remove(removal) } }
        } message:{Text(t("下载将停止。已保存的文件不会被删除。","下载会停止。已保存文件不删除。"))}
        .onAppear { center.launch() }
    }
}
