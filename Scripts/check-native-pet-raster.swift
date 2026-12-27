import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit

let root=URL(fileURLWithPath:CommandLine.arguments[1])
let out=URL(fileURLWithPath:CommandLine.arguments[2])
try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
// Usage: xcrun swift Scripts/check-native-pet-raster.swift Resources/NativePetMotion /new/proof/dir OxSalary
let clip=CommandLine.arguments[3]
let name="PetPose"+clip+"-Regular"
let repo=root.deletingLastPathComponent().deletingLastPathComponent()
let manifest=try JSONSerialization.jsonObject(with:Data(contentsOf:repo.appendingPathComponent("docs/COMPANION-MOTION-LIBRARY.json"))) as! [String:[String:Any]]
let url=root.appendingPathComponent(name+".ttf")
precondition(CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil))
let mapping=manifest[clip]!["slotToPose0Based"] as! [Int]
let expected=manifest[clip]!["uniquePoseCount"] as! Int
precondition(mapping.count==20 && Set(mapping).count==expected)
func sha(_ d:Data)->String{SHA256.hash(data:d).map{String(format:"%02x",$0)}.joined()}
func render(_ face:CTFont,_ glyph:CGGlyph,_ size:Int,_ file:URL?)throws->(Data,[String:Any]){
    var buf=[UInt8](repeating:0,count:size*size*4)
    var bounds=[size,size,0,0];var visible=[size,size,0,0]
    var colorCount=0
    buf.withUnsafeMutableBytes{ ptr in
        let ctx=CGContext(data:ptr.baseAddress,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.clear(CGRect(x:0,y:0,width:size,height:size))
        ctx.setFillColor(CGColor(red:1,green:1,blue:1,alpha:1))
        var code=glyph,varPos=CGPoint.zero
        CTFontDrawGlyphs(face,&code,&varPos,1,ctx)
        if let file {
            let image=ctx.makeImage()!
            let dest=CGImageDestinationCreateWithURL(file as CFURL,UTType.png.identifier as CFString,1,nil)!
            CGImageDestinationAddImage(dest,image,nil)
            precondition(CGImageDestinationFinalize(dest))
        }
    }
    for y in 0..<size {
        for x in 0..<size{
            let i=(y*size+x)*4,a=buf[i+3]
            if a>0 {bounds=[min(bounds[0],x),min(bounds[1],y),max(bounds[2],x+1),max(bounds[3],y+1)]}
            if a>=8 {visible=[min(visible[0],x),min(visible[1],y),max(visible[2],x+1),max(visible[3],y+1)]}
            if a>=128 && (max(buf[i],buf[i+1],buf[i+2])-min(buf[i],buf[i+1],buf[i+2]))>14 {colorCount+=1}
        }
    }
    precondition(bounds[2]>bounds[0] && bounds[3]>bounds[1] && colorCount>200,"empty or noncolor glyph")
    precondition(visible[0]>0 && visible[1]>0 && visible[2]<size && visible[3]<size,"actual visible edge clipped")
    let d=Data(buf)
    return (d,["glyph":Int(glyph),"bounds":bounds,"visibleAt8Bounds":visible,"colorCount":colorCount,"actualRasterSHA256":sha(d)])
}
var all:[[String:Any]]=[]
for size in [160,320]{
    let face=CTFontCreateWithName(name as CFString,CGFloat(size),nil)
    precondition(CTFontCopyPostScriptName(face) as String==name && CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs),"not actual registered color face")
    var unique=[Int:Data](),sample=[Data](),stats=[[String:Any]]()
    for i in 0..<20 {
        let (bits,row)=try render(face,CGGlyph(14+i),size,out.appendingPathComponent("\(clip)-\(size)-slot-\(String(format:"%02d",i)).png"))
        if let prior=unique[mapping[i]]{precondition(prior==bits,"temporal slots changed same authored pose")}
        else{unique[mapping[i]]=bits}
        sample.append(bits);stats.append(row)
    }
    precondition(unique.count==expected && Set(unique.values).count==expected,"manufactured or missing cels")
    for i in 0..<10 {
        let (fallback,_)=try render(face,CGGlyph(3+i),size,nil)
        precondition(sample[i]==fallback,"decimal fallback mismatch")
    }
    var tested=0
    for (hour,minute,sec) in [(10,59,58),(10,59,59),(11,0,0),(11,0,1)]{
        for tenth in 0..<10{
            let text=String(format:"%02d:%02d:%02d.%d",hour,minute,sec,tenth)
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):face]))
            let runs=CTLineGetGlyphRuns(line) as! [CTRun]
            var gs=[CGGlyph]()
            for run in runs {
                var v=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(run));CTRunGetGlyphs(run,CFRange(location:0,length:0),&v);gs+=v
            }
            precondition(gs.last==CGGlyph(14+(sec%2)*10+tenth),"cross-minute GSUB mismatch \(text)")
            tested+=1
        }
    }
    print("PASS \(size)px actual color face, 20 glyph slot rasters → \(expected) original poses, fallback 10/10, \(tested) real second/minute-boundary GSUB runs, visible alpha inside canvas")
    all.append(["size":size,"registeredFace":name,"slotCount":20,"uniqueActualRasterCount":expected,"fallbackEqualityChecks":10,"temporalBoundaryChecks":tested,"slotToPose":mapping,"slots":stats])
}
#if targetEnvironment(simulator)
let runtime="iOS simulator"
#else
let runtime="host"
#endif
let bytes=try JSONSerialization.data(withJSONObject:["status":"PASS \(runtime) CoreText registered color glyph proof","sizes":all,"limitation":"not physical iOS WidgetKit or frame-rate proof"],options:[.prettyPrinted,.sortedKeys])
try bytes.write(to:out.appendingPathComponent("coretext-"+clip+"-proof.json"))
