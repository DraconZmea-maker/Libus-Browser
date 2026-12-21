import SwiftUI
import WebKit

extension Policy {
    func filter() throws -> String {
        var list = [[String:Any]]()
        var sites = ads ? Shield.domains + (UserDefaults.standard.stringArray(forKey: "extraAds") ?? []) : []
        if trackers { sites += ["google-analytics.com","mc.yandex.ru","hotjar.com","clarity.ms","connect.facebook.net","googletagmanager.com"] }
        for site in Set(sites).sorted() where Policy.validHost(site) {
            let pattern = "^https?://([^/]+\\.)?" + site.replacingOccurrences(of: ".", with: "\\.") + "[:/]"
            list.append(["trigger":["url-filter":pattern],"action":["type":"block"]])
        }
        if !cookies { list.append(["trigger":["url-filter":".*"],"action":["type":"block-cookies"]]) }
        var selectors = ads ? [".ad-banner","ins.adsbygoogle","[data-ad-slot]","[id^='div-gpt-ad']"] : []
        if banners { selectors += ["#onetrust-banner-sdk",".cookie-banner","#cookie-notice",".cc-window"] }
        if !selectors.isEmpty {
            list.append(["trigger":["url-filter":".*"],"action":["type":"css-display-none","selector":selectors.joined(separator:",")]])
        }
        return list.isEmpty ? "" : String(decoding: try JSONSerialization.data(withJSONObject: list), as: UTF8.self)
    }
}

