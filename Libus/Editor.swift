import SwiftUI
import WebKit
import PhotosUI

extension Tab {
    var editKey: String { "edits04." + (web.url?.absoluteString.components(separatedBy:"#").first ?? "") }
    func setupPage() {
        let p = currentPolicy
        web.pageZoom = p?.zoom ?? 1
        signal = p?.full == true ? "expand" : "normal"
        let d = UserDefaults.standard
        let edits = recordable ? d.stringArray(forKey:editKey) ?? [] : []
        let night = p?.night == true
        let filter = "brightness(\(p?.brightness ?? 1)) contrast(\(p?.contrast ?? 1)) sepia(\(p?.warmth ?? 0))"
        let css = "html{background:white!important;filter:invert(1) hue-rotate(180deg) \(filter)!important}img,video,picture>img,canvas,svg{filter:invert(1) hue-rotate(180deg)!important}"
        web.callAsyncJavaScript("""
        if(night){let s=document.createElement('style');s.textContent=css;document.head?.appendChild(s)}
        await globalThis.libus?.replay(edits);
        let trackers=performance.getEntriesByType('resource').filter(r=>/google-analytics|mc\\.yandex|hotjar|clarity\\.ms|doubleclick|facebook\\.net/.test(r.name)).length;
        let hidden=[...document.querySelectorAll('.ad-banner,ins.adsbygoogle,[data-ad-slot],.advertisement')].filter(n=>getComputedStyle(n).display==='none').length;
        let bytes=0;try{bytes=(await navigator.storage?.estimate())?.usage||0}catch{}
        return [trackers,hidden,bytes]
        """, arguments:["night":night,"css":css,"edits":edits],in:nil,in:.defaultClient) { [weak self] result in
            if case .success(let value) = result { self?.metrics = value as? [Int] ?? [] }
        }
        if recordable { owner?.note(p == nil ? "Обычные правила" : "Применён профиль") }
    }

    func edit(_ mode:String, options:[String:Any] = [:]) {
        let d = UserDefaults.standard
        var command = options
        command["mode"] = mode
        command["id"] = UUID().uuidString
        command["fx"] = d.integer(forKey:"eraseFX")
        let key = editKey
        let persist = recordable && d.bool(forKey:"rememberEdits")
        web.callAsyncJavaScript("return await globalThis.libus.edit(options)", arguments:["options":command], in:nil,in:.defaultClient) { [weak self] result in
            guard let self, key == self.editKey else { return }
            if case .failure(let e) = result { self.failure = e.localizedDescription; return }
            guard case .success(let value) = result, let response = value as? [String:Any] else { return }
            if mode == "shot", let x = response["x"] as? Double, let y = response["y"] as? Double,
               let w = response["w"] as? Double, let h = response["h"] as? Double, let width = response["width"] as? Double {
                let scale = self.web.scrollView.contentSize.width / max(1,width)
                self.snapshot(CGRect(x:x*scale,y:y*scale,width:w*scale,height:h*scale))
                return
            }
            guard self.recordable else { return }
            var rules = d.stringArray(forKey:key) ?? []
            if let id = response["undo"] as? String {
                rules.removeAll { line in
                    let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String:Any]
                    return obj?["id"] as? String == id
                }
            } else if let rule = response["rule"] as? String {
                self.owner?.note("Изменён элемент страницы")
                if persist { rules.append(rule) }
            }
            if rules.joined().utf8.count > 800000 { self.failure = "Изменение только до перезагрузки. Превышен размер сохранённых правок."; return }
            d.set(rules,forKey:key)
        }
    }
}

struct Editor: View {
    @ObservedObject var tab: Tab
    @Environment(\.dismiss) var dismiss
    @AppStorage("eraseFX") var fx = 0
    @AppStorage("rememberEdits") var persist = false
    @State private var value = ""
    @State private var photo: PhotosPickerItem?
    @State private var fg = "white"
    @State private var bg = "indigo"
    @State private var font = "system-ui"
    @State private var size = 18.0
    @State private var x = 0.0
    @State private var y = 0.0
    func go(_ mode:String, _ args:[String:Any] = [:]) { dismiss(); tab.edit(mode, options:args) }
    var body: some View {
        Form {
            Section("Только локальные изменения") {
                Picker("Анимация",selection:$fx) {
                    Text("Частицы").tag(0); Text("Растворение").tag(1); Text("Огонь").tag(2)
                    Text("Сжатие").tag(3); Text("Осколки").tag(4)
                }
                if tab.recordable { Toggle("Запоминать правки этой страницы",isOn:$persist) }
                Button("Удалить выделенный текст") { go("text") }
                Button("Убрать элемент касанием") { go("hide") }
                Button("Отменить последнее действие") { go("undo") }
                Button("Сбросить правки страницы",role:.destructive) {
                    if tab.recordable { UserDefaults.standard.removeObject(forKey:tab.editKey) }
                    dismiss(); tab.web.reload()
                }
                Text("После выбора инструмента коснись элемента в течение 20 секунд. Текст выдели до открытия редактора.")
            }
            Section("Замена") {
                TextField("Новый текст",text:$value,axis:.vertical)
                Button("Заменить содержимое блока") { go("replace",["value":value]) }
                PhotosPicker("Заменить картинкой",selection:$photo,matching:.images)
            }
            Section("Оформление") {
                Picker("Текст",selection:$fg) { ForEach(["black","white","gold","cyan","tomato"],id:\.self) { Text($0) } }
                Picker("Фон",selection:$bg) { ForEach(["indigo","black","white","teal","transparent"],id:\.self) { Text($0) } }
                Picker("Шрифт",selection:$font) { ForEach(["system-ui","Georgia","monospace","Arial"],id:\.self) { Text($0) } }
                Slider(value:$size,in:10...72)
                Button("Применить к блоку • \(Int(size)) пт") { go("paint",["color":fg,"bg":bg,"size":size,"font":font]) }
                Text("Сдвиг по горизонтали \(Int(x)), по вертикали \(Int(y))")
                Slider(value:$x,in:-300...300)
                Slider(value:$y,in:-500...500)
                Button("Переместить блок") { go("move",["x":x,"y":y]) }
            }
        }.onChange(of:photo) { _,item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type:Data.self),let img = UIImage(data:data),
                   let jpeg = img.preparingThumbnail(of:CGSize(width:1024,height:1024))?.jpegData(compressionQuality:0.72) {
                    go("image",["value":"data:image/jpeg;base64," + jpeg.base64EncodedString()])
                }
            }
        }
    }
}
