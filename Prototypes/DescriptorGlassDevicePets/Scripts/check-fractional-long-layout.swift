import Foundation
import SwiftUI
import AppKit
import CoreText
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
for n in ["PetCoinFast","PetRainFast","PetBlinkFast"] {
 let url=root.appendingPathComponent("Resources/\(n)-Regular.ttf")
 _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
}
struct TestMask: View {
 let name:String
 let anchor:Date
 var body:some View {
     Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
        .font(.custom(name+"-Regular",fixedSize:160))
        .foregroundStyle(.white).lineLimit(1).frame(width:160*17,height:160,alignment:.trailing)
        .multilineTextAlignment(.trailing).offset(x:-160*8)
        .frame(width:160,height:160).clipped()
        .environment(\.locale,Locale(identifier:"en_US_POSIX"))
 }
}
@MainActor func run() {
 let now=Date()
 for i in 0..<10 {
   // Same actual currentDate format used by the iPhone. Chosen starting dates
   // sample each 0.1s interval without assuming the view is a native widget.
   let anchor=now.addingTimeInterval(-36020.04-Double(i)*0.1)
   let preview=VStack(spacing:0) {
      Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
        .font(.system(size:16,design:.monospaced))
      HStack(spacing:0) {
       Color.orange.frame(width:160,height:160).mask{TestMask(name:"PetCoinFast",anchor:anchor)}
       Color.cyan.frame(width:160,height:160).mask{TestMask(name:"PetRainFast",anchor:anchor)}
      }
   }.frame(width:320,height:184)
   let r=ImageRenderer(content:preview); r.scale=1
   guard let image=r.nsImage,let tiff=image.tiffRepresentation,let b=NSBitmapImageRep(data:tiff),let png=b.representation(using:.png,properties:[:]) else{fatalError("no SwiftUI image")}
   try! png.write(to:root.appendingPathComponent("AtomicMaskProof/stopwatch-long-layout-\(i).png"))
 }
}
await run()