struct Profiles: View {
    @EnvironmentObject var browser: Browser
    let host: String
    @State private var entries = Policy.all
    @State private var draft: Policy?
    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: "policies")
        browser.profileCache.removeAll()
        browser.closed.removeAll { !Policy.remember($0.url) }
        browser.checkpoint()
        for tab in browser.tabs where tab.web.url != nil {
            if tab.id == browser.selected { tab.web.reload() } else { tab.needsRefresh = true }
        }
    }
    var body: some View {
        List {
            Section {
                Button("Создать профиль или сценарий") {
                    var p = Policy()
                    if !host.isEmpty { p.hosts = host; p.scope = 2; p.name = host }
                    draft = p
                }
                ForEach(entries) { p in
                    Button {
                        draft = p
                    } label: {
                        VStack(alignment: .leading) {
                            Text(p.name)
                            Text(p.active ? (p.scope == 0 ? "Все сайты" : p.hosts) : "Отключён").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.onDelete { entries.remove(atOffsets: $0); save() }
            } footer: {
                Text("Сайт важнее группы, группа важнее общего профиля. При равенстве действует верхний. Профиль заменяет общие фильтры для указанных доменов. Сохранение перезагрузит страницу.")
            }
        }.navigationTitle("Профили и сценарии")
        .sheet(item: $draft) { item in
            PolicyForm(p: item) { updated in
                entries.removeAll { $0.id == updated.id }
                entries.insert(updated, at: 0)
                save()
                draft = nil
            }
        }
    }
}

struct PolicyForm: View {
    @State var p: Policy
    let commit: (Policy) -> Void
    var body: some View {
        NavigationStack {
            Form {
                TextField("Название", text: $p.name)
                Toggle("Включён", isOn: $p.active)
                Picker("Где применять", selection: $p.scope) {
                    Text("Везде").tag(0)
                    Text("Группа").tag(1)
                    Text("Сайт").tag(2)
                }
                if p.scope != 0 {
                    TextField("Домены через пробел", text: $p.hosts, axis: .vertical)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Text(p.domains.joined(separator: ", ")).font(.caption)
                }
                Section("Данные") {
                    Toggle("Блокировать рекламу", isOn: $p.ads)
                    Toggle("Блокировать трекеры", isOn: $p.trackers)
                    Toggle("Скрывать баннеры cookies", isOn: $p.banners)
                    Toggle("Разрешать cookies", isOn: $p.cookies)
                    Toggle("Временная сессия", isOn: $p.isolate)
                    Toggle("Очищать при выходе", isOn: $p.clear)
                    Toggle("Сохранять историю", isOn: $p.history).disabled(p.face || p.clear)
                    Toggle("Face ID или код iPhone", isOn: $p.face)
                    Text("Временная сессия отделена от обычной. Очистка закрывает вкладку при сворачивании. Прежние данные удаляются отдельно.")
                }
                Section("Разрешения") {
                    Toggle("JavaScript сайтов", isOn: $p.scripts)
                    Toggle("Всплывающие окна", isOn: $p.popups)
                    Toggle("Запросы камеры", isOn: $p.camera)
                    Toggle("Запросы микрофона", isOn: $p.microphone)
                    Toggle("Геолокация страницы", isOn: $p.geo)
                }
                Section("При открытии") {
                    Toggle("Полный экран", isOn: $p.full)
                    Toggle("Тёмная тема сайта", isOn: $p.night)
                    Text("Масштаб \(Int(p.zoom * 100)) %")
                    Slider(value: $p.zoom, in: 0.5...2, step: 0.05)
                    if p.night {
                        Text("Яркость"); Slider(value: $p.brightness, in: 0.4...1.4)
                        Text("Контраст"); Slider(value: $p.contrast, in: 0.6...1.6)
                        Text("Теплота"); Slider(value: $p.warmth, in: 0...1)
                    }
                }
            }.navigationTitle("Профиль")
            .toolbar { Button("Сохранить") { commit(p) }.disabled(!p.valid) }
        }
    }
}

extension Browser {
    func filters(_ p: Policy?) async throws -> WKContentRuleList? {
        guard let p else { return shield }
        let source = try p.filter()
        if source.isEmpty { return nil }
        if let cached = profileCache[source] { return cached }
        let compiled: WKContentRuleList = try await withCheckedThrowingContinuation { continuation in
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "profile-" + p.id.uuidString, encodedContentRuleList: source) { list,error in
                if let list { continuation.resume(returning: list) }
                else { continuation.resume(throwing: error ?? CocoaError(.fileReadCorruptFile)) }
            }
        }
        profileCache[source] = compiled
        return compiled
    }
}

extension Tab {
    var recordable: Bool { !secret && !protected && Policy.remember(web.url) }
    func prepare(_ action: WKNavigationAction, _ preferences: WKWebpagePreferences,
                 _ finish: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        let request = action.request
        let p = Policy.match(request.url)
        let nextStore = p?.ephemeral == true ? p?.id : nil
        let epoch = UUID()
        navigationKey = epoch
        Task { @MainActor in
            guard let owner else { finish(.cancel, preferences); return }
            do {
                let rules = try await owner.filters(p)
                guard epoch == navigationKey else { finish(.cancel, preferences); return }
                if nextStore != storageID {
                    finish(.cancel, preferences)
                    guard request.httpMethod == "GET", let url = request.url else {
                        failure = "Повторите переход из вкладки с нужным профилем."
                        return
                    }
                    storageID = nextStore
                    rebuild(temporary: nextStore != nil || secret)
                    open(url)
                    return
                }
                if p?.face == true && granted != p?.id {
                    guard let policy = p else { finish(.cancel, preferences); return }
                    let ok: Bool = await withCheckedContinuation { c in
                        authorize({ c.resume(returning: true) }, failed: { c.resume(returning: false) })
                    }
                    guard ok && epoch == navigationKey else { finish(.cancel, preferences); return }
                    granted = policy.id
                } else if p?.face != true { granted = nil }
                let controller = web.configuration.userContentController
                controller.removeAllContentRuleLists()
                if let rules { controller.add(rules) }
                controller.removeAllUserScripts()
                if let path = Bundle.main.url(forResource:"PageEditor",withExtension:"js"),
                   let source = try? String(contentsOf:path,encoding:.utf8) {
                    controller.addUserScript(WKUserScript(source:source,injectionTime:.atDocumentStart,forMainFrameOnly:true,in:.defaultClient))
                }
                let geo = p?.geo ?? (UserDefaults.standard.object(forKey: "location") as? Bool != false)
                if !geo {
                    controller.addUserScript(WKUserScript(source: "Object.defineProperty(navigator,'geolocation',{value:undefined})", injectionTime: .atDocumentStart, forMainFrameOnly: false))
                }
                preferences.allowsContentJavaScript = p?.scripts ?? true
                preferences.preferredContentMode = desktop ? .desktop : .mobile
                currentPolicy = p
                if p?.face == true || !Policy.remember(request.url) { preview = nil }
                finish(action.shouldPerformDownload ? .download : .allow, preferences)
            } catch {
                failure = "Не удалось загрузить фильтры профиля."
                finish(.cancel, preferences)
            }
        }
    }
}
