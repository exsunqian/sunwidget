// Isolated simulator host only. Copy into App/WidgetHostApp.swift in a disposable
// checkout. This is the real NativeRenderView and the real built-in salary card.
// All schedules and numbers below are synthetic. No host snapshots are read.
import SwiftUI
import UIKit
@main struct CompactSalaryShots:App {
    var body:some Scene {WindowGroup{Board()}}
    struct Board:View {
        let names=["工作日","休息日","未设班表","大金额"]
        func model(_ i:Int)throws->(RenderPlan,Date) {
            var p=try BuiltinCatalog.editableDefault(.pig).render()
            guard var c=p.composition else{throw HostError.invalid("No built-in salary scene")}
            let d=try CivilDay(2026,12,i==1 ? 27:28).midnight.addingTimeInterval(16*3600)
            let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:510,end:690),.init(start:810,end:1020)])])
            c.workReadout=try WorkReadout.make(profile:i==2 ? nil:profile,monthlyPay:i==3 ? "90000000":"10000",needsPay:true,at:d)
            p.composition=c
            return (p,d)
        }
        @ViewBuilder func card(_ i:Int)->some View {
            if let (p,d)=try? model(i){
                NativeRenderView(plan:p,mode:.widget,renderedAt:d)
                    .environment(\.desktopPetSelection,.rabbit).environment(\.desktopNativeCanvas,true).environment(\.desktopPetMotion,.still)
                    .frame(width:158,height:158).clipShape(RoundedRectangle(cornerRadius:22))
            }else{ Text("Fixture failed").frame(width:158,height:158) }
        }
        var body:some View {VStack(alignment:.leading,spacing:18){
            Text("工资卡 · 小号").font(.title2.weight(.medium))
            ForEach(0..<2){row in HStack(spacing:13){ForEach(0..<2){col in
                let i=row*2+col
                VStack(alignment:.leading,spacing:5){Text(names[i]).font(.caption).foregroundStyle(.secondary);card(i)}
            }}}
            Text("合成班表与金额 · 158 × 158 pt").font(.caption).foregroundStyle(.secondary)
        }.padding(12).frame(maxWidth:.infinity,maxHeight:.infinity).background(Color(.systemGroupedBackground)).preferredColorScheme(.light)}
    }
}
