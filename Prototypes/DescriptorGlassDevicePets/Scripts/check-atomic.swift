import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let names=["PetCoin","PetBlink","PetPulse","PetRain0","PetRain1","PetRain2","PetRain3","PetCoinFast","PetRainFast","PetBlinkFast"]
let w=160
for name in names {
 let url=root.appendingPathComponent("Resources/\(name)-Regular.ttf")
 guard CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil) else { fatalError("register \(name)") }
 let font=CTFontCreateWithName((name+"-Regular") as CFString,160,nil)
 guard (CTFontCopyPostScriptName(font) as String)==(name+"-Regular") else{fatalError("font fallback \(name)")}
 var chars=Array("0123456789".utf16);var glyphs=[CGGlyph](repeating:0,count:10)
 guard CTFontGetGlyphsForCharacters(font,&chars,&glyphs,10) else{fatalError("cmap \(name)")}
 var visible=0
 for (i,g) in glyphs.enumerated(){
  let path=CTFontCreatePathForGlyph(font,g,nil)
  let b=path?.boundingBox ?? .null
  if !b.isNull{visible+=1}
  let ctx=CGContext(data:nil,width:w,height:w,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.clear(CGRect(x:0,y:0,width:w,height:w));ctx.setFillColor(CGColor(gray:1,alpha:1))
  if let path {ctx.addPath(path);ctx.fillPath()}
  let dest=root.appendingPathComponent("AtomicMaskProof/\(name)-\(i).png")
  let o=CGImageDestinationCreateWithURL(dest as CFURL,UTType.png.identifier as CFString,1,nil)!
  CGImageDestinationAddImage(o,ctx.makeImage()!,nil)
  guard CGImageDestinationFinalize(o) else{fatalError("save")}
 }
 print(name, "digit map",glyphs,"nonempty",visible)
 if name.starts(with:"PetRain") && visible != 10 {fatalError("rain must never turn off")}
}

