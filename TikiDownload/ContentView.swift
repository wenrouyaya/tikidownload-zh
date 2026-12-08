import Combine
import UIKit
import QuickLook
import SwiftUI
import UniformTypeIdentifiers


@MainActor
final class AppSettings: ObservableObject {
    @Published var language: String { didSet { UserDefaults.standard.set(language, forKey: "td.language") } }
    @Published var accentName: String { didSet { UserDefaults.standard.set(accentName, forKey: "td.accent") } }
    @Published var appearance: String { didSet { UserDefaults.standard.set(appearance, forKey: "td.appearance") } }

    init() {
        language = UserDefaults.standard.string(forKey: "td.language") ?? "es"
        accentName = UserDefaults.standard.string(forKey: "td.accent") ?? "blue"
        appearance = UserDefaults.standard.string(forKey: "td.appearance") ?? "dark"
    }

    var accent: Color {
        switch accentName {
        case "purple": return Color(red: 0.66, green: 0.43, blue: 1.0)
        case "green": return Color(red: 0.20, green: 0.82, blue: 0.55)
        case "orange": return Color(red: 1.0, green: 0.57, blue: 0.22)
        case "pink": return Color(red: 1.0, green: 0.35, blue: 0.66)
        default: return Color(red: 0.18, green: 0.72, blue: 1.0)
        }
    }
    var foreground: Color { .primary }
    var mutedForeground: Color { foreground.opacity(0.58) }
    var colorScheme: ColorScheme? {
        switch appearance { case "light": return .light; case "system": return nil; default: return .dark }
    }
    func text(_ spanish: String, _ english: String) -> String { language == "en" ? english : spanish }
}

private struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var manager: DownloadManager
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClearCache = false
    @State private var recoverySelection: UUID?
    @State private var confirmRecovery = false
    @State private var showingFolderPicker = false
    @State private var folderPickerAlert = false
    @State private var folderPickerMessage = ""

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(settings.text("设置", "设置")).font(.largeTitle.bold())
                            Text("TikiDownload · v2.3.9 (2309)").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.headline)
                                .frame(width: 38, height: 38)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }

                    settingsGroup(settings.text("语言", "语言")) {
                        Picker(settings.text("语言", "语言"), selection: $settings.language) {
                            Text("中文").tag("es")
                            Text("English").tag("en")
                        }.pickerStyle(.segmented)
                    }

                    settingsGroup(settings.text("应用配色", "APP COLOR")) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 58))], spacing: 14) {
                            colorChoice("blue", title: settings.text("Azul", "Blue"), color: Color(red: 0.18, green: 0.72, blue: 1))
                            colorChoice("purple", title: settings.text("Morado", "Purple"), color: .purple)
                            colorChoice("green", title: settings.text("Verde", "Green"), color: .green)
                            colorChoice("orange", title: settings.text("橙色", "Orange"), color: .orange)
                            colorChoice("pink", title: settings.text("Rosa", "Pink"), color: .pink)
                        }
                    }

                    settingsGroup(settings.text("外观", "APPEARANCE")) {
                        Picker(settings.text("模式", "Mode"), selection: $settings.appearance) {
                            Text(settings.text("深色", "Dark")).tag("dark")
                            Text(settings.text("浅色", "Light")).tag("light")
                            Text(settings.text("Automático", "System")).tag("system")
                        }.pickerStyle(.segmented)
                    }

                    settingsGroup(settings.text("下载引擎", "DOWNLOAD ENGINE")) {
                        Text(settings.text("每个文件的并发连接数", "每个文件的并发连接数"))
                            .font(.subheadline.weight(.semibold))
                        Picker(settings.text("连接", "Threads"), selection: Binding(
                            get: { manager.connectionMode },
                            set: { manager.setConnectionMode($0) }
                        )) {
                            Text(settings.text("Automático", "Automatic")).tag("auto")
                            Text("1").tag("1")
                            Text("2").tag("2")
                            Text("4").tag("4")
                            Text("8").tag("8")
                            Text("16").tag("16")
                        }
                        .pickerStyle(.segmented)
                        Text(settings.text(
                            "智能 Turbo：最多 16 连接启动，比较持续速度后减少连接，但不取消健康连接。遵守 Retry-After。",
                            "智能 Turbo：最多 16 连接启动，比较持续速度后减少连接，但不取消健康任务。遵守 Retry-After。"
                        ))
                        .font(.footnote).foregroundStyle(.secondary)
                        HStack {
                            Label(settings.text("Configuración", "Configuration"), systemImage: "arrow.triangle.2.circlepath")
                            Spacer()
                            Text(manager.connectionModeLabel).foregroundStyle(.secondary)
                        }
                    }

                    settingsGroup(settings.text("下载文件夹", "DOWNLOAD FOLDER")) {
                        Label(settings.text("当前目标： ", "当前位置： ") + manager.destinationDisplayName,
                              systemImage: "folder.fill")
                            .font(.subheadline.weight(.semibold))
                        Text(settings.text("默认在打开应用时创建「我的 iPhone > TikiDownload > Downloads」。也可以另选其他文件夹。", "默认在打开应用时创建「我的 iPhone > TikiDownload > Downloads」。也可以另选「文件」中的文件夹。"))
                            .font(.footnote).foregroundStyle(.secondary)
                        Button { showingFolderPicker = true } label: {
                            Label(settings.text("选择文件夹…", "选文件夹…"), systemImage: "folder.badge.gearshape")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        Button {
                            UserDefaults.standard.removeObject(forKey: "td.downloadFolderBookmark")
                            manager.resetDownloadsFolder()
                        } label: {
                            Label(settings.text("使用默认文件夹", "用默认文件夹"), systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    settingsGroup(settings.text("存储与缓存", "STORAGE & CACHE")) {
                        HStack {
                            Label(settings.text("Caché temporal", "Temporary cache"), systemImage: "internaldrive")
                            Spacer()
                            Text(manager.formattedCacheSize)
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(settings.text("删除临时文件和占用空间的不完整分片。已完成的下载与历史记录不会删除。", "删除临时文件与不完整分片。已完成的下载与历史保留。"))
                            .font(.footnote).foregroundStyle(.secondary)
                        Button {
                            manager.refreshCacheSize()
                            confirmClearCache = true
                        } label: {
                            Label(settings.text("Limpiar caché", "Clear cache"), systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(manager.activeCount > 0)
                        if manager.activeCount > 0 {
                            Text(settings.text("清理前请暂停下载。", "清理缓存前请暂停下载。"))
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }

                    settingsGroup(settings.text("性能", "性能")) {
                        PerformancePanel(monitor: manager.performance)
                    }

                    settingsGroup("恢复中心") {
                        Button("分析临时文件") { manager.scanRecovery() }
                            .buttonStyle(.bordered)
                        ForEach(manager.recoveryReadyIDs, id: \.self) { id in
                            Button("恢复： " + (manager.items.first(where: { $0.id == id })?.fileName ?? id.uuidString)) {
                                recoverySelection = id
                                confirmRecovery = true
                            }.buttonStyle(.borderedProminent)
                        }
                        ForEach(manager.items.filter { $0.state == .verifying }) { item in
                            VStack(alignment: .leading) {
                                Text(item.fileName).font(.caption)
                                ProgressView(value: item.progress)
                                Text("Ensamblando: \(Int(item.progress * 100))% · \(item.formattedSpeed) · \(item.formattedETA)").font(.caption)
                            }
                        }
                        if !manager.recoveryReport.isEmpty {
                            ShareLink(item: manager.recoveryReport) { Label("导出诊断信息", systemImage: "square.and.arrow.up") }
                            Text(manager.recoveryReport).font(.caption2.monospaced()).textSelection(.enabled)
                        }
                    }

                    settingsGroup(settings.text("关于", "ABOUT")) {
                        HStack {
                            Label("TikiDownload", systemImage: "arrow.down.circle")
                            Spacer()
                            Text("v2.3.9").foregroundStyle(.secondary)
                        }
                        Text(settings.text("浏览器与下载管理器", "浏览器与下载管理器"))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
        }
        .alert("恢复本地分片", isPresented: $confirmRecovery) {
            Button("取消", role: .cancel) { }
            Button("拼接") { if let id = recoverySelection { manager.recoverFromDisk(id) } }
        } message: {
            Text("已校验 UUID、顺序与大小。未记录 ETag，无法确认远程一致性。使用前请检查生成的文件。")
        }
        .tint(settings.accent)
        .preferredColorScheme(settings.colorScheme)
        .confirmationDialog(settings.text("清理临时文件？", "清理临时文件？"),
                            isPresented: $confirmClearCache, titleVisibility: .visible) {
            Button(settings.text("Limpiar caché", "Clear cache"), role: .destructive) {
                manager.clearCache()
            }
            Button(settings.text("取消", "Cancel"), role: .cancel) { }
        } message: {
            Text(settings.text("已成功下载的文件不会被删除。", "已成功下载的文件不会被删除。"))
        }
        .onAppear { manager.ensureDownloadsFolder(); manager.refreshCacheSize() }
        .fileImporter(isPresented: $showingFolderPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else {
                    folderPickerMessage = settings.text("未收到任何文件夹。", "未返回文件夹。")
                    folderPickerAlert = true
                    return
                }
                do {
                    try manager.selectDownloadsFolder(url)
                    folderPickerMessage = settings.text("已选文件夹： ", "已选目录：") + url.lastPathComponent
                } catch {
                    folderPickerMessage = settings.text("无法使用该文件夹： ", "无法用文件夹： ") + error.localizedDescription
                }
            case .failure(let error):
                folderPickerMessage = settings.text("无法选择文件夹： ", "无法选择文件夹： ") + error.localizedDescription
            }
            folderPickerAlert = true
        }
        .alert(settings.text("下载文件夹", "Download folder"), isPresented: $folderPickerAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(folderPickerMessage)
        }
    }

    private func settingsGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.caption.bold()).foregroundStyle(.secondary).tracking(1)
            VStack(alignment: .leading, spacing: 12, content: content)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(GlassSurface(cornerRadius: 23, tint: settings.accent.opacity(0.08)))
        }
    }

    private func colorChoice(_ id: String, title: String, color: Color) -> some View {
        Button { settings.accentName = id } label: {
            VStack(spacing: 7) {
                Circle().fill(color.gradient).frame(width: 34, height: 34)
                    .overlay(Circle().stroke(.white.opacity(settings.accentName == id ? 0.95 : 0.15), lineWidth: settings.accentName == id ? 3 : 1))
                    .overlay {
                        if settings.accentName == id { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) }
                    }
                Text(title).font(.caption2).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }
}

struct ContentView: View {
    @EnvironmentObject private var manager: DownloadManager
    @EnvironmentObject private var settings: AppSettings
    @State private var showingSettings = false
    @State private var showingDownloadsFolder = false
    @StateObject private var browser = BrowserStore()
    @StateObject private var archives = ArchiveCenter()
    @StateObject private var torrents = TorrentCenter()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var actualScheme
    @State private var section = 1
    @State private var downloadFilter = "all"
    @StateObject private var uploads = BuzzUploads.shared

    private var accent: Color { settings.accent }
    private var sectionSubtitle: String {
        switch section {
        case 0: return settings.text("浏览网页并下载", "浏览网页并下载")
        case 1: return settings.text("你的下载中心", "你的下载中心")
        case 2: return settings.text("压缩包与拼接", "压缩包与文件拼接")
        case 3: return settings.text("BitTorrent 传输", "BitTorrent 传输")
        default: return settings.text("在云端分享文件", "在云端分享文件")
        }
    }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 12) {
                header
                Group {
                    if section == 0 {
                        BrowserView(store: browser)
                    } else if section == 2 {
                        ArchiveView(center: archives)
                    } else if section == 3 {
                        TorrentView(center: torrents)
                    } else if section == 4 {
                        BuzzUploadView(uploads: uploads)
                    } else {
                        downloadsPanel
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                sectionPicker
            }
            .padding(.top, 9)
            .padding(.bottom, 7)
        }
        .preferredColorScheme(settings.colorScheme)
        .sheet(isPresented: $showingSettings) {
            SettingsView().environmentObject(settings).environmentObject(manager)
        }
        .sheet(isPresented: $showingDownloadsFolder) {
            DownloadsFolderView().environmentObject(manager).environmentObject(settings)
        }
        .alert(settings.text("提示", "提示"), isPresented: Binding(
            get: { manager.lastMessage != nil },
            set: { if !$0 { manager.lastMessage = nil } }
        )) {
            Button("OK") { manager.lastMessage = nil }
        } message: { Text(manager.lastMessage ?? "") }
        .onAppear {
            manager.ensureDownloadsFolder()
            torrents.launch()
            browser.onDownload = { url, cookies, referer, userAgent in
                manager.addDownload(url: url, cookies: cookies, referer: referer, userAgent: userAgent)
                section = 1
            }
        }
        .onOpenURL { url in
            if url.isFileURL && url.pathExtension.lowercased() == "torrent" {
                section = 3
                torrents.importFiles([url])
            } else if url.scheme?.lowercased() == "magnet" {
                section = 3
                torrents.addMagnet(url.absoluteString)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { torrents.checkpoint() }
        }
        .onReceive(manager.$items.removeDuplicates(by: { lhs, rhs in
            lhs.map { $0.id.uuidString + $0.state.rawValue } == rhs.map { $0.id.uuidString + $0.state.rawValue }
        })) { items in
            archives.observe(items, folder: manager.destinationFolderURL,
                             idle: !items.contains { $0.state == .downloading || $0.state == .verifying || $0.state == .queued })
        }
        .tint(accent)
    }

    private var background: some View {
        ZStack {
            (actualScheme == .light
             ? Color(red: 0.93, green: 0.95, blue: 0.985)
             : Color(red: 0.018, green: 0.031, blue: 0.060))
            RadialGradient(colors: [accent.opacity(actualScheme == .light ? 0.18 : 0.34), .clear],
                           center: .topTrailing, startRadius: 5, endRadius: 440)
            RadialGradient(colors: [Color(red: 0.10, green: 0.36, blue: 0.78).opacity(actualScheme == .light ? 0.08 : 0.22), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.48)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "arrow.down.to.line.compact")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 43, height: 43)
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(.white.opacity(0.42), lineWidth: 0.8))
            .shadow(color: accent.opacity(0.24), radius: 12, y: 5)

            VStack(alignment: .leading, spacing: 2) {
                Text("TikiDownload")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .tracking(-0.7)
                Text(sectionSubtitle)
                    .font(.caption)
                    .foregroundStyle(settings.mutedForeground)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if section == 1 {
                HStack(spacing: 5) {
                    Circle().fill(manager.activeCount > 0 ? Color.green : settings.mutedForeground.opacity(0.6)).frame(width: 6, height: 6)
                    Text(manager.activeCount > 0 ? settings.text("En marcha", "Running") : settings.text("就绪", "Ready"))
                        .font(.caption2.weight(.semibold))
                }
                .padding(.horizontal, 9).padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 0.7))
            }
            Button { showingSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(settings.foreground)
                    .frame(width: 42, height: 42)
                    .modifier(GlassSurface(cornerRadius: 21, tint: accent.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(settings.text("设置", "设置"))
        }
        .padding(.horizontal, 18)
    }

    private var sectionPicker: some View {
        HStack(spacing: 3) {
            sectionButton(settings.text("Web", "Web"), icon: "safari", value: 0)
            sectionButton(settings.text("下载", "Downloads"), icon: "arrow.down.circle.fill", value: 1)
            sectionButton(settings.text("Archivos", "Files"), icon: "archivebox.fill", value: 2)
            sectionButton("种子", icon: "network", value: 3)
            sectionButton(settings.text("上传", "Uploads"), icon: "cloud.upload.fill", value: 4)
        }
        .padding(5)
        .modifier(GlassSurface(cornerRadius: 25, tint: accent.opacity(0.10)))
        .padding(.horizontal, 14)
    }

    private func sectionButton(_ title: String, icon: String, value: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) { section = value }
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                    if value == 1 && manager.activeCount > 0 {
                        Circle().fill(Color.green).frame(width: 7, height: 7).offset(x: 4, y: -3)
                    }
                }
                Text(title).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.78)
            }
            .foregroundStyle(section == value ? settings.foreground : settings.mutedForeground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background {
                if section == value {
                    Capsule().fill(.ultraThinMaterial)
                        .overlay(Capsule().fill(accent.opacity(0.16)))
                        .overlay(Capsule().stroke(.white.opacity(0.30), lineWidth: 0.8))
                        .shadow(color: accent.opacity(0.13), radius: 9, y: 3)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var visibleDownloads: [DownloadItem] {
        switch downloadFilter {
        case "active": return manager.items.filter { $0.state == .downloading || $0.state == .queued || $0.state == .verifying }
        case "finished": return manager.items.filter { $0.state == .completed }
        case "attention": return manager.items.filter { $0.state == .paused || $0.state == .failed }
        default: return manager.items
        }
    }

    private var downloadsPanel: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 15) {
                StoragePanel(
                    folder: manager.destinationFolderURL,
                    remaining: manager.items.filter { $0.state != .completed }.reduce(Int64(0)) { $0 + max(0, ($1.expectedBytes ?? 0) - $1.receivedBytes) },
                    extra: manager.items.filter { $0.state != .completed }.reduce(Int64(0)) { $0 + manager.assemblyExtra($1) },
                    detail: settings.text("针对下载与拼接的预防性保护。", "针对下载与拼接的预防性保护。")
                )

                SpeedHeroCard(manager: manager)

                HStack(spacing: 10) {
                    Image(systemName: "link")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                    TextField(settings.text("粘贴直链", "粘贴直链"), text: $manager.urlText)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit(manager.addDownload)
                        .font(.subheadline)
                    if !manager.urlText.isEmpty {
                        Button { manager.urlText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }.buttonStyle(.plain)
                    }
                    Button(action: manager.addDownload) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 29, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(accent, settings.foreground.opacity(0.9))
                    }
                    .disabled(manager.urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel(settings.text("开始下载", "Start download"))
                }
                .padding(.horizontal, 15).padding(.vertical, 13)
                .modifier(GlassSurface(cornerRadius: 19, tint: .white.opacity(0.07)))

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(settings.text("传输", "Transfers"))
                            .font(.title3.weight(.bold))
                        Text(settings.text("你的近期活动", "你的近期活动"))
                            .font(.caption).foregroundStyle(settings.mutedForeground)
                    }
                    Spacer()
                    Button { manager.ensureDownloadsFolder(); showingDownloadsFolder = true } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 38, height: 38)
                            .modifier(GlassSurface(cornerRadius: 19, tint: accent.opacity(0.11)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(settings.text("Abrir carpeta", "Open folder"))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip("all", settings.text("全部", "All"), count: manager.items.count)
                        filterChip("active", settings.text("进行中", "Active"), count: manager.items.filter { $0.state == .downloading || $0.state == .queued || $0.state == .verifying }.count)
                        filterChip("finished", settings.text("已完成", "Completed"), count: manager.items.filter { $0.state == .completed }.count)
                        filterChip("attention", settings.text("已暂停", "Paused"), count: manager.items.filter { $0.state == .paused || $0.state == .failed }.count)
                    }
                }
                if visibleDownloads.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: manager.items.isEmpty ? "arrow.down.document" : "line.3.horizontal.decrease.circle")
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(accent.opacity(0.9))
                        Text(manager.items.isEmpty
                             ? settings.text("下一次下载从这里开始", "下一次下载从这里开始")
                             : settings.text("此分类下没有传输任务", "此分类无传输任务"))
                            .font(.headline)
                        Text(manager.items.isEmpty
                             ? settings.text("粘贴链接或浏览网页进行下载。", "粘贴链接或浏览网页下载。")
                             : settings.text("换个筛选条件查看你的文件。", "换个筛选条件查看文件。"))
                            .font(.subheadline).foregroundStyle(settings.mutedForeground)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 34).padding(.horizontal, 18)
                    .modifier(GlassSurface(cornerRadius: 24, tint: .white.opacity(0.045)))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(visibleDownloads) { item in
                            DownloadRow(item: item)
                                .padding(14)
                                .modifier(GlassSurface(cornerRadius: 22, tint: .white.opacity(0.055)))
                                .contextMenu {
                                    Button(role: .destructive) { manager.remove(item.id) } label: {
                                        Label(settings.text("删除下载", "Remove download"), systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill").foregroundStyle(accent)
                    Text(settings.text("已存到「文件」· ", "存入「文件」·") + manager.destinationDisplayName)
                }
                .font(.caption2).foregroundStyle(settings.mutedForeground)
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 18)
        }
        .scrollIndicators(.hidden)
    }

    private func filterChip(_ value: String, _ title: String, count: Int) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.18)) { downloadFilter = value } } label: {
            HStack(spacing: 6) {
                Text(title)
                Text("\(count)").font(.system(size: 10, weight: .bold, design: .rounded)).monospacedDigit()
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(sectionChipText(value).opacity(0.13), in: Capsule())
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(downloadFilter == value ? settings.foreground : settings.mutedForeground)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background {
                Capsule().fill(downloadFilter == value ? accent.opacity(0.23) : Color.white.opacity(0.045))
                    .overlay(Capsule().stroke(.white.opacity(downloadFilter == value ? 0.25 : 0.08), lineWidth: 0.8))
            }
        }
        .buttonStyle(.plain)
    }

    private func sectionChipText(_ value: String) -> Color {
        value == "active" ? .green : (value == "attention" ? .orange : accent)
    }
}

