import SwiftUI
import WidgetKit
import UIKit
import ImageIO
import CoreText

enum RenderMode:Equatable {case appPreview,widget}

private struct DesktopMaterialKey:EnvironmentKey {static let defaultValue=DesktopMaterial.ordinary}
private struct DesktopCustomSurfaceKey:EnvironmentKey {static let defaultValue=false}
private struct DesktopPetMotionKey:EnvironmentKey {static let defaultValue=DesktopPetMotion.automatic}
/// App thumbnails and quiet preview slots explicitly opt out of every visual
/// loop, not just the known pet glyph. Desktop entry rendering defaults true.
private struct DesktopVisualMotionAllowedKey:EnvironmentKey {static let defaultValue=true}
private struct DesktopNativeCanvasKey:EnvironmentKey {static let defaultValue=false}
private struct DesktopArtworkFooterKey:EnvironmentKey {static let defaultValue:CGFloat=0}
extension EnvironmentValues {
    var desktopMaterial:DesktopMaterial {get {self[DesktopMaterialKey.self]} set {self[DesktopMaterialKey.self]=newValue}}
    var desktopCustomSurface:Bool {get {self[DesktopCustomSurfaceKey.self]} set {self[DesktopCustomSurfaceKey.self]=newValue}}
    var desktopPetMotion:DesktopPetMotion {get {self[DesktopPetMotionKey.self]} set {self[DesktopPetMotionKey.self]=newValue}}
    var desktopVisualMotionAllowed:Bool {get {self[DesktopVisualMotionAllowedKey.self]} set {self[DesktopVisualMotionAllowedKey.self]=newValue}}
    var desktopNativeCanvas:Bool {get {self[DesktopNativeCanvasKey.self]} set {self[DesktopNativeCanvasKey.self]=newValue}}
    var desktopArtworkFooterInset:CGFloat {get {self[DesktopArtworkFooterKey.self]} set {self[DesktopArtworkFooterKey.self]=newValue}}
}

// Bundled, vetted synthetic bitmap-font faces. WidgetKit updates native
// date Text while the extension is suspended; this renderer does not request
// ten timeline entries per second, run a background loop, or translate crops.
private enum NativeMotionFonts {
    private static let lock=NSLock()
    private static var tested:[String:Bool]=[:]
    static func ready(_ name:String)->Bool{
        lock.lock();defer{lock.unlock()}
        if let verified=tested[name]{return verified}
        guard let url=Bundle.main.url(forResource:name,withExtension:"ttf") else{tested[name]=false;return false}
        _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
        let face=CTFontCreateWithName(name as CFString,18,nil)
        let valid=CTFontCopyPostScriptName(face) as String == name &&
            (!name.hasPrefix("PetPose") || CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs))
        tested[name]=valid;return valid
    }
    static func still(_ action:NativePetAction)->UIImage? {
        guard let url=Bundle.main.url(forResource:action.still,withExtension:"png") else{return nil}
        return UIImage(contentsOfFile:url.path)
    }
    static let rain:UIImage?={
        guard let u=Bundle.main.url(forResource:"PetRainTones",withExtension:"png") else{return nil}
        return UIImage(contentsOfFile:u.path)
    }()
}
private struct NativePoseGlyph:View {
    let fontName:String,start:Date,size:CGFloat,pigment:Color,accented:Bool
    private var glyph:some View {
        Text(.currentDate,format:.stopwatch(startingAt:start,maxPrecision:.milliseconds(100)))
            .font(.custom(fontName,fixedSize:size))
            .foregroundStyle(pigment)
            .lineLimit(1).frame(width:size*17,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing).offset(x:-size*8)
            .frame(width:size,height:size).clipped()
            .environment(\.locale,Locale(identifier:"en_US_POSIX"))
    }
    @ViewBuilder var body:some View {
        if accented {glyph.widgetAccentable(false)} else{glyph}
    }
}
private struct NativePetMotionView:View {
    let action:NativePetAction,size:CGFloat,anchor:Date
    var fallback:UIImage?=nil
    var play:Bool=true
    @Environment(\.desktopMaterial) private var material
    @Environment(\.desktopPetMotion) private var motionAllowed
    @Environment(\.desktopVisualMotionAllowed) private var visualMotionAllowed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.desktopRainLevel) private var rainLevel
    private var rainFont:String?{rainLevel.nativeMotionFont}
    private var active:Bool {
        VisualMotionPermission.permits(allowed:visualMotionAllowed,available:play && action.hasMotionGlyph && motionAllowed != .still,
                                       reduced:reduceMotion,lowPower:ProcessInfo.processInfo.isLowPowerModeEnabled,appPreview:false)
            && renderingMode == .fullColor && NativeMotionFonts.ready(action.font)
            && (!action.drawsRain || rainFont == nil || (rainFont.map{NativeMotionFonts.ready($0)} == true && NativeMotionFonts.rain != nil))
    }
    var body:some View {
        let side=max(1,min(size,240))
        ZStack {
            if active {
                if action.drawsRain,let rain=NativeMotionFonts.rain,let rainFont {
                    Image(uiImage:rain).renderingMode(.original).resizable()
                        .widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width:side,height:side)
                        .mask{NativePoseGlyph(fontName:rainFont,start:anchor,size:side,pigment:.white,accented:false)}
                }
                // Exactly the verified Build12/13 routes. The refractive
                // wrapper's white alpha mask keeps the original bitmap RGB
                // but changes the system's dynamic compositing path.
                if material == .refractive {
                    NativePoseGlyph(fontName:action.font,start:anchor,size:side,pigment:.purple,accented:false)
                        .mask{Color.white}
                }else{
                    NativePoseGlyph(fontName:action.font,start:anchor,size:side,pigment:.primary,accented:true)
                }
            }else if let image=NativeMotionFonts.still(action) ?? fallback {
                Image(uiImage:image).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor)
                    .scaledToFit().frame(width:side,height:side)
            }else{
                Image(systemName:"photo").foregroundStyle(.secondary).frame(width:side,height:side)
            }
        }.frame(width:size,height:size)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(action.species.label)
    }
}
// A single transparent glyph is positioned using its actual alpha bounds.
// The outer frame may cut only the allocation's transparent margin, not the
// measured animal or falling coin. All three materials share this placement.
private struct NativePetStageView:View {
    let action:NativePetAction,canvas:CGSize,region:CGSize,bottomInset:CGFloat,anchor:Date
    var fallback:UIImage?=nil
    var play:Bool=true
    var body:some View{
        ZStack(alignment:.topLeading){
            if let p=NativePetStagePlacement.fit(action,canvasW:canvas.width,canvasH:canvas.height,
                                                regionW:region.width,regionH:region.height,bottomInset:bottomInset) {
                NativePetMotionView(action:action,size:p.stage,anchor:anchor,fallback:fallback,play:play)
                    .position(x:p.centerX,y:p.centerY)
            }else if let im=NativeMotionFonts.still(action) ?? fallback {
                Image(uiImage:im).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
                    .frame(width:region.width,height:region.height)
            }
        }.frame(width:region.width,height:region.height,alignment:.topLeading).clipped()
    }
}

private func nativePetAnchor(_ date:Date)->Date {
    Calendar(identifier:.gregorian).startOfDay(for:date).addingTimeInterval(-60)
}

// Style 2 flattens ordinary SwiftUI date text on the tested device, but
// system-scheduled date text remains live when used as an alpha mask.
// Use a static width probe (not a second dynamic Text) and preserve the
// accessible native date separately for VoiceOver.
private struct DesktopCountdown:View {
    let range:ClosedRange<Date>,font:Font,ink:Color
    @Environment(\.desktopMaterial) private var material
    var body:some View {
        let native=Text(timerInterval:range,pauseTime:range.upperBound,countsDown:true,showsHours:true)
            .font(font).monospacedDigit().lineLimit(1).minimumScaleFactor(0.52)
        if material == .refractive {
            Text(verbatim:"88:88:88").font(font).monospacedDigit().lineLimit(1).hidden()
                .overlay {ink.mask {native.foregroundStyle(.white)}}
                .accessibilityRepresentation {native}
        }else {native.foregroundStyle(ink)}
    }
}


enum ThemeColor {
    static func rgb(_ value:String)->(Double,Double,Double,Double){
        let text=String(value.dropFirst());let number=UInt64(text,radix:16) ?? 0xE7F1EF
        if text.count==8 {
            return(Double((number>>24)&255)/255,Double((number>>16)&255)/255,Double((number>>8)&255)/255,Double(number&255)/255)
        }
        return(Double((number>>16)&255)/255,Double((number>>8)&255)/255,Double(number&255)/255,1)
    }
    static func color(_ hex:String)->Color{
        let (r,g,b,a)=rgb(hex);return Color(red:r,green:g,blue:b,opacity:a)
    }
    static func luminance(_ hex:String)->Double{
        let(r,g,b,_)=rgb(hex)
        func linear(_ v:Double)->Double {v<=0.04045 ? v/12.92:pow((v+0.055)/1.055,2.4)}
        return 0.2126*linear(r)+0.7152*linear(g)+0.0722*linear(b)
    }
    static func foreground(_ background:String)->Color{
        let l=luminance(background),dark=luminance("#192931")
        let whiteRatio=1.05/(l+0.05),darkRatio=(max(l,dark)+0.05)/(min(l,dark)+0.05)
        return darkRatio>=whiteRatio ? Color(red:0.10,green:0.16,blue:0.19):.white
    }
    static func accent(_ value:String,on background:String)->Color{
        let x=luminance(value),y=luminance(background)
        return (max(x,y)+0.05)/(min(x,y)+0.05)>=3.2 ? color(value):foreground(background)
    }
}

private enum PosterCache {
    static let images:NSCache<NSString,UIImage>={
        let c=NSCache<NSString,UIImage>();c.countLimit=8;c.totalCostLimit=8*1_048_576;return c
    }()
    static func thumbnail(_ bytes:Data)->UIImage?{
        guard (try? SchemaValidator.image(bytes)) != nil else{return nil}
        let key=WidgetCodec.sha256(bytes) as NSString
        if let found=images.object(forKey:key){return found}
        guard let source=CGImageSourceCreateWithData(bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:768,
                kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) else{return nil}
        let image=UIImage(cgImage:cg)
        images.setObject(image,forKey:key,cost:cg.width*cg.height*4)
        return image
    }
}

private enum HostBlinkFont {
    static let ready:Bool={
        guard let u=Bundle.main.url(forResource:"RainBlink-Regular",withExtension:"ttf") else{return false}
        _=CTFontManagerRegisterFontsForURL(u as CFURL,.process,nil)
        let f=CTFontCreateWithName("RainBlink-Regular" as CFString,18,nil)
        return (CTFontCopyPostScriptName(f) as String)=="RainBlink-Regular"
    }()
}

