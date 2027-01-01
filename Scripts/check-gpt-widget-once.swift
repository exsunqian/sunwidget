import Foundation
import CoreText
import CoreGraphics
import ImageIO
import CryptoKit

let repo=URL(fileURLWithPath:CommandLine.arguments[1])
let output=URL(fileURLWithPath:CommandLine.arguments[2])
let ids=Array(CommandLine.arguments.dropFirst(3))
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
let root=repo.appendingPathComponent("Widget/Resources/GPTDayScenesPrivate/gptDragon")
let source=repo.appendingPathComponent("App/Resources/GPTDayScenesPrivate/gptDragon")
func sha(_ data:Data)->String{SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()}
func last(_ face:CTFont,_ text:String)->Int{
    let l=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):face]))
    let r=(CTLineGetGlyphRuns(l) as! [CTRun]).last!
    var g=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(r));CTRunGetGlyphs(r,CFRange(location:0,length:0),&g);return Int(g.last!)
}
func raster(_ side:Int,_ draw:(CGContext)->Void)->Data{
    var a=[UInt8](repeating:0,count:side*side*4)
    a.withUnsafeMutableBytes{p in
        let c=CGContext(data:p.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(c)
    };return Data(a)
}
func render(_ face:CTFont,_ glyph:Int,_ side:Int)->Data {
    raster(side){c in var g=CGGlyph(glyph),p=CGPoint.zero;CTFontDrawGlyphs(face,&g,&p,1,c)}
}
var all=[[String:Any]]()
for id in ids{
    let folder=root.appendingPathComponent(id),font=folder.appendingPathComponent("widget-once.ttf")
    let meta=try JSONSerialization.jsonObject(with:Data(contentsOf:folder.appendingPathComponent("widget-once.json"))) as! [String:Any]
    let ticks=meta["playTicks"] as! Int,loop=meta["loopFrames"] as! Int,name=meta["postScriptName"] as! String
    let paths=meta["sourceFrameFiles"] as! [String],hashes=meta["sourceFrameSHA256"] as! [String]
    let data=try Data(contentsOf:font)
    precondition(data.count==meta["bytes"] as! Int && data.count<=10*1024*1024 && sha(data)==meta["sha256"] as! String)
    precondition(name=="GPTDayOnce"+id+"-Regular" && (meta["fps"] as! Int)==10)
    precondition((meta["entryTicks"] as! Int)==ticks && paths.count==ticks+(loop>0 ? loop:1))
    if loop>0 {precondition(id=="19" && ticks==34 && loop==20 && meta["mode"] as! String=="onceThenSleep")}
    else{precondition(meta["terminalGlyph"] as! Int==14+ticks && meta["terminalTick"] as! Int==ticks)}
    precondition(CTFontManagerRegisterFontsForURL(font as CFURL,.process,nil))
    let face=CTFontCreateWithName(name as CFString,320,nil)
    precondition(CTFontCopyPostScriptName(face) as String==name && CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs))
    var sizeRows=[[String:Any]]()
    for side in [160,320] {
        let f=CTFontCreateWithName(name as CFString,CGFloat(side),nil)
        var bySource=[String:Data]()
        for i in paths.indices {
            let raw=try Data(contentsOf:source.appendingPathComponent(paths[i]))
            precondition(sha(raw)==hashes[i],"source SHA mismatch")
            let orig=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(raw as CFData,nil)!,0,nil)!
            let desired=raster(side){$0.draw(orig,in:CGRect(x:0,y:0,width:side,height:side))}
            let actual=render(f,14+i,side)
            precondition(actual==desired,"source raster changed \(id) tick \(i)")
            bySource[hashes[i]]=actual
        }
        if loop==0 {
            let end=render(f,14+ticks,side)
            let alpha=end.enumerated().filter{$0.offset%4==3}.reduce(0){$0+Int($1.element)}
            precondition(alpha>0,"terminal not visible")
            for digit in 3...12 {precondition(render(f,digit,side)==end,"fallback terminal differs")}
        }
        sizeRows.append(["size":side,"exactSourceRasters":paths.count,"uniqueRasters":Set(bySource.values).count])
    }
    var startTests=0,endTests=0
    for sec in 0..<60 {for tenth in 0..<10 {
        let t=sec*10+tenth
        let tails=[String(format:"%02d.%d",sec,tenth),String(format:"%d.%d",sec,tenth)]
        for tail in tails {for prefix in ["","0:","00:","0:00:","00:00:"] {
            let text=prefix+tail,g=last(face,text)
            if t<ticks {precondition(g==14+t,"first play mismatch \(id) \(text) glyph \(g)");startTests+=1}
            else if loop>0 {precondition(g==14+ticks+(t-ticks)%loop,"continuous mismatch \(id) \(text)");endTests+=1}
            else {precondition(g==14+ticks || (3...12).contains(g),"unexpected re-entry \(id) \(text)");endTests+=1}
        }}
        for prefix in ["1:","01:","10:","59:","1:00:","01:00:","10:00:","100:00:","100000:00:","21:45:"] {
            for tail in tails {
                let text=prefix+tail,g=last(face,text)
                if loop>0 {precondition(g==14+ticks+(t-ticks+600)%loop,"sleep replay \(text) glyph \(g)")}
                else {precondition(g==14+ticks,"minute/hour replay \(id) \(text) glyph \(g)")}
                endTests+=1
            }
        }
    }}
    print("PASS \(id) \(ticks) finite ticks, \(loop) continuation ticks; \(startTests) entry and \(endTests) elapsed/terminal strings; \(paths.count)x2 source rasts exact")
    all.append(["action":id,"sha256":sha(data),"bytes":data.count,"playTicks":ticks,"loopFrames":loop,"entryStrings":startTests,"postEndOrLaterStrings":endTests,"raster":sizeRows])
}
let data=try JSONSerialization.data(withJSONObject:["status":"PASS macOS CoreText; no WidgetKit event timing claim","actions":all],options:[.prettyPrinted,.sortedKeys])
try data.write(to:output.appendingPathComponent("gpt-widget-once-proof.json"))
