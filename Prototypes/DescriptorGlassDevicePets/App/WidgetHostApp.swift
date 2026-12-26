import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
 var body: some Scene { WindowGroup {
  VStack(alignment:.leading,spacing:16){Text("动物材质回归 · build 8").font(.largeTitle);Text("小号：三种材质分别展示小猪、企鹅、水獭。中号：每个材质都展示三只动物。");Text("普通：长按桌面组件 → 编辑小组件 → 背景颜色 HEX。透明和折射保留桌面壁纸。");Text("完整角色不再使用逐帧互斥遮罩。金币单时钟；企鹅和小猪独立眨眼；四组错相直落雨幕。只验证角色动画、材质和计时。工资、天气定位和实时网络未接入。").font(.footnote)}
   .padding().onAppear{WidgetCenter.shared.reloadAllTimelines()}
 } }
}
