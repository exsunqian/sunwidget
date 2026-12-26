import SwiftUI
import AppIntents
import WidgetKit
import UIKit

#if targetEnvironment(simulator) || !DEBUG
#error("Use this isolated lab on a development device only.")
#endif

struct PlainAppearance: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "普通背景颜色"
    static var description = IntentDescription("只设置当前普通小组件；填 6 位 RGB，如 B9D7C9。")
    @Parameter(title: "背景颜色 HEX", default: "B9D7C9") var hex: String
}
private struct Sample: TimelineEntry {
    let date: Date
    let hex: String
    // A shared past anchor keeps different widget kinds in phase.
    var anchor: Date { Calendar(identifier:.gregorian).startOfDay(for: date).addingTimeInterval(-60) }
}
private func timeline(_ hex: String) -> Timeline<Sample> {
    let now = Date()
    return Timeline(entries:[Sample(date:now,hex:hex)],policy:.after(now.addingTimeInterval(3600)))
}
private struct PlainProvider: AppIntentTimelineProvider {
    func placeholder(in context:Context) -> Sample { Sample(date:.now,hex:"B9D7C9") }
    func snapshot(for configuration:PlainAppearance,in context:Context) async -> Sample { Sample(date:.now,hex:configuration.hex) }
    func timeline(for configuration:PlainAppearance,in context:Context) async -> Timeline<Sample> {
        SwiftTimelineHelper.make(configuration.hex)
    }
}
private enum SwiftTimelineHelper {
    static func make(_ hex:String)->Timeline<Sample>{timeline(hex)}
}
private struct GlassProvider: TimelineProvider {
    func placeholder(in context:Context)->Sample { Sample(date:.now,hex:"B9D7C9") }
    func getSnapshot(in context:Context,completion:@escaping(Sample)->Void) {completion(placeholder(in:context))}
    func getTimeline(in context:Context,completion:@escaping(Timeline<Sample>)->Void){completion(SwiftTimelineHelper.make("B9D7C9"))}
}
private struct Raster: View {
    let tag:String
    let phase:Int
    let display:CGSize
    var stable:Bool = false
    var body: some View {
        let name=phase < 0 ? tag+"-base" : String(format:"%@-%02d",tag,phase)
        if let url=Bundle.main.url(forResource:name,withExtension:"png",subdirectory:stable ? "StableAnimalFrames" : "AnimalFrames"),let image=UIImage(contentsOfFile:url.path) {
            Image(uiImage:image).renderingMode(.original).resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .scaledToFit().frame(width:display.width,height:display.height)
        } else {
            Text("缺帧").font(.caption2).frame(width:display.width,height:display.height)
        }
    }
}
private struct Motion:View {
    let tag:String; let start:Date; let display:CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private func gate(_ dt:Double)->some View {
        let side=max(display.height,display.width)
        return RainBlinkMask(start:start.addingTimeInterval(dt),size:side)
            .frame(width:display.width,height:display.height).clipped()
    }
    var body:some View {
        if reduceMotion || !RainBlinkFont.ready {Raster(tag:tag,phase:0,display:display)}
        else {
            // Keep an unconditional alpha-correct common core. Selected frame pixels
            // are source-over compensations for that exact layer, not duplicate bodies.
            // A short handoff overlap protects against neighboring system timer masks
            // updating on different display pulses (observed on physical-device v6).
            ZStack {
                Raster(tag:tag,phase:-1,display:display,stable:true)
                ForEach(0..<16,id:\.self) {i in
                    Raster(tag:tag,phase:i,display:display,stable:true)
                        .mask {gate(Double(i)*0.125)}
                        .mask {gate(Double(i+1)*0.125+1+0.040)}
                }
            }.frame(width:display.width,height:display.height)
        }
    }
}
private struct Layout: View {
    let sample:Sample;let style:Int
    @Environment(\.widgetFamily) private var family
    func colorValue()->UInt32? {
        var s=sample.hex.trimmingCharacters(in:.whitespacesAndNewlines)
        if s.first == "#" {s.removeFirst()}
        guard s.count==6, s.utf8.allSatisfy({ (48...57).contains($0)||(65...70).contains($0)||(97...102).contains($0) }) else{return nil}
        return UInt32(s,radix:16)
    }
    var bg:Color {
        let n=colorValue() ?? 0xB9D7C9
        return Color(red:Double((n>>16)&255)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
    }
    var ink:Color {
        guard style==0 else{return .primary}
        let n=colorValue() ?? 0xB9D7C9;let r=Double((n>>16)&255)/255, g=Double((n>>8)&255)/255, b=Double(n&255)/255
        return (0.299*r+0.587*g+0.114*b)>0.52 ? .black : .white
    }
    var body:some View {
        GeometryReader { p in
            let medium = family == .systemMedium
            let tag = medium ? "matrix" : ["pig","penguin","otter"][style]
            let h = max(20,min(p.size.height-33,medium ? p.size.width/3 : p.size.width))
            let w = medium ? h*3:h
            VStack(spacing:1){
                HStack {
                    Text(["普通","透明玻璃","折射玻璃"][style]).font(.system(size:11,weight:.medium,design:.rounded))
                    Spacer()
                    ink.frame(width:57,height:15).mask {
                        Text(sample.anchor,style:.timer).font(.system(size:11,design:.monospaced)).foregroundStyle(.white).lineLimit(1)
                    }
                }
                Motion(tag:tag,start:sample.anchor,display:CGSize(width:w,height:h))
                if medium {
                    HStack(spacing:0) { ForEach(["小猪 · 接币","企鹅 · 踏步","水獭 · 雨天"],id:\.self){Text($0).frame(maxWidth:.infinity)} }.font(.system(size:9))
                } else {
                    Text(style==0 ? "小猪 · #"+String(format:"%06X",colorValue() ?? 0xB9D7C9):style==1 ? "企鹅 · 踏步":"水獭 · 雨天").font(.system(size:9))
                }
            }.foregroundStyle(ink).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.containerBackground(for:.widget){if style==0 {bg} else {Color.clear}}
    }
}
struct LabControl: Widget {
 var body:some WidgetConfiguration {
   AppIntentConfiguration(kind:"com.example.glassdescriptorlab.device.control",intent:PlainAppearance.self,provider:PlainProvider()){Layout(sample:$0,style:0)}
    .configurationDisplayName("普通 · 动物回归").description("中号同时展示三只动物；长按编辑可改颜色。").supportedFamilies([.systemSmall,.systemMedium]).containerBackgroundRemovable(true)
 }
}
struct LabClear: Widget {
 var body:some WidgetConfiguration {
   StaticConfiguration(kind:"com.example.glassdescriptorlab.device.clear",provider:GlassProvider()){Layout(sample:$0,style:1)}
    .configurationDisplayName("透明玻璃 · 动物回归").description("中号同时展示三只动物。").supportedFamilies([.systemSmall,.systemMedium]).containerBackgroundRemovable(true)
 }
}
struct LabExperimental: Widget {
 var body:some WidgetConfiguration {
   StaticConfiguration(kind:"com.example.glassdescriptorlab.device.experimental",provider:GlassProvider()){Layout(sample:$0,style:2)}
    .configurationDisplayName("折射玻璃 · 动物回归").description("中号同时展示三只动物；使用蒙版计时。").supportedFamilies([.systemSmall,.systemMedium]).containerBackgroundRemovable(true)
 }
}
@main struct LabBundle:WidgetBundle{var body:some Widget{LabControl();LabClear();LabExperimental()}}

