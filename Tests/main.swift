import Foundation
func parse(_ s: String) -> URL? { Address.resolve(s, engine: "Google") }
precondition(parse("  example.org/path ")?.absoluteString == "https://example.org/path")
precondition(parse("file:///etc/test") == nil)
precondition(parse("  ") == nil)
precondition(parse("https://example.org/a?q=1")?.query == "q=1")
precondition(parse("C++ & Swift")!.absoluteString.contains("C%2B%2B%20%26%20Swift"))
precondition(Address.resolve("привет", engine: "Яндекс")?.host == "ya.ru")
precondition(Address.resolve("привет", engine: "DuckDuckGo")?.host == "duckduckgo.com")
