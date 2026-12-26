// macOS raster proof of the actual shared NativePetStagePlacement and
// native color time glyph. It tests layout/alpha; NOT a system glass screenshot.
import Foundation
import SwiftUI
import AppKit
import CoreText

private struct ProofGlyph:View {
    let action:NativePetAction
    let stage:Double
    let anchor:Date
    let masked:Bool
    private var text:some View {
        Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
            .font(.custom(action.font,fixedSize:stage))
            .foregroundStyle(masked ? .purple:.primary)
            .lineLimit(1).frame(width:stage*17,height:stage,alignment:.trailing)
            .multilineTextAlignment(.trailing).offset(x:-stage*8)
            .frame(width:stage,height:stage).clipped()
            .environment(\.locale,Locale(identifier:"en_US_POSIX"))
    }
    @ViewBuilder var body:some View {
        if masked{text.mask{Color.white}}else{text}
    }
}
private struct ProofCard:View {
    let action:NativePetAction,width:Double,height:Double,material:DesktopMaterial
    let anchor:Date
    var poster:NSImage?=nil
    var editable:Bool=false
    var body:some View {
        let wide=width>=height*1.38
        let header=min(51,max(43,height*0.25))
        let split=wide ? width*0.46:0
        let regionW=width-split,regionH=wide ? height:height-header
        let footer=NativePetChrome.footerInset(wide:wide,hasControls:editable,hasIssue:false)
        let p=NativePetStagePlacement.fit(action,canvasW:width,canvasH:height,regionW:regionW,regionH:regionH,bottomInset:footer)!
        return ZStack(alignment:.topLeading) {
            if material == .ordinary{
                Color(red:0.72,green:0.83,blue:0.77)
            }else{
                // Illustrates transparency against an arbitrary sample only.
                LinearGradient(colors:[Color(red:0.71,green:0.79,blue:0.83),Color(red:0.90,green:0.81,blue:0.90),Color(red:0.69,green:0.82,blue:0.80)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
            if let poster{
                Image(nsImage:poster).resizable().scaledToFill().frame(width:width,height:height,alignment:.bottomTrailing).clipped()
            }else{
                ZStack(alignment:.topLeading){
                    ProofGlyph(action:action,stage:p.stage,anchor:anchor,masked:material == .refractive)
                        .position(x:p.centerX,y:p.centerY)
                }.frame(width:regionW,height:regionH).clipped()
                    .offset(x:split,y:wide ? 0:header)
            }
            VStack(alignment:.leading,spacing:1){
                Text(action == .pig ? "今日工资 · 示例":action == .otter ? "水獭天气 · 示例":action == .penguinRest ? "放松时间":"距离下班")
                    .font(.system(size:wide ? 13:10,weight:.medium,design:.rounded))
                Text(action == .pig ? "¥ 126.50":action == .otter ? "6°":action == .penguinRest ? "下班啦":"01:25:00")
                    .font(.system(size:wide ? 29:22,weight:.semibold,design:.rounded))
            }.foregroundStyle(Color(red:0.13,green:0.18,blue:0.21))
                .frame(width:max(1,wide ? width*0.45-13:width-20),height:wide ? height-26:max(1,header-5),alignment:.topLeading)
                .offset(x:wide ? 13:10,y:wide ? 13:5)
            if editable {
                HStack{
                    Text("R1 · 1234abcd").font(.system(size:8,design:.monospaced))
                    Spacer()
                    Button{} label:{Image(systemName:"arrow.trianglehead.clockwise").font(.system(size:10))}
                        .buttonStyle(.bordered).controlSize(.mini)
                }.foregroundStyle(.primary).frame(width:width-18).position(x:width/2,y:height-13)
            }
        }.frame(width:width,height:height).clipShape(RoundedRectangle(cornerRadius:24))
    }
}
private struct Proof:View{
    let poster:NSImage,anchor:Date
    var body:some View{
        VStack(alignment:.leading,spacing:12){
            Text("0.6.3 · 真实字体与共享 alpha 几何布局预览")
                .font(.system(size:23,weight:.semibold))
            Text("macOS SwiftUI raster；透明/折射栏仅用测试底色证明前景透明与遮罩，不代表 iOS 系统玻璃。").font(.system(size:13)).foregroundStyle(.secondary)
            HStack(spacing:14){
                VStack{Text("普通 · 完整静态海报");ProofCard(action:.penguinRest,width:169,height:169,material:.ordinary,anchor:anchor,poster:poster)}
                ForEach(DesktopMaterial.allCases,id:\.rawValue){m in
                    VStack{Text(m.title+" · 自动下班");ProofCard(action:.penguinRest,width:169,height:169,material:m,anchor:anchor)}
                }
                VStack{Text("小号 · 有同步按钮");ProofCard(action:.penguinRest,width:169,height:169,material:.ordinary,anchor:anchor,editable:true)}
            }.font(.system(size:11))
            HStack(spacing:14){
                ForEach(NativePetAction.allCases,id:\.rawValue){a in
                    VStack{Text(a.rawValue);ProofCard(action:a,width:169,height:169,material:.refractive,anchor:anchor)}
                }
            }.font(.system(size:11))
            HStack(spacing:12){
                ForEach(DesktopMaterial.allCases,id:\.rawValue){m in
                    VStack{Text("中号 · "+m.title);ProofCard(action:.penguinRest,width:344,height:169,material:m,anchor:anchor)}
                }
            }.font(.system(size:11))
        }.padding(22).background(Color.white).foregroundStyle(Color.black)
    }
}
@main struct RunProof{
    @MainActor static func main()throws{
        let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
        for a in NativePetAction.allCases{
            let url=root.appendingPathComponent("Resources/NativePetMotion/"+a.font+".ttf")
            guard CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil) else{fatalError("font registration")}
        }
        let p=try WidgetCodec.decodePackage(Data(contentsOf:root.appendingPathComponent("App/Resources/Penguin.wpack")))
        let poster=NSImage(data:p.poster!)!
        let r=ImageRenderer(content:Proof(poster:poster,anchor:Date().addingTimeInterval(-36020.4)))
        r.scale=1.5
        guard let cg=r.cgImage,let b=NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:]) else{fatalError("render")}
        try b.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
    }
}
