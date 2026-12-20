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
    static func rules() throws -> String {
        var items: [[String: Any]] = domains.map { domain in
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
        return String(decoding: try JSONSerialization.data(withJSONObject: items), as: UTF8.self)
    }
}

extension Browser {
    func setBlocking(_ enabled: Bool) {
        guard !compiling else { return }
        shieldError = false
        if !enabled {
            applyShield(nil)
            return
        }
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
        for tab in tabs {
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
