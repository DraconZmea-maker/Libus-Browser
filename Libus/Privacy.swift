import SwiftUI
import WebKit

struct Privacy: View {
    @EnvironmentObject var browser: Browser
    @AppStorage("appLock") var lock = false
    @AppStorage("restore") var restore = true
    @AppStorage("clearHistory") var clear = false
    @AppStorage("popups") var popups = true
    @AppStorage("media") var media = true
    @AppStorage("location") var location = true
    @State private var denied = false
    var body: some View {
        Form {
            Toggle("Face ID или код iPhone", isOn: Binding(get: { lock }, set: { value in
                authorize({ lock = value }, failed: { denied = true })
            }))
            Toggle("Восстанавливать вкладки", isOn: $restore).onChange(of: restore) { _, _ in browser.checkpoint() }
            Toggle("Очищать историю при сворачивании", isOn: $clear)
            Toggle("Блокировать всплывающие окна", isOn: $popups)
            Toggle("Запросы камеры и микрофона", isOn: $media)
            Toggle("Запросы геолокации", isOn: $location)
            Text("Настройка геолокации действует в новых вкладках. Системные разрешения можно отозвать в настройках iPhone.")
            NavigationLink("Данные сайтов и cookies") { SiteData() }
        }.navigationTitle("Приватность")
        .alert("Не удалось подтвердить личность", isPresented: $denied) { Button("OK") {} }
    }
}

struct SiteData: View {
    @State private var records: [WKWebsiteDataRecord] = []
    private let store = WKWebsiteDataStore.default()
    func refresh() {
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { result in
            records = result.sorted { $0.displayName < $1.displayName }
        }
    }
    var body: some View {
        List {
            Text("Смахни влево, чтобы удалить данные сайта и выйти из аккаунта на нём.")
            ForEach(records, id: \.displayName) { record in
                Text(record.displayName).swipeActions {
                    Button("Удалить", role: .destructive) {
                        store.removeData(ofTypes: record.dataTypes, for: [record]) { refresh() }
                    }
                }
            }
        }.onAppear { refresh() }
    }
}

struct Vault: View {
    @Environment(\.scenePhase) var phase
    @ObservedObject var downloads: Downloads
    @State private var opened = false
    @State private var files: [URL] = []
    @State private var error = ""
    let folder = URL.applicationSupportDirectory.appendingPathComponent("Vault", isDirectory: true)
    func refresh() {
        downloads.refresh()
        files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
    func move(_ url: URL, to destination: URL) {
        do {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            let target = destination.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.moveItem(at: url, to: target)
            refresh()
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
        } catch { self.error = error.localizedDescription }
    }
    var body: some View {
        List {
            if opened {
                Section("Вернуть в загрузки") {
                    ForEach(files, id: \.self) { url in
                        Button(url.lastPathComponent) { move(url, to: downloads.folder) }
                    }
                }
                Section("Переместить в хранилище") {
                    ForEach(downloads.files, id: \.self) { url in
                        Button(url.lastPathComponent) { move(url, to: folder) }
                    }
                }
                Button("Закрыть доступ") { opened = false }
            } else {
                Button("Открыть Libus Vault") {
                    authorize({ opened = true; refresh() }, failed: { error = "Доступ закрыт" })
                }
            }
            Text(error)
        }.onChange(of: phase) { _, value in if value == .background { opened = false } }
    }
}
