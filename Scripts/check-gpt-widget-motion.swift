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
func sha(_ data:Data)->String { SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined() }
func glyphs(_ f:CTFont,_ text:String)->[CGGlyph] {
    let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):f]))
    let runs=CTLineGetGlyphRuns(line) as! [CTRun]
    return runs.flatMap { r -> [CGGlyph] in
        var a=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(r));CTRunGetGlyphs(r,CFRange(location:0,length:0),&a);return a
    }
}
func raster(_ side:Int,_ draw:(CGContext)->Void)->Data {
    var bytes=[UInt8](repeating:0,count:side*side*4)
    bytes.withUnsafeMutableBytes { p in
        let ctx=CGContext(data:p.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,
                          space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.clear(CGRect(x:0,y:0,width:side,height:side));draw(ctx)
    }
    return Data(bytes)
}
func render(_ face:CTFont,_ id:Int,_ side:Int)->Data {
    raster(side) { ctx in
        var g=CGGlyph(id),origin=CGPoint.zero;ctx.setFillColor(CGColor(red:1,green:1,blue:1,alpha:1))
        CTFontDrawGlyphs(face,&g,&origin,1,ctx)
    }
}
func direct(_ raw:Data,_ side:Int)->Data {
    let image=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(raw as CFData,nil)!,0,nil)!
    return raster(side) { ctx in ctx.draw(image,in:CGRect(x:0,y:0,width:side,height:side)) }
}
func alphaMass(_ data:Data)->Int { data.enumerated().filter{$0.offset%4==3}.reduce(0){$0+Int($1.element)} }
var all=[[String:Any]]()
for id in ids {
    let folder=root.appendingPathComponent(id)
    let meta=try JSONSerialization.jsonObject(with:Data(contentsOf:folder.appendingPathComponent("widget-motion.json"))) as! [String:Any]
    let font=folder.appendingPathComponent("widget.ttf"),name=meta["postScriptName"] as! String,slots=meta["loopFrames"] as! Int
    let file=try Data(contentsOf:font)
    precondition(file.count==meta["bytes"] as! Int && sha(file)==meta["sha256"] as! String)
    precondition(600%slots==0 && slots==(meta["coreTicks"] as! Int)+(meta["holdTicks"] as! Int))
    precondition(CTFontManagerRegisterFontsForURL(font as CFURL,.process,nil),"font registration failed "+id)
    let face=CTFontCreateWithName(name as CFString,320,nil)
    precondition(CTFontCopyPostScriptName(face) as String==name && CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs),"not verified color face")
    // Every tenth-second modulo the complete minute, including rollover.
    var tests=0
    for sec in 0..<60 { for tenth in 0..<10 {
        for prefix in ["10:59:","11:00:","02:"] {
            let text=prefix+String(format:"%02d.%d",sec,tenth)
            precondition(glyphs(face,text).last==CGGlyph(14+(sec*10+tenth)%slots),"GSUB mismatch "+id+" "+text)
            tests+=1
        }
        if sec<10 {
            let text=String(format:"%d.%d",sec,tenth)
            precondition(glyphs(face,text).last==CGGlyph(14+(sec*10+tenth)%slots),"short GSUB mismatch "+id+" "+text)
            tests+=1
        }
    }}
    let paths=meta["sourceFrameFiles"] as! [String],hashes=meta["sourceFrameSHA256"] as! [String]
    var sizeRows=[[String:Any]]()
    for side in [160,320] {
        let f=CTFontCreateWithName(name as CFString,CGFloat(side),nil)
        var rasterBySource=[String:Data]()
        var exact=0,maxAverage=0.0,maxPixel=0
        for slot in 0..<slots {
            let b=render(f,14+slot,side)
            precondition(alphaMass(b)>0,"blank cell "+id+" "+String(slot))
            let raw=try Data(contentsOf:source.appendingPathComponent(paths[slot]))
            precondition(sha(raw)==hashes[slot],"source mismatch")
            let ref=direct(raw,side)
            if let previous=rasterBySource[hashes[slot]] {precondition(previous==b,"same source rendered differently")}
            else {rasterBySource[hashes[slot]]=b}
            if b==ref {exact+=1}
            var total=0,peak=0
            for (a,c) in zip(b,ref) {let d=abs(Int(a)-Int(c));total+=d;peak=max(peak,d)}
            maxAverage=max(maxAverage,Double(total)/Double(b.count));maxPixel=max(maxPixel,peak)
        }
        precondition(Set(rasterBySource.values).count>=2,"no native raster changes")
        // Allow platform interpolation/premultiplication differences only;
        // a wrong source frame, missing sprite or sizeable transform fails.
        precondition(maxAverage<4.0,"render visibly differs from source: \(id) \(side) \(maxAverage)")
        sizeRows.append(["side":side,"uniqueNativeRasters":Set(rasterBySource.values).count,"sourceUnique":rasterBySource.count,"exactSourceRasters":exact,"maxMeanByteDelta":maxAverage,"maxByteDelta":maxPixel])
    }
    print("PASS \(id) \(slots) slots; \(tests) shaped time strings; \(sizeRows)")
    all.append(["action":id,"fontSHA256":sha(file),"bytes":file.count,"slots":slots,"shapedStrings":tests,"raster":sizeRows])
}
let json=try JSONSerialization.data(withJSONObject:["status":"PASS macOS native CoreText proof, not device WidgetKit proof","actions":all],options:[.prettyPrinted,.sortedKeys])
try json.write(to:output.appendingPathComponent("gpt-widget-motion-proof-"+ids.joined(separator:"-")+".json"))
