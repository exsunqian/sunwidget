# SunWidget：普通图标外观下的真实独立玻璃（2026-12-25）

## 目的与当前结论

目标是普通浅色/深色图标不变，只让指定主屏小组件获得系统对实时壁纸的折射。要求换壁纸及移动组件仍跟随图案；不接受截图裁剪、绘制渐变、普通模糊或全局 Clear 作为替代。A/B 在 iOS 27.3 真机未达此目标；B0/B1/B2 全为 fullColor、BG on，D:111（仅方法存在）。未发现 iOS 27.3 可公开调用、符合该目标并经真机证明的实现。没有实施修复或安装私有代码。

## 核实到的 API

- iPhoneOS SDK 27.3 的公开 WidgetKit.swiftinterface：`WidgetConfiguration.widgetTexture(_:) ` 和 `WidgetTexture.glass` 明确 iOS unavailable、仅 visionOS。 `containerBackgroundRemovable` 只是允许系统按上下文移除。SwiftUI `glassEffect` 是视图材质，不能指示 SpringBoard 提供壁纸采样。
- 同一 SDK 的 WidgetKit.tbd 导出但公共声明中不存在的 Swift ABI：`WidgetConfiguration.preferredBackgroundStyle(WidgetKit.WidgetBackgroundStyle) -> some`、`isTransparent(Bool) -> some`，枚举存在 transparent/blur/opaque。直接配置层方法在技术上有望按种类生效；但 SDK 没有公开或可见 SPI 类型声明。不能凭导出符号伪造 opaque return、witness table、enum ABI，不能 dlsym 强制调用。
- SwiftUI 的 `_WidgetInputs/_WidgetOutputs` 是公开接口中的空白 opaque struct，无可声明的背景材质字段。

## 实际运行时类型证据

在现有 iOS 27.3 模拟器（24C64）中，独立命令行工具只链接公开 Foundation/WidgetKit，通过 runtime 查询已加载类及方法签名；未调用私有方法、未拦截系统、不安装应用。物理设备 B 的 D:111 只证实三个 setter 存在，并未证明相同类型编码。

| 类与方法 | 模拟器类型编码 | 说明 |
|---|---|---|
| CHSMutableWidgetDescriptor.kind | @16@0:8 | 对象返回，具体 NSString 类型/生命周期尚需核验 |
| CHSMutableWidgetDescriptor.setTransparent: | v20@0:8B16 | Bool |
| CHSMutableWidgetDescriptor.setBackgroundRemovable: | v20@0:8B16 | Bool |
| CHSMutableWidgetDescriptor.setPreferredBackgroundStyle: | v24@0:8q16 | 有符号 Int64 |
| CHSWidgetDescriptor | setters 不存在；mutableCopyWithZone: 存在 | immutable/mutable 类不同 |
| WidgetKit.WidgetExtensionXPCServer.ExportedObject.getAllCurrentDescriptorsWithCompletion: / getCurrentDescriptorsWithCompletion: | v24@0:8@?16 | block 的实际参数/返回/所有权未编码在此签名，不能据此猜测 |
| WidgetKit.DescriptorFetchResult | NSObject; initWithCoder: / encodeWithCoder: 存在 | widgetDescriptors/activityDescriptors/controlDescriptors 三个 Objective-C getter 不存在；只有 Swift ABI getter 导出 |

**阻碍**：不能从上述成员安全获得当前描述符集合，更不能以未知 block ABI 拦截系统回调或猜测 NSCoder 键及重建数据结构。使用未验证的 Swift Generic ABI、回调签名、原始 objc_msgSend 构造结果会有崩溃/破坏扩展注册风险。

## 方案评估及许可证

