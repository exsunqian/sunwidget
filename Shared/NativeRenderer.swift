import SwiftUI
import WidgetKit
import UIKit
import ImageIO
import CoreText

enum RenderMode:Equatable {case appPreview,widget}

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

struct NativeRenderView:View {
    let plan:RenderPlan
    let mode:RenderMode
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.widgetRenderingMode) private var renderingMode
    private let anchor=Date(timeIntervalSinceReferenceDate:floor(Date().timeIntervalSinceReferenceDate)-60)
    private var animate:Bool{
        plan.animationAvailable && !reducedMotion && (mode == .appPreview || !ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
    private var foreground:Color {
        if mode == .widget && renderingMode != .fullColor {return .primary}
        return ThemeColor.foreground(plan.background)
    }
    private var accent:Color {
        if mode == .widget && renderingMode != .fullColor{return .primary}
        return ThemeColor.accent(plan.accent,on:plan.background)
    }
    private func textStack(_ compact:Bool,_ metricSize:CGFloat)->some View{
        VStack(alignment:.leading,spacing:compact ? 2:5){
            Text(plan.title).font(.system(size:compact ? 11:13,weight:.medium,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(foreground)
            Text(plan.metric).font(.system(size:metricSize,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(accent).widgetAccentable()
            if !plan.subtitle.isEmpty{
                Text(plan.subtitle).font(.system(size:compact ? 9:12,weight:.medium,design:.rounded))
                    .lineLimit(compact ? 1:2).minimumScaleFactor(0.65).foregroundStyle(foreground.opacity(0.86))
            }
            if !compact && !plan.footer.isEmpty{
                Text(plan.footer).font(.system(size:9,design:.rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(foreground.opacity(0.68))
            }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .accessibilityElement(children:.combine)
    }
    @ViewBuilder private func graphic(_ size:CGFloat)->some View {
        if let bytes=plan.poster,let image=PosterCache.thumbnail(bytes){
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
            Text(plan.title).font(.system(size:small ? 10:13,weight:.medium,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.67).foregroundStyle(fg.opacity(0.91))
            Text(plan.metric).font(.system(size:metricSize,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.43).foregroundStyle(ac).widgetAccentable()
            if detail && !plan.subtitle.isEmpty {
                Text(plan.subtitle).font(.system(size:small ? 9:11,weight:.medium,design:.rounded))
                    .lineLimit(1).minimumScaleFactor(0.66).foregroundStyle(fg.opacity(0.88))
            }
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
    private func posterScene(_ image:UIImage,width:CGFloat,height:CGFloat)->some View{
        let wide=width>height*1.35
        let panoramic=image.size.width>image.size.height*1.4
        let small=min(width,height)<170
        let inset:CGFloat=small ? 8:14
        let bg=ThemeColor.color(plan.background)
        let fg=foreground
        let ac=accent
        return ZStack(alignment:.topLeading){
            bg
            if wide == panoramic {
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
            if let bytes=plan.poster,let image=PosterCache.thumbnail(bytes),
               mode == .appPreview || renderingMode == .fullColor {
                posterScene(image,width:max(1,g.size.width),height:max(1,g.size.height))
                    .clipShape(RoundedRectangle(cornerRadius:mode == .appPreview ? 20:8))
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
