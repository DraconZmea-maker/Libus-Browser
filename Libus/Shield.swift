import WebKit

enum Shield {
    static let identifier = "libus.ads.v1"
    static let domains = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "googletagservices.com", "adservice.google.com", "adnxs.com",
        "adfox.ru", "an.yandex.ru", "yandexadexchange.net", "ads.betweendigital.com",
        "ads.pubmatic.com", "adsrvr.org", "ads.yahoo.com", "ads.twitter.com",
        "ads.linkedin.com", "ads.reddit.com", "ads.tiktok.com", "ads.vk.com",
        "ads.mail.ru", "ad.mail.ru", "criteo.com", "criteo.net", "rubiconproject.com"
    ]
    static func valid(_ host: String) -> Bool {
        host.count <= 253 && host.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)+$"#, options: .regularExpression) != nil
    }
    static func rules() throws -> String {
        let d = UserDefaults.standard
        var sites = domains + (d.stringArray(forKey: "extraAds") ?? [])
        if d.integer(forKey: "level") >= 2 { sites += ["google-analytics.com","mc.yandex.ru","hotjar.com","clarity.ms"] }
        if d.integer(forKey: "level") >= 3 { sites += ["googletagmanager.com","connect.facebook.net","platform.twitter.com"] }
        var items: [[String: Any]] = Set(sites).sorted().map { domain in
            let host = domain.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": ["url-filter": "^https?://([^/]+\\.)?" + host + "[:/]"],
                "action": ["type": "block"]
            ]
        }
        items.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none",
                       "selector": "ins.adsbygoogle, .ad-banner, .advertisement, [id^='div-gpt-ad'], [data-ad-slot], [id^='yandex_rtb_']"]
        ])
        if d.bool(forKey: "banners") {
            items.append(["trigger":["url-filter":".*"],"action":["type":"css-display-none","selector":"#onetrust-banner-sdk, .cookie-banner, #cookie-notice, .cc-window"]])
        }
        let hosts = (d.string(forKey: "exceptions") ?? "").lowercased().split(whereSeparator: { $0.isWhitespace }).map { String($0) }
        guard hosts.allSatisfy(valid) else { throw CocoaError(.fileReadCorruptFile) }
        if !hosts.isEmpty {
            items.append(["trigger":["url-filter":".*", "if-domain":hosts], "action":["type":"ignore-previous-rules"]])
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: items), as: UTF8.self)
    }
}

extension Browser {
    func setBlocking(_ enabled: Bool) {
        guard !compiling else { return }
        shieldError = false
        if !enabled {
            applyShield(nil)
            activate()
            return
        }
        shieldError = false
        compiling = true
        do {
            let rules = try Shield.rules()
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: Shield.identifier, encodedContentRuleList: rules
            ) { [weak self] list, _ in
                guard let self else { return }
                self.compiling = false
                if let list {
                    self.applyShield(list)
                    self.activate()
                } else {
                    self.shieldError = true
                }
            }
        } catch {
            compiling = false
            shieldError = true
        }
    }

    private func applyShield(_ list: WKContentRuleList?) {
        for tab in tabs where tab.currentPolicy == nil {
            let controller = tab.web.configuration.userContentController
            if let old = shield { controller.remove(old) }
            if let list { controller.add(list) }
        }
        shield = list
        UserDefaults.standard.set(list != nil, forKey: "blockAds")
        for tab in tabs where tab.web.url != nil {
            if tab.id == selected { tab.web.reload() }
            else { tab.needsRefresh = true }
        }
    }
}

import SwiftUI

struct ShieldPanel: View {
    @EnvironmentObject var browser: Browser
    let host: String
    @AppStorage("level") var level = 1
    @AppStorage("banners") var banners = false
    @AppStorage("automatic") var automatic = false
    @AppStorage("exceptions") var exceptions = ""
    var body: some View {
        Form {
            Picker("Уровень", selection: $level) {
                Text("Стандартный").tag(1)
                Text("Усиленный").tag(2)
                Text("Максимальный").tag(3)
            }
            Text("Усиленный блокирует часть аналитики. Максимальный также ограничивает виджеты и может нарушать работу сайтов.")
            Toggle("Скрывать баннеры cookies", isOn: $banners)
            Toggle("Обновлять список раз в сутки", isOn: $automatic)
            Text("При запуске браузер проверяет список в репозитории Libus на GitHub. Адреса посещённых сайтов не отправляются.")
            Section("Исключения • один домен на строку") {
                if !host.isEmpty {
                    Button("Добавить " + host) { exceptions += (exceptions.isEmpty ? "" : "\n") + host }
                }
                TextEditor(text: $exceptions).textInputAutocapitalization(.never).autocorrectionDisabled().frame(minHeight: 100)
            }
            if browser.shieldError { Text("Не удалось применить правила. Проверь домены.") }
            Button("Применить и включить") { browser.setBlocking(true) }.disabled(browser.compiling)
        }.navigationTitle("Libus Shield")
    }
}

extension Browser {
    func updateFilters() async {
        let d = UserDefaults.standard
        guard d.bool(forKey: "automatic"), d.bool(forKey: "blockAds"),
              Date().timeIntervalSince1970 - d.double(forKey: "updated") > 86400,
              let url = URL(string: "https://raw.githubusercontent.com/DraconZmea-maker/Libus-Browser/main/filters.json") else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 65536 else { return }
            let values = try JSONDecoder().decode([String].self, from: data)
            guard values.count < 500, values.allSatisfy(Shield.valid) else { return }
            d.set(Date().timeIntervalSince1970, forKey: "updated")
            if values != d.stringArray(forKey: "extraAds") {
                d.set(values, forKey: "extraAds")
                if !compiling && shield != nil { setBlocking(true) }
            }
        } catch { return }
    }
}
