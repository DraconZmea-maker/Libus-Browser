import SwiftUI
import WebKit

struct Dashboard: View {
    @EnvironmentObject var browser: Browser
    @ObservedObject var tab: Tab
    @AppStorage("island") var island = true
    @AppStorage("motion04") var motion = true
    var body: some View {
        List {
            Section(tab.web.url?.host ?? "Страница") {
                LabeledContent("Профиль",value:tab.currentPolicy?.name ?? "Общие настройки")
                LabeledContent("История",value:tab.recordable ? "Да" : "Нет")
                LabeledContent("Хранилище",value:tab.web.configuration.websiteDataStore.isPersistent ? "Обычное" : "Временное")
                if tab.metrics.count == 3 {
                    LabeledContent("Запросы к трекерам",value:String(tab.metrics[0]))
                    LabeledContent("Скрытые баннеры",value:String(tab.metrics[1]))
                    LabeledContent("Оценка данных сайта",value:tab.metrics[2] == 0 ? "Нет данных" : ByteCountFormatter.string(fromByteCount:Int64(tab.metrics[2]),countStyle:.file))
                }
                Text("Оценка по доступным ресурсам и элементам после загрузки. WebKit не сообщает полное число заблокированных запросов.").font(.caption)
            }
            NavigationLink("Профили и разрешения") { Profiles(host:tab.web.url?.host ?? "") }
            NavigationLink("Хранилище сайтов") { SiteData() }
            Toggle("Загрузки в Dynamic Island",isOn:$island)
            Toggle("Анимация кнопок",isOn:$motion)
            Section("События этой сессии") {
                ForEach(browser.events.indices,id:\.self) { i in Text(browser.events[i]).font(.caption) }
                Button("Очистить") { browser.events = [] }
            }
        }.navigationTitle("Центр приватности")
    }
}
