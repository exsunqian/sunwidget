import Foundation
import AppKit
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import SwiftUI
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let path=root.appendingPathComponent("ColorGlyphProof")
let names=["PetPosePig","PetPosePenguin","PetPoseOtter"]
func write(_ img:CGImage,_ name:String) {
 let url=path.appendingPathComponent(name+".png")
 let d=CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(d,img,nil);guard CGImageDestinationFinalize(d) else{fatalError("png")}
}
struct ColorPoseText:View {
 let name:String;let start:Date;let size:CGFloat;let bg:Int
 var body:some View {
   ZStack {
    if bg==0 {Color(red:0.73,green:0.84,blue:0.78)}
    if bg==1 {Color.clear}
    if bg==2 {LinearGradient(colors:[.black.opacity(0.55),.white.opacity(0.18)],startPoint:.topLeading,endPoint:.bottomTrailing)}
    Text(.currentDate,format:.stopwatch(startingAt:start,maxPrecision:.milliseconds(100)))
        .font(.custom(name+"-Regular",fixedSize:size))
        .foregroundStyle(.purple)
        .lineLimit(1).frame(width:size*17,height:size,alignment:.trailing)
        .multilineTextAlignment(.trailing).offset(x:-size*8)
        .frame(width:size,height:size).clipped()
        .environment(\.locale,Locale(identifier:"en_US_POSIX"))
   }.frame(width:size,height:size)
 }
}
@MainActor func run(){
 for name in names {
  let url=root.appendingPathComponent("Resources/\(name)-Regular.ttf")
  guard CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil) else{fatalError("register \(name)")}
  let font=CTFontCreateWithName((name+"-Regular") as CFString,160,nil)
  guard (CTFontCopyPostScriptName(font) as String)==name+"-Regular" else{fatalError("fallback")}
  print(name,CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs))
  for t in 0..<20 {
   let text="10:00:\(t/10).\(t%10)"
   let a=NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):font])
   let l=CTLineCreateWithAttributedString(a)
   let runs=CTLineGetGlyphRuns(l) as! [CTRun]
   var gs:[CGGlyph]=[]
   for r in runs{
    var g=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(r));CTRunGetGlyphs(r,CFRange(location:0,length:0),&g);gs+=g
   }
   print(text,gs,"last",gs.last!,"expected",t+14)
   let ctx=CGContext(data:nil,width:160,height:160,bitsPerComponent:8,bytesPerRow:640,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
   ctx.clear(CGRect(x:0,y:0,width:160,height:160));ctx.setFillColor(CGColor(gray:0,alpha:1))
   var g=gs.last!;var pt=CGPoint.zero;CTFontDrawGlyphs(font,&g,&pt,1,ctx);write(ctx.makeImage()!,"\(name)-ct-\(t)")
   let starts=Date().addingTimeInterval(-36020.02-Double(t)*0.1)
   // Dynamic stopwatch actual formatter: make raw text visible on same image.
   let v=VStack(spacing:0) {
    Text(.currentDate,format:.stopwatch(startingAt:starts,maxPrecision:.milliseconds(100)))
       .font(.system(size:14,design:.monospaced))
    ColorPoseText(name:name,start:starts,size:160,bg:1)
   }.frame(width:160,height:182,alignment:.bottom)
   let r=ImageRenderer(content:v);r.scale=1
   if let im=r.cgImage {write(im,"\(name)-dynamic-\(t)")}
  }
 }
}
await run()

