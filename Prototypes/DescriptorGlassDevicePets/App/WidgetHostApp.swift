import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
 var body: some Scene { WindowGroup {
  VStack(alignment:.leading,spacing:16){Text("动物材质回归 · build 10").font(.largeTitle);Text("小号：三种材质分别展示小猪、企鹅、水獭。中号：每个材质都展示三只动物。");Text("普通：长按桌面组件 → 编辑小组件 → 背景颜色 HEX。透明和折射保留桌面壁纸。");Text("原动画16个完整透明姿态通过彩色字形合并，在2秒20个小数时隙里原子选择；水獭保留独立高速雨幕。需实机验证三种材质的原色和连续性。标题为秒表蒙版，RAW10为直接秒表。只验证角色动画、材质和计时。工资、天气定位和实时网络未接入。").font(.footnote)}
   .padding().onAppear{WidgetCenter.shared.reloadAllTimelines()}
 } }
}
