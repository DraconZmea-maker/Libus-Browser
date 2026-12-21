import Foundation

struct Policy: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = "Новый профиль"
    var scope = 1
    var hosts = ""
    var active = true
    var ads = true, trackers = true, history = false, isolate = true, clear = false
    var cookies = true, scripts = true, popups = false, camera = false, microphone = false, geo = false
    var face = false, night = false, full = false, banners = false
    var zoom = 1.0, brightness = 1.0, contrast = 1.0, warmth = 0.0
    var domains: [String] {
        hosts.lowercased().split { $0.isWhitespace || $0 == "," }.compactMap { part in
            let s = String(part)
            return URL(string: s.contains("://") ? s : "https://" + s)?.host
        }
    }
    static func validHost(_ host:String) -> Bool {
        host.count <= 253 && host.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)+$"#,options:.regularExpression) != nil
    }
    var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        (scope == 0 || (!domains.isEmpty && domains.allSatisfy(Policy.validHost) && (scope != 2 || domains.count == 1)))
    }
    var ephemeral: Bool { isolate || clear || !cookies }
    static var all: [Policy] {
        (try? JSONDecoder().decode([Policy].self, from: UserDefaults.standard.data(forKey: "policies") ?? Data())) ?? []
    }
    static func match(_ url: URL?) -> Policy? {
        guard let host = url?.host?.lowercased() else { return nil }
        return all.filter { $0.active && ($0.scope == 0 || $0.domains.contains(host)) }
            .sorted { $0.scope > $1.scope }.first
    }
    static func remember(_ url: URL?) -> Bool {
        guard let p = match(url) else { return true }
        return p.history && !p.face && !p.clear
    }
}
