import SwiftUI
import WebKit
import PDFKit
import Photos
import CoreImage

extension Tab {
    func snapshot(_ area: CGRect? = nil) {
        let config = WKPDFConfiguration()
        let bounds = CGRect(origin:.zero,size:web.scrollView.contentSize)
        let rect = (area ?? bounds).intersection(bounds)
        guard rect.width > 0, rect.height > 0 else { failure = "Пустая область"; return }
        config.rect = rect
        web.createPDF(configuration:config) { [weak self] result in
            guard let self, case .success(let data) = result,
                  let page = PDFDocument(data:data)?.page(at:0) else {
                self?.failure = "Страница недоступна для снимка"
                return
            }
            let size = page.bounds(for:.mediaBox).size
            let k = min(2, 16000 / max(size.width,size.height), sqrt(10000000 / max(1,size.width*size.height)))
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            let target = CGSize(width:max(1,size.width*k),height:max(1,size.height*k))
            self.shot = UIGraphicsImageRenderer(size:target,format:fmt).image { context in
                let cg = context.cgContext
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(CGRect(origin:.zero,size:target))
                cg.translateBy(x:0,y:target.height)
                cg.scaleBy(x:k,y:-k)
                page.draw(with:.mediaBox,to:cg)
            }
        }
    }
}

struct ShotEditor: View {
    let source: UIImage
    @State private var edited: UIImage?
    @State private var points = [CGPoint]()
    @State private var mode = 0
    @State private var message = ""
    var image: UIImage { edited ?? source }
    var body: some View {
        VStack {
            Picker("Правка",selection:$mode) {
                Text("Рисовать").tag(0); Text("Обрезать").tag(1); Text("Размыть").tag(2); Text("Листать").tag(3)
            }.pickerStyle(.segmented)
            GeometryReader { geo in
                let k = geo.size.width / image.size.width
                ScrollView {
                    Image(uiImage:image).resizable().scaledToFit()
                        .overlay {
                            Path { path in
                                if let first = points.first, let last = points.last {
                                    if mode == 0 { path.addLines(points) }
                                    else { path.addRect(CGRect(x:first.x,y:first.y,width:last.x-first.x,height:last.y-first.y).standardized) }
                                }
                            }.stroke(.red,lineWidth:3)
                        }
                        .gesture(DragGesture(minimumDistance:3).onChanged { points.append($0.location) }
                            .onEnded { _ in apply(k) },including: mode == 3 ? .subviews : .all)
                }.scrollDisabled(mode != 3)
            }
            Button(mode == 3 ? "Рисовать" : "Прокрутить снимок") { mode = mode == 3 ? 0 : 3 }
            HStack {
                Button("Сброс") { edited = nil }
                Spacer()
                Button("В Фото") {
                    let output = image
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAsset(from:output)
                    }) { ok,_ in DispatchQueue.main.async { message = ok ? "Сохранено в Фото" : "Проверь доступ к Фото" } }
                }
                Spacer()
                Button("В PDF") {
                    let bounds = CGRect(origin:.zero,size:image.size)
                    let url = URL.documentsDirectory.appendingPathComponent("Libus-\(UUID().uuidString.prefix(6)).pdf")
                    do {
                        try UIGraphicsPDFRenderer(bounds:bounds).writePDF(to:url) { c in c.beginPage(); image.draw(in:bounds) }
                        message = "PDF сохранён в загрузках"
                    } catch { message = error.localizedDescription }
                }
            }
            Text(message).font(.caption)
        }.padding()
    }
    func apply(_ scale:CGFloat) {
        defer { points = [] }
        let line = points.map { CGPoint(x:$0.x/scale,y:$0.y/scale) }
        guard let a = line.first, let b = line.last, let base = image.cgImage, mode != 3 else { return }
        let rect = CGRect(x:a.x,y:a.y,width:b.x-a.x,height:b.y-a.y).standardized.integral.intersection(CGRect(origin:.zero,size:image.size))
        if mode == 1 {
            if rect.width >= 4, rect.height >= 4, let cg = base.cropping(to:rect) { edited = UIImage(cgImage:cg) }
            return
        }
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        edited = UIGraphicsImageRenderer(size:image.size,format:f).image { ctx in
            image.draw(at:.zero)
            if mode == 0 {
                let cg = ctx.cgContext
                cg.setStrokeColor(UIColor.systemRed.cgColor)
                cg.setLineWidth(3/scale)
                cg.setLineCap(.round)
                cg.addLines(between:line)
                cg.strokePath()
            } else if let crop = base.cropping(to:rect) {
                let ci = CIImage(cgImage:crop)
                let blurred = ci.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":18/scale])
                if let cg = CIContext().createCGImage(blurred,from:ci.extent) { UIImage(cgImage:cg).draw(in:rect) }
            }
        }
    }
}
