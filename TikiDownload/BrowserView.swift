import SwiftUI
import WebKit

@MainActor
final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    let webView: WKWebView
    @Published var title = "Nueva pestaña"
    @Published var addressText = ""
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    var onPopup: ((WKWebView, UUID) -> Void)?
    var onDownload: ((URL, [HTTPCookie], String?, String?) -> Void)?
    let parentTabID: UUID?
    private var initiatingPageURL: String?


    init(webView: WKWebView? = nil, parentTabID: UUID? = nil) {
        self.webView = webView ?? WKWebView(frame: .zero)
        self.parentTabID = parentTabID
        super.init()
        self.webView.navigationDelegate = self
        self.webView.uiDelegate = self
        self.webView.allowsBackForwardNavigationGestures = true
    }

    func loadAddress(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let candidate: String
        if trimmed.contains("://") { candidate = trimmed }
        else if trimmed.contains(" ") { candidate = "https://www.google.com/search?q=" + (trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") }
        else { candidate = "https://" + trimmed }
        guard let url = URL(string: candidate), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        addressText = url.absoluteString
        webView.load(URLRequest(url: url))
    }

    func syncState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        if let url = webView.url { addressText = url.absoluteString }
        title = webView.title?.isEmpty == false ? (webView.title ?? "Pestaña") : (webView.url?.host ?? "Pestaña")
    }
    // Conserva la página que inició la navegación: es el Referer útil al
    // descargar desde una pestaña o ventana emergente.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let current = webView.url, navigationAction.request.url != current {
            initiatingPageURL = current.absoluteString
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { isLoading = true; syncState() }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { isLoading = false; syncState() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { isLoading = false; syncState() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { isLoading = false; syncState() }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let popup = WKWebView(frame: .zero, configuration: configuration)
        onPopup?(popup, id)
        return popup
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let http = navigationResponse.response as? HTTPURLResponse
        let disposition = (http?.value(forHTTPHeaderField: "Content-Disposition") ?? "").lowercased()
        let isAttachment = disposition.contains("attachment")
        let shouldCapture = !navigationResponse.canShowMIMEType || isAttachment

        guard shouldCapture, let url = navigationResponse.response.url else {
            decisionHandler(.allow)
            return
        }

        // Detenemos la navegación del WebView y transferimos el recurso al
        // gestor. Las cookies se obtienen del almacén persistente compartido
        // por todas las pestañas del navegador.
        decisionHandler(.cancel)
        let referer = initiatingPageURL ?? webView.url?.absoluteString
        let store = webView.configuration.websiteDataStore.httpCookieStore
        store.getAllCookies { [weak self, weak webView] cookies in
            guard let self, let webView else { return }
            let fallbackUA = webView.customUserAgent
            webView.evaluateJavaScript("navigator.userAgent") { result, _ in
                let jsUA = result as? String
                DispatchQueue.main.async {
                    self.onDownload?(url, cookies, referer, jsUA ?? fallbackUA)
                }
            }
        }
    }
}

@MainActor
final class BrowserStore: ObservableObject {
    @Published var tabs: [BrowserTab] = []
    @Published var selectedID: UUID?
    var onDownload: ((URL, [HTTPCookie], String?, String?) -> Void)?
    init() { addTab() }
    var selectedTab: BrowserTab? { tabs.first { $0.id == selectedID } }

    func addTab(url: String? = nil) {
        let tab = BrowserTab()
        configure(tab)
        tabs.append(tab)
        selectedID = tab.id
        if let url { tab.loadAddress(url) }
    }
    private func configure(_ tab: BrowserTab) {
        tab.onPopup = { [weak self] popup, openerID in self?.addPopup(popup, openerID: openerID) }
        tab.onDownload = { [weak self] url, cookies, referer, userAgent in self?.onDownload?(url, cookies, referer, userAgent) }
    }
    private func addPopup(_ webView: WKWebView, openerID: UUID) {
        let tab = BrowserTab(webView: webView, parentTabID: openerID)
        configure(tab)
        tabs.append(tab)
        selectedID = tab.id
    }
    func returnToParent(of tab: BrowserTab) {
        guard let parentID = tab.parentTabID, tabs.contains(where: { $0.id == parentID }) else { return }
        selectedID = parentID
    }

    func close(_ tab: BrowserTab) {
        guard tabs.count > 1 else {
            tab.webView.stopLoading()
            tab.webView.load(URLRequest(url: URL(string: "about:blank")!))
            tab.addressText = ""
            tab.title = "Nueva pestaña"
            return
        }
        let wasSelected = selectedID == tab.id
        tab.webView.stopLoading()
        tabs.removeAll { $0.id == tab.id }
        if wasSelected { selectedID = tabs.last?.id }
    }
}

struct BrowserView: View {
    @ObservedObject var store: BrowserStore
    @EnvironmentObject private var settings: AppSettings
    private var accent: Color { settings.accent }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                navButton("chevron.left", enabled: store.selectedTab?.canGoBack ?? false) {
                    store.selectedTab?.webView.goBack()
                }
                navButton("chevron.right", enabled: store.selectedTab?.canGoForward ?? false) {
                    store.selectedTab?.webView.goForward()
                }
                HStack(spacing: 8) {
                    Image(systemName: browserAddressIsSecure ? "lock.fill" : "globe")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(browserAddressIsSecure ? Color.green.opacity(0.95) : settings.mutedForeground)
                    TextField(settings.text("搜索或输入地址", "搜索或输入地址"), text: Binding(
                        get: { store.selectedTab?.addressText ?? "" },
                        set: { store.selectedTab?.addressText = $0 }
                    ))
                    .font(.subheadline)
                    .textInputAutocapitalization(.never).keyboardType(.URL)
                    .autocorrectionDisabled().submitLabel(.go)
                    .onSubmit { store.selectedTab?.loadAddress(store.selectedTab?.addressText ?? "") }
                    if store.selectedTab?.isLoading == true {
                        ProgressView().controlSize(.small)
                    } else {
                        Button { store.selectedTab?.webView.reload() } label: {
                            Image(systemName: "arrow.clockwise").font(.subheadline.weight(.semibold))
                        }.foregroundStyle(settings.foreground.opacity(0.85))
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 12)
                .modifier(BrowserGlassSurface(radius: 17, tint: .white.opacity(0.12)))
                Button { store.addTab() } label: {
                    Image(systemName: "plus").font(.headline.weight(.semibold))
                        .frame(width: 40, height: 40)
                        .modifier(BrowserGlassSurface(radius: 20, tint: accent.opacity(0.23)))
                }
                .buttonStyle(.plain).foregroundStyle(settings.foreground)
            }
            .buttonStyle(.plain)
            .foregroundStyle(settings.foreground.opacity(0.9))

            if let selected = store.selectedTab,
               let parentID = selected.parentTabID,
               store.tabs.contains(where: { $0.id == parentID }) {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        store.returnToParent(of: selected)
                    }
                } label: {
                    Label("返回原始页面", systemImage: "arrow.uturn.backward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(settings.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .modifier(BrowserGlassSurface(radius: 14, tint: accent.opacity(0.23)))
                }
                .buttonStyle(.plain)
                .accessibilityHint("请返回打开此窗口的标签页")
            }

            if !store.tabs.isEmpty {
                HStack(spacing: 7) {
                    Label(settings.text("PESTAÑAS", "TABS"), systemImage: "square.on.square")
                        .font(.system(size: 9, weight: .bold)).tracking(1.1)
                        .foregroundStyle(settings.mutedForeground)
                    Text("\(store.tabs.count)")
                        .font(.system(size: 10, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(settings.accent)
                    Spacer()
                    Text(settings.text("查看其他页面时请保持一个页面打开", "查看其他页时请保持一个页面"))
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(settings.mutedForeground).lineLimit(1)
                }
                .padding(.horizontal, 3)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.tabs) { tab in
                            HStack(spacing: 7) {
                                Button { store.selectedID = tab.id } label: {
                                    Text(tab.title).lineLimit(1).frame(maxWidth: 112)
                                        .font(.caption.weight(store.selectedID == tab.id ? .semibold : .regular))
                                        .foregroundStyle(store.selectedID == tab.id ? settings.foreground : settings.mutedForeground)
                                }
                                Button { store.close(tab) } label: {
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                                }.foregroundStyle(settings.mutedForeground)
                            }
                            .padding(.horizontal, 11).padding(.vertical, 9)
                            .modifier(BrowserGlassSurface(radius: 18, tint: store.selectedID == tab.id ? accent.opacity(0.27) : .white.opacity(0.035)))
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }

            ZStack {
                ForEach(store.tabs) { tab in
                    WebViewContainer(tab: tab)
                        .opacity(store.selectedID == tab.id ? 1 : 0)
                        .allowsHitTesting(store.selectedID == tab.id)
                }
            }
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.15), lineWidth: 0.9))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
        }
        .padding(.horizontal, 16)
    }

    private var browserAddressIsSecure: Bool {
        (store.selectedTab?.addressText.lowercased().hasPrefix("https://") ?? false)
    }

    private func navButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold))
                .frame(width: 36, height: 42)
                .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .disabled(!enabled)
        .foregroundStyle(enabled ? settings.foreground.opacity(0.9) : settings.mutedForeground.opacity(0.35))
        .buttonStyle(.plain)
    }
}

private struct BrowserGlassSurface: ViewModifier {
    var radius: CGFloat
    var tint: Color
    func body(content: Content) -> some View {
        content.modifier(GlassSurface(cornerRadius: radius, tint: tint))
    }
}

private struct WebViewContainer: UIViewRepresentable {
    @ObservedObject var tab: BrowserTab
    func makeUIView(context: Context) -> WKWebView { tab.webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
