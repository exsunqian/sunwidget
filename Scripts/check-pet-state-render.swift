// macOS native raster proof (NOT a claim of new real-iPhone validation).
// Uses same real SwiftUI fractional stopwatch and Style2 white-mask wrapper.
import Foundation
import SwiftUI
import CoreText
import AppKit
import ImageIO
import UniformTypeIdentifiers

struct NativeStateGlyphProof:View {
    let name:String,anchor:Date,masked:Bool
    var raw:some View {
        Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
            .font(.custom(name+"-Regular",fixedSize:160))
            .foregroundStyle(masked ? .purple:.primary)
            .lineLimit(1).frame(width:160*17,height:160,alignment:.trailing)
            .multilineTextAlignment(.trailing).offset(x:-160*8)
            .frame(width:160,height:160).clipped()
            .environment(\.locale,Locale(identifier:"en_US_POSIX"))
    }
    @ViewBuilder var body:some View {if masked{raw.mask{Color.white}}else{raw}}
}
func save(_ image:CGImage,_ file:URL){
    let d=CGImageDestinationCreateWithURL(file as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(d,image,nil);precondition(CGImageDestinationFinalize(d))
}
func ctImage(_ face:CTFont,_ glyph:CGGlyph)->CGImage {
    let ctx=CGContext(data:nil,width:160,height:160,bitsPerComponent:8,bytesPerRow:640,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x:0,y:0,width:160,height:160));ctx.setFillColor(CGColor(gray:1,alpha:1));var g=glyph;var p=CGPoint.zero;CTFontDrawGlyphs(face,&g,&p,1,ctx);return ctx.makeImage()!
}
@MainActor func run()throws {
    let dir=URL(fileURLWithPath:CommandLine.arguments[1]),out=URL(fileURLWithPath:CommandLine.arguments[2])
    try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
    let candidates=["PigNap","PigSleep","PenguinSleep","OtterSun","OtterCloud","OtterSnow","OtterWind","OtterNight"]
    let only=CommandLine.arguments.count>3 ? CommandLine.arguments[3]:nil
    let names=candidates.filter{only==nil || $0==only}
    for n in names {
        let name="PetPose"+n,ps=name+"-Regular",font=dir.appendingPathComponent(ps+".ttf")
        precondition(CTFontManagerRegisterFontsForURL(font as CFURL,.process,nil));let face=CTFontCreateWithName(ps as CFString,160,nil)
        precondition(CTFontCopyPostScriptName(face) as String==ps && CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs))
        for i in 0..<20 {
            save(ctImage(face,CGGlyph(14+i)),out.appendingPathComponent(n+"-ct-\(i).png"))
            for masked in [false,true] {
                let anchor=Date().addingTimeInterval(-36020.02-Double(i)/10)
                let r=ImageRenderer(content:NativeStateGlyphProof(name:name,anchor:anchor,masked:masked));r.scale=1
                guard let im=r.cgImage else{fatalError("dynamic rendering failed")}
                save(im,out.appendingPathComponent(n+"-\(masked ? "masked":"direct")-\(i).png"))
            }
        }
        print("PASS",n,"20 exact native temporal glyphs and both dynamic wrappers")
    }
    if only != nil{return}
    for n in ["PetRainLight","PetRainFast","PetRainHeavy"] {
        let ps=n+"-Regular";precondition(CTFontManagerRegisterFontsForURL(dir.appendingPathComponent(ps+".ttf") as CFURL,.process,nil))
        let face=CTFontCreateWithName(ps as CFString,160,nil)
        precondition(CTFontCopyPostScriptName(face) as String==ps)
        for i in 0..<10 {
            var c=UniChar(48+i),g:CGGlyph=0
            precondition(CTFontGetGlyphsForCharacters(face,&c,&g,1)&&g != 0)
            save(ctImage(face,g),out.appendingPathComponent(n+"-\(i).png"))
        }
        print("PASS",n,"10 native decimal coverage masks")
    }
}
try await run()
