import Foundation
import AppKit
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import SwiftUI
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let names=["PetColorPig","PetColorPenguin","PetColorOtter"]
let p=root.appendingPathComponent("ColorGlyphProof")
try! FileManager.default.createDirectory(at:p,withIntermediateDirectories:true)
func write(_ img:CGImage,_ name:String) {
 let url=p.appendingPathComponent(name+".png")
 let dest=CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,img,nil);guard CGImageDestinationFinalize(dest) else{fatalError("png")}
}
@MainActor func run() {
 for name in names {
  let url=root.appendingPathComponent("Resources/\(name)-Regular.ttf")
  guard CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil) else{fatalError("font \(name)")}
  let font=CTFontCreateWithName((name+"-Regular") as CFString,160,nil)
  guard (CTFontCopyPostScriptName(font) as String)==name+"-Regular" else{fatalError("fallback")}
  var cs=Array("0123456789".utf16);var gs=[CGGlyph](repeating:0,count:10)
  guard CTFontGetGlyphsForCharacters(font,&cs,&gs,10) else{fatalError("map")}
  print(name,gs,"color",CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs))
  for i in 0..<10 {
   let ctx=CGContext(data:nil,width:160,height:160,bitsPerComponent:8,bytesPerRow:640,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
   ctx.clear(CGRect(x:0,y:0,width:160,height:160));ctx.setFillColor(CGColor(gray:0,alpha:1))
   var g=gs[i];var pt=CGPoint(x:0,y:0);CTFontDrawGlyphs(font,&g,&pt,1,ctx)
   write(ctx.makeImage()!,"\(name)-ct-\(i)")
   let v=Text(String(i)).font(.custom(name+"-Regular",fixedSize:160))
       .foregroundStyle(.purple).frame(width:160,height:160).clipped()
   let render=ImageRenderer(content:v);render.scale=1
   if let im=render.cgImage {write(im,"\(name)-swiftui-\(i)")}
   let anchor=Date().addingTimeInterval(-36020.04-Double(i)*0.1)
   let dyn=Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
       .font(.custom(name+"-Regular",fixedSize:160))
       .foregroundStyle(.purple)
       .lineLimit(1).frame(width:160*17,height:160,alignment:.trailing)
       .multilineTextAlignment(.trailing).offset(x:-160*8)
       .frame(width:160,height:160).clipped()
       .environment(\.locale,Locale(identifier:"en_US_POSIX"))
   let r2=ImageRenderer(content:dyn);r2.scale=1
   if let im=r2.cgImage {write(im,"\(name)-dynamic-\(i)")}
  }
 }
}
await run()

