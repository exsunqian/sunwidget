import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
 var body: some Scene { WindowGroup {
  VStack(alignment:.leading,spacing:16){Text("动物材质回归 · build 13").font(.largeTitle);Text("小号：三种材质分别展示小猪、企鹅、水獭。中号：每个材质都展示三只动物。");Text("普通：长按桌面组件 → 编辑小组件 → 背景颜色 HEX。透明和折射保留桌面壁纸。");Text("三种材质恢复原先三动物正常尺寸，普通与透明未改；折射采用八格实验已经观察到运动的A白色静态遮罩，仅一个完整原色动态姿态。仅修复小猪远端上眼睑外凸，三种背景和其它动作不变。只验证角色动画、材质和计时。工资、天气定位和实时网络未接入。").font(.footnote)}
   .padding().onAppear{WidgetCenter.shared.reloadAllTimelines()}
 } }
}
