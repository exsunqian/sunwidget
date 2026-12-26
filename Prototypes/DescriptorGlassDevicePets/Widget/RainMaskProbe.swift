import SwiftUI
import CoreText

// Reused from SunWidget's own earlier public timer-mask proof.
struct RainBlinkFont {
    static let ready: Bool = {
        guard let u=Bundle.main.url(forResource:"RainBlink-Regular",withExtension:"ttf") else { return false }
        _=CTFontManagerRegisterFontsForURL(u as CFURL,.process,nil)
        return (CTFontCopyPostScriptName(CTFontCreateWithName("RainBlink-Regular" as CFString,18,nil)) as String) == "RainBlink-Regular"
    }()
}

struct RainBlinkMask: View {
    let start: Date
    let size: CGFloat
    var body: some View {
        Text(start,style:.timer)
            .font(.custom("RainBlink-Regular",fixedSize:size))
            .foregroundStyle(.white)
            .frame(width:size*9,height:size,alignment:.trailing)
            .multilineTextAlignment(.trailing)
            .offset(x:-size*4)
            .frame(width:size,height:size).clipped()
    }
}

struct RainPhaseCard: View {
    let phase:Int
    let size:CGFloat
    var body: some View {
        ZStack(alignment:.topLeading) {
            Color(red:0.08,green:0.14,blue:0.21)
            Path { p in
                // Each frame is a complete independently rendered rain scene,
                // never a translated raster crop or a moving scene layer.
                for i in 0..<13 {
                    let period = i % 2 == 0 ? 64 : 48
                    let speed = period/16
                    let x=CGFloat(5+8*i)*size/110
                    let a=(7*i+3*i*i+phase*speed)%period
                    for k in -1...3 {
                        let y=CGFloat(a+k*period)*size/110
                        let len=CGFloat(7+(i%3)*2)*size/110
                        p.move(to:CGPoint(x:x,y:y))
                        p.addLine(to:CGPoint(x:x,y:y+len))
                    }
                }
            }.stroke(Color(red:0.52,green:0.82,blue:0.97),style:StrokeStyle(lineWidth:1.2,lineCap:.round))
            Text(String(format:"P%02d",phase))
                .font(.system(size:13,weight:.semibold,design:.monospaced))
                .foregroundStyle(.white)
                .padding(3)
                .background(.black.opacity(0.88))
                .padding(4)
        }.frame(width:size,height:size).clipped()
    }
}

struct RainMaskSequence: View {
    let start: Date
    let size: CGFloat
    private let step: TimeInterval=0.125
    private func card(_ i:Int)->some View { RainPhaseCard(phase:i,size:size) }
    private func masked(_ i:Int)->some View {
        card(i).mask { RainBlinkMask(start:start.addingTimeInterval(Double(i)*step),size:size) }
    }
    var body: some View {
        ZStack {
            // Base frame always remains present, even if dynamic masks fail.
            card(0)
            if RainBlinkFont.ready {
                ForEach(1..<8,id:\.self) { masked($0) }
                ZStack {
                    ForEach(8..<16,id:\.self) { masked($0) }
                }
                .mask { RainBlinkMask(start:start.addingTimeInterval(-1),size:size) }
            }
        }.frame(width:size,height:size).clipped()
    }
}

