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
// Host samples preserve desktop geometry; only the V2 playback backend differs.
private struct LivingPetAppPreviewKey:EnvironmentKey {static let defaultValue=false}
private struct DesktopNativeCanvasKey:EnvironmentKey {static let defaultValue=false}
private struct DesktopArtworkFooterKey:EnvironmentKey {static let defaultValue:CGFloat=0}
extension EnvironmentValues {
    var desktopMaterial:DesktopMaterial {get {self[DesktopMaterialKey.self]} set {self[DesktopMaterialKey.self]=newValue}}
    var desktopCustomSurface:Bool {get {self[DesktopCustomSurfaceKey.self]} set {self[DesktopCustomSurfaceKey.self]=newValue}}
    var desktopPetMotion:DesktopPetMotion {get {self[DesktopPetMotionKey.self]} set {self[DesktopPetMotionKey.self]=newValue}}
    var desktopVisualMotionAllowed:Bool {get {self[DesktopVisualMotionAllowedKey.self]} set {self[DesktopVisualMotionAllowedKey.self]=newValue}}
    var livingPetAppPreview:Bool {get {self[LivingPetAppPreviewKey.self]} set {self[LivingPetAppPreviewKey.self]=newValue}}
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
    // V2 faces use a different reserved name and exact checked resource.
    // Merely finding an old PetPose face or App frames cannot enable a
    // native animation. CoreText must register the expected color face.
    static func readyLiving(_ clip:LivingPetLoadedEpisode,surface:LivingPetEpisodeSurface)->Bool{
        guard let native=clip.record.native else{return false}
        let descriptor=native.font(surface)
        guard descriptor.postScriptName==clip.record.expectedFontName(surface),let url=clip.fontURL(surface) else{return false}
        let cacheKey=descriptor.postScriptName+"|"+descriptor.sha256
        lock.lock();defer{lock.unlock()}
        if let value=tested[cacheKey]{return value}
        _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
        let face=CTFontCreateWithName(descriptor.postScriptName as CFString,18,nil)
        let valid=(CTFontCopyPostScriptName(face) as String)==descriptor.postScriptName &&
                  CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs)
        tested[cacheKey]=valid
        return valid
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
            if let image=module.image.flatMap({PosterCache.thumbnail($0)}){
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


// Checked static foreground for a versioned v2 role. Crop only the audited
// transparent allocation; never reshape a limb or use the legacy poster as
// fallback. Both App and Widget use this exact content-fit image loader.
enum LivingPetStaticImages {
    private static let cache:NSCache<NSString,UIImage>={
        let c=NSCache<NSString,UIImage>();c.totalCostLimit=4*1024*1024;c.countLimit=4;return c
    }()
    static func image(_ role:LivingPetRole)->UIImage?{
        guard let asset=LivingPetStaticCatalog.asset(role:role) else{return nil}
        let key=asset.sha256 as NSString
        if let cached=cache.object(forKey:key){return cached}
        guard let bytes=LivingPetStaticCatalog.data(role:role),let image=UIImage(data:bytes),let cg=image.cgImage,
              cg.width==asset.width,cg.height==asset.height,asset.left>=0,asset.top>=0,
              asset.right<=cg.width,asset.bottom<=cg.height,asset.right>asset.left,asset.bottom>asset.top,
              let crop=cg.cropping(to:CGRect(x:CGFloat(asset.left),y:CGFloat(asset.top),
                                             width:CGFloat(asset.right-asset.left),height:CGFloat(asset.bottom-asset.top))) else{return nil}
        let foreground=UIImage(cgImage:crop,scale:1,orientation:.up)
        cache.setObject(foreground,forKey:key,cost:crop.bytesPerRow*crop.height)
        return foreground
    }
}

private enum LivingPetEpisodeImages {
    private static let cache:NSCache<NSString,UIImage>={
        let c=NSCache<NSString,UIImage>();c.totalCostLimit=12*1024*1024;c.countLimit=12;return c
    }()
    static func image(clip:LivingPetLoadedEpisode,index:Int,surface:LivingPetEpisodeSurface)->UIImage?{
        guard clip.record.frames.indices.contains(index) else{return nil}
        let key=clip.record.frames[index].sha(surface) as NSString
        if let cached=cache.object(forKey:key){return cached}
        guard let data=clip.png(index:index,surface:surface),let image=UIImage(data:data),let cg=image.cgImage,
              cg.width==clip.record.canvas,cg.height==clip.record.canvas else{return nil}
        cache.setObject(image,forKey:key,cost:cg.bytesPerRow*cg.height)
        return image
    }
}

private struct LivingPetAppEpisodeView:View {
    let clip:LivingPetLoadedEpisode,presentation:LivingPetPresentation,surface:LivingPetEpisodeSurface
    let width:CGFloat,height:CGFloat
    let still:UIImage
    @State private var enteredAt=Date()
    @State private var finished=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.desktopVisualMotionAllowed) private var visualAllowed
    private var permitsFrames:Bool{
        presentation.episode.playback.isAnimated && visualAllowed && !reduceMotion &&
            !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body:some View{
        if !permitsFrames {
            Image(uiImage:still).renderingMode(.original).resizable().scaledToFit()
                .frame(width:width,height:height,alignment:.bottom)
                .transaction{tx in tx.animation=nil;tx.disablesAnimations=true}
        }else{
            // This schedule is App only; 30 Hz is a presentation opportunity,
            // not a promise of 30 distinct poses. Every frame is a reviewed full
            // composition: a source pose or a separately authored rain slot.
            TimelineView(.animation(minimumInterval:clip.record.eyeBlink == nil ? 1.0/30:1.0/60,paused:finished)){ context in
                let start=clip.record.mode == .oneShotThenStill ? enteredAt:
                    LivingPetEpisodeClock.nextBoundary(componentID:presentation.componentID,scene:presentation.scene,after:presentation.renderedAt)
                        .addingTimeInterval(-LivingPetEpisodeClock.period)
                let index=LivingPetEpisodeFrameClock.frameIndex(record:clip.record,elapsed:context.date.timeIntervalSince(start),
                                                                motionAllowed:permitsFrames)
                let frame=LivingPetEpisodeImages.image(clip:clip,index:index,surface:surface) ?? still
                Image(uiImage:frame).renderingMode(.original).resizable().scaledToFit()
                    .frame(width:width,height:height,alignment:.bottom)
                    .onChange(of:index){_,newIndex in
                        if clip.record.mode == .oneShotThenStill && newIndex==clip.record.frames.count-1{finished=true}
                    }
            }
        }
    }
}

private struct LivingPetSceneForeground:View {
    let presentation:LivingPetPresentation
    let width:CGFloat,height:CGFloat,bottomInset:CGFloat
    let mode:RenderMode
    @Environment(\.desktopMaterial) private var material
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.desktopVisualMotionAllowed) private var visualMotionAllowed
    @Environment(\.livingPetAppPreview) private var hostLivingPreview
    private var livingAppPlayback:Bool{mode == .appPreview || hostLivingPreview}

    private var clip:LivingPetLoadedEpisode?{
        guard let key=presentation.episode.asset,key.role==presentation.role,key.sceneMatched else{return nil}
        return LivingPetEpisodeAssetCatalog.shippedFor(key.role,backend:livingAppPlayback ? .app:.widget).clip(for:key)
    }
    @ViewBuilder private func episode(_ clip:LivingPetLoadedEpisode,still:UIImage,width:CGFloat,height:CGFloat,
                                      surface:LivingPetEpisodeSurface)->some View{
        let play=presentation.episode.playback.isAnimated && visualMotionAllowed && !reduceMotion &&
            (!livingAppPlayback || !UIAccessibility.isReduceMotionEnabled) &&
            !ProcessInfo.processInfo.isLowPowerModeEnabled
        if play && livingAppPlayback {
            LivingPetAppEpisodeView(clip:clip,presentation:presentation,surface:surface,width:width,height:height,still:still)
                .id(presentation.componentID.uuidString+"|"+clip.key.path+"|"+String(presentation.storyBucket))
        }else if play && !livingAppPlayback && mode == .widget && presentation.episode.playback == .motion &&
                  renderingMode == .fullColor && clip.record.permitsNative(material) &&
                  NativeMotionFonts.readyLiving(clip,surface:surface),let font=clip.record.native?.font(surface) {
            // The native path is the existing system-updated color glyph,
            // not an App animation schedule or background WidgetKit timer.
            // Only a separately device-reviewed 2s loop is eligible.
            let side=max(1,min(width,height,240))
            let anchor=LivingPetEpisodeFrameClock.nativeAnchor(componentID:presentation.componentID,key:clip.key,at:presentation.renderedAt)
            Group {
                if material == .refractive {
                    NativePoseGlyph(fontName:font.postScriptName,start:anchor,size:side,pigment:.purple,accented:false)
                        .mask{Color.white}
                }else{
                    NativePoseGlyph(fontName:font.postScriptName,start:anchor,size:side,pigment:.primary,accented:true)
                }
            }.frame(width:width,height:height,alignment:.bottom)
        }else{
            Image(uiImage:still).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor)
                .scaledToFit().frame(width:width,height:height,alignment:.bottom)
        }
    }
    var body:some View{
        let margin=max(3,min(width,height)*0.035)
        let w=max(1,width-2*margin),h=max(1,height-bottomInset-margin)
        // System-accented/tinted ordinary widgets must not paint a baked
        // full-color room; use the paired transparent approved still.
        let surface:LivingPetEpisodeSurface=mode == .widget && renderingMode != .fullColor
            ? .foreground:LivingPetEpisodeSurface.forMaterial(material)
        let selected=clip
        let episodeStill=selected.flatMap{LivingPetEpisodeImages.image(clip:$0,index:$0.record.stillIndex,surface:surface)}
        let checked=LivingPetStaticImages.image(presentation.role)
        Group{
            if let selected,let episodeStill{
                episode(selected,still:episodeStill,width:w,height:h,surface:surface)
            }else if let image=checked{
                Image(uiImage:image).renderingMode(.original).resizable()
                    .widgetAccentedRenderingMode(.fullColor).scaledToFit()
                    .frame(width:w,height:h,alignment:.bottom)
            }else{
                Image(systemName:"pawprint").font(.system(size:max(12,min(w,h)*0.24),weight:.light))
                    .foregroundStyle(.secondary)
                    .frame(width:w,height:h,alignment:.center)
            }
        }
        .frame(width:width,height:max(1,height-bottomInset),alignment:.bottom)
        .frame(width:width,height:height,alignment:.top).clipped()
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text(verbatim:presentation.role.label+(checked == nil && episodeStill == nil ? " · 素材暂不可用":" · 伙伴")))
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
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.desktopVisualMotionAllowed) private var visualMotionAllowed
    @Environment(\.livingPetAppPreview) private var hostLivingPreview
    private var livingAppPlayback:Bool{mode == .appPreview || hostLivingPreview}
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
            if composition.layout == .petScene,composition.modules.count==2,
               let scene=PetSceneGeometry.fit(width:Double(g.size.width),
                    height:Double(max(1,g.size.height-(nativeCanvas ? footerInset:0))),
                    nativeMotion:nativeCanvas){
                let data=scene.data,art=scene.illustration,work=composition.modules[0],picture=composition.modules[1]
                let effective=ComponentAnimalPreference.effective(selection:petSelection,stored:plan.appearance?.animal)
                let livingAvailable=effective.livingRole.map{role in
                    LivingPetEpisodeAssetCatalog.shippedFor(role,backend:livingAppPlayback ? .app:.widget)
                        .availability(backend:livingAppPlayback ? .app:.widget,material:material,nativeAllowed:renderingMode == .fullColor)
                } ?? .pending
                let lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled
                let living=LivingPetPresentation.resolve(plan:plan,selection:petSelection,at:renderedAt,motion:petMotion,
                        visualAllowed:visualMotionAllowed && !lowPower,reduceMotion:reducedMotion,
                        lowPower:lowPower,appPreview:livingAppPlayback,availability:livingAvailable)
                let chosen=effective.species
                let artChoice=NativeCompanionCatalog.choice(image:picture.image,requested:chosen)
                let replacement=NativeCompanionImages.load(artChoice.replacement)
                let hour=CivilDay.calendar.component(.hour,from:renderedAt)
                let semanticState=LivingPetSceneState.work(kind:work.kind,readout:composition.workReadout,at:renderedAt)
                // Never fall back to old art but animate a different animal.
                // Only exact plush imagery supports the original native motions.
                // Keep v1 visible until separately approved v2 art is available.
                let known=artChoice.replacement == nil || replacement != nil ? artChoice.motionSpecies:nil
                let action=known.flatMap{species in semanticState.flatMap{LivingPetBehaviorResolver.legacyAction(species:species,state:$0)}}
                let motionAction=mode == .widget && living == nil && effective.livingRole == nil
                    ? petMotion.selectedAction(species:known,scene:known?.explicitScenePreview(kind:work.kind,at:renderedAt,phase:semanticState?.legacyPhase),automatic:action):nil
                ZStack(alignment:.topLeading){
                    if let living {
                        LivingPetSceneForeground(presentation:living,width:art.width,height:art.height,bottomInset:3,mode:mode)
                            .offset(x:art.x,y:art.y)
                    }else{
                        PetSceneIllustration(module:picture,kind:work.kind,ink:ink(work),night:hour<6 || hour>=19,
                                             animalLabel:plan.title.isEmpty ? "伙伴插画":plan.title,width:art.width,height:art.height,
                                             motionAction:motionAction,motionCanvas:g.size,motionAnchor:nativePetAnchor(renderedAt),replacementImage:replacement)
                            .offset(x:art.x,y:art.y)
                    }
                    WorkdayTile(kind:work.kind,date:renderedAt,readout:composition.workReadout,foreground:foreground,
                                accent:ink(work),width:data.width,height:data.height,scale:1,petStyle:true,
                                compactSalary:!scene.wide && g.size.width<=230)
                        .frame(width:data.width,height:data.height,alignment:scene.wide ? .leading:.topLeading)
                        .shadow(color:material == .ordinary ? .clear:.white.opacity(0.70),radius:1)
                        .shadow(color:material == .ordinary ? .clear:.black.opacity(0.42),radius:1)
                        .clipped().offset(x:data.x,y:data.y)
                    if living == nil && mode == .widget && petMotion.isExplicitPreview && (motionAction != nil || petMotion == .attentionPreview) { Text(motionAction == nil ? "此动作暂未适配":petMotion.previewLabel).font(.system(size:7)).lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(foreground.opacity(0.68)).position(x:art.x+art.width/2,y:art.y+6) }
                }.frame(width:g.size.width,height:g.size.height,alignment:.topLeading)
            }else if let metrics=CompositionGeometry.fit(composition,width:Double(w),height:Double(h)){
                VStack(spacing:CGFloat(composition.spacing)){
                    ForEach(metrics.rows.indices,id:\.self){row in
                        let height=CGFloat(metrics.rowHeights[row])
                        HStack(spacing:CGFloat(composition.spacing)){
                            ForEach(metrics.rows[row].map{composition.modules[$0]}){m in
                                NativeModuleView(module:m,date:renderedAt,foreground:foreground,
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
    let plan:RenderPlan
    let mode:RenderMode
    var renderedAt:Date?=nil
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.desktopMaterial) private var material
    @Environment(\.desktopCustomSurface) private var customSurface
    @Environment(\.desktopPetMotion) private var petMotion
    @Environment(\.desktopVisualMotionAllowed) private var visualMotionAllowed
    @Environment(\.livingPetAppPreview) private var hostLivingPreview
    private var livingAppPlayback:Bool{mode == .appPreview || hostLivingPreview}
    @Environment(\.desktopWeather) private var liveWeather
    @Environment(\.desktopPetSelection) private var petSelection
    private var matchingWeather:WeatherReadout?{
        guard let station=plan.weatherStation,let liveWeather,liveWeather.station.code==station.code else{return nil}
        return liveWeather
    }
    private var visibleTitle:String{plan.weatherStation?.city ?? plan.title}
    private var visibleMetric:String{plan.weatherStation == nil ? plan.metric:(matchingWeather?.temperatureText(at:renderedAt ?? Date()) ?? "暂无实况")}
    private var visibleSubtitle:String{plan.weatherStation == nil ? plan.subtitle:(matchingWeather?.conditionText(at:renderedAt ?? Date()) ?? "暂无有效天气")}
    private var visibleFooter:String{plan.weatherStation == nil ? plan.footer:(matchingWeather?.status(at:renderedAt ?? Date()) ?? "中央气象台 · 数据待更新")}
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
    private var effectiveAnimal:ComponentAnimalPreference {
        .effective(selection:petSelection,stored:plan.appearance?.animal)
    }
    private var livingPresentation:LivingPetPresentation?{livingPresentation(at:renderedAt ?? Date())}
    private func livingPresentation(at date:Date)->LivingPetPresentation?{
        guard let role=effectiveAnimal.livingRole else{return nil}
        let available=LivingPetEpisodeAssetCatalog.shippedFor(role,backend:livingAppPlayback ? .app:.widget)
                            .availability(backend:livingAppPlayback ? .app:.widget,
                            material:material,nativeAllowed:renderingMode == .fullColor)
        let lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled
        return LivingPetPresentation.resolve(plan:plan,selection:petSelection,at:date,weather:liveWeather,
                       motion:petMotion,visualAllowed:visualMotionAllowed && !lowPower,reduceMotion:reducedMotion,
                       lowPower:lowPower,appPreview:livingAppPlayback,availability:available)
    }
    private var legacyPet:NativePetSpecies? {NativePetSpecies.legacyPoster(plan.poster)}
    private var legacyReplacement:UIImage?{
        NativeCompanionImages.load(NativeCompanionCatalog.legacyReplacement(
            poster:plan.poster,requested:effectiveAnimal.species))
    }
    private var contextualLegacyAction:NativePetAction?{
        guard effectiveAnimal.livingRole == nil,let pet=legacyPet else{return nil}
        if legacyReplacement != nil,let chosen=effectiveAnimal.species {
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
        guard effectiveAnimal.livingRole == nil,mode == .widget,petMotion != .still,let pet=legacyPet else{return nil}
        let chosen=effectiveAnimal.species ?? pet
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

    // The legacy weather poster contains an inseparable otter/background.
    // Explicit v2 rendering never draws it. Weather text retains the real
    // chosen city, measurement/forecast and freshness; the approved animal
    // is a transparent static foreground. Ordinary color and native glass
    // remain separate surfaces (no simulated wallpaper or animated rain).
    private func livingWeatherScene(_ living:LivingPetPresentation,width:CGFloat,height:CGFloat)->some View{
        let wide=width>=height*1.38
        let inset:CGFloat=wide ? 13:10
        let textTop:CGFloat=wide ? 13:5
        let bottom=max(8,footerInset)
        let header=min(67,max(56,height*0.36))
        let split=wide ? width*0.46:0
        let textWidth=max(1,wide ? width*0.45-inset:width-2*inset)
        let artWidth=max(1,wide ? width-split:width)
        let artHeight=max(1,wide ? height:height-header)
        let fg=foreground,ac=accent
        return ZStack(alignment:.topLeading){
            material == .ordinary && (mode == .appPreview || renderingMode == .fullColor)
                ? ThemeColor.color(plan.background):Color.clear
            LivingPetSceneForeground(presentation:living,width:artWidth,height:artHeight,bottomInset:bottom,mode:mode)
                .offset(x:split,y:wide ? 0:header)
            posterText(fg,ac,metricSize:wide ? 29:22,small:!wide,detail:wide)
                .shadow(color:material == .ordinary ? .clear:.white.opacity(0.55),radius:1)
                .shadow(color:material == .ordinary ? .clear:.black.opacity(0.35),radius:1)
                .frame(width:textWidth,height:wide ? max(1,height-bottom-2*inset):max(1,header-textTop),alignment:.topLeading)
                .offset(x:inset,y:textTop)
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
                if mode == .appPreview || (hostLivingPreview && effectiveAnimal.livingRole != nil && LivingPetSceneEligibility.scene(for:plan) != nil){
                    TimelineView(.periodic(from:Date(),by:30)){context in
                        CompositionNativeView(plan:plan,composition:composition,renderedAt:context.date,mode:mode)
                    }
                }else{
                    CompositionNativeView(plan:plan,composition:composition,renderedAt:renderedAt ?? Date(),mode:mode)
                }
            }else if let living=livingPresentation,living.scene == .weather{
                if livingAppPlayback && visualMotionAllowed && living.episode.rotationEnabled{
                    // Low-frequency App-only scene selection; actual frames
                    // are rendered by the inner App animation schedule.
                    TimelineView(.periodic(from:Date(),by:30)){context in
                        let refreshed=livingPresentation(at:context.date) ?? living
                        livingWeatherScene(refreshed,width:max(1,g.size.width),height:max(1,g.size.height))
                            .clipShape(RoundedRectangle(cornerRadius:mode == .appPreview ? 20:(nativeCanvas ? 0:8)))
                    }
                }else{
                    livingWeatherScene(living,width:max(1,g.size.width),height:max(1,g.size.height))
                        .clipShape(RoundedRectangle(cornerRadius:mode == .appPreview ? 20:(nativeCanvas ? 0:8)))
                }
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
