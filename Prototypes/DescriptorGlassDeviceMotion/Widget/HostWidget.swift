import SwiftUI
import WidgetKit

#if targetEnvironment(simulator) || !DEBUG
#error("This separate lab is for debug physical device testing only.")
#endif

private struct LabEntry: TimelineEntry {
    let date: Date
    let anchor: Date
    let phase: Int
}
private struct LabProvider: TimelineProvider {
    func placeholder(in context: Context) -> LabEntry { LabEntry(date: .now, anchor: .now, phase: 0) }
    func getSnapshot(in context: Context, completion: @escaping (LabEntry) -> Void) {
        let now=Date.now
        completion(.init(date:now,anchor:now,phase:0))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LabEntry>) -> Void) {
        let start=Date.now
        completion(.init(entries:[0,30,60,120].enumerated().map { idx,seconds in
            .init(date:start.addingTimeInterval(Double(seconds)),anchor:start,phase:idx)
        },policy:.after(start.addingTimeInterval(600))))
    }
}
private struct LabView: View {
    let entry: LabEntry
    let title: String
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var background
    private var statusKey:String {
        title == "Experimental" ? "GlassLabExperimentalV4" : title == "Clear" ? "GlassLabClearV4" : "GlassLabControlV4"
    }
    var body: some View {
        VStack(spacing:4) {
            Text(title).font(.headline)
            HStack(spacing:6) {
                RainMaskSequence(start:Date(timeIntervalSinceReferenceDate:floor(entry.anchor.timeIntervalSinceReferenceDate)-60),size:62)
                VStack(spacing:2) {
                    Text("Mask").font(.system(size:9))
                    ZStack {
                        Circle().fill(.pink).mask { RainBlinkMask(start:entry.anchor.addingTimeInterval(-60),size:24) }
                        Circle().fill(.yellow).mask { RainBlinkMask(start:entry.anchor.addingTimeInterval(-61),size:24) }
                    }.frame(width:24,height:24)
                    Text(RainBlinkFont.ready ? "FONT OK" : "FONT FAIL").font(.system(size:8))
                    Text(entry.anchor,style:.timer).font(.system(size:9,design:.monospaced))
                }
            }
            Text(mode.description+" · BG "+(background ? "on":"off")).font(.system(size:9))
            Text(UserDefaults.standard.string(forKey:statusKey) ?? UserDefaults.standard.string(forKey:"GlassLabABIStatusV4") ?? "Awaiting ABI").font(.system(size:10)).lineLimit(1).minimumScaleFactor(0.7)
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
struct LabClear: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"com.example.glassdescriptorlab.device.clear",provider:LabProvider()){LabView(entry:$0,title:"Clear")}
            .configurationDisplayName("Clear").description("Isolated alternative material").supportedFamilies([.systemSmall])
            .containerBackgroundRemovable(true)
    }
}
@main struct LabBundle: WidgetBundle { var body: some Widget { LabControl();LabExperimental();LabClear() } }
