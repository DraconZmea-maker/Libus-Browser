import SwiftUI
import WebKit
import VisionKit

@main
struct LibusApp: App {
    @StateObject private var studio = Studio()
    @StateObject private var browser = Browser()
    @AppStorage("theme") var theme = "Системная"
    @AppStorage("accent") var accent = "Индиго"
    var body: some Scene {
        WindowGroup {
            Gate()
            .environmentObject(browser)
            .environmentObject(studio)
            .task { await browser.updateFilters() }
            .tint(accent == "Свой" ? studio.look.color : accent == "Мята" ? Color.teal : accent == "Роза" ? .pink : .indigo)
            .preferredColorScheme(theme == "Тёмная" ? .dark : theme == "Светлая" ? .light : nil)
        }
    }
}

enum Panel: String, Identifiable {
    case reader = "Чтение", cinema = "Libus Cinema", scripts = "Libus Scripts", qr = "Нажми на QR-код", vault = "Libus Vault"
    case links = "Стартовая страница", tabs = "Вкладки", history = "История", stars = "Избранное", downloads = "Загрузки", settings = "Настройки"
    var id: String { rawValue }
}

struct Screen: View {
    @EnvironmentObject var browser: Browser
    @ObservedObject var tab: Tab
    @EnvironmentObject var studio: Studio
    @State private var fullscreen = false
    @State private var second: UUID?
    @State private var scanned = ""
    @State private var reviewScan = false
    @State private var draft = ""
    @FocusState private var editing: Bool
    @State private var panel: Panel?
    @AppStorage("engine") var engine = "Google"
    @AppStorage("theme") var theme = "Системная"
    @AppStorage("accent") var accent = "Индиго"
    @AppStorage("top") var top = false

    @AppStorage("above") var above = true

    var shortcuts: some View {
        StartLinks(open: { tab.open($0) }, configure: { panel = .links })
    }

