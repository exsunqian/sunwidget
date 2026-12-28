
import SwiftUI
import WidgetKit
import Foundation
import UIKit
struct RainLabEntry:TimelineEntry{
 let date:Date,anchor:Date
 let allowMotion:Bool
 static func make(_ allow:Bool)->Self{
  let now=Date(),anchor=Calendar(identifier:.gregorian).startOfDay(for:now).addingTimeInterval(-60)
  return .init(date:now,anchor:anchor,allowMotion:allow)
 }
}
struct RainLabProvider:TimelineProvider{
 typealias Entry=RainLabEntry
 func placeholder(in context:Context)->RainLabEntry{.make(false)}
 func getSnapshot(in context:Context,completion:@escaping (RainLabEntry)->Void){completion(.make(false))}
 func getTimeline(in context:Context,completion:@escaping (Timeline<RainLabEntry>)->Void){completion(Timeline(entries:[.make(true)],policy:.never))}
}
private struct RainGlyph:View{
 let ps:String,anchor:Date,side:CGFloat
 var body:some View{
  Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
   .font(.custom(ps,fixedSize:side)).foregroundStyle(Color.primary)
   .lineLimit(1).frame(width:side*17,height:side,alignment:.trailing)
   .multilineTextAlignment(.trailing).offset(x:-side*8)
   .frame(width:side,height:side).clipped()
   .environment(\.locale,Locale(identifier:"en_US_POSIX"))
   .widgetAccentable(false)
 }
}
struct RainLabView:View{
 let variant:LabVariant,entry:RainLabEntry
 @Environment(\.widgetRenderingMode) private var renderingMode
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 @ViewBuilder private func photo(_ image:UIImage?,side:CGFloat)->some View{
  if let image{Image(uiImage:image).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width:side,height:side)}else{Text("asset rejected").font(.caption).frame(width:side,height:side)}
 }
 var body:some View{
  let full=renderingMode == .fullColor
  let bg=variant.fullFrame ? nil:LabAssets.image("OrdinaryBackdrop-448.png")
  let active=entry.allowMotion && full && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled && LabFontGate.ready(variant) && (variant.fullFrame || bg != nil)
  GeometryReader{geo in
   let side=max(1,min(240,min(geo.size.width-8,geo.size.height-37)))
   VStack(spacing:2){
    if active{
     ZStack{if !variant.fullFrame{photo(bg,side:side)};RainGlyph(ps:variant.fontPS,anchor:entry.anchor,side:side)}.frame(width:side,height:side).clipped()
    }else{photo(LabAssets.image(full ? "StillOrdinary.png":"StillForeground.png"),side:side)}
    Text(variant.title).font(.caption2.weight(.medium)).lineLimit(1)
    HStack(spacing:4){Text(active ? "Glyph requested":"Static fallback").font(.system(size:8));Text(entry.anchor,style:.timer).font(.system(size:9,design:.monospaced)).lineLimit(1)}
   }.frame(maxWidth:.infinity,maxHeight:.infinity)
  }.containerBackground(for:.widget){Color(uiColor:.systemBackground)}
 }
}
struct RainLabWidget:Widget{
 let variant:LabVariant
 init(){self.variant = .a}
 init(variant:LabVariant){self.variant=variant}
 var body:some WidgetConfiguration{
  StaticConfiguration(kind:variant.kind,provider:RainLabProvider()){RainLabView(variant:variant,entry:$0)}
   .configurationDisplayName(Text(verbatim:variant.title)).description(Text(verbatim:"Independent public rain font lab — not SunWidget"))
   .supportedFamilies([.systemSmall,.systemMedium]).containerBackgroundRemovable(false).contentMarginsDisabled()
 }
}
// Separate, unmasked public dynamic-date control. No custom font, image,
 // clipping, foreground effect or animation modifier on either live clock.
struct RainClockControl:Widget {
 var body:some WidgetConfiguration {
  StaticConfiguration(kind:"com.sunqian.sunwidget.nativeglyphlab20261228.clock",provider:RainLabProvider()){entry in
   VStack(alignment:.leading,spacing:4){
    Text("Clock control").font(.caption.weight(.medium))
    Text(entry.allowMotion ? "Timeline entry" : "Snapshot entry").font(.caption2)
    Text(entry.date,format:.dateTime.hour().minute().second()).font(.caption2)
    Text("Timer").font(.caption2)
    Text(entry.anchor,style:.timer).font(.system(size:18,design:.monospaced))
    Text("Stopwatch").font(.caption2)
    Text(.currentDate,format:.stopwatch(startingAt:entry.anchor,maxPrecision:.milliseconds(100)))
     .font(.system(size:15,design:.monospaced))
     .lineLimit(1).minimumScaleFactor(0.65)
   }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
    .containerBackground(for:.widget){Color(uiColor:.systemBackground)}
    .environment(\.locale,Locale(identifier:"en_US_POSIX"))
  }
  .configurationDisplayName("Clock control (no artwork)")
  .description("Public dynamic dates only — simulator control")
  .supportedFamilies([.systemSmall,.systemMedium])
 }
}
@main struct RainLabBundle:WidgetBundle{
 var body:some Widget {
  RainLabWidget(variant:.a);RainLabWidget(variant:.b);RainLabWidget(variant:.c);RainLabWidget(variant:.d)
  RainClockControl()
 }
}