// Each complete frame receives all its own vector rain marks and the
// stationary composition. No shifting a flattened crop or moving layers.
private struct RainWindowFrame:View {
    let frame:RenderFrame
    let size:CGFloat
    var body:some View{
        ZStack {
            LinearGradient(colors:[Color(red:0.16,green:0.30,blue:0.36),
                                    Color(red:0.38,green:0.55,blue:0.54),
                                    Color(red:0.53,green:0.65,blue:0.60)],startPoint:.topLeading,endPoint:.bottomTrailing)
            Path{p in
                p.move(to:CGPoint(x:0,y:size*0.75))
                p.addQuadCurve(to:CGPoint(x:size*0.53,y:size*0.68),control:CGPoint(x:size*0.22,y:size*0.41))
                p.addQuadCurve(to:CGPoint(x:size,y:size*0.70),control:CGPoint(x:size*0.78,y:size*0.49))
                p.addLine(to:CGPoint(x:size,y:size));p.addLine(to:CGPoint(x:0,y:size));p.closeSubpath()
            }.fill(Color(red:0.19,green:0.38,blue:0.35).opacity(0.88))
            Path{p in
                p.move(to:CGPoint(x:0,y:size*0.84))
                p.addQuadCurve(to:CGPoint(x:size*0.55,y:size*0.80),control:CGPoint(x:size*0.27,y:size*0.68))
                p.addQuadCurve(to:CGPoint(x:size,y:size*0.82),control:CGPoint(x:size*0.79,y:size*0.71))
                p.addLine(to:CGPoint(x:size,y:size));p.addLine(to:CGPoint(x:0,y:size));p.closeSubpath()
            }.fill(Color(red:0.12,green:0.26,blue:0.25))
            Circle().fill(Color(red:0.93,green:0.80,blue:0.52).opacity(0.85))
                .frame(width:size*0.12,height:size*0.12).offset(x:size*0.31,y:-size*0.29)
            // Window mullions, reflection, and familiar soft border stay fixed.
            Path{p in
                p.move(to:CGPoint(x:size*0.51,y:0));p.addLine(to:CGPoint(x:size*0.51,y:size))
                p.move(to:CGPoint(x:0,y:size*0.57));p.addLine(to:CGPoint(x:size,y:size*0.57))
            }.stroke(.white.opacity(0.15),lineWidth:max(0.8,size*0.012))
            // Draw independent vertical streaks; each frame is authored as
            // full geometry. The grouping is opacity only, not movement.
            ForEach(0..<4,id:\.self){bin in
                Path{p in
                    for d in frame.drops where min(3,Int(d.opacity*4))==bin{
                        let x=CGFloat(d.x)*size,y=CGFloat(d.y)*size
                        p.move(to:CGPoint(x:x,y:y-CGFloat(d.length)*size));p.addLine(to:CGPoint(x:x,y:y))
                    }
                }.stroke(Color(red:0.80,green:0.91,blue:0.95).opacity(0.30+Double(bin)*0.15),
                         style:StrokeStyle(lineWidth:max(0.7,size*0.012),lineCap:.round))
            }
            LinearGradient(colors:[.white.opacity(0.11),.clear,.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
                .allowsHitTesting(false)
        }
        .frame(width:size,height:size)
        .clipShape(RoundedRectangle(cornerRadius:size*0.17))
        .overlay(RoundedRectangle(cornerRadius:size*0.17).strokeBorder(.white.opacity(0.22),lineWidth:0.7))
    }
}
private struct BlinkMask:View {
    let start:Date
    let size:CGFloat
    var body:some View{
        Text(start,style:.timer)
            .font(.custom("RainBlink-Regular",fixedSize:size))
            .foregroundStyle(.white)
            .frame(width:size*9,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing)
            .offset(x:-size*4)
            .frame(width:size,height:size).clipped()
    }
}
private struct WidgetRainSequence:View {
    let frames:[RenderFrame]
    let size:CGFloat
    let anchor:Date
    private let step=0.125
    private func card(_ i:Int)->some View {RainWindowFrame(frame:frames[i],size:size)}
    private func masked(_ i:Int)->some View{
        card(i).mask {BlinkMask(start:anchor.addingTimeInterval(Double(i)*step),size:size)}
    }
    var body:some View{
        ZStack {
            card(0)
            if frames.count==16,HostBlinkFont.ready{
                ForEach(1..<8,id:\.self){masked($0)}
                ZStack{ForEach(8..<16,id:\.self){masked($0)}}
                    .mask{BlinkMask(start:anchor.addingTimeInterval(-1),size:size)}
            }
        }.frame(width:size,height:size).clipped()
    }
}


// The composition renderer only sees resolved, typed module data. Widget
// clocks use the Timeline entry time; the countdown uses system timer text.
// Sized before being placed in the archived widget view. No Canvas, timer,
// network, environmental permission, or source-image layers are required.
private struct CalendarTile:View {
    let kind:ModuleKind, date:Date, foreground:Color, accent:Color
    let width:CGFloat, height:CGFloat
    private func smallText(_ text:String,_ size:CGFloat,_ weight:Font.Weight = .medium)->some View{
        Text(verbatim:text).font(.system(size:size,weight:weight,design:.rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.77)
    }
    private func dayRow(_ days:[Int?],highlight:Int?,point:CGFloat)->some View{
        HStack(spacing:1){
            ForEach(days.indices,id:\.self){i in
                let selected=highlight==i
                smallText(days[i].map{String($0)} ?? " ",point,selected ? .bold:.regular)
                    .foregroundStyle(selected ? accent:foreground)
                    .frame(maxWidth:.infinity)
                    .background{if selected{RoundedRectangle(cornerRadius:4).fill(accent.opacity(0.20))}}
                    .overlay{if selected{RoundedRectangle(cornerRadius:4).strokeBorder(accent,lineWidth:0.8)}}
            }
        }
    }
    private func headings(_ m:CivilMonth,_ point:CGFloat)->some View{
        HStack(spacing:1){ForEach(m.weekdays.indices,id:\.self){i in
            smallText(m.weekdays[i],point).foregroundStyle(foreground.opacity(0.72)).frame(maxWidth:.infinity)
        }}
    }
    private func grid(_ m:CivilMonth)->some View{
        let point=max(8,min(13,(height-19)/CGFloat(m.rowCount+1)*0.66,width/14))
        return VStack(spacing:1){
            smallText(m.title,max(9,min(13,point+1)),.semibold).foregroundStyle(foreground)
                .frame(maxWidth:.infinity,alignment:.leading)
            headings(m,point)
            ForEach(0..<m.rowCount,id:\.self){row in
                let days:[Int?]=(0..<7).map{col in
                    let d=row*7+col-m.leading+1
                    return (1...m.days).contains(d) ? d:nil
                }
                dayRow(days,highlight:days.firstIndex(of:m.today),point:point)
            }
        }
    }
    private func monthDots(_ m:CivilMonth)->some View{
        let columns=width<120 ? 11:16,rows=(m.days+columns-1)/columns
        let r=max(2,min(8,(width-2)/CGFloat(columns)*0.67,(height-14)/CGFloat(rows)*0.68))
        return VStack(alignment:.leading,spacing:2){
            smallText("\(m.month)月 \(m.today)/\(m.days) 日",max(9,min(13,height/4)),.semibold)
                .foregroundStyle(foreground)
            ForEach(0..<rows,id:\.self){row in
                HStack(spacing:0){ForEach(0..<columns,id:\.self){col in
                    let d=row*columns+col+1
                    ZStack{
                        if d<m.today{Circle().fill(accent)}
                        else if d==m.today{Circle().strokeBorder(accent,lineWidth:max(1,r/4))}
                        else if d<=m.days{Circle().fill(foreground.opacity(0.22))}
                    }.frame(width:r,height:r).frame(maxWidth:.infinity)
                }}
            }
        }
    }
    @ViewBuilder var body:some View{
        if let m=CivilMonth.make(date){
            Group{
                if (kind == .monthGrid && (width<112 || height<93)) ||
                   (kind == .weekStrip && width<90) || (kind == .monthDots && width<76){
                    // Legible native fallback rather than seven illegible columns.
                    VStack(spacing:1){
                        smallText(kind == .monthDots ? "本月日期":kind == .monthGrid ? "本月":"本周",9)
                        smallText("\(m.month)月\(m.today)日",12,.semibold)
                    }.foregroundStyle(foreground)
                }else if kind == .monthGrid{grid(m)}
                else if kind == .monthDots{monthDots(m)}
                else{
                    VStack(spacing:3){
                        headings(m,min(12,width/12))
                        dayRow(m.week.map{Optional($0)},highlight:m.currentColumn,point:min(15,width/10))
                    }
                }
            }.accessibilityElement(children:.ignore)
             .accessibilityLabel(Text(verbatim:kind.label))
             .accessibilityValue(Text(verbatim:"今天是\(m.year)年\(m.month)月\(m.today)日，星期\(m.weekdays[m.currentColumn])，本月共\(m.days)天"))
        }else{Text("日期不可用")}
    }
}
private struct SampleTile:View {
    let module:ResolvedModule, foreground:Color, accent:Color
    let width:CGFloat, height:CGFloat
    private func number(_ n:Double)->String{String(format:"%.6g",n)}
    @ViewBuilder private func marks(_ plot:ChartSeries.Plot)->some View{
        GeometryReader{g in
            let pad:CGFloat=3,w=max(0,g.size.width-2*pad),h=max(0,g.size.height-2*pad)
            let count=plot.levels.count
            let x:(Int)->CGFloat = {i in pad+(count==1 ? w/2:w*CGFloat(i)/CGFloat(max(1,count-1)))}
            let y:(Double)->CGFloat = {n in pad+h*(1-CGFloat(n))}
            if let zero=plot.zero{
                let baseline=y(zero),slot=w/CGFloat(max(count,1))
                ZStack(alignment:.topLeading){
                    Path{p in p.move(to:CGPoint(x:pad,y:baseline));p.addLine(to:CGPoint(x:pad+w,y:baseline))}
                        .stroke(foreground.opacity(0.45),lineWidth:1)
                    Path{p in
                        for (i,n) in plot.levels.enumerated() where n != zero{
                            let edge=y(n),barHeight=abs(edge-baseline)
                            p.addRect(CGRect(x:pad+slot*(CGFloat(i)+0.16),y:min(edge,baseline),width:slot*0.68,height:barHeight))
                        }
                    }.fill(accent)
                }
            }else{
                ZStack{
                    Path{p in
                        for (i,n) in plot.levels.enumerated(){
                            let pt=CGPoint(x:x(i),y:y(n))
                            if i==0{p.move(to:pt)}else{p.addLine(to:pt)}
                        }
                    }.stroke(accent,style:StrokeStyle(lineWidth:2,lineCap:.round,lineJoin:.round))
                    if let last=plot.levels.last{
                        Path{p in p.addEllipse(in:CGRect(x:x(count-1)-2.4,y:y(last)-2.4,width:4.8,height:4.8))}.fill(accent)
                    }
                }
            }
        }
    }
    @ViewBuilder var body:some View{
        if let data=module.samples,let last=data.last,let low=data.min(),let high=data.max(),
           let plot=ChartSeries.plot(data,bars:module.kind == .barChart){
            VStack(alignment:.leading,spacing:2){
                if width>=66{
                    HStack(spacing:3){
                        if let caption=module.caption,!caption.isEmpty{
                            Text(verbatim:caption).font(.system(size:10,weight:.medium,design:.rounded))
                                .foregroundStyle(foreground).lineLimit(1)
                        }
                        Spacer(minLength:0)
                        Text(verbatim:"末值 "+number(last)).font(.system(size:10,weight:.semibold,design:.rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(accent).layoutPriority(1)
                    }
                }
                if width<66{
                    Text(verbatim:"末值 "+number(last)).font(.system(size:11,weight:.semibold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(accent)
                }else{marks(plot)}
            }.accessibilityElement(children:.ignore)
             .accessibilityLabel(Text(verbatim:module.caption ?? module.kind.label))
             .accessibilityValue(Text(verbatim:"手动数列，\(data.count)个值。最小\(number(low))，最大\(number(high))，末值\(number(last))"))
        }else{Text("没有有效数列")}
    }
}


private struct WorkdayTile:View {
    let kind:ModuleKind, date:Date, readout:WorkReadout?, foreground:Color,accent:Color
    let width:CGFloat,height:CGFloat,scale:CGFloat
    var petStyle=false
    var compactSalary=false
    private var showNote:Bool {width>=80 && height >= (petStyle ? 77:51)}
    private var showHeading:Bool {petStyle || height>=39}
    private func clock(_ date:Date)->String{
        let t=CivilDay.calendar.dateComponents([.hour,.minute],from:date)
        return String(format:"%02d:%02d",t.hour ?? 0,t.minute ?? 0)
    }
    private func cash(_ n:Decimal)->String {
        let f=NumberFormatter();f.locale=Locale(identifier:"zh_CN")
        f.numberStyle = .decimal;f.minimumFractionDigits=2;f.maximumFractionDigits=2
        return "¥"+(f.string(from:NSDecimalNumber(decimal:n)) ?? NSDecimalNumber(decimal:n).stringValue)
    }
    private var typ:Font{
        let pts=petStyle ? max(13,min(40,height*(showNote ? 0.39:0.48),width*0.24)) : max(10,min(21*scale,height*0.46,width*0.21))
        return .system(size:pts,weight:petStyle ? .medium:.semibold,design:.rounded)
    }
    @ViewBuilder private func heading(_ title:String)->some View{
        if petStyle {
            HStack(spacing:4){
                Image(systemName:kind == .earnedToday ? "circle.dotted.circle":"sun.horizon")
                    .font(.system(size:10,weight:.semibold)).accessibilityHidden(true)
                Text(verbatim:title).font(.system(size:width>=200 ? 13:10.5,weight:.semibold,design:.rounded))
            }.foregroundStyle(foreground)
        }else{
            Text(verbatim:title).font(.system(size:max(8,min(11*scale,width*0.16)),weight:.medium,design:.rounded)).foregroundStyle(foreground)
        }
    }
    private func lines(_ heading:String,_ value:String,_ note:String)->some View{
        VStack(alignment:.leading,spacing:2){
            if showHeading{self.heading(heading)}
            Text(verbatim:value).font(typ).monospacedDigit().foregroundStyle(accent)
            if showNote && (petStyle || kind != .earnedToday || width>=138){Text(verbatim:note).font(.system(size:9,weight:.regular,design:.rounded)).foregroundStyle(foreground)}
        }.lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth:.infinity,alignment:.leading)
         .accessibilityElement(children:.ignore).accessibilityLabel(Text(verbatim:heading))
         .accessibilityValue(Text(verbatim:value+"，"+note))
    }
    private func compactAmount(_ value:String,_ state:String,_ detail:String)->some View{
        VStack(spacing:1){
            Text(verbatim:value)
                .font(.system(size:min(31,max(17,height*0.58)),weight:.medium,design:.rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.68)
                .foregroundStyle(accent)
            Text(verbatim:state).font(.system(size:10.5,weight:.regular,design:.rounded))
                .foregroundStyle(foreground).lineLimit(1)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        .accessibilityElement(children:.ignore).accessibilityLabel("今日工资估算")
        .accessibilityValue(Text(verbatim:value+"，"+state+detail)).privacySensitive()
    }
    private func compactPrompt(_ message:String)->some View{
        Text(verbatim:message).font(.system(size:14,weight:.medium,design:.rounded))
            .foregroundStyle(foreground).lineLimit(1).minimumScaleFactor(0.85)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
    }
    @ViewBuilder private var shortSalary:some View{
        if let readout,let r=readout.reading(at:date){
            if !readout.salaryEnabled{compactPrompt("请设置月薪")}
            else if let n=r.amount, r.phase != .unknown {
                let state:String = switch r.phase{
                    case .working:"工作中";case .onBreak:"午休";case .beforeWork:"未上班"
                    case .afterWork:"已下班";case .dayOff:"休息日";case .unknown:"班表未知"
                }
                compactAmount(cash(n),state,(r.monthAmount.map{"，本月 "+cash($0)} ?? "")+"，截至 "+clock(date))
            }else{compactPrompt("请检查本月班表")}
        }else if readout != nil {compactPrompt("请更新班表")}
        else{compactPrompt("请设置班表")}
    }
    @ViewBuilder var body:some View{
        if compactSalary && kind == .earnedToday {shortSalary}
        else if let readout,let r=readout.reading(at:date){
            if kind == .earnedToday {
                if !readout.salaryEnabled{lines("今日工资估算","未设置月薪","在此组件填写月薪后启用")}
                else if let n=r.amount {
                    let state:String = r.phase == .onBreak ? "休息中 · 暂停累计":r.phase == .afterWork ? "已下班":r.phase == .dayOff ? "休息日":r.phase == .beforeWork ? "未上班":"工作中"
                    lines("今日工资 · 估算",cash(n),(r.monthAmount.map{"本月 "+cash($0)+" · "} ?? "")+state+" · 截至"+clock(date)).privacySensitive()
                }else{lines("今日工资估算","本月无有效工作日","无法按月薪估算")}
            }else if (r.phase == .working || r.phase == .onBreak),let stop=r.stops,stop>date{
                VStack(alignment:.leading,spacing:2){
                    if petStyle {
                        heading(r.phase == .onBreak ? "休息中 · 距下班":"距离下班")
                    }else{Text(r.phase == .onBreak ? "休息中 · 距下班":"距离下班").font(.system(size:10,weight:.medium,design:.rounded)).foregroundStyle(foreground)}
                    DesktopCountdown(range:date...stop,font:typ,ink:accent)
                        .accessibilityLabel("距离下班")
                    if (petStyle ? showNote:height>=54 && width>=80){Text(verbatim:"下班 "+clock(stop)+" · 北京时间").font(.system(size:9,design:.rounded)).foregroundStyle(foreground)}
                }.lineLimit(1).minimumScaleFactor(0.60).frame(maxWidth:.infinity,alignment:.leading)
            }else if r.phase == .dayOff{lines("今日班次","休息日","今天不累计工时")}
            else if r.phase == .beforeWork,let next=r.nextBoundary{lines("今日班次",clock(next)+" 上班","北京时间 · 尚未开始")}
            else if r.phase == .afterWork{lines("今日班次","已下班",r.stops.map{clock($0)+" 结束"} ?? "今日班次结束")}
            else{lines("今日班次","时间不可用","")}
        }else if readout != nil{lines(kind.label,WorkReadout.unavailable(at:date),"不对未知日期推算")}
        else{lines(kind.label,"未设置班表","请在 App 实例设置工时")}
    }
}

private extension ModuleAlignment {
    var swiftUI:Alignment{switch self{case .leading:return .leading;case .center:return .center;case .trailing:return .trailing}}
    var textAlignment:TextAlignment{switch self{case .leading:return .leading;case .center:return .center;case .trailing:return .trailing}}
    var stackAlignment:HorizontalAlignment{switch self{case .leading:return .leading;case .center:return .center;case .trailing:return .trailing}}
}

// Only surfaces single-cell settings. The same view also renders that cell in the
// full app preview and in the WidgetKit extension. Uses fallback values in this draft.
struct WorkshopAlignmentSample:View{
    let module:ModuleSpec
    var body:some View{
        GeometryReader{g in
            if let resolved=try? CompositionValidator.compile(.init(modules:[module]),values:[:]).modules.first{
                NativeModuleView(module:resolved,date:.now,foreground:.primary,accent:.primary,width:g.size.width,height:g.size.height)
                    .frame(width:g.size.width,height:g.size.height).clipped()
            }
        }.padding(.horizontal,12).frame(height:50)
         .background(Color(uiColor:.tertiarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:9))
         .accessibilityElement(children:.ignore).accessibilityLabel("单元格预览").accessibilityIdentifier("workshop.cell.preview")
    }
}

private struct NativeModuleView:View {
    @Environment(\.desktopPetMotion) private var motion
    var character:AICompanionCharacter = .gptDragon
    var mode:RenderMode = .appPreview
    let module:ResolvedModule
    let date:Date
    let foreground:Color
    let accent:Color
    let width:CGFloat
    let height:CGFloat
    var workReadout:WorkReadout?=nil
    private var scale:CGFloat{module.scale == .small ? 0.83:module.scale == .large ? 1.15:1}
    private var textColor:Color{accent}
    private var cellAlignment:ModuleAlignment{module.alignment ?? module.kind.defaultCellAlignment ?? .center}
    private var textSize:CGFloat{max(9,min(16*scale,height*0.82,width*0.32))}
    private var titleSize:CGFloat{max(11,min(23*scale,height*0.86,width*0.45))}
    private var fraction:Double{module.value?.number ?? 0}
    private var percent:String{String(format:"%.0f%%",fraction*100)}
    private var timerFont:Font{.system(size:max(10,min(18*scale,width*0.19,height*0.55)),weight:.semibold,design:.rounded)}
    private func label(_ value:String)->some View{
        Text(value).font(.system(size:max(8,min(11*scale,width*0.21)),weight:.medium,design:.rounded))
            .foregroundStyle(foreground.opacity(0.86)).lineLimit(1).minimumScaleFactor(0.72)
    }
    private func progressBar()->some View{
        VStack(alignment:.leading,spacing:3){
            if let caption=module.caption,!caption.isEmpty {label(caption)}
            HStack(spacing:4){
                GeometryReader{g in
                    ZStack(alignment:.leading){
                        Capsule().fill(accent.opacity(0.16))
                        Capsule().fill(accent).frame(width:g.size.width*CGFloat(fraction))
                    }
                }.frame(height:max(3,min(7,height*0.18)))
                Text(percent).font(.system(size:max(9,min(12*scale,width*0.19)),weight:.medium,design:.rounded))
                    .foregroundStyle(foreground).lineLimit(1).minimumScaleFactor(0.65).monospacedDigit()
            }
        }.accessibilityElement(children:.ignore)
         .accessibilityLabel(module.caption ?? "进度").accessibilityValue(percent)
    }
    private func progressRing()->some View{
        let hasCaption = !(module.caption ?? "").isEmpty
        let diameter=max(18,min(width-4,height-(hasCaption ? 13:0),72*scale))
        let stroke=max(2,diameter*0.095)
        return VStack(spacing:2){
            ZStack{
                Circle().stroke(accent.opacity(0.16),lineWidth:stroke)
                Circle().trim(from:0,to:CGFloat(fraction))
                    .stroke(accent,style:StrokeStyle(lineWidth:stroke,lineCap:.round))
                    .rotationEffect(.degrees(-90))
                Text(percent).font(.system(size:max(8,diameter*0.20),weight:.semibold,design:.rounded))
                    .foregroundStyle(foreground).lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
            }.padding(stroke/2).frame(width:diameter,height:diameter)
            if let caption=module.caption,!caption.isEmpty{label(caption)}
        }.accessibilityElement(children:.ignore)
         .accessibilityLabel(module.caption ?? "进度").accessibilityValue(percent)
    }
    @ViewBuilder private func timer()->some View{
        if let raw=module.value?.text,let target=CompositionClock.target(raw){
            VStack(spacing:2){
                if let caption=module.caption,!caption.isEmpty{label(caption)}
                if target>date{
                    // Public system timer with explicit end and pause; never
                    // switch to counting upwards once the target is reached.
                    DesktopCountdown(range:date...target,font:timerFont,ink:textColor)
                        .lineLimit(1).minimumScaleFactor(0.52)
                        .accessibilityHint("目标倒计时")
                }else{
                    Text("已到期").font(timerFont).foregroundStyle(textColor).lineLimit(1).minimumScaleFactor(0.72)
                }
            }
        }else{label("目标不可用")}
    }
    @ViewBuilder var body:some View{
        switch module.kind{
        case .title:
            Text(module.value?.text ?? "").font(.system(size:titleSize,weight:.semibold,design:.rounded))
                .foregroundStyle(textColor).lineLimit(1).minimumScaleFactor(0.64)
                .multilineTextAlignment(cellAlignment.textAlignment)
                .frame(maxWidth:.infinity,alignment:cellAlignment.swiftUI)
        case .text:
            Text(module.value?.text ?? "").font(.system(size:textSize,weight:.regular,design:.rounded))
                .foregroundStyle(textColor).lineLimit(height>30 ? 2:1).minimumScaleFactor(0.68)
                .multilineTextAlignment(cellAlignment.textAlignment)
                .frame(maxWidth:.infinity,alignment:cellAlignment.swiftUI)
        case .symbol:
            if let name=module.value?.text,ModuleSpec.allowedSymbols.contains(name){
                Image(systemName:name).font(.system(size:max(11,min(30*scale,height*0.78,width*0.65)),weight:.medium))
                    .foregroundStyle(textColor).accessibilityLabel("图标 "+name)
                    .frame(maxWidth:.infinity,alignment:cellAlignment.swiftUI)
            }
        case .image:
            if NativeCompanionCatalog.identify(module.image) != nil{
                AICompanionSceneView(character:character,scene:AICompanionScene.selected(phase:workReadout?.reading(at:date)?.phase,motion:motion),mode:mode,width:width,height:height,ink:foreground,date:date)
            }else if let image=module.image.flatMap({PosterCache.thumbnail($0)}){
                Image(uiImage:image).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius:min(9,height/5))).accessibilityLabel("本地图像")
            }else{label("图像不可用")}
        case .divider:
            Rectangle().fill(accent.opacity(0.32)).frame(height:1).accessibilityHidden(true)
        case .space:
            Color.clear.accessibilityHidden(true)
        case .linearProgress:progressBar()
        case .ringProgress:progressRing()
        case .date,.weekday,.clock:
            VStack(alignment:cellAlignment.stackAlignment,spacing:1){
                if module.kind == .clock{label("刷新时刻")}
                Text(CompositionClock.display(module.kind,at:date))
                    .font(.system(size:titleSize,weight:.medium,design:.rounded))
                    .foregroundStyle(textColor).lineLimit(1).minimumScaleFactor(0.64)
                    .monospacedDigit()
            }.frame(maxWidth:.infinity,alignment:cellAlignment.swiftUI)
        case .monthGrid,.weekStrip,.monthDots:CalendarTile(kind:module.kind,date:date,foreground:foreground,accent:accent,width:width,height:height)
        case .offDutyCountdown,.earnedToday:WorkdayTile(kind:module.kind,date:date,readout:workReadout,foreground:foreground,accent:accent,width:width,height:height,scale:scale)
        case .sparkline,.barChart:SampleTile(module:module,foreground:foreground,accent:accent,width:width,height:height)
        case .countdown:timer()
        }
    }
}

// One native composition for the portable [work metric, illustration] contract.
// A little paper landscape lives entirely in the illustration area. It is
// knowingly static: only genuine work data and the system timer change.
// Use the same approved asset catalog in every host preview and in the
// extension. The source PNG may be under AnimalAssets/Finish in the App, or
// the three preexisting plush PNGs at the extension root. Do not silently
// substitute a different finish when a requested resource is unavailable.
private enum NativeCompanionImages {
    private static let cache:NSCache<NSString,UIImage>={
        let c=NSCache<NSString,UIImage>();c.countLimit=9;c.totalCostLimit=6*1_048_576;return c
    }()
    static func load(_ art:NativeCompanionArt?)->UIImage?{
        guard let art,let url=NativeCompanionCatalog.url(for:art) else{return nil}
        let key=url.path as NSString
        if let image=cache.object(forKey:key){return image}
        guard let image=UIImage(contentsOfFile:url.path),let cg=image.cgImage else{return nil}
        cache.setObject(image,forKey:key,cost:cg.bytesPerRow*cg.height)
        return image
    }
}

private struct PetSceneIllustration:View {
    let module:ResolvedModule, kind:ModuleKind, ink:Color, night:Bool, animalLabel:String
    let width:CGFloat,height:CGFloat
    var motionAction:NativePetAction?=nil
    var motionCanvas:CGSize = .zero
    var motionAnchor:Date=Date(timeIntervalSince1970:0)
    var replacementImage:UIImage?=nil
    private func ridge(_ y:CGFloat,_ swell:CGFloat)->Path {
        Path { p in
            p.move(to:CGPoint(x:0,y:height*y))
            p.addQuadCurve(to:CGPoint(x:width*0.57,y:height*(y-0.02)),control:CGPoint(x:width*0.24,y:height*(y-swell)))
            p.addQuadCurve(to:CGPoint(x:width,y:height*(y-0.04)),control:CGPoint(x:width*0.80,y:height*(y+swell*0.30)))
            p.addLine(to:CGPoint(x:width,y:height));p.addLine(to:CGPoint(x:0,y:height));p.closeSubpath()
        }
    }
    var body:some View{
        let square=max(1,min(width*0.89,height*0.99))
        let x=width*0.49,y=height-square*0.48-height*0.045
        ZStack(alignment:.topLeading){
            if motionAction == nil {
              if kind == .offDutyCountdown {
                ridge(0.64,0.34).fill(ink.opacity(0.070))
                ridge(0.80,0.22).fill(ink.opacity(0.12))
                Image(systemName:night ? "moon.stars.fill":"sun.max")
                    .font(.system(size:max(11,min(25,height*0.17)),weight:.light))
                    .foregroundStyle(ink.opacity(0.52)).position(x:width*0.81,y:height*0.23)
            }else{
                // A handful of embossed, oblique coin edges. These never
                // represent an amount or a transaction.
                let diameter=min(height*0.28,width*0.23)
                ForEach(0..<3,id:\.self){i in
                    Ellipse().strokeBorder(ink.opacity(i==0 ? 0.17:0.095),lineWidth:1)
                        .frame(width:diameter,height:diameter*0.42)
                        .rotationEffect(.degrees(-17))
                        .position(x:width*0.82,y:height*0.66+CGFloat(i)*2)
                }
                ridge(0.79,0.095).fill(ink.opacity(0.10))
            }
            Ellipse().fill(ink.opacity(0.13))
                .frame(width:square*0.59,height:max(3,square*0.058))
                .position(x:x,y:y+square*0.394)
            }
            if let ui=replacementImage ?? module.image.flatMap({PosterCache.thumbnail($0)}) {
                if let motionAction{
                    NativePetStageView(action:motionAction,canvas:motionCanvas,region:CGSize(width:width,height:height),
                                       bottomInset:3,anchor:motionAnchor,fallback:ui)
                        .position(x:width/2,y:height/2)
                }else{
                    Image(uiImage:ui).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFit()
                        .frame(width:square,height:square).position(x:x,y:y)
                }
            }else {
                Image(systemName:"photo").foregroundStyle(ink).position(x:x,y:y)
            }
        }
        .frame(width:width,height:height,alignment:.topLeading).clipped()
        .accessibilityElement(children:.ignore).accessibilityLabel(Text(verbatim:animalLabel))
    }
}

private struct DesktopRainLevelKey:EnvironmentKey{static let defaultValue:WeatherRainLevel = .medium}
extension EnvironmentValues{
    var desktopRainLevel:WeatherRainLevel{get{self[DesktopRainLevelKey.self]}set{self[DesktopRainLevelKey.self]=newValue}}
}
private struct DesktopWeatherKey:EnvironmentKey{static let defaultValue:WeatherReadout?=nil}
extension EnvironmentValues{
    var desktopWeather:WeatherReadout?{get{self[DesktopWeatherKey.self]}set{self[DesktopWeatherKey.self]=newValue}}
}
private struct DesktopAICompanionKey:EnvironmentKey{static let defaultValue:AICompanionCharacter?=nil}
private struct DesktopCompanionFramePreviewKey:EnvironmentKey{static let defaultValue=false}
extension EnvironmentValues {
    var desktopAICompanion:AICompanionCharacter?{get{self[DesktopAICompanionKey.self]}set{self[DesktopAICompanionKey.self]=newValue}}
    var desktopCompanionFramePreview:Bool{get{self[DesktopCompanionFramePreviewKey.self]}set{self[DesktopCompanionFramePreviewKey.self]=newValue}}
}

// Bundled owner-approved original 2D frame sequences. The same clip ID
// resolves in the host and extension. No legacy animal, generic artwork,
// other role, or other scene may be used as a substitute.
private enum AICompanionImages {
    private static let cache:NSCache<NSString,UIImage>={
        let c=NSCache<NSString,UIImage>();c.countLimit=16;c.totalCostLimit=18*1_048_576;return c
    }()
    static func image(clip:AICompanionClip,file:AICompanionAssetManifest.File)->UIImage? {
        let key=file.sha256 as NSString
        if let old=cache.object(forKey:key){return old}
        guard let data=clip.read(file),let image=UIImage(data:data),let cg=image.cgImage else{return nil}
        cache.setObject(image,forKey:key,cost:cg.bytesPerRow*cg.height)
        return image
    }
}
private enum AICompanionNativeFonts {
    private static let lock=NSLock()
    private static var checked:[String:Bool]=[:]
    static func ready(_ clip:AICompanionClip)->Bool{
        guard let f=clip.manifest.widgetFont,let url=clip.widgetFontURL else{return false}
        lock.lock();defer{lock.unlock()}
        let key=f.file.sha256
        if let old=checked[key]{return old}
        // Exactly the same proven, native date-text carrier as the old
        // renderer, with locally vetted original 2D frames in a color font.
        // Never register an external arbitrary font or animate an unrelated glyph.
        _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
        let face=CTFontCreateWithName(f.postScriptName as CFString,18,nil)
        let valid=(CTFontCopyPostScriptName(face) as String)==f.postScriptName &&
            CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs)
        checked[key]=valid;return valid
    }
}
private struct AICompanionSceneView:View {
    let character:AICompanionCharacter,scene:AICompanionScene,mode:RenderMode
    @Environment(\.desktopCompanionFramePreview) private var hostFramePreview
    let width:CGFloat,height:CGFloat,ink:Color,date:Date
    @Environment(\.desktopMaterial) private var material
    @Environment(\.desktopPetMotion) private var motion
    @Environment(\.desktopVisualMotionAllowed) private var allowed
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var clip:AICompanionClip?{AICompanionAssetCatalog.clip(character:character,scene:scene)}
    private var playbackAllowed:Bool{
        VisualMotionPermission.permits(allowed:allowed,available:motion != .still,
            reduced:reduced,lowPower:ProcessInfo.processInfo.isLowPowerModeEnabled,appPreview:mode == .appPreview || hostFramePreview)
    }
    @ViewBuilder private func art(_ image:UIImage)->some View{
        Image(uiImage:image).renderingMode(.original).resizable()
            .widgetAccentedRenderingMode(.fullColor).scaledToFit()
            .frame(width:width,height:height)
    }
    private var missing:some View{
        VStack(spacing:3){
            Text(character.title).font(.system(size:11,weight:.semibold)).lineLimit(1)
            Text(scene.title+" · 素材待导入").font(.system(size:9,weight:.regular))
                .lineLimit(2).multilineTextAlignment(.center)
        }.foregroundStyle(ink.opacity(0.76))
        .padding(4).frame(width:width,height:height)
    }
    var body:some View {
        ZStack {
            if let clip,let poster=AICompanionImages.image(clip:clip,file:clip.manifest.poster){
                if (mode == .appPreview || hostFramePreview) && playbackAllowed && clip.hasAnimation{
                    // Preview only, never a background timer in WidgetKit.
                    TimelineView(.animation(minimumInterval:1/Double(clip.manifest.fps))){context in
                        let elapsed=max(0,context.date.timeIntervalSince1970)
                        if let frame=clip.frame(at:elapsed),let im=AICompanionImages.image(clip:clip,file:frame){
                            art(im)
                        }else{art(poster)}
                    }
                }else if mode == .widget && playbackAllowed && renderingMode == .fullColor,
                         let font=clip.manifest.widgetFont,AICompanionNativeFonts.ready(clip){
                    let side=max(1,min(240,min(width,height)))
                    if material == .refractive {
                        NativePoseGlyph(fontName:font.postScriptName,start:nativePetAnchor(date),size:side,pigment:.purple,accented:false)
                            .mask{Color.white}
                            .frame(width:width,height:height)
                    }else{
                        NativePoseGlyph(fontName:font.postScriptName,start:nativePetAnchor(date),size:side,pigment:.primary,accented:true)
                            .frame(width:width,height:height)
                    }
                }else{
                    // Best honest fallback is the authored poster for this same
                    // role+scene. A frame sequence is not a guaranteed desktop
                    // animation until a compatible native glyph is supplied and
                    // independently device-tested.
                    art(poster)
                }
            }else{
                missing
            }
        }
        .frame(width:width,height:height).clipped()
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text(verbatim:character.title+" · "+scene.title+" · "+(clip==nil ? "素材待导入":"已导入2D素材")))
    }
}


// App-local preview override. Never persisted or used by a real WidgetKit entry.
private struct GPTDayActionKey:EnvironmentKey {static let defaultValue:String?=nil}
private struct GPTDayDraftKey:EnvironmentKey {static let defaultValue=false}
// Widget provider only: an actual, trusted event entry has a fixed logical
// anchor. The renderer never creates an event from its own wall clock and a
// stale entry cannot reset this anchor after an extension/system refresh.
struct GPTDayNativeEvent:Equatable,Sendable {
    let id:String,key:String,anchor:Date,expires:Date
}
private struct GPTDayNativeEventKey:EnvironmentKey{static let defaultValue:GPTDayNativeEvent?=nil}
extension EnvironmentValues {
    var desktopGPTDayAction:String?{get{self[GPTDayActionKey.self]}set{self[GPTDayActionKey.self]=newValue}}
    var desktopGPTDayDraftPreview:Bool{get{self[GPTDayDraftKey.self]}set{self[GPTDayDraftKey.self]=newValue}}
    var desktopGPTDayNativeEvent:GPTDayNativeEvent?{get{self[GPTDayNativeEventKey.self]}set{self[GPTDayNativeEventKey.self]=newValue}}
}
private enum GPTDaySceneImages {
    private static let cache:NSCache<NSString,UIImage>={
        let c=NSCache<NSString,UIImage>();c.countLimit=12;c.totalCostLimit=9*1_048_576;return c
    }()
    static func image(_ clip:GPTDaySceneClip,index:Int?=nil)->UIImage?{
        let file:GPTDaySceneFile?
        if let index {file=clip.file(at:index)}else{file=clip.posterFile}
        guard let file else{return nil};let key=file.sha256 as NSString
        if let old=cache.object(forKey:key){return old}
        let data:Data?
        if let index {data=clip.imageData(at:index)}else{data=clip.posterData()}
        guard let bytes=data,let image=UIImage(data:bytes),let cg=image.cgImage else{return nil}
        cache.setObject(image,forKey:key,cost:cg.bytesPerRow*cg.height);return image
    }
}
// Private, signed-bundle-only 10 Hz carrier. A sidecar is generated from the
// approved scene's actual poses and checked before any font registration. The
// native stopwatch formatter chooses the pose glyph in SpringBoard; there is
// no 10 Hz WidgetKit TimelineProvider, video player or background timer. A
// carrier loops the core plus its recorded hold; it cannot reliably express
// arbitrary one-shot entrance/exit events or a 24 fps App sequence.
private enum GPTDayNativeFonts {
    private struct Motion:Decodable {
        let schema:Int,id:String,file:String,sha256:String,bytes:Int,postScriptName:String
        let fps:Int,loopFrames:Int,coreTicks:Int,holdTicks:Int
    }
    private static let allowed:Set<String>=["02","03","04","05","06","07","08","09","11","13","14","15","16","17","20"]
    private struct OnceMotion:Decodable {
        let schema:Int,id:String,file:String,sha256:String,bytes:Int,postScriptName:String
        let fps:Int,entryTicks:Int,playTicks:Int,terminalTick:Int?,terminalGlyph:Int?,loopFrames:Int,mode:String
    }
    private static let onceAllowed:Set<String>=["01","10","12","18","19"]
    private static var onceChecked=Set<String>()
    private static var onceFaces=[String:String]()
    private static let lock=NSLock()
    private static var checked=Set<String>()
    private static var faces=[String:String]()
    private static func nonlinkDirectory(_ url:URL)->Bool {
        guard let v=try? url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]) else{return false}
        return v.isDirectory==true && v.isSymbolicLink != true
    }
    private static func localFile(_ url:URL,cap:Int,exact:Int?=nil)->Data? {
        guard let v=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              v.isRegularFile==true,v.isSymbolicLink != true,let size=v.fileSize,(1...cap).contains(size),
              exact==nil || exact==size,let bytes=try? Data(contentsOf:url,options:.mappedIfSafe),bytes.count==size else{return nil}
        return bytes
    }
    static func ready(_ id:String)->String? {
        guard allowed.contains(id) else{return nil}
        // Cache per immutable bundled action. No downloaded or user path is
        // read, and missing or damaged action fonts keep the exact poster.
        lock.lock();defer{lock.unlock()}
        if checked.contains(id){return faces[id]}
        checked.insert(id)
        guard var folder=Bundle.main.resourceURL else{return nil}
        for component in ["GPTDayScenesPrivate","gptDragon",id] {
            folder=folder.appendingPathComponent(component,isDirectory:true)
            guard nonlinkDirectory(folder) else{return nil}
        }
        let manifest=folder.appendingPathComponent("widget-motion.json",isDirectory:false)
        let name="GPTDayScene"+id+"-Regular"
        guard let bytes=localFile(manifest,cap:16_384),let m=try? JSONDecoder().decode(Motion.self,from:bytes),
              m.schema==1,m.id==id,m.file=="widget.ttf",m.postScriptName==name,m.fps==10,
              (10...100).contains(m.loopFrames),600 % m.loopFrames==0,
              (1...m.loopFrames).contains(m.coreTicks),(0...m.loopFrames).contains(m.holdTicks),
              m.coreTicks+m.holdTicks==m.loopFrames,WidgetCodec.validSHA(m.sha256) else{return nil}
        let font=folder.appendingPathComponent("widget.ttf",isDirectory:false)
        guard let data=localFile(font,cap:10*1_048_576,exact:m.bytes),WidgetCodec.sha256(data)==m.sha256,
              data.count>=12,data.starts(with:[0,1,0,0]) else{return nil}
        // The pre-existing date glyph path uses a process-scope registration;
        // it does not install a font in the user's iOS font settings.
        _=CTFontManagerRegisterFontsForURL(font as CFURL,.process,nil)
        let face=CTFontCreateWithName(name as CFString,18,nil)
        guard (CTFontCopyPostScriptName(face) as String)==name,
              CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs),
              CTFontGetGlyphCount(face)>=14+m.loopFrames else{return nil}
        // The compiler-side audit checks every tenths-of-second mapping. A
        // small process-start shaping probe confirms actual CoreText selected
        // the expected GSUB frame instead of system digits or a text fallback.
        let attributes=[NSAttributedString.Key(kCTFontAttributeName as String):face]
        var sampled=Set<CGGlyph>()
        for second in [0,1,4,5,58,59] {
            for tenth in [0,9] {
                let text=String(format:"10:59:%02d.%d",second,tenth)
                let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attributes))
                guard let runs=CTLineGetGlyphRuns(line) as? [CTRun],let last=runs.last,
                      CTRunGetGlyphCount(last)>0 else{return nil}
                var glyph=CGGlyph(0)
                CTRunGetGlyphs(last,CFRange(location:CTRunGetGlyphCount(last)-1,length:1),&glyph)
                guard glyph==CGGlyph(14+(second*10+tenth)%m.loopFrames) else{return nil}
                sampled.insert(glyph)
            }
        }
        guard sampled.count>1 else{return nil}
        faces[id]=name;return name
    }
    // A different, separately audited finite font guards positive hour/minute
    // fields and maps the entire short elapsed sequence once. Its later
    // glyphs are the exact terminal pose, except 19 which continues 20.
    static func readyOnce(_ id:String)->String? {
        guard onceAllowed.contains(id) else{return nil}
        lock.lock();defer{lock.unlock()}
        if onceChecked.contains(id){return onceFaces[id]}
        onceChecked.insert(id)
        guard var folder=Bundle.main.resourceURL else{return nil}
        for component in ["GPTDayScenesPrivate","gptDragon",id] {
            folder=folder.appendingPathComponent(component,isDirectory:true)
            guard nonlinkDirectory(folder) else{return nil}
        }
        let name="GPTDayOnce"+id+"-Regular"
        guard let bytes=localFile(folder.appendingPathComponent("widget-once.json",isDirectory:false),cap:16_384),
              let m=try? JSONDecoder().decode(OnceMotion.self,from:bytes),
              m.schema==1,m.id==id,m.file=="widget-once.ttf",m.postScriptName==name,m.fps==10,
              (1...100).contains(m.playTicks),m.entryTicks==m.playTicks,WidgetCodec.validSHA(m.sha256) else{return nil}
        if id=="19" {
            guard m.mode=="onceThenSleep",m.playTicks==34,m.loopFrames==20,m.terminalTick==nil,m.terminalGlyph==nil else{return nil}
        }else{
            guard m.mode=="onceThenStill",m.loopFrames==0,m.terminalTick==m.playTicks,m.terminalGlyph==14+m.playTicks else{return nil}
        }
        let font=folder.appendingPathComponent("widget-once.ttf",isDirectory:false)
        guard let data=localFile(font,cap:10*1_048_576,exact:m.bytes),WidgetCodec.sha256(data)==m.sha256,
              data.count>=12,data.starts(with:[0,1,0,0]) else{return nil}
        _=CTFontManagerRegisterFontsForURL(font as CFURL,.process,nil)
        let face=CTFontCreateWithName(name as CFString,18,nil)
        let count=14+m.playTicks+(id=="19" ? m.loopFrames:1)
        guard (CTFontCopyPostScriptName(face) as String)==name,CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs),
              CTFontGetGlyphCount(face)>=count else{return nil}
        let attributes=[NSAttributedString.Key(kCTFontAttributeName as String):face]
        func shaped(_ text:String)->Int? {
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attributes))
            guard let runs=CTLineGetGlyphRuns(line) as? [CTRun],let last=runs.last,CTRunGetGlyphCount(last)>0 else{return nil}
            var glyph=CGGlyph(0);CTRunGetGlyphs(last,CFRange(location:CTRunGetGlyphCount(last)-1,length:1),&glyph)
            return Int(glyph)
        }
        // Trace first/last finite frames, exact transition, minute rollover
        // and later hours. Terminal digit aliases 3...12 have the audited
        // identical still bitmap; the positive prefix guard uses terminalGlyph.
        for tick in Set([0,min(1,m.playTicks-1),m.playTicks-1,m.playTicks,m.playTicks+1,599,600,609,36019]) {
            let hours=tick/36000,minute=(tick/600)%60,second=(tick/10)%60,tenth=tick%10
            guard let glyph=shaped(String(format:"%02d:%02d:%02d.%d",hours,minute,second,tenth)) else{return nil}
            if tick<m.playTicks {guard glyph==14+tick else{return nil}}
            else if id=="19" {guard glyph==14+m.playTicks+(tick-m.playTicks)%m.loopFrames else{return nil}}
            else if tick>=600 {guard glyph==m.terminalGlyph else{return nil}}
            else {guard glyph==m.terminalGlyph || (3...12).contains(glyph) else{return nil}}
        }
        onceFaces[id]=name;return name
    }
}
private struct GPTDayRequest:Equatable {
    let id:String,key:String,once:Bool,nextID:String?,explicit:Bool
}
private enum GPTDaySelection {
    static func choice(readout:WorkReadout?,date:Date,instance:UUID,kind:ModuleKind,
                       explicitID:String?,motion:DesktopPetMotion,staticOnly:Bool,
                       consumed:Set<String> = [],salaryEvent:String?=nil,observedSleep:Bool=false)->(GPTDayRequest?,String?) {
        let available=GPTDaySceneAssets.available()
        if explicitID==nil && motion == .attentionPreview {return (nil,nil)}
        let demo=explicitID ?? (motion == .workPreview ? "03" : (motion == .gamingPreview ? "13":nil))
        if let demo {
            guard available.contains(demo),let clip=GPTDaySceneAssets.clip(demo) else{return (nil,nil)}
            return (.init(id:demo,key:"preview:"+demo,once:clip.action.playback=="onceThenStill",nextID:demo=="19" && available.contains("20") ? "20":nil,explicit:true),nil)
        }
        // Salary shares ordinary life stories, but not the countdown-only cue.
        let lifeAvailable=kind == .earnedToday ? available.subtracting(["11"]):available
        guard let (policy,second)=try? AICompanionDayPolicy.from(readout:readout,now:date,componentID:instance,
                role:"gptDragon",available:lifeAvailable) else{return (nil,nil)}
        let spans=policy.spans()
        guard let base=spans.first(where:{$0.start<=second && second<$0.end})?.choice else{return (nil,nil)}
        var chosen=base
        if !staticOnly && motion != .preview {
            let domain:AICompanionDayPolicy.Domain=kind == .earnedToday ? .salary:.countdown
            let special=policy.choose(second:second,spans:spans,domain:domain,consumed:consumed,
                                      salaryEvent:salaryEvent,actualAccrual:salaryEvent != nil)
            chosen=special.action != nil ? special:policy.choose(second:second,spans:spans,domain:.life,
                                                                  consumed:consumed,observedSleepBoundary:observedSleep)
        }
        guard let id=chosen.action,let key=chosen.key,let clip=GPTDaySceneAssets.clip(id) else{return (nil,base.phase)}
        return (.init(id:id,key:motion == .preview ? "preview:"+id:key,once:chosen.mode=="once" || clip.action.playback=="onceThenStill",nextID:chosen.nextAction,explicit:motion == .preview),base.phase)
    }
}
// Bounded local presentation ledger: only the visibly starting App animation
// consumes a stable one-shot key. The Widget uses a separate provider event
// anchor and does not touch the App presentation ledger; explicit previews
// do not mark actual events. No money is stored here.
private enum GPTDayEventLedger {
    private static let defaultsKey="GPTDailySceneConsumed.v1"
    private static let lock=NSLock()
    private static func prefix(_ component:UUID,_ kind:ModuleKind)->String {component.uuidString.lowercased()+"|"+kind.rawValue+"|"}
    static func consumed(_ component:UUID,_ kind:ModuleKind)->Set<String>{
        lock.lock();defer{lock.unlock()}
        let p=prefix(component,kind)
        return Set((UserDefaults.standard.stringArray(forKey:defaultsKey) ?? []).filter{$0.hasPrefix(p)}.map{String($0.dropFirst(p.count))})
    }
    static func consume(_ key:String,component:UUID,kind:ModuleKind)->Bool{
        lock.lock();defer{lock.unlock()}
        let identifier=prefix(component,kind)+key
        var rows=UserDefaults.standard.stringArray(forKey:defaultsKey) ?? []
        guard !rows.contains(identifier) else{return false}
        rows.append(identifier);UserDefaults.standard.set(Array(rows.suffix(2048)),forKey:defaultsKey);return true
    }
}
// App player: stable start, entry once, core loop, exit only on episode change.
// The existing 30s schedule refresh is independent of this foreground clock.
private final class GPTDayPlayer:ObservableObject {
    struct Playing {
        var request:GPTDayRequest;var clip:GPTDaySceneClip;var start:Date
        var exitStart:Date?;var pending:GPTDayRequest?
    }
    struct Sample {let clip:GPTDaySceneClip,index:Int,advance:Bool}
    private struct PayObservation{let day:String,segment:String,allocation:String,revision:UUID,estimate:Decimal,date:Date}
    @Published private(set) var playing:Playing?
    @Published private(set) var evaluated=false
    private var previousPhase:String?,previousScheduleDate:Date?
    private var previousPay:PayObservation?
    private var latest:(WorkReadout?,Date,UUID,UUID,ModuleKind,String?,DesktopPetMotion)?
    private var draftScope=false
    private var draftConsumed=Set<String>()
    private func consumed(_ id:UUID,_ kind:ModuleKind)->Set<String>{draftScope ? draftConsumed:GPTDayEventLedger.consumed(id,kind)}
    private func consume(_ key:String,_ id:UUID,_ kind:ModuleKind)->Bool{
        if draftScope{return draftConsumed.insert(key).inserted}
        return GPTDayEventLedger.consume(key,component:id,kind:kind)
    }
    private func payEvent(_ readout:WorkReadout?,_ now:Date,revision:UUID)->String?{
        guard let readout,readout.salaryEnabled,let reading=readout.reading(at:now),reading.phase == .working,
              let estimate=reading.amount,let row=readout.days.first(where:{$0.date==reading.day.description}),
              row.estimateUnavailable != true,let pay=row.paySegments?.first(where:{
                  let t=now.timeIntervalSince(reading.day.midnight);return Double($0.start*60)<=t && t<Double($0.end*60)
              }),let rate=WorkReadout.number(pay.amount),rate>0 else{previousPay=nil;return nil}
        let segment="\(pay.start)-\(pay.end)",prior=previousPay
        let allocation=(row.paySegments ?? []).map{"\($0.start)-\($0.end):\($0.amount):\($0.isOvertime)"}.joined(separator:"|")
        previousPay=PayObservation(day:row.date,segment:segment,allocation:allocation,revision:revision,estimate:estimate,date:now)
        // Fictional coin cue on a verified positive-rate estimate update; do
        // not infer a payment from amount, or play on a cold-start balance.
        guard let prior,prior.day==row.date,prior.segment==segment,prior.allocation==allocation,prior.revision==revision,now>prior.date,estimate>prior.estimate else{return nil}
        return segment+":"+String(Int(now.timeIntervalSince(reading.day.midnight))/900)
    }
    func update(readout:WorkReadout?,date:Date,instance:UUID,revision:UUID,kind:ModuleKind,explicitID:String?,motion:DesktopPetMotion,draft:Bool=false,visualNow:Date=Date(),observe:Bool=true){
        if draftScope != draft {draftScope=draft;draftConsumed.removeAll();playing=nil;previousPhase=nil;previousScheduleDate=nil;previousPay=nil}
        latest=(readout,date,instance,revision,kind,explicitID,motion)
        let initial=GPTDaySelection.choice(readout:readout,date:date,instance:instance,kind:kind,explicitID:explicitID,motion:motion,staticOnly:true)
        let observedSleep=observe && !draftScope && previousPhase != nil && previousPhase != "sleep" && initial.1=="sleep" &&
            (previousScheduleDate.map{date.timeIntervalSince($0)>0 && date.timeIntervalSince($0)<=120} ?? false)
        let event=observe && !draftScope && kind == .earnedToday && explicitID==nil && motion == .automatic ? payEvent(readout,date,revision:revision):nil
        if observe {previousPhase=initial.1;previousScheduleDate=date}
        let chosen=GPTDaySelection.choice(readout:readout,date:date,instance:instance,kind:kind,explicitID:explicitID,motion:motion,staticOnly:false,
                                         consumed:consumed(instance,kind),salaryEvent:event,observedSleep:observedSleep).0
        request(chosen,at:visualNow);evaluated=true
    }
    private func begin(_ desired:GPTDayRequest?,at time:Date){
        guard let desired,let clip=GPTDaySceneAssets.clip(desired.id),clip.posterData() != nil else {playing=nil;return}
        if desired.once && !desired.explicit,let (_,_,instance,_,kind,_,_)=latest,
           !consume(desired.key,instance,kind){playing=nil;return}
        playing=Playing(request:desired,clip:clip,start:time,exitStart:nil,pending:nil)
        if let next=desired.nextID,let nextClip=GPTDaySceneAssets.clip(next),nextClip.posterData() != nil {
            // No generated fade, blank or return to sitting between 19 and 20.
            let key=desired.key.hasSuffix(":entry") ? String(desired.key.dropLast(6)):desired.key+":sleep"
            request(.init(id:next,key:key,once:false,nextID:nil,explicit:desired.explicit),at:time)
        }else if desired.once && !desired.explicit,let (readout,date,instance,_,kind,explicit,motion)=latest {
            let next=GPTDaySelection.choice(readout:readout,date:date,instance:instance,kind:kind,explicitID:explicit,motion:motion,staticOnly:false,
                                            consumed:consumed(instance,kind)).0
            if next != desired {request(next,at:time)}
        }
    }
    private func request(_ desired:GPTDayRequest?,at time:Date){
        guard var old=playing else{begin(desired,at:time);return}
        if old.request==desired{return}
        if let next=old.request.nextID,next==desired?.id,old.pending?.id==desired?.id{return}
        if old.exitStart != nil {
            if old.pending != desired {old.pending=desired;playing=old};return
        }
        let elapsed=max(0,time.timeIntervalSince(old.start)),clip=old.clip
        let lead=Double(clip.entryFrames)/Double(clip.fps),core=Double(clip.coreFrames)/Double(clip.fps)
        let endCore=old.request.once ? max(elapsed,lead+core):lead+max(1,ceil(max(0,elapsed-lead)/core))*core
        old.exitStart=old.start.addingTimeInterval(endCore);old.pending=desired;playing=old
    }
    func sample(at date:Date)->Sample?{
        guard let p=playing else{return nil}
        let clip=p.clip,elapsed=max(0,date.timeIntervalSince(p.start))
        if let exiting=p.exitStart,date>=exiting {
            let seconds=max(0,date.timeIntervalSince(exiting)),slot=Int(min(Double(Int.max/2),seconds*Double(clip.fps)))
            if slot<clip.exitFrames{return .init(clip:clip,index:clip.entryFrames+clip.coreFrames+slot,advance:false)}
            if let next=p.pending,let n=GPTDaySceneAssets.clip(next.id) {
                return .init(clip:n,index:n.coreIndex(elapsedSeconds:max(0,seconds-Double(clip.exitFrames)/Double(clip.fps)),once:next.once),advance:true)
            }
            return .init(clip:clip,index:clip.terminalCoreIndex,advance:true)
        }
        return .init(clip:clip,index:clip.coreIndex(elapsedSeconds:elapsed,once:p.request.once),advance:false)
    }
    func advance(at date:Date){
        guard let p=playing,let exit=p.exitStart else{return}
        let start=exit.addingTimeInterval(Double(p.clip.exitFrames)/Double(p.clip.fps));guard date>=start else{return}
        // On return from suspension, never catch up a missed historical entry,
        // celebration or salary event. Resolve the current trusted day again.
        if date.timeIntervalSince(start)>0.5,let (readout,_,id,revision,kind,explicit,motion)=latest {
            playing=nil
            update(readout:readout,date:date,instance:id,revision:revision,kind:kind,explicitID:explicit,motion:motion,draft:draftScope,visualNow:date,observe:false)
            return
        }
        begin(p.pending,at:start)
        if playing==nil,p.pending != nil,let (readout,now,id,revision,kind,explicit,motion)=latest {
            update(readout:readout,date:now,instance:id,revision:revision,kind:kind,explicitID:explicit,motion:motion,draft:draftScope,visualNow:date,observe:false)
        }
    }
}
private struct GPTDayView:View {
    let instance:UUID,revision:UUID,kind:ModuleKind,readout:WorkReadout?,mode:RenderMode
    let width:CGFloat,height:CGFloat,ink:Color,date:Date
    @Environment(\.desktopCompanionFramePreview) private var hostFramePreview
    @Environment(\.desktopVisualMotionAllowed) private var allowed
    @Environment(\.desktopPetMotion) private var motion
    @Environment(\.desktopGPTDayAction) private var overrideAction
    @Environment(\.desktopGPTDayDraftPreview) private var draft
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.desktopGPTDayNativeEvent) private var nativeEvent
    @Environment(\.desktopMaterial) private var material
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var app:Bool{mode == .appPreview || hostFramePreview}
    private var active:Bool{app && GPTDaySceneAssets.catalog().values.contains(where:{$0.hasTimeline}) && VisualMotionPermission.permits(allowed:allowed,available:motion != .still,reduced:reduced,lowPower:ProcessInfo.processInfo.isLowPowerModeEnabled,appPreview:true)}
    private var preview:String?{app ? overrideAction:nil}
    @StateObject private var player=GPTDayPlayer()
    private struct UpdateKey:Hashable{let date:Date,revision:UUID,id:String?,motion:DesktopPetMotion,active:Bool,draft:Bool}
    private var key:UpdateKey{.init(date:date,revision:revision,id:preview,motion:motion,active:active,draft:draft)}
    private func artworkFit(_ clip:GPTDaySceneClip)->GPTDayArtworkGeometry{
        GPTDayArtworkGeometry.fit(clip.artworkBounds,width:Double(width),height:Double(height),
                                  topInset:motion.isExplicitPreview ? 12:2)
    }
    private func art(_ image:UIImage,clip:GPTDaySceneClip)->some View{
        let fit=artworkFit(clip)
        return Image(uiImage:image).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor)
            .scaledToFit().frame(width:fit.side,height:fit.side)
            .offset(x:fit.offsetX,y:fit.offsetY).frame(width:width,height:height).clipped()
    }
    private var missing:some View {
        VStack(spacing:3){Text(AICompanionCharacter.gptDragon.title).font(.system(size:11,weight:.semibold));Text("当前时段素材待导入").font(.system(size:9)).multilineTextAlignment(.center)}
            .foregroundStyle(ink.opacity(0.76)).frame(width:width,height:height)
    }
    @ViewBuilder private var still:some View{
        let chosen=GPTDaySelection.choice(readout:readout,date:date,instance:instance,kind:kind,explicitID:preview,motion:motion,staticOnly:true).0
        if let id=chosen?.id,let clip=GPTDaySceneAssets.clip(id),let poster=GPTDaySceneImages.image(clip){art(poster,clip:clip)}else{missing}
    }
    private var validNativeEvent:GPTDayNativeEvent? {
        guard !app,motion == .automatic,let e=nativeEvent,!e.key.isEmpty,e.key.utf8.count<=256,
              e.expires>e.anchor,e.expires.timeIntervalSince(e.anchor)<=10,
              date>=e.anchor,date<e.expires,max(date,Date())<e.expires,
              let readout,let reading=readout.reading(at:e.anchor),
              let row=readout.days.first(where:{$0.date==reading.day.description}) else{return nil}
        let elapsed=e.anchor.timeIntervalSince(reading.day.midnight)
        if e.id=="10" {
            // Do not infer an actual accrual from lifetime or current totals.
            // Only the provider supplies an observed-increase event; also
            // recheck its trusted current positive-paying segment here.
            guard kind == .earnedToday,readout.salaryEnabled,reading.phase == .working,row.estimateUnavailable != true,
                  let segment=row.paySegments?.first(where:{Double($0.start*60)<=elapsed && elapsed<Double($0.end*60)}),
                  let amount=WorkReadout.number(segment.amount),amount>0,
                  e.key.hasPrefix(row.date+":salary:") else{return nil}
        }else {
            let available=GPTDaySceneAssets.available()
            guard let (policy,second)=try? AICompanionDayPolicy.from(readout:readout,now:e.anchor,componentID:instance,role:"gptDragon",available:available) else{return nil}
            let spans=policy.spans()
            let choice=policy.choose(second:second,spans:spans,domain:.life,observedSleepBoundary:e.id=="19")
            guard choice.action==e.id,choice.mode=="once",choice.key==e.key else{return nil}
            let boundary:Int
            switch e.id {
            case "01":guard let first=row.shifts.first else{return nil};boundary=max(0,first.start-15)*60
            case "12":guard let last=row.shifts.last else{return nil};boundary=last.end*60
            case "18":boundary=23*3600+25*60
            case "19":
                // Bedtime can be delayed by an actual final overtime shift.
                // Accept only the first true non-sleep -> sleep span after
                // the configured bedtime, never an arbitrary later refresh.
                guard let sleepStart=spans.first(where:{span in
                    span.start>=policy.settings.bedtime*60 && span.choice.phase=="sleep" &&
                    spans.contains(where:{$0.end==span.start && $0.choice.phase != "sleep"})
                }) else{return nil}
                boundary=sleepStart.start
            default:return nil
            }
            guard abs(elapsed-Double(boundary))<0.01 else{return nil}
        }
        return e
    }
    @ViewBuilder private func nativeGlyph(_ font:String,anchor:Date,clip:GPTDaySceneClip)->some View {
        let fit=artworkFit(clip)
        Group {
            if material == .refractive {
                NativePoseGlyph(fontName:font,start:anchor,size:fit.side,pigment:.purple,accented:false)
                    .mask{Color.white}
            }else{
                NativePoseGlyph(fontName:font,start:anchor,size:fit.side,pigment:.primary,accented:true)
            }
        }.offset(x:fit.offsetX,y:fit.offsetY).frame(width:width,height:height).clipped()
    }
    @ViewBuilder private var desktop:some View {
        let chosen=GPTDaySelection.choice(readout:readout,date:date,instance:instance,kind:kind,explicitID:nil,motion:motion,staticOnly:true).0
        let permits=VisualMotionPermission.permits(allowed:allowed,available:motion != .still,
                                              reduced:reduced,lowPower:ProcessInfo.processInfo.isLowPowerModeEnabled,appPreview:false) && renderingMode == .fullColor
        if permits,let event=validNativeEvent,let clip=GPTDaySceneAssets.clip(event.id),clip.posterData() != nil,
           let font=GPTDayNativeFonts.readyOnce(event.id) {
            // Crucially, never use Date() as an entrance anchor. If WidgetKit
            // delivers a precomputed event late, the native date formatter
            // advances directly to the elapsed frame or its terminal/sleep.
            nativeGlyph(font,anchor:event.anchor,clip:clip)
        }else {
        // Render the same chosen role, episode and alpha composition. No font
        // is substituted for a different action. Reduce Motion, low power,
        // restricted color rendering, static option or bad font -> poster.
        if let id=chosen?.id,let clip=GPTDaySceneAssets.clip(id),let poster=GPTDaySceneImages.image(clip) {
            if permits,chosen?.once != true,let font=GPTDayNativeFonts.ready(id) {nativeGlyph(font,anchor:nativePetAnchor(date),clip:clip)}
            else{art(poster,clip:clip)}
        }else{missing}
        }
    }
    var body:some View {
        Group {
            if active {
                TimelineView(.animation(minimumInterval:1/24.0)){context in
                    let sample=player.sample(at:context.date)
                    Group {
                        if let sample,let image=GPTDaySceneImages.image(sample.clip,index:sample.index) ?? GPTDaySceneImages.image(sample.clip){art(image,clip:sample.clip)}
                        else if player.evaluated {still}
                        else {Color.clear.frame(width:width,height:height)}
                    }.onChange(of:sample?.advance == true,initial:true){_,due in if due {player.advance(at:context.date)}}
                }.task(id:key){player.update(readout:readout,date:date,instance:instance,revision:revision,kind:kind,explicitID:preview,motion:motion,draft:draft)}
            }else if !app {
                // One native date-text view, not foreground TimelineView.
                desktop
            }else{still}
        }.frame(width:width,height:height).clipped().accessibilityElement(children:.ignore)
            .accessibilityLabel(Text(verbatim:AICompanionCharacter.gptDragon.title))
    }
}

