
import SwiftUI
@main struct LabApp:App{var body:some Scene{WindowGroup{LabHome()}}}
struct LabHome:View{
 @State private var results:[String:String]=[:]
 var body:some View{
  NavigationStack{
   List{
    Section("隔离实验 · 非 SunWidget 正式版"){
     Text("四种公开 WidgetKit 普通背景实验。12份真实羊体态 / 20个连续雨显示槽；不访问原App数据。")
     Text("桌面添加 A、B、C、D，小号或中号。系统染色/透明外观一律静态安全回退；无私有接口。")
    }
    Section("CoreText host probe"){
     ForEach(LabVariant.allCases){v in
      VStack(alignment:.leading,spacing:5){
       Text(v.title).font(.headline)
       Button("检查实际字形"){results[v.id]=LabCoreTextProbe.run(v)}
       if let s=results[v.id]{Text(s).font(.caption.monospaced()).textSelection(.enabled)}
      }
     }
    }
    Section("真实设备"){Text("尚待独立真机验证，不承诺100ms每槽都在桌面呈现。")}
   }.navigationTitle("Rain Font Lab")
  }
 }
}
