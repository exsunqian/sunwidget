#if DEBUG
import SwiftUI
import WidgetKit

struct PublicGlassProbeEntry: TimelineEntry { let date: Date }

private struct PublicGlassProbeProvider: TimelineProvider {
    func placeholder(in context: Context) -> PublicGlassProbeEntry { .init(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (PublicGlassProbeEntry) -> Void) {
        completion(.init(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PublicGlassProbeEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [.init(date: now)], policy: .after(now.addingTimeInterval(900))))
    }
}

struct PublicGlassProbeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SunWidget.lab.systemGlass.A", provider: PublicGlassProbeProvider()) { entry in
            GlassProbeForeground(anchor: entry.date, routeLabel: "A · 跟随系统")
                .containerBackground(for: .widget) {
                    // A solid reference, NOT a glass imitation. In Clear the
                    // system owns the material and may remove this whole view.
                    Color(uiColor: .secondarySystemBackground)
                }
        }
        .configurationDisplayName("玻璃 A · 跟随系统")
        .description("原生材质对照。选择桌面 Clear，观察系统是否替换组件背景。")
        .containerBackgroundRemovable(true)
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
#endif
