import Foundation
import SwiftUI
import AppKit
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let dir=root.appendingPathComponent("ColorGlyphProof/continuous")
try! FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
@MainActor func run() async {
 let font="PetPosePig-Regular"
 let u=root.appendingPathComponent("Resources/"+font+".ttf")
 _=CTFontManagerRegisterFontsForURL(u as CFURL,.process,nil)
 let anchor=Date().addingTimeInterval(-56.15)
 let begin=Date()
 for i in 0..<100 {
  let elapsed=Date().timeIntervalSince(begin)
  if Double(i)*0.1>elapsed {try? await Task.sleep(for:.milliseconds(Int((Double(i)*0.1-elapsed)*1000)))}
  let pre=Date().timeIntervalSince(anchor)
  let v=Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
   .font(.custom(font,fixedSize:160)).foregroundStyle(.purple).lineLimit(1)
   .frame(width:160*17,height:160,alignment:.trailing).offset(x:-160*8)
   .frame(width:160,height:160).clipped().environment(\.locale,Locale(identifier:"en_US_POSIX"))
  let renderer=ImageRenderer(content:v);renderer.scale=1
  guard let img=renderer.cgImage else{fatalError("render")}
  let after=Date().timeIntervalSince(anchor)
  let path=dir.appendingPathComponent(String(format:"pose-%03d.png",i))
  let d=CGImageDestinationCreateWithURL(path as CFURL,UTType.png.identifier as CFString,1,nil)!
  CGImageDestinationAddImage(d,img,nil);CGImageDestinationFinalize(d)
  print(i,pre,after)
 }
}
await run()

