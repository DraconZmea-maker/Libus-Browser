import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct Look: Codable {
    var red = 0.34, green = 0.32, blue = 0.93
    var blur = 4.0, opacity = 0.32
    var reverse = false
    var color: Color { Color(red: red, green: green, blue: blue) }
}

@MainActor
final class Studio: ObservableObject {
    static let path = URL.applicationSupportDirectory.appendingPathComponent("wall.jpg")
    @Published var look = (try? JSONDecoder().decode(Look.self, from: UserDefaults.standard.data(forKey: "look") ?? Data())) ?? Look() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(look), forKey: "look") }
    }
    @Published var wallpaper = UIImage(contentsOfFile: Studio.path.path)
    func photo(_ data: Data?) throws {
        if let data {
            guard let image = UIImage(data: data), let thumb = image.preparingThumbnail(of: CGSize(width: 1800, height: 1800)),
                  let jpeg = thumb.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileReadCorruptFile) }
            try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            try jpeg.write(to: Self.path, options: .atomic)
            wallpaper = thumb
        } else {
            try FileManager.default.removeItem(at: Self.path)
            wallpaper = nil
        }
    }
}

struct ThemeFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let look: Look
    init(_ value: Look) { look = value }
    init(configuration: ReadConfiguration) throws {
        look = try JSONDecoder().decode(Look.self, from: configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try JSONEncoder().encode(look))
    }
}

struct StudioPanel: View {
    @EnvironmentObject var studio: Studio
    @AppStorage("accent") var accent = "Индиго"
    @State private var photo: PhotosPickerItem?
    @State private var exporting = false
    @State private var importing = false
    @State private var failed = false
    var body: some View {
        Form {
            ColorPicker("Свой цвет", selection: Binding(get: { studio.look.color }, set: { color in
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                if UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a) {
                    studio.look.red = Double(r)
                    studio.look.green = Double(g)
                    studio.look.blue = Double(b)
                    accent = "Свой"
                }
            }), supportsOpacity: false)
            Toggle("Обратный порядок кнопок", isOn: $studio.look.reverse)
            PhotosPicker("Обои из галереи", selection: $photo, matching: .images)
            if let image = studio.wallpaper {
                Image(uiImage: image).resizable().scaledToFit().frame(height: 150)
                    .blur(radius: studio.look.blur).opacity(studio.look.opacity)
                Text("Размытие")
                Slider(value: $studio.look.blur, in: 0...24)
                Text("Видимость обоев")
                Slider(value: $studio.look.opacity, in: 0...1)
                Button("Убрать обои") { do { try studio.photo(nil); photo = nil } catch { failed = true } }
            }
            Section("Тема без фотографии") {
                Button("Сохранить тему") { exporting = true }
                Button("Загрузить тему") { importing = true }
            }
        }.navigationTitle("Libus Studio")
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                do {
                    if let data = try await item.loadTransferable(type: Data.self) { try studio.photo(data) }
                } catch { failed = true }
            }
        }
        .fileExporter(isPresented: $exporting, document: ThemeFile(studio.look), contentType: .json, defaultFilename: "Libus") { result in
            if case .failure = result { failed = true }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let l = try JSONDecoder().decode(Look.self, from: Data(contentsOf: url))
                guard [l.red,l.green,l.blue,l.opacity].allSatisfy({ (0...1).contains($0) }),
                      (0...24).contains(l.blur) else { failed = true; return }
                studio.look = l
                accent = "Свой"
            } catch { failed = true }
        }
        .alert("Не удалось обработать файл", isPresented: $failed) { Button("OK") {} }
    }
}
