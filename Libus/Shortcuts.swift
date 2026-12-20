import SwiftUI

struct StartLinks: View {
    @EnvironmentObject var browser: Browser
    @AppStorage("source") var source = "Избранное"
    @AppStorage("layout") var layout = "Плитки"
    @AppStorage("labels") var labels = true
    let open: (URL) -> Void
    let configure: () -> Void

    var body: some View {
        if source != "Скрыть" {
            let pages = source == "Избранное" ? Array(browser.stars.prefix(9)) : browser.pins
            VStack(spacing: 12) {
                HStack {
                    Text(source).font(.headline)
                    Spacer()
                    Button("Настроить", action: configure).font(.subheadline)
                }
                if pages.isEmpty {
                    Button("Добавить сайт", action: configure)
                }
                let row = layout == "Список"
                LazyVGrid(columns: row ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 78))], spacing: 14) {
                    ForEach(pages) { page in
                        Button { open(page.url) } label: {
                            let stack = row ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout())
                            stack {
                                ShortcutGlyph(page: page, fallback: String((page.url.host ?? "L").replacingOccurrences(of: "www.", with: "").prefix(1)).uppercased())
                                    .font(.title3.bold()).frame(width: 46, height: 46)
                                    .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 15))
                                if labels || row {
                                    Text(page.title).font(row ? .body : .caption).lineLimit(1).foregroundStyle(.primary)
                                }
                                if row { Spacer(); Image(systemName: "chevron.right") }
                            }
                        }.accessibilityLabel(page.title)
                        .contextMenu { IconChoices(page: page) }
                    }
                }
            }
        }
    }
}

struct LinkSettings: View {
    @EnvironmentObject var browser: Browser
    @AppStorage("source") var source = "Избранное"
    @AppStorage("layout") var layout = "Плитки"
    @AppStorage("labels") var labels = true
    @AppStorage("above") var above = true
    @State private var address = ""
    @State private var name = ""
    @State private var invalid = false

    var body: some View {
        Form {
            Section("Быстрый доступ") {
                Picker("Показывать", selection: $source) {
                    ForEach(["Закреплённые", "Избранное", "Скрыть"], id: \.self) { Text($0) }
                }
                Picker("Вид", selection: $layout) {
                    Text("Плитки").tag("Плитки")
                    Text("Список").tag("Список")
                }
                if layout == "Плитки" { Toggle("Подписи", isOn: $labels) }
                Toggle("Выше строки поиска", isOn: $above)
            }
            Section("Закрепить сайт") {
                TextField("Название", text: $name)
                TextField("Адрес сайта", text: $address).keyboardType(.URL)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if invalid { Text("Проверь адрес сайта").foregroundStyle(.red) }
                Button("Добавить наверх") {
                    let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !raw.contains(where: { $0.isWhitespace }),
                          let url = URL(string: raw.contains("://") ? raw : "https://" + raw),
                          ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                          let host = url.host, host.contains("."), url.user == nil else {
                        invalid = true
                        return
                    }
                    let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    browser.pin(Page(title: title.isEmpty ? host : title, url: url))
                    source = "Закреплённые"
                    address = ""
                    name = ""
                    invalid = false
                }
            }
            if !browser.pins.isEmpty {
                Section {
                    ForEach(browser.pins) { page in
                        Text(page.title).lineLimit(1)
                    }
                    .onMove { browser.pins.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { browser.pins.remove(atOffsets: $0) }
                } header: {
                    HStack { Text("Закреплённые"); Spacer(); EditButton() }
                } footer: {
                    Text("Нажми «Изменить», чтобы переставить или удалить сайты.")
                }
            }
        }.navigationTitle("Стартовая страница").navigationBarTitleDisplayMode(.inline)
    }
}

struct ShortcutGlyph: View {
    let page: Page
    let fallback: String
    @AppStorage("glyphs") var glyphs = Data()
    var body: some View {
        let map = (try? JSONDecoder().decode([String:String].self, from: glyphs)) ?? [:]
        Text(map[page.url.absoluteString] ?? fallback)
    }
}

struct IconChoices: View {
    let page: Page
    @AppStorage("glyphs") var glyphs = Data()
    var body: some View {
        Menu("Значок") {
            ForEach(["⭐️","🎬","💻","📚","🎧","🎮","🌐","❤️","Сбросить"], id: \.self) { icon in
                Button(icon) {
                    var map = (try? JSONDecoder().decode([String:String].self, from: glyphs)) ?? [:]
                    map[page.url.absoluteString] = icon == "Сбросить" ? nil : icon
                    glyphs = (try? JSONEncoder().encode(map)) ?? Data()
                }
            }
        }
    }
}