private struct SpeedHeroCard: View {
    @ObservedObject var manager: DownloadManager
    @EnvironmentObject private var settings: AppSettings
    @State private var samples = Array(repeating: 0.0, count: 34)
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var speed: Double {
        manager.items.filter { $0.state == .downloading }
            .reduce(0.0) { $0 + max(0, $1.speedBytesPerSecond ?? 0) }
    }
    private var speedText: String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, speed)), countStyle: .file) + "/s"
    }
    private var active: Int { manager.activeCount }
    private var completed: Int { manager.items.filter { $0.state == .completed }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label(settings.text("总速度", "总速度"), systemImage: "waveform.path")
                    .font(.caption.weight(.bold)).tracking(1.1)
                    .foregroundStyle(settings.mutedForeground)
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(active > 0 ? Color.green : settings.mutedForeground.opacity(0.6)).frame(width: 6, height: 6)
                    Text(manager.connectionMode == "auto" ? "智能TURBO" : manager.connectionModeLabel.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .rounded)).tracking(0.7)
                }
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(settings.accent.opacity(0.12), in: Capsule())
            }
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(speedText)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(-1.2).monospacedDigit().contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.72)
                Spacer(minLength: 0)
                Image(systemName: active > 0 ? "arrow.down.forward.circle.fill" : "speedometer")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(settings.accent.opacity(0.95))
            }
            SpeedSparkline(samples: samples, accent: settings.accent)
                .frame(height: 38)
                .accessibilityLabel(settings.text("最近速度图表", "最近速度图表"))
            HStack(spacing: 9) {
                speedMetric(settings.text("进行中", "Active"), value: "\(active)", icon: "arrow.down.circle.fill", color: .green)
                speedMetric(settings.text("已完成", "Completed"), value: "\(completed)", icon: "checkmark.circle.fill", color: settings.accent)
                speedMetric(settings.text("Archivos", "Files"), value: "\(manager.items.count)", icon: "doc.fill", color: settings.mutedForeground)
            }
        }
        .padding(16)
        .modifier(GlassSurface(cornerRadius: 25, tint: settings.accent.opacity(0.13)))
        .onReceive(ticker) { _ in
            samples.append(speed)
            if samples.count > 34 { samples.removeFirst(samples.count - 34) }
        }
    }

    private func speedMetric(_ title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(value).font(.subheadline.weight(.bold)).monospacedDigit()
                Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(settings.mutedForeground).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct SpeedSparkline: View {
    let samples: [Double]
    let accent: Color
    var body: some View {
        GeometryReader { geometry in
            let maxValue = max(samples.max() ?? 0, 1)
            Path { path in
                for (index, value) in samples.enumerated() {
                    let x = geometry.size.width * CGFloat(index) / CGFloat(max(1, samples.count - 1))
                    let y = geometry.size.height * (1 - CGFloat(value / maxValue) * 0.88) - 1
                    if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(LinearGradient(colors: [accent.opacity(0.35), accent, Color.cyan.opacity(0.85)], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct DownloadsFolderView: View {
    @EnvironmentObject private var manager: DownloadManager
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var files: [URL] = []
    @State private var previewURL: URL?

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack {
                        Image(systemName: "folder.fill").foregroundStyle(.yellow)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(manager.destinationDisplayName).font(.headline)
                            Text(settings.text("TikiDownload 的目标文件夹", "TikiDownload 下载目标"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section(settings.text("已保存的文件", "Saved files")) {
                    if files.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "folder").font(.largeTitle).foregroundStyle(.secondary)
                            Text(settings.text("文件夹为空。已完成的下载会显示在这里。", "文件夹为空。已完成的下载会显示在这里。"))
                                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                        }
                    } else {
                        ForEach(files, id: \.absoluteString) { url in
                            Button { previewURL = url } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: url.hasDirectoryPath ? "folder.fill" : "doc")
                                        .foregroundStyle(url.hasDirectoryPath ? .yellow : settings.accent)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(url.lastPathComponent).foregroundStyle(.primary).lineLimit(1)
                                        Text(fileSize(url)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "eye").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(settings.text("下载文件夹", "下载文件夹"))
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(settings.text("关闭", "Close")) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { reload() } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .onAppear { reload() }
        }
        .quickLookPreview($previewURL)
    }

    private func reload() { files = manager.listDestinationFiles() }
    private func fileSize(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return url.hasDirectoryPath ? settings.text("文件夹", "Folder") : ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

private struct DownloadRow: View {
    @EnvironmentObject private var manager: DownloadManager
    @EnvironmentObject private var settings: AppSettings
    @State private var previewURL: URL?
    let item: DownloadItem

    private var accent: Color { settings.accent }
    private var activeThreads: Int { manager.activeThreadsByID[item.id] ?? 0 }
    private var targetThreads: Int { manager.targetThreadsByID[item.id] ?? max(1, activeThreads) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 11) {
                DownloadProgressRing(progress: item.progress, state: item.state, accent: accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.fileName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Circle().fill(statusColor).frame(width: 6, height: 6)
                        Text(statusText).font(.caption.weight(.medium)).foregroundStyle(settings.mutedForeground)
                    }
                }
                Spacer(minLength: 4)
                controls
            }

            if item.state == .downloading || item.state == .verifying || item.state == .completed {
                VStack(spacing: 6) {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.09))
                            Capsule().fill(LinearGradient(colors: [accent.opacity(0.75), accent], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(4, geometry.size.width * min(1, max(0, item.progress))))
                        }
                    }
                    .frame(height: 6)
                    HStack {
                        Text(item.formattedProgress).font(.caption2.monospacedDigit().weight(.medium))
                        Spacer()
                        Text("\(Int(item.progress * 100))%")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(accent)
                    }
                    .foregroundStyle(settings.mutedForeground)
                }
            }

            if item.state == .downloading {
                HStack(spacing: 7) {
                    infoPill(icon: "speedometer", text: item.formattedSpeed, tint: accent)
                    infoPill(icon: "square.stack.3d.up", text: "\(activeThreads)/\(max(1, targetThreads))", tint: activeThreads > 0 ? .green : .orange)
                    Spacer(minLength: 0)
                    Label(compactETA, systemImage: "clock")
                        .font(.caption2.weight(.medium)).foregroundStyle(settings.mutedForeground)
                        .lineLimit(1)
                }
            } else if item.state == .verifying {
                Label(settings.text("正在校验文件并拼接分片", "正在校验文件并拼接分片"), systemImage: "checkmark.shield")
                    .font(.caption2.weight(.medium)).foregroundStyle(settings.mutedForeground)
            } else if item.state == .completed, let url = manager.fileURL(for: item) {
                HStack(spacing: 14) {
                    Label(settings.text("Verificado", "Verified"), systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                    Spacer()
                    Button { previewURL = url } label: {
                        Label(settings.text("打开", "Open"), systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.plain).foregroundStyle(accent)
                    ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel(settings.text("分享文件", "Share file"))
                }
                .font(.caption.weight(.semibold))
            }

            if let error = item.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2).foregroundStyle(.orange).lineLimit(3)
            }
        }
        .quickLookPreview($previewURL)
    }

    private var compactETA: String {
        guard let seconds = item.estimatedSecondsRemaining else { return settings.text("Calculando ETA", "Calculating ETA") }
        if seconds >= 3600 { return "\(seconds / 3600) h \((seconds % 3600) / 60) min" }
        if seconds >= 60 { return "\(seconds / 60) min \(seconds % 60) s" }
        return "\(seconds) s"
    }

    private var statusColor: Color {
        switch item.state {
        case .downloading: return .green
        case .completed: return .green
        case .failed: return .red
        case .paused: return .orange
        case .verifying: return accent
        case .queued: return .secondary
        }
    }

    private var statusText: String {
        switch item.state {
        case .queued: return settings.text("En espera", "Queued")
        case .downloading: return settings.text("下载中", "下载中")
        case .paused: return settings.text("已暂停", "Paused")
        case .verifying: return settings.text("正在校验完整性…", "校验完整性…")
        case .completed: return settings.text("已完成并校验", "已完成并校验")
        case .failed: return settings.text("需要处理", "Needs attention")
        }
    }

    private func infoPill(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(text).foregroundStyle(settings.foreground).lineLimit(1)
        }
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(.white.opacity(0.055), in: Capsule())
    }

    @ViewBuilder private var controls: some View {
        switch item.state {
        case .downloading:
            Button { manager.pause(item.id) } label: {
                Image(systemName: "pause.fill").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white).frame(width: 34, height: 34)
                    .background(accent.gradient, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel(settings.text("Pausar", "Pause"))
        case .paused, .queued, .failed:
            Button { manager.resume(item.id) } label: {
                Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white).frame(width: 34, height: 34)
                    .background(accent.gradient, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel(settings.text("继续", "Resume"))
        case .verifying:
            ProgressView().controlSize(.small).frame(width: 34, height: 34)
        case .completed:
            Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
                .frame(width: 34, height: 34)
        }
    }
}

private struct DownloadProgressRing: View {
    let progress: Double
    let state: DownloadItem.State
    let accent: Color
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.09), lineWidth: 4)
            Circle().trim(from: 0, to: min(1, max(0, progress)))
                .stroke(state == .completed ? Color.green : accent,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if state == .completed {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.green)
            } else if state == .failed {
                Image(systemName: "exclamationmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.red)
            } else {
                Text("\(Int(progress * 100))")
                    .font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(.primary)
            }
        }
        .frame(width: 43, height: 43)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(progress * 100)) por ciento")
    }
}

struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }
    func body(content: Content) -> some View {
        glass(content)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.08), .white.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.9))
            .shadow(color: .black.opacity(0.12), radius: 9, x: 0, y: 5)
    }
    @ViewBuilder private func glass(_ content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.clear.tint(tint.opacity(0.45)), in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .background(tint, in: shape)
        }
    }
}