    var body: some View {
        VStack(spacing: 0) {
            if top && !fullscreen { address }
            ZStack {
                WebSurface(web: tab.web)
                if tab.page == nil {
                    home
                }
                if let failure = tab.failure {
                    VStack {
                        Text(failure)
                        Button("Закрыть") { tab.failure = nil }
                    }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18)).padding()
                }
            }
            if let second, let another = browser.tabs.first(where: { $0.id == second && !$0.protected }) {
                HStack {
                    Text(another.web.url?.host ?? "Libus Split").lineLimit(1)
                    Spacer()
                    Button("Закрыть разделение") { self.second = nil }
                }.padding(.horizontal)
                WebSurface(web: another.web).id(another.id)
            }
            if tab.busy { ProgressView().controlSize(.small) }
            if !top && !fullscreen { address }
            if !editing && !fullscreen { controls }
        }
        .background(Color(uiColor: .secondarySystemBackground))
        .overlay(alignment: .topTrailing) {
            if fullscreen {
                Button { fullscreen = false } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left").padding().background(.regularMaterial, in: Circle())
                }.padding()
            }
        }
        .statusBarHidden(fullscreen)
        .onAppear { browser.activate() }
        .alert("Открыть ссылку?", isPresented: $reviewScan) {
            Button("Открыть") {
                defer { scanned = "" }
                if let url = URL(string: scanned), ["https","http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil { tab.open(url) }
                else { tab.failure = "QR-код не содержит веб-ссылку" }
            }
            Button("Отмена", role: .cancel) { scanned = "" }
        } message: { Text(scanned) }
        .disabled(browser.compiling)
        .alert("Фильтр не загрузился", isPresented: $browser.shieldError) {
            Button("Повторить") { browser.setBlocking(true) }
            Button("Отключить", role: .cancel) { browser.setBlocking(false) }
        } message: { Text("Сейчас реклама не блокируется.") }
        .sheet(item: $panel, onDismiss: { if !scanned.isEmpty { reviewScan = true } }) { item in
            NavigationStack {
                content(item).navigationTitle(item.rawValue)
                    .toolbar { Button("Готово") { panel = nil } }
            }
        }
    }

    var home: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: tab.secret ? "theatermasks.fill" : "location.north.circle.fill")
                    .font(.system(size: 66)).foregroundStyle(.white, Color.accentColor)
                    .shadow(color: Color.accentColor.opacity(0.25), radius: 15, y: 8)
                Text(tab.secret ? "Инкогнито" : "Libus").font(.system(size: 40, weight: .bold, design: .rounded))
                if tab.secret {
                    Text("История этой вкладки не сохранится. Скачанные файлы останутся на устройстве.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                if !tab.secret && above { shortcuts }
                Button { editing = true } label: {
                    HStack { Image(systemName: "magnifyingglass"); Text("Поиск через " + engine); Spacer() }
                        .padding().background(.regularMaterial, in: Capsule())
                }
                if !tab.secret && !above { shortcuts }
            }.padding(24).padding(.top, 56)
        }.background {
            if let image = studio.wallpaper, !tab.secret {
                GeometryReader { geo in
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: studio.look.blur).opacity(studio.look.opacity).clipped()
                }
            }
        }.background(LinearGradient(colors: [Color.accentColor.opacity(0.19), .clear], startPoint: .topLeading, endPoint: .bottomTrailing).background(Color(uiColor: .systemBackground)))
    }

    var address: some View {
        HStack {
            if browser.compiling {
                ProgressView().controlSize(.small)
            } else if browser.shield != nil {
                Button { panel = .settings } label: { Image(systemName: "shield.fill") }
                    .accessibilityLabel("Блокировка рекламы включена")
            }
            Image(systemName: tab.secret ? "theatermasks.fill" : tab.web.hasOnlySecureContent && tab.page != nil ? "lock.fill" : "globe")
            TextField("Адрес или поиск", text: $draft)
                .focused($editing).textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.webSearch).submitLabel(.go)
                .onChange(of: editing) { _, value in
                    draft = value ? tab.page?.url.absoluteString ?? "" : tab.page?.url.host ?? ""
                }
                .onChange(of: tab.page?.url, initial: true) { _, url in
                    if !editing { draft = url?.host ?? "" }
                }
                .onSubmit {
                    let input = draft
                    editing = false
                    if let url = Address.resolve(input, engine: engine) { tab.open(url) }
                    else { tab.failure = "Введи адрес HTTP или HTTPS либо поисковый запрос." }
                }
            if editing {
                Button { draft = "" } label: { Image(systemName: "xmark.circle.fill") }
                Button("Отмена") { editing = false }
            } else {
                Button {
                    if tab.busy { tab.web.stopLoading() } else { tab.web.reload() }
                } label: { Image(systemName: tab.busy ? "xmark" : "arrow.clockwise") }
                .disabled(tab.page == nil && !tab.busy)
            }
        }.padding(12).background(.background, in: Capsule()).padding(.horizontal, 12).padding(.vertical, 6)
    }

    var controls: some View {
        HStack {
            Button { tab.web.goBack() } label: { Image(systemName: "chevron.left") }.disabled(!tab.web.canGoBack)
            Spacer()
            Button { tab.web.goForward() } label: { Image(systemName: "chevron.right") }.disabled(!tab.web.canGoForward)
            Spacer()
            Button { tab.capture(); browser.add(tab.secret) } label: { Image(systemName: "plus.circle.fill").font(.title) }
            Spacer()
            Button { tab.capture(); panel = .tabs } label: {
                Text(String(browser.tabs.count)).font(.caption.bold()).frame(width: 25, height: 25)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(lineWidth: 2))
            }
            Spacer()
            Menu {
                extraActions
                Button("Новая вкладка") { tab.capture(); browser.add() }
                Button("Инкогнито") { tab.capture(); browser.add(true) }
                if let page = tab.page {
                    ShareLink(item: page.url)
                    if !tab.secret {
                        Button("Закрепить на стартовой") { browser.pin(page) }
                        Button(browser.stars.contains { $0.url == page.url } ? "Убрать из избранного" : "В избранное") {
                            if browser.stars.contains(where: { $0.url == page.url }) { browser.stars.removeAll { $0.url == page.url } }
                            else { browser.stars.insert(page, at: 0) }
                        }
                    }
                }
                Button("Избранное") { panel = .stars }
                Button("История") { panel = .history }
                Button("Загрузки") { panel = .downloads }
                Button("Настройки") { panel = .settings }
            } label: { Image(systemName: "ellipsis.circle") }
        }.font(.title3).padding(.horizontal, 24).frame(height: 48)
        .environment(\.layoutDirection, studio.look.reverse ? .rightToLeft : .leftToRight)
    }

    @ViewBuilder func content(_ item: Panel) -> some View {
        switch item {
        case .links: LinkSettings()
        case .settings:
            Form {
                Section {
                    Toggle("Блокировка рекламы", isOn: Binding(
                        get: { browser.shield != nil },
                        set: { browser.setBlocking($0) }
                    )).disabled(browser.compiling)
                    if browser.compiling { ProgressView("Подготовка фильтра…") }
                } header: {
                    Text("Libus Shield")
                } footer: {
                    Text("Действует во всех вкладках. Текущая страница перезагрузится, остальные обновятся при открытии. Если сайт работает некорректно, отключи фильтр.")
                }
                NavigationLink("Фильтры и исключения") { ShieldPanel(host: tab.web.url?.host ?? "") }
                NavigationLink("Libus Studio") { StudioPanel() }
                NavigationLink("Приватность") { Privacy() }
                NavigationLink("Стартовая страница") { LinkSettings() }
                Picker("Поиск", selection: $engine) { ForEach(Address.engines, id: \.self) { Text($0) } }
                Picker("Тема", selection: $theme) { ForEach(["Системная", "Светлая", "Тёмная"], id: \.self) { Text($0) } }
                Picker("Цвет", selection: $accent) { ForEach(["Индиго", "Мята", "Роза", "Свой"], id: \.self) { Text($0) } }
                Toggle("Адресная строка сверху", isOn: $top)
                Text("Libus Browser 0.3").foregroundStyle(.secondary)
            }
        case .downloads: FileList(downloads: browser.downloads)
        case .tabs: TabShelf()
        case .reader: Article(web: tab.web)
        case .cinema: Cinema(tab: tab)
        case .scripts: SiteTools(tab: tab)
        case .vault: Vault(downloads: browser.downloads)
        case .qr:
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                QRView { scanned = $0; panel = nil }
            } else { Text("Камера недоступна. Проверь разрешения iPhone.") }
        case .history, .stars:
            let history = item == .history
            let pages = history ? browser.history : browser.stars
            List {
                ForEach(pages) { page in
                    Button { panel = nil; tab.open(page.url) } label: {
                        VStack(alignment: .leading) {
                            Text(page.title).lineLimit(1)
                            Text(page.url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }.onDelete { offsets in
                    if history { browser.history.remove(atOffsets: offsets) }
                    else { browser.stars.remove(atOffsets: offsets) }
                }
                if history && !pages.isEmpty {
                    Button("Очистить историю", role: .destructive) { browser.history = []; browser.closed = [] }
                }
            }.overlay { if pages.isEmpty { Text("Здесь пока пусто").foregroundStyle(.secondary) } }
        }
    }
}

struct FileList: View {
    @ObservedObject var downloads: Downloads
    var body: some View {
        List {
            Text(downloads.status.isEmpty ? "Файлы сохраняются на iPhone в папке Libus" : downloads.status)
            ForEach(downloads.files, id: \.self) { file in
                ShareLink(item: file) { Label(file.lastPathComponent, systemImage: "doc") }
                    .swipeActions {
                        Button("Удалить", role: .destructive) {
                            do { try FileManager.default.removeItem(at: file); downloads.refresh() }
                            catch { downloads.status = error.localizedDescription }
                        }
                    }
            }
        }.onAppear { downloads.refresh() }
    }
}

extension Screen {
    @ViewBuilder var extraActions: some View {
        if tab.page != nil {
            Menu("Страница") {
                Button("Найти на странице") { tab.web.findInteraction?.presentFindNavigator(showingReplace: false) }
                Button(tab.desktop ? "Мобильная версия" : "Версия для ПК") {
                    tab.desktop.toggle()
                    tab.web.reload()
                }
                Button("Чтение и перевод") { panel = .reader }
                Button("Сохранить PDF") { tab.pdf() }
                Button("На весь экран") { fullscreen = true }
                Button("Libus Cinema") { panel = .cinema }
                Button("Стили и скрипты") { panel = .scripts }
            }
        }
        if !browser.closed.isEmpty && !tab.secret {
            Menu("Недавно закрытые") {
                ForEach(Array(browser.closed.enumerated()), id: \.offset) { index, page in
                    Button(page.title) {
                        if browser.closed.indices.contains(index) { browser.closed.remove(at: index) }
                        browser.add(request: URLRequest(url: page.url))
                    }
                }
            }
        }
        let choices = browser.tabs.filter { $0.id != tab.id && $0.secret == tab.secret && !$0.protected && ($0.page != nil || $0.pending != nil) }
        if !choices.isEmpty {
            Menu("Libus Split") {
                ForEach(choices) { other in
                    Button(other.page?.title ?? other.pending?.host ?? "Сайт") {
                        if let url = other.pending { other.pending = nil; other.open(url) }
                        if other.needsRefresh { other.needsRefresh = false; other.web.reload() }
                        second = other.id
                    }
                }
            }
        }
        Button("Защищённая вкладка") {
            authorize({
                browser.add(true)
                browser.tabs.last?.protected = true
            }, failed: { tab.failure = "Не удалось подтвердить личность" })
        }
        Button("QR-сканер") { panel = .qr }
        Button("Libus Vault") { panel = .vault }
    }
}
