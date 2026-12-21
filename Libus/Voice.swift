import SwiftUI
import Speech
import AVFoundation

@MainActor
final class Dictation: ObservableObject {
    @Published var text = ""
    @Published var status = "Запрашиваем доступ…"
    @Published var active = false
    @Published var level: CGFloat = 0
    let engine = AVAudioEngine()
    let recognizer = SFSpeechRecognizer(locale:Locale(identifier:"ru-RU"))
    var task: SFSpeechRecognitionTask?
    var request: SFSpeechAudioBufferRecognitionRequest?
    var delay: Task<Void,Never>?
    var timeout: Task<Void,Never>?
    var installed = false
    var generation = UUID()
    func stop() {
        generation = UUID()
        delay?.cancel()
        timeout?.cancel()
        active = false
        if installed {
            engine.stop()
            engine.inputNode.removeTap(onBus:0)
            installed = false
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
    }
    func begin(_ done:@escaping (String)->Void) async {
        stop()
        let id = generation
        let auth: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning:$0) }
        }
        guard auth == .authorized, await AVAudioApplication.requestRecordPermission(), generation == id else {
            status = "Разреши микрофон и распознавание речи в настройках iPhone"
            return
        }
        guard let recognizer, recognizer.isAvailable else { status = "Распознавание сейчас недоступно"; return }
        let input = SFSpeechAudioBufferRecognitionRequest()
        if recognizer.supportsOnDeviceRecognition { input.requiresOnDeviceRecognition = true }
        else if !UserDefaults.standard.bool(forKey:"remoteSpeech") {
            status = "Локальное распознавание недоступно. Разреши сетевое распознавание ниже или используй клавиатуру."
            return
        }
        input.shouldReportPartialResults = true
        request = input
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record,mode:.measurement,options:[])
            try session.setActive(true)
            let node = engine.inputNode
            let format = node.outputFormat(forBus:0)
            guard format.sampleRate > 0, format.channelCount > 0 else { stop(); status = "Нет доступа к микрофону"; return }
            node.installTap(onBus:0,bufferSize:1024,format:format) { [weak self] buffer,_ in
                input.append(buffer)
                if let data = buffer.floatChannelData?[0] {
                    var peak: Float = 0
                    for i in stride(from:0,to:Int(buffer.frameLength),by:12) { peak = max(peak,abs(data[i])) }
                    let value = CGFloat(min(1,peak*6))
                    DispatchQueue.main.async { self?.level = value }
                }
            }
            installed = true
            engine.prepare()
            try engine.start()
            active = true
            text = ""
            status = "Говори…"
            timeout = Task {
                try? await Task.sleep(nanoseconds:25_000_000_000)
                if !Task.isCancelled && generation == id { stop(); status = "Запись завершена" }
            }
            task = recognizer.recognitionTask(with:input) { [weak self] result,error in
                Task { @MainActor in
                    guard let self, self.generation == id else { return }
                    if let result {
                        self.text = result.bestTranscription.formattedString
                        self.delay?.cancel()
                        let final = result.isFinal
                        self.delay = Task {
                            if !final { try? await Task.sleep(nanoseconds:1_500_000_000) }
                            guard !Task.isCancelled, self.generation == id, !self.text.isEmpty else { return }
                            self.stop()
                            done(self.text)
                        }
                    } else if error != nil { self.stop(); self.status = "Повтори запрос" }
                }
            }
        } catch { stop(); status = error.localizedDescription }
    }
}

struct VoiceSearch: View {
    let automatic: Bool
    let done:(String)->Void
    @StateObject private var model = Dictation()
    @AppStorage("remoteSpeech") var remote = false
    @Environment(\.scenePhase) var phase
    var body: some View {
        VStack(spacing:24) {
            Spacer()
            Image(systemName:"mic.fill").font(.largeTitle).foregroundStyle(.tint)
            HStack(spacing:4) {
                ForEach(0..<19,id:\.self) { i in
                    Capsule().fill(Color.accentColor).frame(width:5,height:8 + model.level * CGFloat(85 - abs(i-9)*7))
                }
            }.frame(height:100).animation(.easeOut(duration:0.1),value:model.level)
            Text(model.status).multilineTextAlignment(.center)
            TextField("Запрос",text:$model.text).textFieldStyle(.roundedBorder).onSubmit { model.stop(); done(model.text) }
            if model.active { Button("Остановить") { model.stop(); model.status = "Остановлено" } }
            else { Button("Слушать") { Task { await model.begin(done) } }.buttonStyle(.borderedProminent) }
            Spacer()
            Toggle("Разрешить распознавание через Apple при отсутствии локального",isOn:$remote).font(.footnote)
            Text("После паузы запрос отправится выбранной поисковой системе.").font(.caption)
        }.padding().task { if automatic { await model.begin(done) } else { model.status = "Нажми «Слушать», чтобы включить микрофон" } }
        .onDisappear { model.stop() }
        .onChange(of:phase) { _,state in if state == .background { model.stop() } }
    }
}