1. Apple SDK 公开路线：WWDC26 WidgetKit 说明由系统 Clear/Tinted 模式接管背景 [WWDC26](https://developer.apple.com/videos/play/wwdc2026/277/)、[WidgetKit Liquid Glass](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)、[背景移除](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background)、[iOS27用户指南](https://support.apple.com/guide/iphone/iph385473442/27/ios/27)。这与当前真机 A/B 一致。
2. [Koco Widgets 开发者说明](https://apps.apple.com/ec/app/koco-widgets-launcher-app/id6702013570?platform=watch)：1.24.0 实时玻璃及另一组 Transparent/Solid 材质，需在系统选择器重新添加相应类型。未找到源码或开发者公开实现；行为与按 kind 声明描述符吻合，但不能证明其内部采用哪种 API。不能复制或反编译它的实现。
3. [ClearAndBlurredWidgets](https://github.com/pookjw/ClearAndBlurredWidgets)：仓库 API license=null，目录无许可证，主分支最后提交 2025-07-04。作者称其为私有 API [作者自述](https://stackoverflow.com/questions/68718989/swift-widget-background-transparent/78984412)。通过 WidgetKit 自身扩展描述符路径影响系统背景，不需要把 SwiftUI glassEffect 当透底，不代表公开/安全 API。未复制项目任何实现。 [#4](https://github.com/pookjw/ClearAndBlurredWidgets/issues/4) 仍无逐实例独立解法，[#5](https://github.com/pookjw/ClearAndBlurredWidgets/issues/5) 与未合并 [#6](https://github.com/pookjw/ClearAndBlurredWidgets/pull/6) 记录 iOS27 beta EXC_BAD_ACCESS 及白底回退；[#7](https://github.com/pookjw/ClearAndBlurredWidgets/issues/7) 记录玻璃设置后系统 timer 停止。
4. 2026-12-10 Evan Bacon 讨论 Dot 默认普通桌面真实玻璃，指出需私有 WidgetKit descriptor 路径 [X 原帖](https://x.com/Baconbrix/status/2131094946790961267)（原 X 无法直接读取，公开镜像 [可见内容](https://www.xitter.gq/Baconbrix/status/2131094946790961267)）。原仓库作者的回复是其本人主张，不是 OpenAI 官方技术确认。不要抄未经明确许可的 X 代码。
5. GitHub 检索 MIT/Apache 相关 iOS WidgetKit/透明/玻璃/27.x、及 ClearAndBlurredWidgets 的有许可证 fork，未发现同时有合法许可与现代 27.x 真实主屏独立折射验证的可复用项目。[Invisibility](https://github.com/wangyiwei2015/Invisibility) MIT 但 2024 归档、输入壁纸图像和位置来生成底图；[cupertino_native_plus](https://github.com/NarekManukyan/cupertino_native_plus) MIT 但实际为 Flutter 内嵌控件，不是主屏 WidgetKit 材质。[MSPure](https://github.com/RobinVivant/MSPure)、[Glim](https://github.com/RobinVivant/Glim) MIT 且现代 iOS 组件项目，但未提供独立壁纸折射证据。[Maui.Spine](https://github.com/jonatansoderberg/Maui.Spine/blob/master/docs/wiki/widgets.md) 文档记录普通全彩桌面透明层仍会获得系统白底。
6. [App Review 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements) 要求公开 API；私有接口即使某 App 暂获放行也不是官方允许，可能升级失效、崩溃、审核失败。

## 可逆实验 C：公开 API 对照（仅设计，未实现）

在新的 Debug-only 封闭测试目录/branch 中，C0/C1 使用同一透明前景、同一完整透明 containerBackground、相同尺寸和边距，唯一变量分别是 containerBackgroundRemovable(false/true)，独立新 kind。普通浅色/深色外观，同一高对比合成测试壁纸，同格比较；记录 actual renderingMode/BG flag 与线条是否经过边缘产生几何位移。全局 Clear 仅作阳性对照，必须恢复正常图标外观。若普通外观均 BG on 且无实时位移，则排除 B 的 removable(false) 这一遗漏因子。此实验无正面证据证明能满足独立材质目标，**不能当作修复**。

## 下一步：仅在明确批准后用专用模拟器验证窄路径

- 不动现有 QA 模拟器、现有手机安装或 SunWidget 主分支；克隆隔离工程/新 Debug kind（若需要独立 bundle/target 再获确认），使用虚构前景、虚构壁纸、无 App Group/网络/个人数据。禁止写系统文件或注入其他进程。
- 先被动验证实际注册生命周期：自己的 kind 何时可读且为确切字符串、可变描述符在设置背景标志前是否已建立、setter 调用发生于哪个进程和时机、之后是否有覆盖。若还没有合法取得对象与可核验的调用顺序，停止，不调用 setter。
- 若能提供有授权的、类型明确的配置接口最优。否则仅对上述可证实 ABI 的 own-extension mutable descriptor 任何候选均应先送审；避免 XPC 回调 hook/未知 block 参数/构造整个 descriptor result。
- 若明确选择进行私有实验且上述前提成立，限定单新 kind；逐次探测真实类/签名、检查版本和生命周期、其他 kind 原样转发；任一条件不匹配回退原路径。要求比较普通组件注册、更新、动态 timer、长期刷新，检查模拟器崩溃日志与普通图标/其他组件是否被误伤。不得以 simulator 结果宣称手机通过；物理设备试验须再次批准。Release 不得带任何私有诊断或 hook。
- 安全边界：现阶段没有可证明在 iOS27.3 稳定安全的修改路径，因此没有实施任何私有 hook，不提交远端，无真机安装。继续等待 Apple 公开 iOS 单组件材质 API、受支持授权，或实验计划经用户知情批准。

