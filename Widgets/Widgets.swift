import WidgetKit
import SwiftUI
import ActivityKit

struct Entry: TimelineEntry { let date = Date() }
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries:[Entry()],policy:.never))
    }
}
struct Tile: View {
    @Environment(\.widgetFamily) var family
    let route: String
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Libus").font(.headline)
                Spacer()
                Image(systemName:"location.north.circle.fill").foregroundStyle(.cyan)
            }
            Spacer(minLength:0)
            if family == .systemSmall {
                Image(systemName:route == "voice" ? "mic.fill" : route == "private" ? "theatermasks.fill" : "star.fill").font(.largeTitle)
                Text(route == "voice" ? "Сказать" : route == "private" ? "Инкогнито" : "Избранное").bold().minimumScaleFactor(0.7)
            } else {
                HStack {
                    Link(destination:URL(string:"libus04://voice")!) { Label("Голос",systemImage:"mic.fill") }
                    Spacer()
                    Link(destination:URL(string:"libus04://private")!) { Label("Инкогнито",systemImage:"theatermasks.fill") }
                }.font(.subheadline.bold()).padding(10).background(.white.opacity(0.13),in:Capsule())
                if family == .systemLarge { Text("Избранное по порядку").font(.caption) }
                HStack {
                    ForEach(0..<4,id:\.self) { i in
                        Link(destination:URL(string:"libus04://star\(i)")!) {
                            Label("\(i+1)",systemImage:"star.fill").font(.caption.bold()).frame(maxWidth:.infinity).padding(.vertical,6)
                        }
                    }
                }
                if family == .systemLarge {
                    Link(destination:URL(string:"libus04://favorites")!) { Label("Все закладки",systemImage:"bookmark") }
                    Link(destination:URL(string:"libus04://search")!) { Label("Поиск",systemImage:"magnifyingglass") }
                    Spacer()
                }
            }
        }.foregroundStyle(.white).widgetURL(URL(string:"libus04://" + route))
        .containerBackground(for:.widget) { LinearGradient(colors:[Color(red:0.06,green:0.04,blue:0.23),.indigo],startPoint:.topLeading,endPoint:.bottomTrailing) }
    }
}
struct VoiceTile: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Libus.voice", provider: Provider()) { _ in
            Tile(route: "voice")
        }
        .configurationDisplayName("Голосовой поиск")
        .description("Быстрые действия Libus")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct PrivateTile: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Libus.private", provider: Provider()) { _ in
            Tile(route: "private")
        }
        .configurationDisplayName("Инкогнито")
        .description("Быстрые действия Libus")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct FavoritesTile: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Libus.favorites", provider: Provider()) { _ in
            Tile(route: "favorites")
        }
        .configurationDisplayName("Избранное")
        .description("Быстрые действия Libus")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
struct LiveDownload: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:Transfer.self) { c in
            HStack {
                Label("Libus",systemImage:"arrow.down.circle.fill")
                if c.state.percent < 0 { Text("Загрузка…") }
                else { ProgressView(value:Double(c.state.percent),total:100); Text("\(c.state.percent)%") }
            }.padding()
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text("Libus") }
                DynamicIslandExpandedRegion(.trailing) { Text(c.state.percent < 0 ? "…" : "\(c.state.percent)%") }
                DynamicIslandExpandedRegion(.bottom) {
                    if c.state.percent < 0 { Text("Загрузка…") }
                    else { ProgressView(value:Double(c.state.percent),total:100).tint(.cyan) }
                }
            } compactLeading: { Image(systemName:"arrow.down.circle.fill").foregroundStyle(.cyan) }
            compactTrailing: { Text(c.state.percent < 0 ? "…" : "\(c.state.percent)%").font(.caption) }
            minimal: { Image(systemName:"arrow.down") }
            .widgetURL(URL(string:"libus04://downloads"))
        }
    }
}
@main
struct LibusWidgets: WidgetBundle {
    var body: some Widget {
        VoiceTile()
        PrivateTile()
        FavoritesTile()
        LiveDownload()
    }
}
