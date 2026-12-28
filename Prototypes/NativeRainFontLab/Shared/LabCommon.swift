
import SwiftUI
import UIKit
import CoreText
import CoreGraphics
import CryptoKit
import Foundation
enum LabVariant:String,CaseIterable,Identifiable,Hashable {
 case a,b,c,d
 var id:String{rawValue}
 var kind:String{"com.sunqian.sunwidget.nativeglyphlab20261228.rain."+rawValue}
 var fontPS:String{switch self{case .a:return "SWLabSheepRainOrdinary160Png-Regular";case .b:return "SWLabSheepRainForeground320Png-Regular";case .c:return "SWLabSheepRainForeground320Dup-Regular";case .d:return "SWLabSheepRainForeground160320Dup-Regular"}}
 var fontSHA:String{switch self{case .a:return "61b4f97bb847810c3422d0778bc79f18350c40be78dbace774e6bcb3462c8526";case .b:return "d2c4e7cff53e99b255cb38e48cdbe367c8ffa18975307baa5a752b12aecf26ea";case .c:return "36b0fb9712c5ef24708e19adca61a9455501f22023f272fd5a6de35283f64efd";case .d:return "0de1d5ab2dbd9c456ed25a7d1f3e87849daf09b297ad76ef4628b0967e4aa1a3"}}
 var strikeSizes:[Int]{switch self{case .a:return [160];case .b:return [320];case .c:return [320];case .d:return [160,320]}}
 var title:String{switch self{case .a:return "A · 160 full PNG";case .b:return "B · 320 foreground PNG";case .c:return "C · 320 foreground dupe";case .d:return "D · 160+320 foreground dupe"}}
 var fullFrame:Bool{self == .a}
}
enum LabAssets {
 static let hostID="com.sunqian.sunwidget.nativeglyphlab20261228",extID="com.sunqian.sunwidget.nativeglyphlab20261228.widget"
 private static let imageHashes:[String:String]=["StillOrdinary.png":"85159da67698fdbed929067e63bd28d12c58fb7a8fa3f9e2bad27ffb017989a9","StillForeground.png":"77c46b468eb5d5f17a9ee31df1544865327bc289c4f6637424bd44ef5b0322a6","OrdinaryBackdrop-448.png":"54de03bf6af1cfeb7713045497c3bddda156a67e27ab94fd41fbb5c0b500e3a8"]
 static let bundle:Bundle?={
  let main=Bundle.main
  if main.bundleIdentifier==extID{return main}
  guard main.bundleIdentifier==hostID,let url=main.builtInPlugInsURL?.appendingPathComponent("SWNativeRainLabWidget.appex",isDirectory:true),let b=Bundle(url:url),b.bundleIdentifier==extID else{return nil}
  return b
 }()
 static func digest(_ d:Data)->String{SHA256.hash(data:d).map{String(format:"%02x",$0)}.joined()}
 static func checked(_ filename:String,sha:String,max:Int)->(URL,Data)?{
  guard let root=bundle?.resourceURL,let bytes=try? Data(contentsOf:root.appendingPathComponent(filename),options:.mappedIfSafe),bytes.count>0,bytes.count<=max,digest(bytes)==sha else{return nil}
  return (root.appendingPathComponent(filename),bytes)
 }
 static func font(_ v:LabVariant)->URL?{checked(v.fontPS+".ttf",sha:v.fontSHA,max:4*1024*1024)?.0}
 static func image(_ name:String)->UIImage?{
  guard let hash=imageHashes[name],let (_,data)=checked(name,sha:hash,max:512*1024) else{return nil}
  return UIImage(data:data)
 }
}
enum LabFontGate {
 private static let lock=NSLock()
 private static var cache:[LabVariant:Bool]=[:]
 static func ready(_ v:LabVariant)->Bool {
  lock.lock();defer{lock.unlock()}
  if let prior=cache[v]{return prior}
  guard let url=LabAssets.font(v) else{cache[v]=false;return false}
  _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
  let face=CTFontCreateWithName(v.fontPS as CFString,18,nil)
  let ok=(CTFontCopyPostScriptName(face) as String)==v.fontPS && CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs)
  cache[v]=ok;return ok
 }
}
enum LabCoreTextProbe {
 static func glyphs(_ text:String,face:CTFont)->[CGGlyph]{
  let attr=NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):face])
  let line=CTLineCreateWithAttributedString(attr)
  let runs=CTLineGetGlyphRuns(line) as! [CTRun];var result=[CGGlyph]()
  for run in runs{var codes=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(run));CTRunGetGlyphs(run,CFRange(location:0,length:0),&codes);result+=codes}
  return result
 }
 static func rgba(_ face:CTFont,glyph:CGGlyph,side:Int)->Data? {
  var bytes=[UInt8](repeating:0,count:side*side*4)
  let ok=bytes.withUnsafeMutableBytes{raw -> Bool in
   guard let space=CGColorSpace(name:CGColorSpace.sRGB),let c=CGContext(data:raw.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
   c.clear(CGRect(x:0,y:0,width:side,height:side));c.setFillColor(CGColor(red:1,green:1,blue:1,alpha:1));var g=glyph,pos=CGPoint.zero;CTFontDrawGlyphs(face,&g,&pos,1,c);return true
  }
  return ok ? Data(bytes):nil
 }
 static func nonemptyColor(_ bytes:Data)->Bool{
  var colored=0;let a=[UInt8](bytes)
  for i in stride(from:0,to:a.count,by:4){if a[i+3]>64 && Int(max(a[i],max(a[i+1],a[i+2])))-Int(min(a[i],min(a[i+1],a[i+2])))>12{colored+=1}}
  return colored>100
 }
 static func run(_ v:LabVariant)->String{
  guard LabFontGate.ready(v) else{return "FAIL: resource SHA / actual face / color trait"}
  var rows=[String]()
  for n in v.strikeSizes{
   let face=CTFontCreateWithName(v.fontPS as CFString,CGFloat(n),nil)
   guard (CTFontCopyPostScriptName(face) as String)==v.fontPS,CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs) else{return "FAIL: requested CoreText face"}
   var temporal=0
   for(h,m,s) in [(10,59,58),(10,59,59),(11,0,0),(11,0,1)]{
    for t in 0..<10{let label=String(format:"%02d:%02d:%02d.%d",h,m,s,t);if glyphs(label,face:face).last==CGGlyph(14+(s%2)*10+t){temporal+=1}}
   }
   let poses=(0..<20).compactMap{rgba(face,glyph:CGGlyph(14+$0),side:n)}
   guard poses.count==20 else{return "FAIL: CoreText missing rasters"}
   let distinct=Set(poses).count;let visible=poses.filter{nonemptyColor($0)}.count
   var fallback=0
   for i in 0..<10{if let b=rgba(face,glyph:CGGlyph(3+i),side:n),b==poses[i]{fallback+=1}}
   let ok=temporal==40&&distinct==20&&visible==20&&fallback==10
   rows.append("\(ok ? "PASS" : "FAIL") \(n): glyph \(temporal)/40 · distinct \(distinct)/20 · color \(visible)/20 · alias \(fallback)/10")
  }
  return rows.joined(separator:"\n")+"\nCoreText host/simulator only; not WidgetKit animation proof"
 }
}
