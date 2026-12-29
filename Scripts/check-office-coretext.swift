import Foundation
import CoreText
let url = URL(fileURLWithPath: CommandLine.arguments[1])
precondition(CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil))
let ps = "SunSceneOffice-Regular"
let face = CTFontCreateWithName(ps as CFString, 224, nil)
precondition(CTFontCopyPostScriptName(face) as String == ps)
precondition(CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs))
for sec in 0..<60 {
    for tenth in 0..<10 {
        let s = String(format: "12:33:%02d.%d", sec, tenth)
        let a = [NSAttributedString.Key(kCTFontAttributeName as String): face]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: a))
        let runs = CTLineGetGlyphRuns(line) as! [CTRun]
        let last = runs.last!, n = CTRunGetGlyphCount(last)
        precondition(n > 0)
        var actual = CGGlyph()
        CTRunGetGlyphs(last, CFRange(location: n-1, length: 1), &actual)
        let expected = CTFontGetGlyphWithName(face, String(format: "phase%02d", (sec%4)*10+tenth) as CFString)
        precondition(expected != 0 && actual == expected, s)
    }
}
print("PASS: 600 Apple Core Text cases; Home Screen motion must still be visually verified.")
