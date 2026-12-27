import Foundation
import CoreText
let directory=URL(fileURLWithPath:CommandLine.arguments[1])
let candidates = try FileManager.default.contentsOfDirectory(atPath:directory.path).filter{$0.hasPrefix("PetPose") && $0.hasSuffix("-Regular.ttf")}.map{String($0.dropLast("-Regular.ttf".count))}.sorted()
precondition(candidates.count >= 12)
for name in candidates{
    let ps=name+"-Regular"
    let url=directory.appendingPathComponent(ps+".ttf")
    guard CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil) else{fatalError("font registration")}
    let face=CTFontCreateWithName(ps as CFString,160,nil)
    guard CTFontCopyPostScriptName(face) as String == ps, CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs) else{fatalError("not actual color font")}
    for second in [0,1,58,59] {
        for tenth in 0..<10 {
            let text=String(format:"10:59:%02d.%d",second,tenth)
            let attrs=[NSAttributedString.Key(kCTFontAttributeName as String):face]
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs))
            let runs=CTLineGetGlyphRuns(line) as! [CTRun]
            var gs:[CGGlyph]=[]
            for run in runs{
                var out=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(run))
                CTRunGetGlyphs(run,CFRange(location:0,length:0),&out);gs+=out
            }
            precondition(gs.last==CGGlyph(14+(second%2)*10+tenth),"GSUB time glyph mismatch: "+text)
        }
    }
    print("PASS "+name+" color face and 40 second/minute-boundary temporal glyphs")
}