private struct PerformancePanel: View {
    @ObservedObject var monitor: PerformanceMonitor
    @EnvironmentObject private var settings: AppSettings
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(settings.text("RAM del proceso", "Process memory")).font(.caption)
            Text(PerformanceMonitor.format(monitor.current)).font(.largeTitle.monospacedDigit().bold())
            GeometryReader { geo in
                Path { path in
                    let values = monitor.graph
                    let ceiling = Double(max(values.max() ?? 1, 1))
                    for (i, value) in values.enumerated() {
                        let point = CGPoint(x: geo.size.width * CGFloat(i) / CGFloat(max(1, values.count - 1)), y: geo.size.height * (1 - CGFloat(Double(value) / ceiling)))
                        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }.stroke(settings.accent, lineWidth: 2)
            }.frame(height: 60).accessibilityHidden(true)
            metric(settings.text("Pico de sesión", "Session peak"), PerformanceMonitor.format(monitor.peak))
            metric(settings.text("采样均值", "Sample average"), PerformanceMonitor.format(UInt64(max(0, monitor.average))))
            metric(settings.text("RAM física", "Physical RAM"), PerformanceMonitor.format(ProcessInfo.processInfo.physicalMemory))
            metric(settings.text("进程占用估算", "进程占用估算余量"), monitor.available.map { PerformanceMonitor.format($0) } ?? "—")
            metric(settings.text("Estado térmico", "Thermal state"), monitor.thermal)
            Text(settings.text("在 iOS 运行本应用期间每秒采样。不含独立的 WebKit 进程，采样间隔内的峰值可能未被记录。", "运行期间每秒采样。不含独立 WebKit 进程，采样间隔内的峰值可能未被记录。")).font(.caption).foregroundStyle(.secondary)
            Button(settings.text("重置会话统计", "重置会话统计")) { monitor.resetSession() }.buttonStyle(.bordered)
            ForEach(Array(monitor.records.prefix(10))) { record in
                Divider()
                Text(record.name).font(.caption.bold()).lineLimit(2)
                metric(settings.text("下载/拼接期间的峰值", "传输/拼接峰值"), PerformanceMonitor.format(record.peak))
                metric(settings.text("拼接峰值", "Assembly peak"), record.assemblyPeak > 0 ? PerformanceMonitor.format(record.assemblyPeak) : "—")
                metric(settings.text("已记录的拼接耗时", "已记录拼接耗时"), String(format: "%.1f s", record.assemblySeconds))
            }
            ShareLink(item: monitor.report) { Label(settings.text("导出报告", "Export report"), systemImage: "square.and.arrow.up") }
            Text(settings.text("历史记录统计共享进程，不是每个文件的独占内存。", "历史统计共享进程，不是每个文件的独占内存。")).font(.caption2).foregroundStyle(.secondary)
        }
    }
    private func metric(_ label: String, _ value: String) -> some View {
        HStack { Text(label).font(.caption); Spacer(); Text(value).font(.caption.monospacedDigit().weight(.semibold)) }
    }
}


