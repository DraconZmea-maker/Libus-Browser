import Foundation

enum Address {
    static let engines = ["Google", "Яндекс", "DuckDuckGo"]

    static func resolve(_ input: String, engine: String) -> URL? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let explicit = s.contains("://")
        if explicit || (!s.contains(where: { $0.isWhitespace }) && s.contains(".")) {
            if let url = URL(string: explicit ? s : "https://" + s),
               ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
               let host = url.host, !host.isEmpty, url.user == nil,
               explicit || host.contains(".") { return url }
            if explicit { return nil }
        }
        let base = engine == "Яндекс" ? "https://ya.ru/search/" :
            (engine == "DuckDuckGo" ? "https://duckduckgo.com/" : "https://www.google.com/search")
        var parts = URLComponents(string: base)
        parts?.queryItems = [URLQueryItem(name: engine == "Яндекс" ? "text" : "q", value: s)]
        let encoded = parts?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts?.percentEncodedQuery = encoded
        return parts?.url
    }
}
