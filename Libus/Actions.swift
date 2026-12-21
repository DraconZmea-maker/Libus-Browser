import SwiftUI
import WebKit

enum Command: String, CaseIterable, Identifiable, Codable {
    case back = "Назад", forward = "Вперёд", add = "Новая вкладка", tabs = "Вкладки", voice = "Голосовой поиск"
    case menu = "Меню", settings = "Настройки", refresh = "Обновить", erase = "Ластик", editor = "Редактор"
    case screen = "Снимок", reader = "Чтение", full = "Во весь экран", secret = "Инкогнито", home = "Сайт", off = "Выключено"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .add: return "plus.circle.fill"
        case .tabs: return "square.on.square"
        case .voice: return "mic.fill"
        case .menu: return "ellipsis.circle"
        case .settings: return "gearshape"
        case .refresh: return "arrow.clockwise"
        case .erase: return "eraser.fill"
        case .editor: return "pencil"
        case .screen: return "camera"
        case .reader: return "book"
        case .full: return "arrow.up.left.and.arrow.down.right"
        case .secret: return "theatermasks"
        case .home: return "globe"
        case .off: return "minus"
        }
    }
}

struct KeyStyle: Codable, Identifiable {
    var id = UUID()
    var action: Command
    var icon = "", site = "", color = ""
    var size = 21.0, opacity = 1.0, curve = 14.0
    var hidden = false
    var lane = 0
    var tint: Color {
        switch color {
        case "Синий": return .blue
        case "Мята": return .mint
        case "Розовый": return .pink
        case "Красный": return .red
        case "Жёлтый": return .yellow
        case "Фиолетовый": return .purple
        case "Текст": return .primary
        default: return .accentColor
        }
    }
    static let defaults: [KeyStyle] = [.init(action:.back),.init(action:.forward),.init(action:.add),.init(action:.voice),.init(action:.tabs),.init(action:.menu),.init(action:.refresh,lane:1)]
}
struct BindingRule: Codable {
    var action: Command
    var url = ""
}
@MainActor
final class Controls: ObservableObject {
    static let shared = Controls()
    static let names = ["Двойное касание двумя пальцами","Тройное касание","Два пальца вниз","Два пальца вверх","Два пальца влево","Два пальца вправо","Буква L","Буква V","Буква Z"]
    static let initial: [BindingRule] = [.init(action:.add),.init(action:.erase),.init(action:.voice),.init(action:.tabs),.init(action:.off),.init(action:.off),.init(action:.home,url:"https://ya.ru"),.init(action:.voice),.init(action:.off)]
    @Published var keys = (try? JSONDecoder().decode([KeyStyle].self, from: UserDefaults.standard.data(forKey:"keys04") ?? Data())) ?? KeyStyle.defaults {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(keys), forKey:"keys04") }
    }
    @Published var bindings = (try? JSONDecoder().decode([BindingRule].self, from: UserDefaults.standard.data(forKey:"gestures04") ?? Data())) ?? Controls.initial {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(bindings), forKey:"gestures04") }
    }
}

struct GestureSettings: View {
    @ObservedObject var model = Controls.shared
    @AppStorage("gesturesOff") var disabled = false
    @AppStorage("drawOff") var drawOff = false
    @AppStorage("stroke") var stroke = 50.0
    var body: some View {
        Form {
            Toggle("Включить жесты", isOn: Binding(get: { !disabled }, set: { disabled = !$0 }))
            if !disabled {
                Section("На веб-странице") {
                    ForEach(0..<6, id: \.self) { i in item(i) }
                }
                Section("Рисование двумя пальцами") {
                    Toggle("Распознавать буквы", isOn: Binding(get: { !drawOff },set: { drawOff = !$0 }))
                    if !drawOff {
                        ForEach(6..<9, id: \.self) { i in item(i) }
                    }
                    Text("Минимальный размах \(Int(stroke)) пт")
                    Slider(value:$stroke, in:30...130)
                }
                Button("Сбросить назначения") { model.bindings = Controls.initial; stroke = 50; drawOff = false }
            }
        }.navigationTitle("Жесты")
    }
    @ViewBuilder func item(_ i:Int) -> some View {
        Picker(Controls.names[i], selection:$model.bindings[i].action) {
            ForEach(Command.allCases) { Text($0.rawValue).tag($0) }
        }
        if model.bindings[i].action == .home {
            TextField("Адрес сайта",text:$model.bindings[i].url).keyboardType(.URL).textInputAutocapitalization(.never)
        }
    }
}

