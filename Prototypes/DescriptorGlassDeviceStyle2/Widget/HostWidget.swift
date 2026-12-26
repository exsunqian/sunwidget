import SwiftUI
import WidgetKit

#if targetEnvironment(simulator) || !DEBUG
#error("This separate lab is for debug physical device testing only.")
#endif

private struct LabEntry: TimelineEntry { let date: Date }
private struct LabProvider: TimelineProvider {
    func placeholder(in context: Context) -> LabEntry { LabEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (LabEntry) -> Void) { completion(.init(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LabEntry>) -> Void) {
        completion(.init(entries:[.init(date:.now)],policy:.after(.now.addingTimeInterval(900))))
    }
}
private struct LabView: View {
    let entry: LabEntry
    let title: String
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var background
    var body: some View {
        VStack(spacing:8) {
            Text(title).font(.headline)
            HStack(spacing:4) {
                Circle().fill(.pink).frame(width:25,height:25)
                Circle().fill(.yellow).frame(width:22,height:22)
            }
            Text(entry.date,style:.timer).font(.title3.monospacedDigit())
            Text(mode.description+" · BG "+(background ? "on":"off")).font(.caption2)
            Text(UserDefaults.standard.string(forKey:title == "Experimental" ? "GlassLabExperimentalV2" : "GlassLabControlV2") ?? UserDefaults.standard.string(forKey:"GlassLabABIStatusV2") ?? "Awaiting ABI").font(.system(size:10)).lineLimit(1).minimumScaleFactor(0.7)
        }.foregroundStyle(.primary)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .containerBackground(for:.widget){Color.clear}
    }
}
struct LabControl: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"com.example.glassdescriptorlab.device.control",provider:LabProvider()){LabView(entry:$0,title:"Control")}
            .configurationDisplayName("Control").description("Untouched comparator").supportedFamilies([.systemSmall,.systemMedium])
            .containerBackgroundRemovable(true)
    }
}
struct LabExperimental: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"com.example.glassdescriptorlab.device.experimental",provider:LabProvider()){LabView(entry:$0,title:"Experimental")}
            .configurationDisplayName("Experimental").description("Isolated descriptor test").supportedFamilies([.systemSmall,.systemMedium])
            .containerBackgroundRemovable(true)
    }
}
@main struct LabBundle: WidgetBundle { var body: some Widget { LabControl();LabExperimental() } }
