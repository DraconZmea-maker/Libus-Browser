import SwiftUI
import WebKit

@main
struct LibusApp: App {
    @StateObject private var browser = Browser()
    @AppStorage("theme") var theme = "Системная"
    @AppStorage("accent") var accent = "Индиго"
    var body: some Scene {
        WindowGroup {
            Group {
                if let tab = browser.tabs.first(where: { $0.id == browser.selected }) {
                    Screen(tab: tab).id(tab.id)
                }
            }
            .environmentObject(browser)
            .tint(accent == "Мята" ? Color.teal : accent == "Роза" ? .pink : .indigo)
            .preferredColorScheme(theme == "Тёмная" ? .dark : theme == "Светлая" ? .light : nil)
        }
    }
}

enum Panel: String, Identifiable {
    case links = "Стартовая страница", tabs = "Вкладки", history = "История", stars = "Избранное", downloads = "Загрузки", settings = "Настройки"
    var id: String { rawValue }
}

struct Screen: View {
    @EnvironmentObject var browser: Browser
    @ObservedObject var tab: Tab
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
            if top { address }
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
            if tab.busy { ProgressView().controlSize(.small) }
            if !top { address }
            if !editing { controls }
        }
        .background(Color(uiColor: .secondarySystemBackground))
        .onAppear {
            if tab.needsRefresh {
                tab.needsRefresh = false
                tab.web.reload()
            }
        }
        .disabled(browser.compiling)
        .alert("Фильтр не загрузился", isPresented: $browser.shieldError) {
            Button("Повторить") { browser.setBlocking(true) }
            Button("Отключить", role: .cancel) { browser.setBlocking(false) }
        } message: { Text("Сейчас реклама не блокируется.") }
        .sheet(item: $panel) { item in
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
                NavigationLink("Стартовая страница") { LinkSettings() }
                Picker("Поиск", selection: $engine) { ForEach(Address.engines, id: \.self) { Text($0) } }
                Picker("Тема", selection: $theme) { ForEach(["Системная", "Светлая", "Тёмная"], id: \.self) { Text($0) } }
                Picker("Цвет", selection: $accent) { ForEach(["Индиго", "Мята", "Роза"], id: \.self) { Text($0) } }
                Toggle("Адресная строка сверху", isOn: $top)
                Text("Libus Browser 0.2").foregroundStyle(.secondary)
            }
        case .downloads: FileList(downloads: browser.downloads)
        case .tabs:
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
                    ForEach(browser.tabs) { other in
                        VStack {
                            HStack {
                                Text(other.secret ? "Инкогнито" : other.page?.title ?? "Новая").lineLimit(1)
                                Spacer()
                                Button { browser.close(other) } label: { Image(systemName: "xmark.circle.fill") }
                            }
                            Button {
                                panel = nil
                                browser.selected = other.id
                            } label: {
                                ZStack {
                                    Color.accentColor.opacity(0.08)
                                    if let image = other.preview, !other.secret {
                                        Image(uiImage: image).resizable().scaledToFit()
                                    } else { Image(systemName: other.secret ? "theatermasks" : "globe").font(.largeTitle) }
                                }.frame(height: 165)
                            }
                        }.padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }.padding()
            }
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
                    Button("Очистить историю", role: .destructive) { browser.history = [] }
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
