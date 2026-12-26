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
        title == "Experimental" ? "GlassLabExperimentalV5" : title == "Clear" ? "GlassLabClearV5" : "GlassLabControlV5"
    }
    var body: some View {
        VStack(spacing:4) {
            Text(title).font(.headline)
            HStack {
                Text("RAW").font(.system(size:9)).frame(width:36,alignment:.leading)
                Text(entry.anchor,style:.timer).font(.system(size:16,design:.monospaced)).lineLimit(1)
            }
            HStack {
                Text("MASK A").font(.system(size:9)).frame(width:36,alignment:.leading)
                Color.primary.frame(width:68,height:20).mask {
                    Text(entry.anchor,style:.timer)
                        .font(.system(size:16,design:.monospaced))
                        .foregroundStyle(.white).lineLimit(1)
                }
            }
            HStack {
                Text("MASK B").font(.system(size:9)).frame(width:36,alignment:.leading)
                Color.primary.frame(width:68,height:20).mask {
                    Text(timerInterval:entry.anchor...entry.anchor.addingTimeInterval(600),countsDown:false,showsHours:false)
                        .font(.system(size:16,design:.monospaced))
                        .foregroundStyle(.white).lineLimit(1)
                }
            }
            HStack(spacing:3) {
                ZStack {
                    Circle().fill(.pink).mask { RainBlinkMask(start:entry.anchor.addingTimeInterval(-60),size:12) }
                    Circle().fill(.yellow).mask { RainBlinkMask(start:entry.anchor.addingTimeInterval(-61),size:12) }
                }.frame(width:12,height:12)
                Text("MASK FONT "+(RainBlinkFont.ready ? "OK" : "FAIL")).font(.system(size:8))
            }
            Text(UserDefaults.standard.string(forKey:statusKey) ?? UserDefaults.standard.string(forKey:"GlassLabABIStatusV5") ?? "Awaiting ABI").font(.system(size:9)).lineLimit(1).minimumScaleFactor(0.7)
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
