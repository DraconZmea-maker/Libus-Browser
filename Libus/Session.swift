import SwiftUI
import WebKit
import LocalAuthentication

struct SavedTab: Codable {
    let url: URL
    let group: String
    let current: Bool
}

extension Browser {
    func restore() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "restore") as? Bool != false,
              let data = defaults.data(forKey: "session"),
              let items = try? JSONDecoder().decode([SavedTab].self, from: data) else { add(); return }
        for item in items where Policy.remember(item.url) && ["https","http"].contains(item.url.scheme ?? "") {
            let t = Tab(false, owner: self)
            t.pending = item.url
            t.group = item.group
            tabs.append(t)
            if item.current || tabs.count == 1 { selected = t.id }
        }
        if tabs.isEmpty { add() }
    }

    func checkpoint() {
        let d = UserDefaults.standard
        guard d.object(forKey: "restore") as? Bool != false else {
            d.removeObject(forKey: "session")
            return
        }
        let items: [SavedTab] = tabs.compactMap { t in
            guard !t.secret, !t.protected, let url = t.pending ?? t.web.url,
                  Policy.remember(url), ["https","http"].contains(url.scheme ?? "") else { return nil }
            return SavedTab(url: url, group: t.group, current: t.id == selected)
        }
        d.set(try? JSONEncoder().encode(items), forKey: "session")
    }

    func activate() {
        guard !compiling, !locked, let tab = tabs.first(where: { $0.id == selected }) else { return }
        if let url = tab.pending {
            tab.pending = nil
            tab.open(url)
        } else if tab.needsRefresh {
            tab.needsRefresh = false
            tab.web.reload()
        }
    }

    func background() {
        for t in tabs where t.currentPolicy?.clear == true { close(t) }

        if UserDefaults.standard.bool(forKey: "clearHistory") {
            history = []
            closed = []
        }
        checkpoint()
        if UserDefaults.standard.bool(forKey: "appLock") || tabs.contains(where: { $0.protected || $0.currentPolicy?.face == true }) {
            locked = true
        }
    }
}

@MainActor
func authorize(_ success: @escaping @MainActor () -> Void, failed: @escaping @MainActor () -> Void) {
    Task {
        let allowed = try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открыть защищённые данные Libus")
        if allowed == true { success() } else { failed() }
    }
}

struct Gate: View {
    @EnvironmentObject var browser: Browser
    @Environment(\.scenePhase) var phase
    @State private var denied = false
    var body: some View {
        Group {
            if browser.locked {
                VStack(spacing: 20) {
                    Image(systemName: "faceid").font(.largeTitle)
                    Button("Разблокировать Libus") {
                        authorize({ browser.locked = false }, failed: { denied = true })
                    }.buttonStyle(.borderedProminent)
                    if denied { Text("Не удалось подтвердить личность") }
                }
            } else if let tab = browser.tabs.first(where: { $0.id == browser.selected }) {
                Screen(tab: tab).id(tab.id)
            }
        }
        .onChange(of: phase) { _, value in
            if value == .background { browser.background() }
        }
    }
}

struct TabShelf: View {
    @EnvironmentObject var browser: Browser
    @Environment(\.dismiss) var dismiss
    @AppStorage("compactTabs") var compact = false
    @State private var group = ""
    @State private var filter = ""
    var groups: [String] { Array(Set(browser.tabs.map(\.group))).filter { !$0.isEmpty }.sorted() }
    var body: some View {
        VStack {
            HStack {
                Picker("Группа", selection: $filter) {
                    Text("Все").tag("")
                    ForEach(groups, id: \.self) { Text($0).tag($0) }
                }
                Spacer()
                Button(compact ? "Плитки" : "Список") { compact.toggle() }
            }
            HStack {
                TextField("Группа текущей вкладки", text: $group)
                Button("Назначить") {
                    let name = group.trimmingCharacters(in: .whitespacesAndNewlines)
                    browser.tabs.first { $0.id == browser.selected }?.group = name
                    filter = name
                    browser.checkpoint()
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: compact ? 1 : 2)) {
                    ForEach(browser.tabs.filter { filter.isEmpty || $0.group == filter }) { t in
                        VStack {
                            HStack {
                                Button {
                                    dismiss()
                                    browser.selected = t.id
                                } label: {
                                    Text((t.protected || t.currentPolicy?.face == true) ? "Защищено" : t.secret ? "Инкогнито" : t.page?.title ?? t.pending?.host ?? "Новая")
                                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                Button { browser.close(t); filter = "" } label: { Image(systemName: "xmark.circle.fill") }
                            }
                            if !compact {
                                Button {
                                    dismiss()
                                    browser.selected = t.id
                                } label: {
                                    ZStack {
                                        Color.accentColor.opacity(0.06)
                                        if let image = t.preview, !t.secret, !t.protected {
                                            Image(uiImage: image).resizable().scaledToFit()
                                        } else { Image(systemName: t.secret ? "theatermasks" : "globe") }
                                    }.frame(height: 145)
                                }
                            }
                        }.padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
        }.padding().onAppear { group = browser.tabs.first { $0.id == browser.selected }?.group ?? "" }
    }
}