struct StoragePanel: View {
    @EnvironmentObject private var settings: AppSettings
    let folder: URL
    let remaining: Int64?
    let extra: Int64?
    let detail: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            let free = StorageGuard.free(folder)
            let critical = free.map { $0 < StorageGuard.reserve } ?? false
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Image(systemName: critical ? "externaldrive.badge.exclamationmark" : "externaldrive.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(critical ? Color.orange : settings.accent)
                        .frame(width: 34, height: 34)
                        .background((critical ? Color.orange : settings.accent).opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(settings.text("存储", "存储"))
                            .font(.subheadline.weight(.semibold))
                        Text(critical ? settings.text("保护已启用", "保护已启用") : settings.text("可用空间", "Available space"))
                            .font(.caption2).foregroundStyle(settings.mutedForeground)
                    }
                    Spacer()
                    Text(free.map { StorageGuard.format($0) } ?? "—")
                        .font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit()
                }
                if remaining != nil || extra != nil {
                    HStack(spacing: 7) {
                        if let remaining {
                            storageMetric(settings.text("剩余", "剩余"), value: StorageGuard.format(remaining), icon: "arrow.down.to.line")
                        }
                        if let extra {
                            storageMetric(settings.text("Ensamblado", "Assembly"), value: StorageGuard.format(extra), icon: "square.stack.3d.up")
                        }
                    }
                }
                if let free, free < StorageGuard.reserve {
                    Label(settings.text("可用空间不足 512 MiB：下载将受保护。", "可用空间不足 512 MiB：下载将受保护。"), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                } else if let free, let remaining, let extra,
                          Double(remaining) + Double(extra) + Double(StorageGuard.reserve) > Double(free) {
                    Label(settings.text("结束时空间可能不足。", "结束时空间可能不足。"), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                }
                Text(detail).font(.system(size: 10)).foregroundStyle(settings.mutedForeground).lineLimit(2)
            }
            .padding(13)
            .modifier(GlassSurface(cornerRadius: 20, tint: settings.accent.opacity(0.075)))
        }
    }

    private func storageMetric(_ title: String, value: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(settings.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(settings.mutedForeground)
                Text(value).font(.caption2.weight(.semibold)).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

// All three cloud providers read the selected original file directly; GoFile uses a bounded-memory multipart stream.
struct BuzzUpload: Codable, Identifiable {
    var id = UUID()
    var name: String
    var size: Int64
    var sent: Int64 = 0
    var state = "queued"
    var link: URL?
    var error: String?
    var speed: Double = 0
    var provider: String?
}

final class BuzzUploads: NSObject, ObservableObject, URLSessionDataDelegate, URLSessionTaskDelegate, UIDocumentPickerDelegate {
    static let shared = BuzzUploads()
    static let identifier = "com.tiki.TikiDownload.buzzuploads"
    @Published private(set) var items: [BuzzUpload] = []
    @Published var message: String?
    @Published var preparing = false
    @Published var provider = "Buzzheavier"
    @Published var selectedFiles: [URL] = []
    private var activePicker: UIDocumentPickerViewController?
    private var importOptions = (account: "", parent: "", location: "")
    func openImporter(account: String, parent: String, location: String) {
        importOptions = (account, parent, location)
        pickerStatus = "打开文件…"
        if let old = activePicker, old.presentingViewController != nil { pickerStatus = "选择器已打开。"; return }
        activePicker = nil
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            pickerStatus = "未找到活动窗口。"; return
        }
        var presenter = root
        while let next = presenter.presentedViewController { presenter = next }
        // Open the provider document in place. No full-file copy is created for any cloud service.
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: false)
        picker.allowsMultipleSelection = true
        picker.delegate = self
        activePicker = picker
        presenter.present(picker, animated: true)
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        activePicker = nil
        receiveImport(.success(urls))
    }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        activePicker = nil
        pickerStatus = "选择已取消。"
    }
    func receiveImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else { pickerStatus = "未收到任何文件。"; return }
            pickerStatus = "Recibidos: \(urls.count). Preparando subida…"
            add(urls, account: importOptions.account, parent: importOptions.parent, location: importOptions.location)
        case .failure(let error):
            pickerStatus = "Selector: " + error.localizedDescription
            message = pickerStatus
        }
    }
    @Published var pickerStatus = "选择一个文件以开始。"
    private var dropDriveJobs: [UUID: Task<Void, Never>] = [:]
    private var dropDriveSamples: [UUID: (Date, Int64)] = [:]
    // Direct uploads retain the original security-scoped URL instead of staging a full copy.
    private var directSourceURLs: [UUID: URL] = [:]
    private var directScopedAccess: Set<UUID> = []
    private var directStreams: [Int: InputStream] = [:]
    private var directStreamBodies: [Int: TikiGoFileMultipartBody] = [:]
    private var directPayloadOffsets: [Int: Int64] = [:]
    private var directCoordinationSemaphores: [Int: DispatchSemaphore] = [:]
    private var responses: [String: Data] = [:]
    private var samples: [String: (Date, Int64)] = [:]
    var backgroundCompletion: (() -> Void)?
    private let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("BuzzUploads", isDirectory: true)
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        c.sessionSendsLaunchEvents = true
        c.isDiscretionary = false
        c.timeoutIntervalForResource = 7 * 24 * 3600
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    private lazy var directSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false
        c.httpCookieStorage = nil
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 90
        c.timeoutIntervalForResource = 7 * 24 * 3600
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    override private init() {
        super.init()
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // Remove only abandoned DropDrive segment caches from a prior process.
        try? FileManager.default.removeItem(at: dropDriveCacheRoot)
        var folder = root
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        if let data = try? Data(contentsOf: root.appendingPathComponent("history.json")), let saved = try? JSONDecoder().decode([BuzzUpload].self, from: data) { items = saved }
    }
    func connect() {
        session.getAllTasks { backgroundTasks in
            self.directSession.getAllTasks { directTasks in
                DispatchQueue.main.async {
                    let ids = Set((backgroundTasks + directTasks).compactMap { $0.taskDescription })
                    for i in self.items.indices where ["queued", "uploading"].contains(self.items[i].state) &&
                        !ids.contains(self.items[i].id.uuidString) && self.dropDriveJobs[self.items[i].id] == nil {
                        if self.items[i].provider == "DropDrive" {
                            try? FileManager.default.removeItem(at: self.dropDrivePartDirectory(self.items[i].id))
                        }
                        self.items[i].state = "failed"
                        self.items[i].error = "关闭应用导致直传中断。请重新选择文件后重试。"
                    }
                    self.save()
                }
            }
        }
    }
    @discardableResult
    private func save() -> Bool {
        do {
            try JSONEncoder().encode(items).write(to: root.appendingPathComponent("history.json"), options: .atomic)
            return true
        } catch { message = error.localizedDescription; return false }
    }
    private func staged(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString) }
    private var dropDriveCacheRoot: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TikiDownloadDropDriveParts", isDirectory: true)
    }
    private func dropDrivePartDirectory(_ id: UUID) -> URL {
        dropDriveCacheRoot.appendingPathComponent(id.uuidString, isDirectory: true)
    }
    func add(_ urls: [URL], account: String, parent: String, location: String) {
        if provider == "DropDrive" && !Self.validDropDriveToken(account) {
            message = "请输入你 16 位字符的 DropDrive 账户令牌。"; return
        }
        guard !preparing else { pickerStatus = "已经在准备另一个文件。"; return }
        preparing = true; message = nil
        pickerStatus = "正在检查可直传的文件…"
        let provider = self.provider
        let sources = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
        DispatchQueue.global(qos: .utility).async {
            for (url, access) in sources {
                var keepSecurityScope = false
                defer { if access && !keepSecurityScope { url.stopAccessingSecurityScopedResource() } }
                do {
                    var coordinationError: NSError?
                    var fileError: Error?
                    var size: Int64 = 0
                    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readableURL in
                        do {
                            let values = try readableURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                            guard values.isRegularFile == true, let bytes = values.fileSize, bytes > 0 else {
                                throw NSError(domain: "BuzzUpload", code: 2, userInfo: [NSLocalizedDescriptionKey: "请选择一个正常的非空文件。"])
                            }
                            size = Int64(bytes)
                        } catch { fileError = error }
                    }
                    if let error = coordinationError { throw error }
                    if let error = fileError { throw error }
                    let id = UUID()
                    let fileSize = size
                    DispatchQueue.main.async {
                        self.items.insert(BuzzUpload(id: id, name: url.lastPathComponent, size: fileSize, provider: provider), at: 0)
                        self.directSourceURLs[id] = url
                        if access { self.directScopedAccess.insert(id) }
                        self.start(id, account: account, parent: parent, location: location)
                    }
                    keepSecurityScope = true
                } catch {
                    DispatchQueue.main.async { self.message = url.lastPathComponent + ": " + error.localizedDescription }
                }
            }
            DispatchQueue.main.async {
                self.preparing = false
                self.pickerStatus = self.message ?? "Subida directa iniciada. El archivo original no se copia a TikiDownload. Mantén la app abierta."
            }
        }
    }
    func start(_ id: UUID, account: String, parent: String, location: String) {
        guard let i = items.firstIndex(where: { $0.id == id }), ["queued", "failed", "cancelled"].contains(items[i].state) else { return }
        if items[i].provider == "DropDrive" {
            guard directSourceURLs[id] != nil || FileManager.default.fileExists(atPath: staged(id).path) else {
                message = "不再保留对原始文件的访问权限。请重新选择以开始新的上传。"; return
            }
            startDropDrive(id, account: account)
            return
        }
        if let source = directSourceURLs[id] {
            if !directScopedAccess.contains(id), source.startAccessingSecurityScopedResource() {
                directScopedAccess.insert(id)
            }
            switch items[i].provider ?? "Buzzheavier" {
            case "GoFile": startGoFileDirect(id, source: source)
            default: startBuzzDirect(id, account: account, parent: parent, location: location, source: source)
            }
            return
        }
        guard FileManager.default.fileExists(atPath: staged(id).path) else { message = "临时文件不可用。请重新选择原始文件。"; return }
        if items[i].provider == "GoFile" {
            let name = items[i].name
            let source = staged(id)
            let body = root.appendingPathComponent(id.uuidString + ".multipart")
            let boundary = "Tiki-" + UUID().uuidString
            items[i].state = "queued"; save()
            DispatchQueue.global(qos: .utility).async {
                do {
                    let free = try self.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage ?? 0
                    let size = (try source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    guard free > Int64(size) + 512 * 1024 * 1024 else { throw URLError(.dataLengthExceedsMaximum) }
                    try? FileManager.default.removeItem(at: body)
                    guard FileManager.default.createFile(atPath: body.path, contents: nil) else { throw URLError(.cannotCreateFile) }
                    let output = try FileHandle(forWritingTo: body); defer { try? output.close() }
                    let input = try FileHandle(forReadingFrom: source); defer { try? input.close() }
                    let safe = name.replacingOccurrences(of: "\r", with: "_").replacingOccurrences(of: "\n", with: "_").replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\\", with: "_")
                    try output.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safe)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
                    while let data = try input.read(upToCount: 1024*1024), !data.isEmpty { try output.write(contentsOf: data) }
                    try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8)); try output.synchronize()
                    DispatchQueue.main.async {
                        guard let j = self.items.firstIndex(where: { $0.id == id }) else { return }
                        var request = URLRequest(url: URL(string: "https://upload.gofile.io/uploadfile")!)
                        request.httpMethod = "POST"; request.setValue("multipart/form-data; boundary=" + boundary, forHTTPHeaderField: "Content-Type")
                        let task = self.session.uploadTask(with: request, fromFile: body); task.taskDescription = id.uuidString
                        self.items[j].state = "uploading"; self.items[j].sent = 0; self.items[j].error = nil; self.save(); task.resume()
                    }
                } catch { try? FileManager.default.removeItem(at: body); DispatchQueue.main.async { if let j = self.items.firstIndex(where: { $0.id == id }) { self.items[j].state = "failed"; self.items[j].error = error.localizedDescription; self.save() } } }
            }
            return
        }
        var c = URLComponents(); c.scheme = "https"; c.host = "w.buzzheavier.com"
        var allowed = CharacterSet.urlPathAllowed; allowed.remove(charactersIn: "/%?#")
        guard let name = items[i].name.addingPercentEncoding(withAllowedCharacters: allowed), items[i].name.count <= 500 else { message = "名称无效。"; return }
        let token = account.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = parent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.isEmpty || (!folder.isEmpty && folder.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil) else { message = "填写你账户的文件夹 ID。"; return }
        c.percentEncodedPath = (token.isEmpty ? "/" : "/\(folder)/") + name
        if !location.isEmpty { c.queryItems = [URLQueryItem(name: "locationId", value: location)] }
        guard let url = c.url else { return }
        var r = URLRequest(url: url); r.httpMethod = "PUT"; r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        let task = session.uploadTask(with: r, fromFile: staged(id)); task.taskDescription = id.uuidString
        items[i].state = "uploading"; items[i].sent = 0; items[i].speed = 0; items[i].error = nil; save(); task.resume()
    }
    private func startBuzzDirect(_ id: UUID, account: String, parent: String, location: String, source: URL) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var c = URLComponents(); c.scheme = "https"; c.host = "w.buzzheavier.com"
        var allowed = CharacterSet.urlPathAllowed; allowed.remove(charactersIn: "/%?#")
        guard let name = items[i].name.addingPercentEncoding(withAllowedCharacters: allowed), items[i].name.count <= 500 else {
            items[i].state = "failed"; items[i].error = "文件名无效。"; releaseDirectSourceAccess(id, discardURL: false); save(); return
        }
        let token = account.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = parent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.isEmpty || (!folder.isEmpty && folder.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil) else {
            items[i].state = "failed"; items[i].error = "填写你账户的文件夹 ID。"; releaseDirectSourceAccess(id, discardURL: false); save(); return
        }
        c.percentEncodedPath = (token.isEmpty ? "/" : "/\(folder)/") + name
        if !location.isEmpty { c.queryItems = [URLQueryItem(name: "locationId", value: location)] }
        guard let url = c.url else { items[i].state = "failed"; items[i].error = "无法构建 Buzzheavier 地址。"; releaseDirectSourceAccess(id, discardURL: false); save(); return }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        items[i].state = "uploading"; items[i].sent = 0; items[i].speed = 0; items[i].error = nil; items[i].link = nil
        save()

        // Keep the File Provider coordination active for the entire network read.
        DispatchQueue.global(qos: .utility).async {
            var coordinationError: NSError?
            NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readableURL in
                let finished = DispatchSemaphore(value: 0)
                DispatchQueue.main.sync {
                    guard self.items.contains(where: { $0.id == id && $0.state == "uploading" }) else { finished.signal(); return }
                    let task = self.directSession.uploadTask(with: request, fromFile: readableURL)
                    task.taskDescription = id.uuidString
                    self.directCoordinationSemaphores[task.taskIdentifier] = finished
                    self.directPayloadOffsets[task.taskIdentifier] = 0
                    task.resume()
                }
                finished.wait()
            }
            if let coordinationError {
                DispatchQueue.main.async {
                    if let j = self.items.firstIndex(where: { $0.id == id && $0.state == "uploading" }) {
                        self.items[j].state = "failed"; self.items[j].error = coordinationError.localizedDescription
                        self.releaseDirectSourceAccess(id, discardURL: false); self.save()
                    }
                }
            }
        }
    }

    private func startGoFileDirect(_ id: UUID, source: URL) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let name = items[i].name
        let size = items[i].size
        let boundary = "Tiki-" + UUID().uuidString
        items[i].state = "uploading"; items[i].sent = 0; items[i].speed = 0; items[i].error = nil; items[i].link = nil
        save()

        // Coordinate the original provider file until URLSession finishes reading the streamed body.
        DispatchQueue.global(qos: .utility).async {
            var coordinationError: NSError?
            NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readableURL in
                let finished = DispatchSemaphore(value: 0)
                DispatchQueue.main.sync {
                    guard self.items.contains(where: { $0.id == id && $0.state == "uploading" }) else { finished.signal(); return }
                    guard let body = TikiGoFileMultipartBody(fileURL: readableURL, fileName: name, fileSize: size, boundary: boundary) else {
                        if let j = self.items.firstIndex(where: { $0.id == id }) {
                            self.items[j].state = "failed"; self.items[j].error = "无法打开原始文件以进行传输。"
                            self.releaseDirectSourceAccess(id, discardURL: false); self.save()
                        }
                        finished.signal(); return
                    }
                    var request = URLRequest(url: URL(string: "https://upload.gofile.io/uploadfile")!)
                    request.httpMethod = "POST"
                    request.setValue("multipart/form-data; boundary=" + boundary, forHTTPHeaderField: "Content-Type")
                    request.setValue("application/json", forHTTPHeaderField: "Accept")
                    let task = self.directSession.uploadTask(withStreamedRequest: request)
                    task.taskDescription = id.uuidString
                    self.directStreamBodies[task.taskIdentifier] = body
                    self.directPayloadOffsets[task.taskIdentifier] = Int64(body.prefix.count)
                    self.directCoordinationSemaphores[task.taskIdentifier] = finished
                    task.resume()
                }
                finished.wait()
            }
            if let coordinationError {
                DispatchQueue.main.async {
                    if let j = self.items.firstIndex(where: { $0.id == id && $0.state == "uploading" }) {
                        self.items[j].state = "failed"; self.items[j].error = coordinationError.localizedDescription
                        self.releaseDirectSourceAccess(id, discardURL: false); self.save()
                    }
                }
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, needNewBodyStream completionHandler: @escaping (InputStream?) -> Void) {
        guard session === directSession, let body = directStreamBodies[task.taskIdentifier],
              let stream = body.makeStream() else {
            completionHandler(nil); return
        }
        directStreams[task.taskIdentifier] = stream
        completionHandler(stream)
    }

    static func validDropDriveToken(_ value: String) -> Bool {
        let token = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.count == 16 && token.utf8.count == 16 && !token.contains(where: { $0.isWhitespace || $0.isNewline })
    }

    func canRetryDirectUpload(_ id: UUID) -> Bool {
        directSourceURLs[id] != nil || FileManager.default.fileExists(atPath: staged(id).path)
    }

    private func releaseDirectSourceAccess(_ id: UUID, discardURL: Bool) {
        if directScopedAccess.remove(id) != nil, let url = directSourceURLs[id] {
            url.stopAccessingSecurityScopedResource()
        }
        if discardURL { directSourceURLs[id] = nil }
    }

    private func startDropDrive(_ id: UUID, account: String) {
        guard let i = items.firstIndex(where: { $0.id == id }), dropDriveJobs[id] == nil else { return }
        let token = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.validDropDriveToken(token) else {
            items[i].state = "failed"; items[i].error = "请输入你 16 位字符的 DropDrive 账户令牌。"
            releaseDirectSourceAccess(id, discardURL: false)
            save(); return
        }
        let source = directSourceURLs[id] ?? staged(id)
        if directSourceURLs[id] != nil && !directScopedAccess.contains(id) {
            if source.startAccessingSecurityScopedResource() { directScopedAccess.insert(id) }
        }
        let name = items[i].name
        let size = items[i].size
        items[i].state = "uploading"; items[i].sent = 0; items[i].speed = 0
        items[i].error = nil; items[i].link = nil; save()
        dropDriveSamples[id] = (Date(), 0)
        dropDriveJobs[id] = Task { @MainActor [weak self] in
            guard let self else { return }
            let partsDirectory = self.dropDrivePartDirectory(id)
            try? FileManager.default.removeItem(at: partsDirectory)
            try? FileManager.default.createDirectory(at: partsDirectory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: partsDirectory) }
            let client = DropDriveUploadClient(temporaryDirectory: partsDirectory)
            do {
                let link = try await client.upload(source: source, name: name, size: size, token: token) { [weak self] bytes in
                    DispatchQueue.main.async {
                        guard let self, self.dropDriveJobs[id] != nil,
                              let j = self.items.firstIndex(where: { $0.id == id && $0.state == "uploading" }) else { return }
                        let now = Date()
                        let old = self.dropDriveSamples[id] ?? (now, bytes)
                        self.items[j].sent = min(size, max(0, bytes))
                        if bytes < old.1 {
                            self.items[j].speed = 0; self.dropDriveSamples[id] = (now, bytes)
                        } else if now.timeIntervalSince(old.0) >= 1 {
                            self.items[j].speed = Double(bytes - old.1) / now.timeIntervalSince(old.0)
                            self.dropDriveSamples[id] = (now, bytes)
                        }
                    }
                }
                if let j = self.items.firstIndex(where: { $0.id == id }) {
                    self.items[j].state = "completed"; self.items[j].link = link
                    self.items[j].sent = size; self.items[j].speed = 0
                    if self.save() {
                        if self.directSourceURLs[id] == nil { try? FileManager.default.removeItem(at: source) }
                    }
                }
                self.releaseDirectSourceAccess(id, discardURL: true)
            } catch {
                if let j = self.items.firstIndex(where: { $0.id == id }) {
                    let cancelled = Task.isCancelled || (error as NSError).code == NSURLErrorCancelled
                    self.items[j].state = cancelled ? "cancelled" : "failed"
                    self.items[j].speed = 0
                    self.items[j].error = cancelled ? "上传已取消。原始文件未被修改；只要仍可访问即可重试。" :
                        (error as? DropDriveError)?.errorDescription ?? "DropDrive：传输中断。请从头重试。"
                    self.save()
                }
                self.releaseDirectSourceAccess(id, discardURL: false)
            }
            self.dropDriveJobs[id] = nil
            self.dropDriveSamples[id] = nil
        }
    }

    func cancel(_ id: UUID) {
        if let job = dropDriveJobs[id] { job.cancel(); return }
        session.getAllTasks { tasks in tasks.filter { $0.taskDescription == id.uuidString }.forEach { $0.cancel() } }
        directSession.getAllTasks { tasks in tasks.filter { $0.taskDescription == id.uuidString }.forEach { $0.cancel() } }
    }
    func remove(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }), !["queued", "uploading"].contains(items[i].state) else { return }
        releaseDirectSourceAccess(id, discardURL: true)
        try? FileManager.default.removeItem(at: staged(id))
        try? FileManager.default.removeItem(at: dropDrivePartDirectory(id))
        items.remove(at: i); save()
    }
    private func taskKey(_ session: URLSession, _ task: URLSessionTask) -> String {
        (session === directSession ? "direct" : "background") + "-\(task.taskIdentifier)"
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard let i = items.firstIndex(where: { $0.id.uuidString == task.taskDescription }) else { return }
        let key = taskKey(session, task)
        let offset = session === directSession ? (directPayloadOffsets[task.taskIdentifier] ?? 0) : 0
        let payloadSent = max(0, totalBytesSent - offset)
        let displayedSent = min(items[i].size, max(items[i].sent, payloadSent))
        let now = Date(); let old = samples[key] ?? (now, displayedSent)
        items[i].sent = displayedSent
        if now.timeIntervalSince(old.0) >= 1 {
            items[i].speed = Double(max(0, displayedSent - old.1)) / now.timeIntervalSince(old.0)
            samples[key] = (now, displayedSent)
        } else if samples[key] == nil { samples[key] = old }
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let key = taskKey(session, dataTask)
        if (responses[key]?.count ?? 0) + data.count <= 1024 * 1024 { responses[key, default: Data()].append(data) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let key = taskKey(session, task)
        let data = responses.removeValue(forKey: key) ?? Data()
        samples.removeValue(forKey: key)
        if session === directSession {
            directStreams[task.taskIdentifier] = nil
            directStreamBodies[task.taskIdentifier] = nil
            directPayloadOffsets[task.taskIdentifier] = nil
            directCoordinationSemaphores.removeValue(forKey: task.taskIdentifier)?.signal()
        }
        guard let i = items.firstIndex(where: { $0.id.uuidString == task.taskDescription }) else { return }
        let id = items[i].id
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        let wasDirect = directSourceURLs[id] != nil
        items[i].speed = 0
        if items[i].provider == "GoFile" {
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let payload = json?["data"] as? [String: Any]
            let link = (payload?["downloadPage"] as? String).flatMap { URL(string: $0) }
            if error == nil, (200..<300).contains(status), json?["status"] as? String == "ok",
               let link, link.scheme == "https", link.host == "gofile.io" {
                items[i].link = link; items[i].state = "completed"; items[i].sent = items[i].size
                save()
                if wasDirect { releaseDirectSourceAccess(id, discardURL: true) }
                else { try? FileManager.default.removeItem(at: staged(id)) }
            } else {
                items[i].state = (error as NSError?)?.code == NSURLErrorCancelled ? "cancelled" : "failed"
                items[i].error = error?.localizedDescription ?? (json?["status"] as? String ?? "HTTP \(status)")
                save()
                if wasDirect { releaseDirectSourceAccess(id, discardURL: false) }
            }
            try? FileManager.default.removeItem(at: root.appendingPathComponent(id.uuidString + ".multipart"))
            return
        }
        if error == nil && (200..<300).contains(status) {
            let raw = String(data: data, encoding: .utf8) ?? ""
            let json = try? JSONSerialization.jsonObject(with: data)
            items[i].link = Self.link(json) ?? Self.link(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            items[i].state = "completed"; items[i].sent = items[i].size
            if items[i].link == nil { items[i].error = "服务器已接收文件，但未返回可识别的链接。 " + String(raw.prefix(500)) }
            save()
            if wasDirect { releaseDirectSourceAccess(id, discardURL: true) }
            else { try? FileManager.default.removeItem(at: staged(id)) }
        } else {
            items[i].state = (error as NSError?)?.code == NSURLErrorCancelled ? "cancelled" : "failed"
            items[i].error = error?.localizedDescription ?? "HTTP \(status)"
            save()
            if wasDirect { releaseDirectSourceAccess(id, discardURL: false) }
        }
    }
    static func link(_ value: Any?) -> URL? {
        if let s = value as? String, let u = URL(string: s), u.scheme == "https", u.host == "buzzheavier.com" { return u }
        if let d = value as? [String: Any] {
            for k in ["url", "link", "downloadUrl", "data"] { if let u = link(d[k]) { return u } }
            if let id = d["id"] as? String, id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil { return URL(string: "https://buzzheavier.com/" + id) }
        }
        return nil
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) { let done = backgroundCompletion; backgroundCompletion = nil; done?() }
}

struct BuzzUploadView: View {
    @ObservedObject var uploads: BuzzUploads
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var manager: DownloadManager
    @State private var localPicker = false
    @State private var account = ""
    @State private var dropDriveToken = ""
    @State private var parent = ""
    @State private var location = ""
    @State private var copied: UUID?

    private var selectedAccount: String { uploads.provider == "DropDrive" ? dropDriveToken : account }
    private var missingCredentials: Bool {
        if uploads.provider == "DropDrive" { return !BuzzUploads.validDropDriveToken(dropDriveToken) }
        return uploads.provider == "Buzzheavier" && !account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && parent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var providerSubtitle: String {
        switch uploads.provider {
        case "DropDrive", "Buzzheavier": return settings.text("从原始文件直接上传", "从原始文件直传")
        case "GoFile": return settings.text("multipart 已传输，无完整复制", "流式 multipart，无完整复制")
        default: return settings.text("Subida directa", "Direct upload")
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LinearGradient(colors: [settings.accent, settings.accent.opacity(0.48)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            Image(systemName: "cloud.arrow.up.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                        }
                        .frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(settings.text("云端上传", "Cloud uploads")).font(.title3.bold())
                            Text(settings.text("选择在哪里分享你的文件", "选择在哪里分享文件"))
                                .font(.caption).foregroundStyle(settings.mutedForeground)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(settings.text("目标服务", "目标服务"))
                        .font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(settings.mutedForeground)
                    HStack(spacing: 8) {
                        providerButton("Buzzheavier", icon: "bolt.horizontal.circle.fill", subtitle: "Cloud")
                        providerButton("GoFile", icon: "cloud.fill", subtitle: "Anonymous")
                        providerButton("DropDrive", icon: "arrow.up.doc.fill", subtitle: "Direct")
                    }
                    HStack(spacing: 6) {
                        Circle().fill(settings.accent).frame(width: 6, height: 6)
                        Text(providerSubtitle).font(.caption.weight(.medium)).foregroundStyle(settings.foreground)
                        Spacer()
                        Text(uploads.provider == "DropDrive" ? (BuzzUploads.validDropDriveToken(dropDriveToken) ? settings.text("Cuenta lista", "Account ready") : settings.text("Token requerido", "Token required")) : (uploads.provider == "GoFile" || account.isEmpty ? settings.text("Anónimo", "Anonymous") : settings.text("Cuenta", "Account")))
                            .font(.caption2.weight(.semibold)).foregroundStyle(settings.mutedForeground)
                    }
                }
                .padding(16)
                .modifier(GlassSurface(cornerRadius: 24, tint: settings.accent.opacity(0.13)))

                if uploads.provider == "DropDrive" {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("DropDrive", systemImage: "person.crop.circle.fill").font(.subheadline.weight(.bold))
                        SecureField(settings.text("16 位字符令牌", "16 位字符令牌"), text: $dropDriveToken)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .padding(12).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        Label(settings.text("直读：不会复制整个文件。", "直读：不复制整个文件。"), systemImage: "checkmark.circle.fill")
                            .font(.caption2).foregroundStyle(.green)
                        Text(settings.text("令牌仅用于本次会话且不会保存。传输期间请保持应用运行。", "令牌仅用于本次会话且不保存。传输期间请保持应用运行。"))
                            .font(.caption2).foregroundStyle(settings.mutedForeground)
                        Link(settings.text("在 DropDrive 获取令牌", "Get a DropDrive token"), destination: URL(string: "https://dropdrive.rip/")!)
                            .font(.caption.weight(.semibold))
                    }
                    .padding(14).modifier(GlassSurface(cornerRadius: 20, tint: settings.accent.opacity(0.07)))
                } else if uploads.provider == "Buzzheavier" {
                    VStack(alignment: .leading, spacing: 9) {
                        Label(settings.text("直读：原始文件以 PUT 直接发送，不创建副本。", "直读：原始文件以 PUT 发送，不创建副本。"), systemImage: "checkmark.circle.fill")
                            .font(.caption2).foregroundStyle(.green)
                        Text(settings.text("直传期间请保持 TikiDownload 运行。", "直传期间请保持应用运行。"))
                            .font(.caption2).foregroundStyle(settings.mutedForeground)
                        DisclosureGroup(settings.text("账户选项（可选）", "账户选项（可选）")) {
                            SecureField("账户 ID", text: $account)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .padding(10).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
                            TextField(settings.text("ID de carpeta", "Folder ID"), text: $parent)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .padding(10).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
                            TextField(settings.text("Location ID（留空则自动）", "Location ID（留空自动）"), text: $location)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .padding(10).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
                            Text(settings.text("你可以匿名上传，无需填写这些字段。", "可匿名上传，无需填写这些字段。"))
                                .font(.caption2).foregroundStyle(settings.mutedForeground)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(14).modifier(GlassSurface(cornerRadius: 20, tint: .white.opacity(0.045)))
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(settings.text("GoFile 直接以原始文件流式发送 multipart，不做完整复制。", "GoFile streams multipart directly from the original file without a full duplicate."), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(settings.text("上传使用受限内存，需要保持应用运行；若被 iOS 关闭，请重新选择文件。", "传输使用受限内存，需保持应用运行；若被关闭请重新选择文件。"))
                            .foregroundStyle(settings.mutedForeground)
                    }
                    .font(.caption)
                        .font(.caption).foregroundStyle(settings.mutedForeground)
                        .padding(13).frame(maxWidth: .infinity, alignment: .leading)
                        .modifier(GlassSurface(cornerRadius: 16, tint: .white.opacity(0.045)))
                }

                VStack(spacing: 9) {
                    Button {
                        uploads.openImporter(account: selectedAccount, parent: parent, location: location)
                    } label: {
                        Label(settings.text("Elegir archivos", "Choose files"), systemImage: "plus.circle.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 7)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(uploads.preparing || missingCredentials)
                    Button { localPicker = true } label: {
                        Label(settings.text("Desde mis descargas", "From my downloads"), systemImage: "folder.fill")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 5)
                    }
                    .buttonStyle(.bordered)
                    .disabled(uploads.preparing || missingCredentials)
                    Text(uploads.pickerStatus)
                        .font(.caption2).foregroundStyle(settings.mutedForeground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14).modifier(GlassSurface(cornerRadius: 20, tint: settings.accent.opacity(0.055)))

                if !uploads.selectedFiles.isEmpty {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Text(settings.text("已选文件", "Selected files")).font(.subheadline.bold())
                            Spacer()
                            Text("\(uploads.selectedFiles.count)").font(.caption.monospacedDigit().weight(.bold)).foregroundStyle(settings.accent)
                        }
                        ForEach(Array(uploads.selectedFiles.enumerated()), id: \.offset) { index, url in
                            HStack(spacing: 9) {
                                Image(systemName: "doc.fill").foregroundStyle(settings.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.lastPathComponent).font(.caption.weight(.semibold)).lineLimit(1)
                                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                                        .font(.caption2).foregroundStyle(settings.mutedForeground)
                                }
                                Spacer()
                                Button { uploads.selectedFiles.remove(at: index) } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(settings.mutedForeground)
                                }.buttonStyle(.plain)
                            }
                            if index < uploads.selectedFiles.count - 1 { Divider().overlay(.white.opacity(0.06)) }
                        }
                        Button {
                            let files = uploads.selectedFiles
                            uploads.selectedFiles = []
                            uploads.add(files, account: selectedAccount, parent: parent, location: location)
                        } label: {
                            Label(settings.text("Iniciar subida", "Start upload"), systemImage: "arrow.up.circle.fill")
                                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 7)
                        }
                        .buttonStyle(.borderedProminent).disabled(uploads.preparing || missingCredentials)
                    }
                    .padding(15).modifier(GlassSurface(cornerRadius: 22, tint: settings.accent.opacity(0.11)))
                }

                if uploads.preparing {
                    HStack(spacing: 10) { ProgressView(); Text(settings.text("正在准备文件…", "准备文件…")).font(.subheadline); Spacer() }
                        .padding(14).modifier(GlassSurface(cornerRadius: 16, tint: .white.opacity(0.05)))
                }

                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(settings.text("传输", "Transfers")).font(.title3.bold())
                        Text(settings.text("上传状态", "上传状态")).font(.caption).foregroundStyle(settings.mutedForeground)
                    }
                    Spacer()
                    Text("\(uploads.items.count)").font(.caption.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(settings.accent.opacity(0.12), in: Capsule())
                }

                if uploads.items.isEmpty && !uploads.preparing {
                    VStack(spacing: 9) {
                        Image(systemName: "cloud.arrow.up").font(.system(size: 34, weight: .light)).foregroundStyle(settings.accent)
                        Text(settings.text("还没有上传任务", "No uploads yet")).font(.headline)
                        Text(settings.text("选择一或多个文件进行分享。", "选择一或多个文件分享。"))
                            .font(.caption).foregroundStyle(settings.mutedForeground).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(25)
                    .modifier(GlassSurface(cornerRadius: 22, tint: .white.opacity(0.045)))
                }

                ForEach(uploads.items) { item in
                    uploadCard(item)
                }
            }
            .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $localPicker) {
            BuzzLocalFiles(folder: manager.destinationFolderURL) { url in
                uploads.add([url], account: selectedAccount, parent: parent, location: location)
                localPicker = false
            }
        }
        .alert(settings.text("上传", "Uploads"), isPresented: Binding(
            get: { uploads.message != nil }, set: { if !$0 { uploads.message = nil } }
        )) {
            Button("OK") { uploads.message = nil }
        } message: { Text(uploads.message ?? "") }
    }

    private func providerButton(_ name: String, icon: String, subtitle: String) -> some View {
        let selected = uploads.provider == name
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { uploads.provider = name }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(name).font(.system(size: 10, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(subtitle).font(.system(size: 8, weight: .medium)).foregroundStyle(settings.mutedForeground).lineLimit(1)
            }
            .foregroundStyle(selected ? settings.foreground : settings.mutedForeground)
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(selected ? settings.accent.opacity(0.19) : Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? settings.accent.opacity(0.55) : .white.opacity(0.07), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(uploads.preparing)
    }

    @ViewBuilder private func uploadCard(_ item: BuzzUpload) -> some View {
        let progress = min(1, max(0, Double(item.sent) / Double(max(1, item.size))))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.state == "completed" ? "checkmark.circle.fill" : item.state == "failed" ? "exclamationmark.triangle.fill" : "doc.fill")
                    .font(.system(size: 22)).foregroundStyle(item.state == "completed" ? Color.green : item.state == "failed" ? Color.red : settings.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Text(item.provider ?? "Buzzheavier").font(.caption2.weight(.medium)).foregroundStyle(settings.mutedForeground)
                }
                Spacer(minLength: 5)
                Text("\(Int(progress * 100))%").font(.headline.monospacedDigit()).foregroundStyle(item.state == "completed" ? .green : settings.accent)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.09))
                    Capsule().fill(settings.accent.gradient).frame(width: max(4, geometry.size.width * progress))
                }
            }.frame(height: 6)
            HStack {
                Text("\(ByteCountFormatter.string(fromByteCount: item.sent, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file))")
                Spacer()
                if item.state == "uploading" && !(item.provider == "DropDrive" && item.sent >= item.size) {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(max(0, item.speed)), countStyle: .file) + "/s")
                        .fontWeight(.semibold).foregroundStyle(settings.foreground)
                } else {
                    Text(uploadState(item.state)).fontWeight(.semibold)
                }
            }
            .font(.caption2.monospacedDigit()).foregroundStyle(settings.mutedForeground)
            if item.state == "uploading" {
                if item.provider == "DropDrive" && item.sent >= item.size {
                    Label(settings.text("正在校验并发布链接…", "正在校验并发布链接…"), systemImage: "hourglass")
                        .font(.caption2).foregroundStyle(settings.mutedForeground)
                } else if item.speed > 0 {
                    let seconds = Int(Double(max(0, item.size - item.sent)) / max(1, item.speed))
                    Label(settings.text("Restante: ", "Remaining: ") + compactTime(seconds), systemImage: "clock")
                        .font(.caption2).foregroundStyle(settings.mutedForeground)
                }
                Button(settings.text("Cancelar subida", "Cancel upload"), role: .destructive) { uploads.cancel(item.id) }
                    .font(.caption.weight(.semibold))
            }
            if let link = item.link {
                HStack(spacing: 10) {
                    ShareLink(item: link) { Label(settings.text("分享", "Share"), systemImage: "square.and.arrow.up") }
                    Spacer()
                    Button(copied == item.id ? settings.text("已复制", "Copied") : settings.text("Copiar enlace", "Copy link")) {
                        UIPasteboard.general.url = link
                        copied = item.id
                    }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.plain).foregroundStyle(settings.accent)
                Text(link.absoluteString).font(.caption2).foregroundStyle(settings.mutedForeground).textSelection(.enabled).lineLimit(2)
            }
            if let error = item.error {
                Text(error).font(.caption2).foregroundStyle(.orange).textSelection(.enabled)
            }
            if ["failed", "cancelled"].contains(item.state) {
                HStack {
                    if !uploads.canRetryDirectUpload(item.id) {
                        Button(settings.text("重新选择文件", "重选文件")) {
                            let provider = item.provider ?? "Buzzheavier"
                            uploads.provider = provider
                            let token = provider == "DropDrive" ? dropDriveToken : account
                            uploads.openImporter(account: token, parent: provider == "Buzzheavier" ? parent : "", location: provider == "Buzzheavier" ? location : "")
                        }
                    } else {
                        Button(settings.text("Reintentar", "Retry")) {
                            uploads.start(item.id, account: item.provider == "DropDrive" ? dropDriveToken : account, parent: parent, location: location)
                        }
                    }
                    Spacer()
                    Button(role: .destructive) { uploads.remove(item.id) } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                }
                .font(.caption.weight(.semibold)).buttonStyle(.plain)
            } else if item.state == "completed" {
                HStack {
                    Label(settings.text("上传已完成", "Upload complete"), systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                    Spacer()
                    Button(role: .destructive) { uploads.remove(item.id) } label: { Image(systemName: "trash") }
                        .font(.caption).buttonStyle(.plain)
                }
            }
        }
        .padding(14).modifier(GlassSurface(cornerRadius: 21, tint: settings.accent.opacity(0.065)))
    }

    private func uploadState(_ state: String) -> String {
        switch state {
        case "completed": return settings.text("Completado", "Completed")
        case "failed": return settings.text("Error", "Failed")
        case "cancelled": return settings.text("Cancelado", "Cancelled")
        case "uploading": return settings.text("上传中", "Uploading")
        default: return settings.text("En espera", "Queued")
        }
    }

    private func compactTime(_ seconds: Int) -> String {
        if seconds >= 3600 { return "\(seconds / 3600) h \((seconds % 3600) / 60) min" }
        if seconds >= 60 { return "\(seconds / 60) min \(seconds % 60) s" }
        return "\(seconds) s"
    }
}

private struct BuzzLocalFiles: View {
    let folder: URL
    let onPick: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var files: [URL] = []
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                if let error = error { Text(error).foregroundStyle(.orange) }
                if files.isEmpty && error == nil { Text("No hay archivos disponibles en esta carpeta.") }
                ForEach(files, id: \.self) { url in
                    Button { onPick(url) } label: { Label(url.lastPathComponent, systemImage: "doc") }
                }
            }.navigationTitle("我的下载").toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }.task {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            do {
                files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]).filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            } catch { self.error = error.localizedDescription }
        }
    }
}