private struct DesktopPetSelectionKey:EnvironmentKey{
    static let defaultValue:ComponentAnimalPreference = .inherit
}
extension EnvironmentValues{
    var desktopPetSelection:ComponentAnimalPreference{get{self[DesktopPetSelectionKey.self]}set{self[DesktopPetSelectionKey.self]=newValue}}
}
private struct CompositionNativeView:View {
    let plan:RenderPlan
    let composition:ResolvedComposition
    let renderedAt:Date
    let mode:RenderMode
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.desktopMaterial) private var material
    @Environment(\.desktopCustomSurface) private var customSurface
    @Environment(\.desktopPetMotion) private var petMotion
    @Environment(\.desktopPetSelection) private var petSelection
    @Environment(\.desktopAICompanion) private var aiCompanion
    @Environment(\.desktopNativeCanvas) private var nativeCanvas
    @Environment(\.desktopArtworkFooterInset) private var footerInset
    private var fullColor:Bool{mode == .appPreview || renderingMode == .fullColor}
    private var foreground:Color{
        fullColor && material == .ordinary ? ThemeColor.foreground(plan.background):.primary
    }
    private func ink(_ m:ResolvedModule)->Color{
        if !fullColor || material != .ordinary{return .primary}
        if let color=m.tint{return ThemeColor.accent(color,on:plan.background)}
        return m.kind == .title || m.kind == .text || m.kind == .date || m.kind == .weekday || m.kind == .clock
            ? foreground:ThemeColor.accent(plan.accent,on:plan.background)
    }
    @ViewBuilder private var surface:some View{
        if fullColor && material == .ordinary{
            ZStack{
                ThemeColor.color(plan.background)
                if !customSurface,let gradient=composition.gradient{
                    // A real local SwiftUI gradient; not a claim of sampling
                    // wallpaper or reproducing the system's material shader.
                    LinearGradient(colors:gradient.map{ThemeColor.color($0)},startPoint:.topLeading,endPoint:.bottomTrailing)
                    // Maintain legibility of arbitrary user color choices.
                    ThemeColor.color(plan.background).opacity(0.42)
                }
            }
        }else{Color.clear}
    }
    var body:some View{
        GeometryReader{g in
            let inset:CGFloat=mode == .appPreview ? 10:CGFloat(CompositionGeometry.desktopInset)
            let w=max(1,g.size.width-2*inset)
            let h=max(1,g.size.height-2*inset)
            if (composition.layout == .petScene || composition.layout == .aiScene),
               let first=composition.modules.first,first.kind.isWork,
               (composition.layout == .aiScene ? composition.modules.count==1:composition.modules.count==2),
               let scene=PetSceneGeometry.fit(width:Double(g.size.width),
                    height:Double(max(1,g.size.height-(nativeCanvas ? footerInset:0))),
                    nativeMotion:nativeCanvas,
                    compactCompanionHeader:first.kind == .earnedToday &&
                        AICompanionSceneEligibility.work(composition,explicit:aiCompanion != nil || plan.appearance?.hasExplicitAICharacter == true) &&
                        (aiCompanion ?? plan.appearance?.character ?? .gptDragon) == .gptDragon){
                let data=scene.data,art=scene.illustration,work=first
                let reading=composition.workReadout?.reading(at:renderedAt)
                let explicit=aiCompanion != nil || plan.appearance?.hasExplicitAICharacter == true
                let useAI=AICompanionSceneEligibility.work(composition,explicit:explicit)
                let role=aiCompanion ?? plan.appearance?.character ?? .gptDragon
                let state=AICompanionScene.selected(phase:reading?.phase,motion:petMotion)
                ZStack(alignment:.topLeading){
                    if useAI {
                        if role == .gptDragon {
                            GPTDayView(instance:plan.instanceID,revision:plan.publicationID,kind:work.kind,readout:composition.workReadout,mode:mode,
                                       width:art.width,height:art.height,ink:ink(work),date:renderedAt)
                                .id(plan.instanceID.uuidString+"|"+work.kind.rawValue).offset(x:art.x,y:art.y)
                        }else{
                            AICompanionSceneView(character:role,scene:state,mode:mode,width:art.width,height:art.height,
                                ink:ink(work),date:renderedAt).offset(x:art.x,y:art.y)
                        }
                    }else if let picture=composition.modules.last {
                        // Unrecognized user illustration remains intact and
                        // stationary, not silently replaced with another role.
                        if let bytes=picture.image,let ui=PosterCache.thumbnail(bytes){
                            Image(uiImage:ui).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
                                .frame(width:art.width,height:art.height).offset(x:art.x,y:art.y)
                        }
                    }
                    WorkdayTile(kind:work.kind,date:renderedAt,readout:composition.workReadout,foreground:foreground,
                                accent:ink(work),width:data.width,height:data.height,scale:1,petStyle:true,
                                compactSalary:!scene.wide && g.size.width<=230)
                        .frame(width:data.width,height:data.height,alignment:scene.wide ? .leading:.topLeading)
                        .shadow(color:material == .ordinary ? .clear:.white.opacity(0.70),radius:1)
                        .shadow(color:material == .ordinary ? .clear:.black.opacity(0.42),radius:1)
                        .clipped().offset(x:data.x,y:data.y)
                    if useAI && petMotion.isExplicitPreview {
                        Text(petMotion.previewLabel).font(.system(size:7)).lineLimit(1).minimumScaleFactor(0.65)
                            .foregroundStyle(foreground.opacity(0.68)).position(x:art.x+art.width/2,y:art.y+6)
                    }
                }.frame(width:g.size.width,height:g.size.height,alignment:.topLeading)
            }else if let metrics=CompositionGeometry.fit(composition,width:Double(w),height:Double(h)){
                VStack(spacing:CGFloat(composition.spacing)){
                    ForEach(metrics.rows.indices,id:\.self){row in
                        let height=CGFloat(metrics.rowHeights[row])
                        HStack(spacing:CGFloat(composition.spacing)){
                            ForEach(metrics.rows[row].map{composition.modules[$0]}){m in
                                NativeModuleView(character:aiCompanion ?? plan.appearance?.character ?? .gptDragon,mode:mode,module:m,date:renderedAt,foreground:foreground,
                                                 accent:ink(m),width:CGFloat(metrics.cellWidth),height:height,workReadout:composition.workReadout)
                                    .frame(width:CGFloat(metrics.cellWidth),height:height)
                                    .clipped()
                            }
                        }.frame(width:w,alignment:.leading)
                    }
                }.frame(width:w,height:h,alignment:.topLeading)
                 .padding(inset)
            }else{
                // Do not silently discard trailing modules in a small widget.
                VStack(spacing:4){
                    Image(systemName:"rectangle.expand.vertical").font(.system(size:16,weight:.medium))
                    Text("这个尺寸放不下全部模块").font(.system(size:12,weight:.medium,design:.rounded))
                    Text("请选择较大尺寸或减少模块").font(.system(size:10,design:.rounded))
                }.foregroundStyle(foreground)
                 .multilineTextAlignment(.center).frame(maxWidth:.infinity,maxHeight:.infinity).padding(8)
            }
        }
        .background{surface}
        .clipShape(RoundedRectangle(cornerRadius:nativeCanvas && mode == .widget ? 0:CGFloat(composition.cornerRadius)))
    }
}

