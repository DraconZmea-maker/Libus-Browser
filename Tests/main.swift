import Foundation
func parse(_ s: String) -> URL? { Address.resolve(s, engine: "Google") }
precondition(parse("  example.org/path ")?.absoluteString == "https://example.org/path")
precondition(parse("file:///etc/test") == nil)
precondition(parse("  ") == nil)
precondition(parse("https://example.org/a?q=1")?.query == "q=1")
precondition(parse("C++ & Swift")!.absoluteString.contains("C%2B%2B%20%26%20Swift"))
precondition(Address.resolve("привет", engine: "Яндекс")?.host == "ya.ru")
precondition(Address.resolve("привет", engine: "DuckDuckGo")?.host == "duckduckgo.com")

func checkPolicies() throws {
    let store = UserDefaults.standard
    let previous = store.object(forKey:"policies")
    defer { store.set(previous,forKey:"policies") }
    var global = Policy()
    global.scope = 0
    global.history = true
    var group = Policy()
    group.hosts = "news.example.org, mail.example.org"
    var single = Policy()
    single.scope = 2
    single.hosts = "https://mail.example.org/path"
    single.face = true
    single.history = true
    precondition(global.valid && group.valid && single.valid)
    store.set(try JSONEncoder().encode([global,group,single]),forKey:"policies")
    precondition(Policy.match(parse("mail.example.org"))?.id == single.id)
    precondition(Policy.match(parse("news.example.org"))?.id == group.id)
    precondition(Policy.match(parse("other.example.org"))?.id == global.id)
    precondition(!Policy.remember(parse("mail.example.org")))
    precondition(!Policy.remember(parse("news.example.org")))
    precondition(Policy.remember(parse("other.example.org")))
    single.isolate = false
    single.cookies = false
    precondition(single.ephemeral)
}
try checkPolicies()
