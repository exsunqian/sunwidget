import SwiftUI
import AppIntents
import WidgetKit
import UIKit
import CoreText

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
private enum AtomicFonts {
    static let names = ["PetCoin","PetBlink","PetPulse","PetCoinFast","PetRainFast","PetBlinkFast","PetPosePig","PetPosePenguin","PetPoseOtter","PetVectorPig","PetOpaqueFast"] + (0..<4).map{"PetRain\($0)"}
    static let ready: Bool = names.allSatisfy { name in
        let ps=name+"-Regular"
        guard let url=Bundle.main.url(forResource:ps,withExtension:"ttf") else{return false}
        _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
        return (CTFontCopyPostScriptName(CTFontCreateWithName(ps as CFString,18,nil)) as String)==ps
    }
}
private struct AtomicMask:View {
    let name:String;let start:Date;let size:CGFloat
    var body:some View {
        Text(start,style:.timer)
            .font(.custom(name+"-Regular",fixedSize:size))
            .foregroundStyle(.white)
            .frame(width:size*9,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing)
            .offset(x:-size*4)
            .frame(width:size,height:size).clipped()
    }
}
private struct FractionalMask:View {
    let name:String;let start:Date;let size:CGFloat
    var body:some View {
        Text(.currentDate,format:.stopwatch(startingAt:start,maxPrecision:.milliseconds(100)))
            .font(.custom(name+"-Regular",fixedSize:size))
            .foregroundStyle(.white)
            .lineLimit(1)
            .frame(width:size*17,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing)
            .offset(x:-size*8)
            .frame(width:size,height:size).clipped()
            .environment(\.locale,Locale(identifier:"en_US_POSIX"))
    }
}
private struct PartImage:View {
    let name:String;let size:CGFloat
    var body:some View {
        if let url=Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"AtomicAnimalParts"),let im=UIImage(contentsOfFile:url.path) {
            Image(uiImage:im).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
                .frame(width:size,height:size)
        }
    }
}
private struct ColorFullPose:View {
    let tag:String;let start:Date;let size:CGFloat
    var body:some View {
        // One dynamic Text, one color-bitmap glyph, one complete pose. GSUB
        // combines the last three characters s.d into one glyph whose advance
        // remains size points. Even and odd seconds alternate the two halves.
        Text(.currentDate,format:.stopwatch(startingAt:start,maxPrecision:.milliseconds(100)))
            .font(.custom("PetPose"+tag.capitalized+"-Regular",fixedSize:size))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .frame(width:size*17,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing)
            .offset(x:-size*8)
            .frame(width:size,height:size).clipped()
            .environment(\.locale,Locale(identifier:"en_US_POSIX"))
            .widgetAccentable(false)
            .accessibilityHidden(true)
    }
}
private struct AtomicPet:View {
    let tag:String;let start:Date;let side:CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var active:Bool {AtomicFonts.ready && !reduceMotion}
    private func part(_ name:String)->some View {PartImage(name:name,size:side)}
    var body:some View {
        ZStack {
            if tag=="otter",active{
                // Orthogonal weather effect only: unchanged v9 single fractional
                // rain mask and paired-tone strokes. Not baked into actor glyph.
                part("rain-tones")
                    .mask{FractionalMask(name:"PetRainFast",start:start,size:side)}
            }
            if active {ColorFullPose(tag:tag,start:start,size:side)}
            else {part(tag+"-body")}
        }.frame(width:side,height:side)
        .accessibilityLabel(tag)
    }
}
private struct Motion:View {
    let tag:String;let start:Date;let display:CGSize
    var body:some View {
        if tag=="matrix"{
            HStack(spacing:0){
                ForEach(["pig","penguin","otter"],id:\.self){pet in AtomicPet(tag:pet,start:start,side:display.height)}
            }.frame(width:display.width,height:display.height)
        } else{AtomicPet(tag:tag,start:start,side:display.height)}
    }
}
private struct ProbeGlyphText:View {
    let fontName:String;let start:Date;let size:CGFloat
    var body:some View {
        Text(.currentDate,format:.stopwatch(startingAt:start,maxPrecision:.milliseconds(100)))
            .font(.custom(fontName+"-Regular",fixedSize:size))
            .foregroundStyle(.purple)
            .lineLimit(1).frame(width:size*17,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing).offset(x:-size*8)
            .frame(width:size,height:size).clipped()
            .environment(\.locale,Locale(identifier:"en_US_POSIX"))
    }
}
private struct RefractiveColorProbe:View {
    let anchor:Date;let side:CGFloat
    private let captions=["A 白遮罩","B 合成组","C 绘制组","D 动态遮罩","E 轮廓","F COLR","G Overlay","H Accent"]
    private var sbix:some View {ProbeGlyphText(fontName:"PetPosePig",start:anchor,size:side)}
    @ViewBuilder private func view(_ n:Int)->some View{
        switch n {
        case 0: sbix.mask{Color.white}
        case 1: sbix.compositingGroup()
        case 2: sbix.drawingGroup(opaque:false,colorMode:.nonLinear)
        case 3: sbix.mask{FractionalMask(name:"PetOpaqueFast",start:anchor,size:side)}
        case 4: Color.orange.frame(width:side,height:side).mask{sbix}
        case 5: ProbeGlyphText(fontName:"PetVectorPig",start:anchor,size:side)
        case 6: Color.clear.frame(width:side,height:side).overlay{sbix}
        default: sbix.widgetAccentable(true)
        }
    }
    var body:some View {
        VStack(spacing:2){
            ForEach(0..<2,id:\.self){row in
                HStack(spacing:5){
                    ForEach(0..<4,id:\.self){col in
                        let n=row*4+col
                        VStack(spacing:0){
                            view(n).frame(width:side,height:side)
                            Text(captions[n]).font(.system(size:8,weight:.medium)).lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }.frame(width:side+3)
                    }
                }
            }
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
            let h = max(20,min(p.size.height-39,medium ? p.size.width/3 : p.size.width))
            let w = medium ? h*3:h
            VStack(spacing:1){
                HStack {
                    Text(["普通","透明玻璃","折射玻璃"][style]).font(.system(size:11,weight:.medium,design:.rounded))
                    Spacer()
                    ink.frame(width:64,height:13).mask {
                        Text(.currentDate,format:.stopwatch(startingAt:sample.anchor,maxPrecision:.milliseconds(100)))
                            .font(.system(size:10,design:.monospaced)).foregroundStyle(.white).lineLimit(1)
                    }
                }
                HStack(spacing:2) {
                    Text("RAW10").font(.system(size:8,design:.monospaced))
                    Text(.currentDate,format:.stopwatch(startingAt:sample.anchor,maxPrecision:.milliseconds(100)))
                        .font(.system(size:9,design:.monospaced)).lineLimit(1)
                }.foregroundStyle(ink.opacity(0.8))
                if style==2 && medium {
                    RefractiveColorProbe(anchor:sample.anchor,side:max(23,min((p.size.width-28)/4,(p.size.height-49)/2)))
                } else {
                    Motion(tag:tag,start:sample.anchor,display:CGSize(width:w,height:h))
                }
                if medium && style != 2 {
                    HStack(spacing:0) { ForEach(["小猪 · 接币","企鹅 · 踏步","水獭 · 雨天"],id:\.self){Text($0).frame(maxWidth:.infinity)} }.font(.system(size:9))
                } else if !medium {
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

