import SwiftUI
import WebKit

struct Page: Codable, Identifiable {
    let title: String
    let url: URL
    var id: URL { url }
}

@MainActor
final class Browser: ObservableObject {
    @Published var tabs: [Tab] = []
    @Published var selected = UUID()
    @Published var history = read("history") { didSet { save(history, "history") } }
    @Published var stars = read("stars") { didSet { save(stars, "stars") } }
    let downloads = Downloads()
    var profileCache: [String:WKContentRuleList] = [:]
    @Published var shortcut: String?
    @Published var events: [String] = []
    func note(_ event: String) {
        events = [Date.now.formatted(date: .omitted, time: .shortened) + "  " + event] + Array(events.prefix(49))
    }
    @Published var locked = UserDefaults.standard.bool(forKey: "appLock")
    @Published var closed: [Page] = []
    @Published var shield: WKContentRuleList?
    @Published var compiling = false
    @Published var shieldError = false
    @Published var pins = read("pins") { didSet { save(pins, "pins") } }

    func pin(_ page: Page) {
        pins.removeAll { $0.url == page.url }
        pins.insert(page, at: 0)
        UserDefaults.standard.set("Закреплённые", forKey: "source")
    }

    private static func read(_ key: String) -> [Page] {
        (try? JSONDecoder().decode([Page].self, from: UserDefaults.standard.data(forKey: key) ?? Data())) ?? []
    }
    private func save(_ items: [Page], _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: key)
    }
    init() {
        restore()
        if UserDefaults.standard.bool(forKey: "blockAds") { setBlocking(true) }
    }
    func add(_ secret: Bool = false, request: URLRequest? = nil) {
        let t = Tab(secret, owner: self)
        tabs.append(t)
        selected = t.id
        if let request { t.web.load(request) }
    }
    func close(_ t: Tab) {
        if t.recordable, let page = t.page {
            closed = [page] + Array(closed.prefix(19))
        }
        t.web.stopLoading()
        tabs.removeAll { $0.id == t.id }
        if tabs.isEmpty { add() }
        else if selected == t.id, let last = tabs.last { selected = last.id }
        checkpoint()
    }
}

@MainActor
final class Downloads: NSObject, ObservableObject, WKDownloadDelegate {
    let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    @Published var files: [URL] = []
    @Published var status = ""
    let island = Island()
    private var active: [ObjectIdentifier: WKDownload] = [:]
    func refresh() {
        files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    func start(_ download: WKDownload) {
        active[ObjectIdentifier(download)] = download
        download.delegate = self
        island.start(download)
        status = "Загрузка…"
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let name = String((suggestedFilename as NSString).lastPathComponent.prefix(80))
        completionHandler(folder.appendingPathComponent(String(UUID().uuidString.prefix(8)) + "-" + name))
    }
    func downloadDidFinish(_ download: WKDownload) {
        island.end(download)
        active[ObjectIdentifier(download)] = nil
        status = active.isEmpty ? "Сохранено в «Файлах»" : "Загрузка…"
        refresh()
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        island.end(download)
        active[ObjectIdentifier(download)] = nil
        status = error.localizedDescription
    }
}

@MainActor
final class Tab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    @Published var web: WKWebView
    @Published var currentPolicy: Policy?
    var storageID: UUID?
    var granted: UUID?
    var navigationKey = UUID()
    @Published var signal: String?
    @Published var shot: UIImage?
    @Published var metrics = [Int]()
    var gestureDriver: GestureDriver?
    var needsRefresh = false
    var pending: URL?
    @Published var group = ""
    @Published var protected = false
    @Published var desktop = false
    let secret: Bool
    weak var owner: Browser?
    @Published var page: Page?
    @Published var busy = false
    @Published var preview: UIImage?
    @Published var failure: String?
    private var observations: [NSKeyValueObservation] = []

    init(_ secret: Bool, owner: Browser) {
        self.secret = secret
        self.owner = owner
        web = Self.makeWeb(secret)
        super.init()
        connect()
    }
    private static func makeWeb(_ temporary: Bool) -> WKWebView {
        let config = WKWebViewConfiguration()
        if temporary { config.websiteDataStore = .nonPersistent() }
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        return WKWebView(frame: .zero, configuration: config)
    }
    func rebuild(temporary: Bool) {
        observations.removeAll()
        web.navigationDelegate = nil
        web.uiDelegate = nil
        web.stopLoading()
        web = Self.makeWeb(temporary)
        page = nil
        preview = nil
        connect()
    }
    private func connect() {
        gestureDriver = GestureDriver(web: web) { [weak self] value in self?.signal = value }
        web.isFindInteractionEnabled = true
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        observations = [
            web.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.title) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.sync() } }
        ]
    }
    func sync() {
        busy = web.isLoading
        if let url = web.url {
            page = Page(title: web.title ?? url.host ?? "Сайт", url: url)
        }
    }
    func open(_ url: URL) {
        failure = nil
        web.load(URLRequest(url: url))
    }
    func capture() {
        guard recordable, web.window != nil, page != nil else { return }
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = 160
        web.takeSnapshot(with: config) { [weak self] image, _ in self?.preview = image }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sync()
        applyStyles()
        setupPage()
        guard recordable, let owner, let page else { return }
        owner.checkpoint()
        owner.history = [page] + Array(owner.history.filter { $0.url != page.url }.prefix(499))
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failure = nil
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        if e.code != NSURLErrorCancelled && !(e.domain == "WebKitErrorDomain" && e.code == 102) {
            failure = "Не удалось открыть страницу. Проверь адрес и подключение."
        }
        sync()
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            if navigationAction.navigationType != .linkActivated && !(currentPolicy?.popups ?? (UserDefaults.standard.object(forKey: "popups") as? Bool == false)) {
                if recordable { owner?.note("Окно заблокировано") }
                return nil
            }
            capture()
            owner?.add(secret || protected, request: navigationAction.request)
        }
        return nil
    }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let fallback = UserDefaults.standard.object(forKey: "media") as? Bool != false
        let camera = currentPolicy?.camera ?? fallback
        let mic = currentPolicy?.microphone ?? fallback
        let ok = type == .camera ? camera : type == .microphone ? mic : camera && mic
        if recordable { owner?.note(ok ? "Запрос доступа к медиа" : "Доступ к медиа отклонён") }
        decisionHandler(ok ? .prompt : .deny)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        if navigationAction.targetFrame?.isMainFrame == true {
            prepare(navigationAction, preferences, decisionHandler)
            return
        }
        decisionHandler(navigationAction.shouldPerformDownload ? .download : .allow, preferences)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame && Policy.match(navigationResponse.response.url) != currentPolicy {
            decisionHandler(.cancel)
            failure = "Переадресация меняет профиль. Открой конечный адрес отдельно."
            return
        }
        let attachment = (navigationResponse.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        decisionHandler(attachment || !navigationResponse.canShowMIMEType ? .download : .allow)
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { owner?.downloads.start(download) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { owner?.downloads.start(download) }
}

struct WebSurface: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
