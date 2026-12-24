# A 实验：由桌面系统接管小组件背景

**状态：实验分支，待 iPhone 真机验证；不替换正常 SunWidget，不要求重新发布组件。** 测的是系统 Clear 桌面外观，不是让一个实例在任意外观下强制折射壁纸。

### 构造与对照

Debug 编译的现有 Widget Extension 注册独立的「玻璃 A · 跟随系统」，小号/中号，无权限、网络、用户数据、签名或迁移改动。Release 不包含实验入口。保留系统内边距与系统裁剪，不自行描绘整块圆角的高光。色块是对照而不是假玻璃：`containerBackground(for: .widget)` 内只有自适应纯色，配置显式允许系统移除。前景不铺底图，包含原创新绘的透明 PNG（粉色存钱猪/薄金色硬币）、单独的系统着色圆点、¥126.50 校准字样、倒计时及微动星光。图片请求 fullColor；是否保色看实际系统。两个路线可使用同一个前景，以免素材差异混入比较。

角标显示 WidgetKit 实际给的 renderingMode 与 showsWidgetContainerBackground；**不能把 accented 自动判成 Clear**，它也可能是 Tinted。倒计时最多 15 分钟，Timeline 请求由系统安排，不表示可以指定每秒刷新；星光是现有字体与系统 timer 的实验性组合，不依赖逐帧刷新。减少动态效果、低亮或缺少字体时不画动态星光。背景透色、背景模糊与完全复刻 Dock 是三件不同的事。[Apple：小组件在着色与 Liquid Glass 下的设计](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)；[可移除的小组件背景](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background)；[图片保留自身颜色](https://developer.apple.com/documentation/widgetkit/widgetaccentedrenderingmode/fullcolor)。

### 明日验收入口

1. Mac 用现有 Xcode、原签名配置和同一设备，从本分支编译 **WidgetHostMVP / Debug**，不要卸载旧 App。打开一次 App，长按桌面，添加「SunWidget」下的「玻璃 A · 跟随系统」。不需要配实例、点发布或额外授权。只看到普通“SunWidget”时先查 Debug 构建及小组件库，不要用主 App 预览代替。
2. 放在壁纸明暗或色块交界处；让 Apple 自带小组件留在邻近位置作对照。保持同一个 A 实例大小、位置、内容不变，依次切换桌面默认/浅色、深色、Clear、Tinted。如按钮叫「透明」或「色调」，以设备实际系统菜单为准。记录手选模式与角标原文，不能靠角标反推 Clear。
3. 换成另一张对比明显的壁纸或移到壁纸图案明显不同的位置，复测 Clear。这一步避免把某一张壁纸的相似底色误判为透底。记录：纯色底是否被移除、边缘与系统材质表现、粉/金是否保色、金额可读、控制圆点色、倒计时与星光在 60 秒内是否变化。另测减少动态效果；不承诺与 Dock 逐像素一致。
4. 回到正常桌面外观，A 应回到普通背景；现有非实验实例仍显示原有内容。若测试 B 分支，保持同一壁纸/位置/系统设置、尽量同一物理时间，换同签名 Debug 包重复，再顺序对照；两次安装不是两个不同 App，无需改变 bundle ID。释放后系统缓存可导致短暂旧画面。
5. 实际验收：**背景**、**全彩前景**和**动态前景**分别判定通过、失败或未测；有半透明并不等于可在普通外观强制独立玻璃。示例记录如下。仅在用户认可并确认主线兼容后才考虑合并。请勿将包含私人壁纸或通知的截图直接提交到公共仓库。

| 桌面外观/壁纸 | 系统 mode / BG | 背景随壁纸、边缘表现 | 猪/币颜色、金额可读 | 60s 计时/星光 | 结果 |
|---|---|---|---|---|---|
| 默认或深色 / 1 | 未测 | 未测 | 未测 | 未测 | 待验 |
| Clear / 1 和 2 | 未测 | 未测 | 未测 | 未测 | 待验 |
| Tinted / 1 | 未测 | 未测 | 未测 | 未测 | 待验 |

### 可重复检查

Linux 或 macOS：`python3 Tests/GlassPublicProbeChecks.py`；Xcode 安装有 iOS Simulator SDK 18+ 时，`./Scripts/check.sh` 也会对实验的 WidgetKit Swift 源文件单独 typecheck；这一步不等于整 App 达到 iOS 27 项目要求。完整模拟器和真机的最低 SDK、签名与生产流程均不改变。
