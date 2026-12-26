import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
 var body: some Scene { WindowGroup {
  VStack(alignment:.leading,spacing:16){Text("动物材质回归 · build 11").font(.largeTitle);Text("小号：三种材质分别展示小猪、企鹅、水獭。中号：每个材质都展示三只动物。");Text("普通：长按桌面组件 → 编辑小组件 → 背景颜色 HEX。透明和折射保留桌面壁纸。");Text("普通、透明保持 build10。折射中号改为八格独立对照：白遮罩、合成组、绘制组、动态遮罩、彩字轮廓、COLR、Overlay、Accent。观察哪个彩色角色真实在动。只验证角色动画、材质和计时。工资、天气定位和实时网络未接入。").font(.footnote)}
   .padding().onAppear{WidgetCenter.shared.reloadAllTimelines()}
 } }
}
