import SwiftUI
import WebKit
import Translation
import VisionKit

extension Tab {
    func pdf() {
        web.createPDF(configuration: WKPDFConfiguration()) { [weak self] result in
            guard let self, let folder = self.owner?.downloads.folder else { return }
            do {
                let file = folder.appendingPathComponent("Libus-\(UUID().uuidString.prefix(8)).pdf")
                try result.get().write(to: file, options: .atomic)
                self.owner?.downloads.refresh()
                self.failure = "PDF сохранён в загрузках"
            } catch { self.failure = "Не удалось создать PDF" }
        }
    }

    func run(_ code: String, args: [String: Any] = [:]) {
        web.callAsyncJavaScript(code, arguments: args, in: nil, in: .defaultClient) { [weak self] result in
            if case .failure(let error) = result { self?.failure = error.localizedDescription }
        }
    }
}

struct Article: View {
    let web: WKWebView
    @State private var bodyText = ""
    @State private var translate = false
    @State private var size = 20.0
    var body: some View {
        VStack {
            HStack {
                Slider(value: $size, in: 14...34)
                if #available(iOS 17.4, *) {
                    Button("Перевести") { translate = true }
                        .translationPresentation(isPresented: $translate, text: bodyText)
                }
            }
            ScrollView {
                Text(bodyText).font(.system(size: size, design: .serif)).lineSpacing(7).textSelection(.enabled)
            }
        }.padding().task {
            let code = "(document.querySelector('article,main,[role=main]') || document.body).innerText"
            bodyText = (try? await web.evaluateJavaScript(code) as? String) ?? "Текст недоступен"
        }
    }
}

struct SiteTools: View {
    @ObservedObject var tab: Tab
    @Environment(\.dismiss) var dismiss
    @State private var css = ""
    @State private var script = ""
    @State private var confirm = false
    var host: String { tab.web.url?.host ?? "" }
    var body: some View {
        Form {
            Section(host) {
                Text("CSS для этого сайта")
                TextEditor(text: $css).font(.body.monospaced()).frame(minHeight: 80)
                Button("Применить стиль") {
                    if !tab.secret && !tab.protected { UserDefaults.standard.set(css, forKey: "css." + host) }
                    tab.style(css)
                    dismiss()
                }
                Button("Скрыть элемент касанием") {
                    tab.pick()
                    dismiss()
                }
                Button("Вернуть скрытые элементы") {
                    UserDefaults.standard.removeObject(forKey: "hide." + host)
                    tab.web.reload()
                    dismiss()
                }
            }
            Section("JavaScript • однократный запуск") {
                TextEditor(text: $script).font(.body.monospaced()).frame(minHeight: 110)
                Button("Выполнить") { confirm = true }.disabled(script.isEmpty)
                Text("Запускай только свой проверенный код. Он получает доступ к содержимому страницы.")
            }
        }.onAppear {
            if !tab.secret { css = UserDefaults.standard.string(forKey: "css." + host) ?? "" }
        }.confirmationDialog("Выполнить код на \(host)?", isPresented: $confirm) {
            Button("Запустить", role: .destructive) { tab.run(script); dismiss() }
        }
    }
}

extension Tab {
    func style(_ css: String) {
        run("""
        let s=document.getElementById('libus-local-style');
        if(!s){s=document.createElement('style');s.id='libus-local-style';document.head.appendChild(s)}
        s.textContent=css;
        """, args: ["css":css])
    }
    func pick() {
        let host = web.url?.host ?? ""
        web.callAsyncJavaScript("""
        return await new Promise(resolve=>{
          const pick=e=>{
            e.preventDefault();e.stopImmediatePropagation();
            let n=e.target,path=[];
            if(n===document.body||n===document.documentElement){resolve('');return}
            while(n && n!==document.body){
              if(n.id){path.unshift('#'+CSS.escape(n.id));break}
              if(!n.parentElement){resolve('');return}
              path.unshift(':nth-child('+(Array.from(n.parentElement.children).indexOf(n)+1)+')');
              n=n.parentElement;
            }
            if(n===document.body)path.unshift('body');
            e.target.style.setProperty('display','none','important');resolve(path.join('>'));
          };
          window.addEventListener('click',pick,{capture:true,once:true});
          setTimeout(()=>{window.removeEventListener('click',pick,true);resolve('')},15000);
        })
        """, arguments: [:], in: nil, in: .defaultClient) { [weak self] result in
            guard let self, !self.secret, !self.protected, self.web.url?.host == host,
                  case .success(let value) = result, let selector = value as? String, !selector.isEmpty else { return }
            let d = UserDefaults.standard
            d.set((d.stringArray(forKey: "hide." + host) ?? []) + [selector], forKey: "hide." + host)
        }
    }
    func applyStyles() {
        guard !secret, let host = web.url?.host else { return }
        let d = UserDefaults.standard
        if let css = d.string(forKey: "css." + host) { style(css) }
        if let selectors = d.stringArray(forKey: "hide." + host) {
            run("for(const s of selectors)document.querySelector(s)?.style.setProperty('display','none','important')",args:["selectors":selectors])
        }
    }
}

struct QRView: UIViewControllerRepresentable {
    let found: (String) -> Void
    class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(_ found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case .barcode(let code) = item, let text = code.payloadStringValue {
                dataScanner.stopScanning()
                found(text)
            }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(found) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])])
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}
}

struct Cinema: View {
    let tab: Tab
    @Environment(\.dismiss) var dismiss
    var body: some View {
        List {
            ForEach([0.5, 0.75, 1, 1.25, 1.5, 2], id: \.self) { rate in
                Button("\(rate.formatted())×") {
                    tab.run("let v=document.querySelector('video');if(!v)throw Error('Видео не найдено');v.playbackRate=rate",args:["rate":rate])
                    dismiss()
                }
            }
            Button("Картинка в картинке") {
                tab.run("""
                let v=document.querySelector('video');
                if(v?.webkitSupportsPresentationMode?.('picture-in-picture'))v.webkitSetPresentationMode('picture-in-picture');
                else if(v?.requestPictureInPicture)await v.requestPictureInPicture();
                else throw Error('Видео не поддерживает этот режим');
                """)
                dismiss()
            }
            Text("Для первого совместимого видео на странице.")
        }
    }
}