struct NativeRenderView:View {
    @Environment(\.desktopCompanionFramePreview) private var hostFramePreview
    let plan:RenderPlan
    let mode:RenderMode
    var renderedAt:Date?=nil
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.desktopMaterial) private var material
    @Environment(\.desktopCustomSurface) private var customSurface
    @Environment(\.desktopPetMotion) private var petMotion
    @Environment(\.desktopVisualMotionAllowed) private var visualMotionAllowed
    @Environment(\.desktopWeather) private var liveWeather
    @Environment(\.desktopPetSelection) private var petSelection
    @Environment(\.desktopAICompanion) private var aiCompanion
    private var visibleTitle:String{plan.weatherStation?.city ?? plan.title}
    private var visibleMetric:String{plan.weatherStation == nil ? plan.metric:(liveWeather?.temperatureText(at:renderedAt ?? Date()) ?? "暂无实况")}
    private var visibleSubtitle:String{plan.weatherStation == nil ? plan.subtitle:(liveWeather?.conditionText(at:renderedAt ?? Date()) ?? "暂无有效天气")}
    private var visibleFooter:String{plan.weatherStation == nil ? plan.footer:(liveWeather?.status(at:renderedAt ?? Date()) ?? "中央气象台 · 数据待更新")}
    @Environment(\.desktopNativeCanvas) private var nativeCanvas
    @Environment(\.desktopArtworkFooterInset) private var footerInset
    private let anchor=Date(timeIntervalSinceReferenceDate:floor(Date().timeIntervalSinceReferenceDate)-60)
    private var animate:Bool{
        VisualMotionPermission.permits(allowed:visualMotionAllowed,available:plan.animationAvailable,
                                       reduced:reducedMotion,lowPower:ProcessInfo.processInfo.isLowPowerModeEnabled,
                                       appPreview:mode == .appPreview)
    }
    private var foreground:Color {
        if mode == .widget && (material != .ordinary || renderingMode != .fullColor) {return .primary}
        return ThemeColor.foreground(plan.background)
    }
    private var accent:Color {
        if mode == .widget && (material != .ordinary || renderingMode != .fullColor){return .primary}
        return ThemeColor.accent(plan.accent,on:plan.background)
    }
    private func textStack(_ compact:Bool,_ metricSize:CGFloat)->some View{
        VStack(alignment:.leading,spacing:compact ? 2:5){
            Text(visibleTitle).font(.system(size:compact ? 11:13,weight:.medium,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(foreground)
            Text(visibleMetric).font(.system(size:metricSize,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(accent).widgetAccentable()
            if !visibleSubtitle.isEmpty{
                Text(visibleSubtitle).font(.system(size:compact ? 9:12,weight:.medium,design:.rounded))
                    .lineLimit(compact ? 1:2).minimumScaleFactor(0.65).foregroundStyle(foreground.opacity(0.86))
            }
            if (!compact || plan.weatherStation != nil) && !visibleFooter.isEmpty{
                Text(visibleFooter).font(.system(size:9,design:.rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(foreground.opacity(0.68))
            }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .accessibilityElement(children:.combine)
    }
    @ViewBuilder private func graphic(_ size:CGFloat)->some View {
        if plan.kind == .rainWindow,plan.weatherStation != nil,
           (liveWeather?.scene(at:renderedAt ?? Date()) ?? .unknown) != .rain{
            let scene=liveWeather?.scene(at:renderedAt ?? Date()) ?? .unknown
            let symbol:String = {
                switch scene{case .sun:return "sun.max";case .cloud:return "cloud";case .snow:return "snowflake";case .wind:return "wind";case .night:return "moon.stars";case .unknown:return "cloud.questionmark";case .rain:return "cloud.rain"}
            }()
            ZStack{
                Circle().fill(accent.opacity(0.08))
                Image(systemName:symbol).font(.system(size:size*0.38,weight:.light)).foregroundStyle(accent)
            }.frame(width:size*0.78,height:size*0.78).accessibilityLabel(visibleSubtitle)
        }else if let bytes=plan.poster,let image=PosterCache.thumbnail(bytes){
            ZStack {
                RoundedRectangle(cornerRadius:16).fill(ThemeColor.color(plan.accent).opacity(0.08))
                Image(uiImage:image).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFit()
            }.frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:16))
        }else if plan.kind == .rainWindow,let first=plan.frames.first{
            if animate && mode == .appPreview && plan.frames.count==16 {
                TimelineView(.animation(minimumInterval:0.125)){context in
                    let tick=Int(floor(context.date.timeIntervalSinceReferenceDate*8))
                    let index=(tick%16+16)%16
                    RainWindowFrame(frame:plan.frames[index],size:size)
                }
            } else if animate && mode == .widget && plan.frames.count==16{
                WidgetRainSequence(frames:plan.frames,size:size,anchor:anchor)
            } else {
                RainWindowFrame(frame:first,size:size)
            }
        }else{
            ZStack{
                Circle().fill(accent.opacity(0.09))
                Circle().trim(from:0.08,to:0.82).stroke(accent.opacity(0.45),style:StrokeStyle(lineWidth:2,lineCap:.round)).rotationEffect(.degrees(-90))
                Image(systemName:"sparkle").font(.system(size:size*0.30,weight:.light)).foregroundStyle(accent.opacity(0.85))
            }.frame(width:size*0.78,height:size*0.78)
        }
    }
    // Full-scene layout for the approved picture-book artwork. Tall/small
    // scenes and panoramic scenes have different text-safe areas; always
    // preserve source proportions. The widget's system tint/vibrant modes
    // use the simpler, adaptive composition rather than simulating glass.
    private func posterText(_ fg:Color,_ ac:Color,metricSize:CGFloat,small:Bool,detail:Bool)->some View{
        VStack(alignment:.leading,spacing:small ? 2:4){
            Text(visibleTitle).font(.system(size:small ? 10:13,weight:.medium,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.67).foregroundStyle(fg.opacity(0.91))
            Text(visibleMetric).font(.system(size:metricSize,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.43).foregroundStyle(ac).widgetAccentable()
            if (detail || plan.weatherStation != nil) && !visibleSubtitle.isEmpty {
                Text(visibleSubtitle).font(.system(size:small ? 9:11,weight:.medium,design:.rounded))
                    .lineLimit(1).minimumScaleFactor(0.66).foregroundStyle(fg.opacity(0.88))
            }
                    if plan.weatherStation != nil && !visibleFooter.isEmpty{
                Text(visibleFooter).font(.system(size:small ? 7:9)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(fg.opacity(0.70))
            }
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
    private var legacyPet:NativePetSpecies? {NativePetSpecies.legacyPoster(plan.poster)}
    private var legacyReplacement:UIImage?{
        NativeCompanionImages.load(NativeCompanionCatalog.legacyReplacement(
            poster:plan.poster,requested:petSelection.species ?? plan.appearance?.animal.species))
    }
    private var contextualLegacyAction:NativePetAction?{
        guard let pet=legacyPet else{return nil}
        if legacyReplacement != nil,let chosen=petSelection.species ?? plan.appearance?.animal.species {
            return chosen.replacementAction(original:pet,title:plan.title,metric:plan.metric,subtitle:plan.subtitle,at:renderedAt ?? Date(),weather:liveWeather)
        }
        if pet == .otter && plan.weatherStation==nil{
            return pet.legacyAction(title:plan.title,metric:plan.metric,subtitle:plan.subtitle) ?? .otterUnknown
        }
        return pet.stateAction(title:plan.title,metric:plan.metric,subtitle:plan.subtitle,at:renderedAt ?? Date(),weather:liveWeather)
    }
    private var selectedRainLevel:WeatherRainLevel{
        if plan.weatherStation != nil{return liveWeather?.rainLevel(at:renderedAt ?? Date()) ?? .none}
        return WeatherRainLevel(rawValue:plan.intensity) ?? .medium
    }
    private var activeLegacyAction:NativePetAction?{
        guard mode == .widget,petMotion != .still,let pet=legacyPet else{return nil}
        let chosen=(petSelection.species ?? plan.appearance?.animal.species) ?? pet
        if petMotion == .attentionPreview { return (chosen == pet || legacyReplacement != nil) ? chosen.explicitAttentionPreview:nil }
        let fallback=legacyReplacement == nil ? pet.neutralStillAction:chosen.explicitLegacyScenePreview(original:pet,at:renderedAt ?? Date())
        let action=petMotion == .preview ? (legacyReplacement == nil ? (contextualLegacyAction ?? fallback):(fallback ?? contextualLegacyAction)):contextualLegacyAction
        return action?.hasMotionGlyph == true ? action:nil
    }
    private var activeLegacyPet:NativePetSpecies?{activeLegacyAction?.species}
    private var hasAlternativeSurface:Bool {legacyReplacement != nil || (mode == .widget && (material != .ordinary || customSurface || contextualLegacyAction != nil || activeLegacyAction != nil || plan.weatherStation != nil))}
    private var separatedAnimal:UIImage? {
        guard hasAlternativeSurface else{return nil}
        if let replacement=legacyReplacement{return replacement}
        if let pet=legacyPet,let action=contextualLegacyAction ?? pet.neutralStillAction,let still=NativeMotionFonts.still(action){return still}
        // An editable built-in may now contain an arbitrary user-selected
        // image. Only legacy, read-only identities may imply a fixed asset.
        guard !BuiltinCatalog.isFeaturedPackage(plan.packageID),let name=BuiltinCatalog.foregroundAsset(plan.packageID),
              let url=Bundle.main.url(forResource:name,withExtension:"png")
        else{return nil}
        return UIImage(contentsOfFile:url.path)
    }
    @ViewBuilder private func separatedArt(_ image:UIImage,side:CGFloat)->some View {
        let staticImage=separatedAnimal ?? image
        if let action=activeLegacyAction {
            NativePetMotionView(action:action,size:side,anchor:nativePetAnchor(renderedAt ?? Date()),fallback:staticImage).environment(\.desktopRainLevel,selectedRainLevel)
        }else{
            Image(uiImage:staticImage).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor)
                .scaledToFit().frame(width:side,height:side)
        }
    }
    // Recognized original cards use the widget's actual physical canvas.
    // Unknown poster formats keep the prior content margins and layout.
    private func knownPosterScene(_ image:UIImage,species:NativePetSpecies,width:CGFloat,height:CGFloat)->some View{
        let wide=width>=height*1.38
        let panoramic=image.size.width>image.size.height*1.4
        let inset:CGFloat=wide ? 13:10
        let textTop:CGFloat=wide ? 13:5
        let footer=max(8,footerInset)
        let header=plan.weatherStation != nil && !wide ? min(67,max(56,height*0.36)):min(51,max(43,height*0.25)+(petMotion.isExplicitPreview ? 6:0))
        let textWidth=wide ? width*0.45-inset:width-2*inset
        let action=activeLegacyAction ?? contextualLegacyAction ?? species.neutralStillAction
        let play=activeLegacyAction != nil
        let bg=material == .ordinary ? ThemeColor.color(plan.background):.clear
        let fg=foreground,ac=accent
        let text=posterText(fg,ac,metricSize:wide ? 29:22,small:!wide,detail:wide)
            .shadow(color:material == .ordinary ? .clear:.white.opacity(0.55),radius:1)
            .shadow(color:material == .ordinary ? .clear:.black.opacity(0.35),radius:1)
        let canvas=CGSize(width:width,height:height)
        let split=wide ? width*0.46:0
        let artRegion=wide ? CGSize(width:width-split,height:height):CGSize(width:width,height:max(1,height-header))
        return ZStack(alignment:.topLeading){
            bg
            if let active=activeLegacyAction,let replacement=legacyReplacement {
                NativePetStageView(action:active,canvas:canvas,region:artRegion,bottomInset:footer,anchor:nativePetAnchor(renderedAt ?? Date()),fallback:replacement,play:true)
                    .environment(\.desktopRainLevel,petMotion == .preview && active == .penguinRain && selectedRainLevel == .none ? .medium:selectedRainLevel).offset(x:split,y:wide ? 0:header)
            }else if let replacement=legacyReplacement{
                // The recognized poster keeps its text/data and native
                // text-safe region; a cross-theme companion is a neutral
                // transparent still rather than an incompatible weather pose.
                let side=min(artRegion.width*0.96,max(1,artRegion.height-footer))
                Image(uiImage:replacement).renderingMode(.original).resizable()
                    .widgetAccentedRenderingMode(.fullColor).scaledToFit()
                    .frame(width:side,height:side)
                    .position(x:split+artRegion.width/2,y:(wide ? 0:header)+artRegion.height-footer-side/2)
            }else if hasAlternativeSurface,let action {
                NativePetStageView(action:action,canvas:canvas,region:artRegion,
                                   bottomInset:footer,anchor:nativePetAnchor(renderedAt ?? Date()),
                                   fallback:separatedAnimal ?? image,play:play)
                    .environment(\.desktopRainLevel,selectedRainLevel)
                    .offset(x:split,y:wide ? 0:header)
            }else{
                // Full original poster behind editable text. Square-scene
                // medium cards retain their full square artwork with a
                // color-matched extension instead of cropping off the head.
                if wide && !panoramic{
                    Image(uiImage:image).resizable().scaledToFill()
                        .frame(width:height,height:height).clipped()
                        .position(x:width-height/2,y:height/2)
                    LinearGradient(stops:[.init(color:bg,location:0),.init(color:bg,location:0.38),
                                          .init(color:bg.opacity(0.25),location:0.50),.init(color:.clear,location:0.68)],
                                   startPoint:.leading,endPoint:.trailing)
                }else{
                    Image(uiImage:image).resizable().scaledToFill()
                        .frame(width:width,height:height,alignment:panoramic && !wide ? .trailing:.bottomTrailing).clipped()
                    LinearGradient(stops:[.init(color:bg.opacity(0.58),location:0),
                                           .init(color:bg.opacity(0.13),location:0.32),.init(color:.clear,location:0.55)],
                                   startPoint:wide ? .leading:.top,endPoint:wide ? .trailing:.bottom)
                }
            }
            VStack(alignment:.leading,spacing:1){
                text
                if mode == .widget && petMotion.isExplicitPreview && (play || petMotion == .attentionPreview) {
                    Text(play ? petMotion.previewLabel:"此动作暂未适配").font(.system(size:8)).foregroundStyle(fg.opacity(0.74))
                }
            }.frame(width:max(1,textWidth),height:wide ? max(1,height-footer-2*inset):max(1,header-textTop),
                    alignment:.topLeading).offset(x:inset,y:textTop)
        }.frame(width:width,height:height,alignment:.topLeading).clipped()
    }
    private func aiCompanionPosterScene(width:CGFloat,height:CGFloat)->some View{
        let wide=width>height*1.35
        let tiny=min(width,height)<170
        let inset:CGFloat=tiny ? 8:13
        let footer=max(0,nativeCanvas ? footerInset:0)
        let textWidth=max(1,wide ? width*0.45-inset:width-2*inset)
        let header=wide ? 0:min(height*0.43,max(49,tiny ? 56:83))
        let x=wide ? width*0.46:0
        let artW=max(1,width-x),artH=max(1,height-header-footer)
        let role=aiCompanion ?? plan.appearance?.character ?? .gptDragon
        let when=renderedAt ?? Date()
        // Legacy editable title/subtitle are not evidence of work status.
        // Only a valid weather readout supplies a rain scene; otherwise idle.
        let scene=AICompanionScene.selected(phase:nil,weather:liveWeather?.scene(at:when),motion:petMotion)
        return ZStack(alignment:.topLeading){
            if material == .ordinary{ThemeColor.color(plan.background)}else{Color.clear}
            AICompanionSceneView(character:role,scene:scene,mode:mode,width:artW,height:artH,ink:foreground,date:when)
                .offset(x:x,y:header)
            posterText(foreground,accent,metricSize:wide ? 29:22,small:tiny,detail:wide)
                .shadow(color:material == .ordinary ? .clear:.white.opacity(0.55),radius:1)
                .shadow(color:material == .ordinary ? .clear:.black.opacity(0.35),radius:1)
                .frame(width:textWidth,height:wide ? max(1,height-footer-2*inset):max(1,header-inset),
                       alignment:.topLeading).offset(x:inset,y:inset)
        }.frame(width:width,height:height,alignment:.topLeading).clipped()
    }
    private func posterScene(_ image:UIImage,width:CGFloat,height:CGFloat)->some View{
        let wide=width>height*1.35
        let panoramic=image.size.width>image.size.height*1.4
        let small=min(width,height)<170
        let inset:CGFloat=small ? 8:14
        let bg=material == .ordinary ? ThemeColor.color(plan.background):.clear
        let fg=foreground
        let ac=accent
        return ZStack(alignment:.topLeading){
            bg
            if hasAlternativeSurface {
                let compact=width<210
                let side=min(height*(compact ? 0.58:0.92),width*(compact ? 0.65:0.44))
                // Never tint/redraw a character or key out live frame pixels.
                let art=separatedArt(image,side:side)
                let text=posterText(fg,ac,metricSize:small ? 23:29,small:small,detail:!compact)
                    .shadow(color:material == .ordinary ? .clear:.white.opacity(0.80),radius:1)
                    .shadow(color:material == .ordinary ? .clear:.black.opacity(0.45),radius:1)
                if compact {
                    VStack(alignment:.leading,spacing:1){
                        text
                        if petMotion.isExplicitPreview,activeLegacyPet != nil {
                            Text("动作预览").font(.system(size:8)).foregroundStyle(fg.opacity(0.70))
                        }
                        Spacer(minLength:0);art.frame(maxWidth:.infinity)
                    }
                        .padding(3).frame(width:width,height:height)
                }else{
                    HStack(spacing:5){
                        VStack(alignment:.leading,spacing:2){
                            text
                            if petMotion.isExplicitPreview,activeLegacyPet != nil{Text(petMotion.previewLabel).font(.system(size:8)).foregroundStyle(fg.opacity(0.70))}
                        };art
                    }.padding(4).frame(width:width,height:height)
                }
            }else if wide == panoramic {
                Image(uiImage:image).resizable().scaledToFill()
                    .frame(width:width,height:height,alignment:.bottomTrailing).clipped()
                // A small color-matched contrast veil only in the text
                // region; this is artwork, not a claimed system material.
                if wide {
                    LinearGradient(stops:[.init(color:bg.opacity(0.58),location:0),.init(color:bg.opacity(0.18),location:0.35),.init(color:.clear,location:0.57)],startPoint:.leading,endPoint:.trailing)
                }else{
                    LinearGradient(stops:[.init(color:bg.opacity(0.52),location:0),.init(color:bg.opacity(0.12),location:0.27),.init(color:.clear,location:0.47)],startPoint:.top,endPoint:.bottom)
                }
                posterText(fg,ac,metricSize:small ? 25:32,small:small,detail:wide || height>=205)
                    .frame(width:max(1,wide ? width*0.46:width-inset*2),alignment:.leading)
                    .padding(inset)
            }else if wide {
                // A square scene in a wide card: show the whole character
                // and a subtle matching background extension, not a crop.
                HStack(spacing:4){
                    posterText(fg,ac,metricSize:small ? 23:29,small:small,detail:true)
                        .padding(.leading,inset).padding(.vertical,inset)
                    Image(uiImage:image).resizable().scaledToFit()
                        .frame(width:height,height:height)
                }.frame(width:width,height:height,alignment:.leading).clipped()
            }else{
                VStack(spacing:0){
                    posterText(fg,ac,metricSize:small ? 23:29,small:small,detail:false)
                        .padding(.horizontal,inset).padding(.top,inset)
                    Spacer(minLength:2)
                    Image(uiImage:image).resizable().scaledToFit()
                        .frame(width:width,height:height*0.50)
                }.frame(width:width,height:height).clipped()
            }
        }.frame(width:width,height:height).clipped()
    }
    var body:some View{
        GeometryReader{g in
            if plan.kind == .composition,let composition=plan.composition{
                if mode == .appPreview || (hostFramePreview && (aiCompanion ?? plan.appearance?.character ?? .gptDragon) == .gptDragon &&
                    AICompanionSceneEligibility.work(composition,explicit:aiCompanion != nil || plan.appearance?.hasExplicitAICharacter == true)){
                    TimelineView(.periodic(from:Date(),by:30)){context in
                        CompositionNativeView(plan:plan,composition:composition,renderedAt:context.date,mode:mode)
                    }
                }else{
                    CompositionNativeView(plan:plan,composition:composition,renderedAt:renderedAt ?? Date(),mode:mode)
                }
            }else if AICompanionSceneEligibility.poster(plan,explicit:aiCompanion != nil || plan.appearance?.hasExplicitAICharacter == true) {
                aiCompanionPosterScene(width:max(1,g.size.width),height:max(1,g.size.height))
                    .clipShape(RoundedRectangle(cornerRadius:mode == .appPreview ? 20:8))
            }else if let bytes=plan.poster,let image=PosterCache.thumbnail(bytes),
               mode == .appPreview || renderingMode == .fullColor || hasAlternativeSurface {
                if mode == .widget,nativeCanvas,let legacyPet {
                    knownPosterScene(image,species:legacyPet,width:max(1,g.size.width),height:max(1,g.size.height))
                }else{
                    posterScene(image,width:max(1,g.size.width),height:max(1,g.size.height))
                        .clipShape(RoundedRectangle(cornerRadius:mode == .appPreview ? 20:8))
                }
            }else{
                let wide=g.size.width>210 && g.size.width>=g.size.height*1.35
                let padding:CGFloat=mode == .appPreview ? 13:2
                let w=max(1,g.size.width-2*padding),h=max(1,g.size.height-2*padding)
                let cap:CGFloat=mode == .widget ? 106:152
                let size=wide ? max(30,min(cap,h,w*0.43)):max(28,min(cap,w*0.65,h*0.52))
                Group{
                    if wide{
                        HStack(spacing:8){textStack(h<88,h<88 ? 22:32);graphic(size)}
                    }else{
                        VStack(alignment:.leading,spacing:3){
                            textStack(h<145,h<145 ? 23:34)
                            Spacer(minLength:1)
                            HStack{Spacer(minLength:0);graphic(size);Spacer(minLength:0)}
                        }
                    }
                }
                .padding(padding)
                .frame(width:g.size.width,height:g.size.height,alignment:.center)
                .background {
                    if mode == .appPreview{
                        RoundedRectangle(cornerRadius:20).fill(ThemeColor.color(plan.background))
                    }
                }
            }
        }.clipped()
    }
}
