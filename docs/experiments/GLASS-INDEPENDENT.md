# B：个别桌面组件能否独立呈现系统玻璃？

**实验问题**：iPhone 的主屏幕图标保持普通浅色或深色，只有一个小组件能否显示取样并扭曲真实壁纸的玻璃？本分支提供对照实验，**没有实测结果，不把清透、模糊、反光或系统 Clear 模式算作成功**。

## 实现和边界

同一个扩展按 kind 注册 B0（完全透明的绘图背景）、B1（全尺寸 SwiftUI 原生 `.glassEffect(.regular, in: ContainerRelativeShape())`）、B2（`.ultraThinMaterial`）。三者均保留相同的 `containerBackground(for: .widget)` 及不可移除背景策略，使用同一份带透明通道的小猪、金币、固定金额和计时器作前景。B0 空绘图不等于系统真的透出壁纸；B2 原生模糊不等于折射。选择器是三个单独的测试 kind，不是已实现任意实例动态换材质。不向脚本开放这些能力，不访问照片、壁纸、App Group 或网络，没有上传。

B 另带极窄的只读描述符诊断：仅在 27.3.x、仅在本扩展进程中检查一个**已加载**的类是否暴露三个方法。D:– 表示版本未探测，D:? 表示该类在本进程不可见，D:xxx 的三位依次为背景风格、透明、背景可移除的方法是否可见。没有主动加载私有框架，没有调用这些 setter，也没有编写全扩展的私有消息拦截器。**即使是 111，也完全不能证明系统允许改材质或接纳请求**；000/? 也不能证明其他受控实验不可能。

[Apple 的组件渲染说明](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)把系统模式与组件前景渲染分开；[可移除的组件背景](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background)并不是选择桌面宿主独立玻璃的开关。[SwiftUI glassEffect](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)只能证明请求的是原生视图材质，不能证明 SpringBoard 会为它提供壁纸。
[独立背景研究示例](https://github.com/pookjw/ClearAndBlurredWidgets)的代码对整套扩展的描述符返回链进行运行时改写，不是本库公开 API 中能获得、只属于当前 kind 的描述符句柄。该仓库当次未找到明确的源代码许可；未复制其实现或资源。改写系统回调会扩大到本扩展正式组件，因此这里不实现，也不通过修改系统、注入、截图或假渐变代替。若仅 B1 不成功，结论只适用于本实验路径，不否定该研究的可能性。诊断不得进发布产物，参见 [App Review 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements)。

## 启用 / 回滚（需本机 iOS 27 SDK；今晚不安装）

常规 Debug 和所有 Release 均不注册 B，签名、bundle ID 和原实例不变。以分支的 Debug 构建，**额外指定** `SUNWIDGET_INDEPENDENT_GLASS_FLAG=SUNWIDGET_GLASS_B`，普通 Debug 不会自动开启。例如先验证完整编译（不签名、不安装）：

```sh
bash Scripts/check.sh
xcodebuild -project WidgetHostMVP.xcodeproj -scheme WidgetHostMVP -configuration Debug \
  -destination 'generic/platform=iOS' SUNWIDGET_INDEPENDENT_GLASS_FLAG=SUNWIDGET_GLASS_B \
  CODE_SIGNING_ALLOWED=NO build
```

明日用户确认后，在已配对的测试设备沿用已有签名，Xcode 工程的 Widget 扩展 **Debug** 配置里设置上述自定义 build setting，选测试 iPhone 运行；不要把它放进 Release 或改签名标识。把 B0、B1、B2 作为普通中号组件加入同页。仅安装 A 的独立分支不会同时注册 B；无需合并 main，先做 B 组三者同屏，如需与 A 对照可用独立测试工作树汇集两组 Debug 注册，或固定位置先后拍照。移除实验组件和设置后换回原 Debug 包即回滚。

## 真机验收与判据（尚未执行）

1. 锁定同一普通浅色图标外观，禁用全局 Clear/着色。选**无隐私信息**、非纯色、没有系统额外模糊的高对比斜纹/网格壁纸；不向 SunWidget 提供该图。先拍一张此区域**没有组件**的背景，把图案本来位置作为基准。
2. 先同屏观察 B0/B1/B2，再在**同一格、同尺寸**分别取样、拍照，避免三种底板恰好盖住不同图案。脱离调试器，图标风格不变；记录路标、D 码、前景读数和屏幕表现，不把宿主 App 内预览当成主屏结果。
3. 换圆点/文字线条等第二张高对比壁纸重复；把组件移一格重复。同样在普通深色桌面重复以上步骤。先关闭降低透明度；最后打开降低透明度/减弱动态复测并**分列**，不把辅助功能回退计作初始失败。
4. 对照 **同一条壁纸线条**：越过组件边缘时是否相对 B0 出现可重复位移或弯折，且换壁纸/位置后跟随真实图案变化？一般亮边、渐变、颜色吻合、起雾、直线模糊变宽、前景金币闪亮均不算折射。没有几何变形只能记“透明/模糊”，不能称为已复现 Dock 玻璃。B0/B1/B2 都一样则记“无可分辨差异”。若只有全局 Clear 下有效，判 B 的独立目标不通过。
5. 同时确认原正式组件仍能选实例和显示；小猪、金额和计时器不被裁切。计时/渲染更新频率归 iOS 调度，不是材质测试的通过标准。

|外观 / 壁纸|系统与构建|B0 / B1 / B2 D 码和前景|同一壁纸线是否折射|移动/换壁纸响应|普通图标仍不变|结论|
|---|---|---|---|---|---|---|
|普通浅色 / 斜纹和圆点|待测|待测|待测|待测|待测|待测|
|普通深色 / 斜纹和圆点|待测|待测|待测|待测|待测|待测|
|降低透明度/减弱动态|待测|待测|待测|待测|待测|仅记录回退|

没有 iOS 真机证据时不开放为生产选项，也不合并 main。即使视觉通过，Release 前仍须移除私有诊断，仅用公开 API 复现，并经独立评审。