@MainActor
final class GestureDriver: NSObject, UIGestureRecognizerDelegate {
    let send: (String) -> Void
    var points = [CGPoint]()
    init(web:WKWebView, send:@escaping (String)->Void) {
        self.send = send
        super.init()
        for i in 0...1 {
            let tap = UITapGestureRecognizer(target:self,action:#selector(tapped(_:)))
            tap.numberOfTapsRequired = i == 0 ? 2 : 3
            tap.numberOfTouchesRequired = i == 0 ? 2 : 1
            tap.delegate = self
            tap.cancelsTouchesInView = false
            web.addGestureRecognizer(tap)
        }
        let pan = UIPanGestureRecognizer(target:self,action:#selector(moved(_:)))
        pan.minimumNumberOfTouches = 2
        pan.maximumNumberOfTouches = 2
        pan.cancelsTouchesInView = false
        pan.delegate = self
        web.addGestureRecognizer(pan)
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    func emit(_ i:Int) {
        if !UserDefaults.standard.bool(forKey:"gesturesOff") { send(String(i)) }
    }
    @objc func tapped(_ g:UITapGestureRecognizer) { emit(g.numberOfTapsRequired == 2 ? 0 : 1) }
    @objc func moved(_ g:UIPanGestureRecognizer) {
        if g.state == .began { points = [.zero] }
        let t = g.translation(in:g.view)
        points.append(t)
        guard g.state == .ended else { return }
        let d = UserDefaults.standard
        let m = CGFloat(d.object(forKey:"stroke") as? Double ?? 50)
        let x = t.x, y = t.y
        guard max(abs(x),abs(y)) >= m else { return }
        if !d.bool(forKey:"drawOff"), x > m {
            if points.contains(where: { $0.y > max(y,0) + m * 0.6 && $0.x > x*0.2 && $0.x < x*0.8 }) { emit(7); return }
            if y > m {
                if let a = points.firstIndex(where:{ $0.x > x*0.7 && $0.y < y*0.3 }),
                   points[a...].contains(where:{ $0.x < x*0.3 && $0.y > y*0.7 }) { emit(8); return }
                if points.contains(where:{ abs($0.x) < x*0.25 && $0.y > y*0.75 }) { emit(6); return }
            }
        }
        emit(abs(x) > abs(y) ? (x < 0 ? 4 : 5) : (y > 0 ? 2 : 3))
    }
}

struct KeySettings: View {
    @ObservedObject var model = Controls.shared
    var focus: UUID? = nil
    @State private var selected: UUID?
    var body: some View {
        Form {
            Section("Удерживай кнопку на панели для настройки") {
                ForEach(model.keys) { key in
                    Button { selected = key.id } label: {
                        Label(key.action.rawValue + (key.hidden ? " · скрыта" : ""),systemImage:key.icon.isEmpty ? key.action.symbol : key.icon)
                            .foregroundStyle(key.tint)
                    }
                }.onMove { model.keys.move(fromOffsets:$0,toOffset:$1) }
                Button("Добавить кнопку") {
                    let k = KeyStyle(action:.reader)
                    model.keys.append(k)
                    selected = k.id
                }
            }
            if let i = model.keys.firstIndex(where: { $0.id == selected }) {
                KeyFields(key:$model.keys[i])
                Section {
                    Button("Переместить в начало") { model.keys.move(fromOffsets:IndexSet(integer:i),toOffset:0) }
                    Button("Переместить в конец") { model.keys.move(fromOffsets:IndexSet(integer:i),toOffset:model.keys.count) }
                    Button("Удалить",role:.destructive) { selected = nil; model.keys.remove(at:i) }
                }
            }
            Button("Восстановить панель") { selected = nil; model.keys = KeyStyle.defaults }
        }.toolbar { ToolbarItem(placement:.topBarLeading) { EditButton() } }
        .navigationTitle("Кнопки").onAppear { selected = focus }
    }
}
struct KeyFields: View {
    @Binding var key: KeyStyle
    var body: some View {
        Section("Действие и вид") {
            Picker("Действие",selection:$key.action) { ForEach(Command.allCases) { Text($0.rawValue).tag($0) } }
            if key.action == .home { TextField("Адрес",text:$key.site).textInputAutocapitalization(.never) }
            Picker("Расположение",selection:$key.lane) {
                Text("Панель").tag(0); Text("У адреса").tag(1); Text("Сверху").tag(2)
            }
            Picker("Значок",selection:$key.icon) {
                Text("По действию").tag("")
                ForEach(Command.allCases) { Image(systemName:$0.symbol).tag($0.symbol) }
            }
            Picker("Цвет",selection:$key.color) {
                Text("Цвет темы").tag("")
                ForEach(["Синий","Мята","Розовый","Красный","Жёлтый","Фиолетовый","Текст"],id:\.self) { Text($0).tag($0) }
            }
            Text("Размер"); Slider(value:$key.size,in:14...32)
            Text("Непрозрачность"); Slider(value:$key.opacity,in:0.2...1)
            Text("Скругление"); Slider(value:$key.curve,in:0...22)
            Toggle("Скрыть",isOn:$key.hidden)
        }
    }
}
