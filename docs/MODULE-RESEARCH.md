# SunWidget 可视化内置模块研究与规划

研究日期：2026-12-24。本文是公开调研和功能路线，**不是已实现功能的证明**。

## 1. 当前基线和设计目标

SunWidget 0.2.1 的 [声明模型](https://github.com/exsunqian/sunwidget/blob/main/Shared/WidgetModels.swift)、[原生渲染器](https://github.com/exsunqian/sunwidget/blob/main/Shared/NativeRenderer.swift) 与 [架构说明](https://github.com/exsunqian/sunwidget/blob/main/docs/ARCHITECTURE.md) 已核对。现有布局只含 `metric`、`rainWindow`，有四个文本槽、主题色、单帧海报、雨量和动画开关；不能自由叠放多个元素。三动物示例是原创静态图和示例数字；普通新实例仍需首次显式同步。16相位雨窗短时8fps已有实机证据，不是普通GIF/任意动画支持；独立Dock玻璃未经证实。

目标是「像搭积木一样自行组合」，不再为每种组件重复手写整套页面。首先加入可验证的原生渲染原子，然后加入计算、状态与数据源，最后扩展权限和平台能力。

## 2. 产品与开源参考

以下基于开发者官方说明与实际仓库。仅参考功能概念、公开API和结构，不复制品牌、保护素材、模板、社区作品、产品专有实现。

| 来源 | 可借鉴模块 | 许可与边界 |
|---|---|---|
| [Widgy](https://apps.apple.com/us/app/widgy-widgets-home-lock-watch/id1524540481) | 可视层编辑器；文本、照片、符号、图形、图表、变量、列表、线性计量、环图、导入导出；尺寸、主题、着色预览 | 商业App，免费下载但有内购；学习模块分类、参数驱动和编辑体验，不复制UI资产、动态实现。 |
| [Widgetsmith](https://apps.apple.com/us/app/widgetsmith/id1523682319) / [官方FAQ](https://widgetsmith.app/widgetsmith-faq) | 照片、相册切换、日期/时间、事件、倒计时、时区、主题保存、按时段展示 | 商业产品，部分功能依赖授权/付费；独立实现。 |
| [Koco Widgets](https://apps.apple.com/us/app/koco-widgets-app-launcher/id6702013570) | 多种风格与尺寸、时钟/日程/倒数、主题、快捷功能、提醒完成、Live Activity | 商业内购；其直接启动、动图、通知红点和实时玻璃行为不等于公共API证明。 |
| [Scriptable原生元素](https://scriptable.app/docs/reference/listwidget/) / [WidgetStack](https://scriptable.app/docs/reference/widgetstack/) / [WidgetDate](https://scriptable.app/docs/reference/widgetdate/) | 文字、图片、日期、间距、栈、进度和交互；原生元素分层 | 参考官方API，不在SunWidget执行Scriptable JS；其宿主能力不等于本项目免费签名能力。 |
| [Scripting Widget API](https://scriptingapp.github.io/TestFlight/guide/Widget/Widget%20API) / [Quick Start](https://scriptingapp.github.io/TestFlight/zh/guide/Widget/Widget%20Quick%20Start) | TSX/SwiftUI组件化、同一脚本不同尺寸与参数、时间线、专用背景 | 不能确认商业高级功能免费，不复制脚本环境、私有API或模拟透明。 |
| [ScriptWidget Runtime API](https://github.com/everettjf/scriptwidget/blob/main/docs/scriptwidget-runtime-api.md) | 栈/网格、文字/标签、形状、计量、图表、图片、日期、按钮；组件平台差异及材质边界 | [Apache-2.0](https://github.com/everettjf/scriptwidget/blob/main/LICENSE)，GitHub 324 stars。作者明确预览GIF可能在iOS桌面静止；iOS列表只呈现能容纳的行；内部磨砂不等于系统壁纸玻璃。 |
| [WidgetExamples](https://github.com/pawello2222/WidgetExamples) | SwiftUI/WidgetKit配置、倒计时、交互、Activity实际代码示例 | MIT，1109 stars；作者另列私有API示例，本项目只参考公开API，剔除AppGroup依赖。 |
| [Weather-Cal](https://github.com/mzeryck/Weather-Cal) | 可配置多个模块、日期/事件/天气/电量的布局参数 | MIT，825 stars；原为Scriptable脚本，不能直接导入本项目。 |
| [iWidget](https://github.com/Littleor/iWidget) | 原生WidgetKit的开源宿主示例 | GPL-3.0，353 stars；只借鉴功能思想，不把GPL代码直接并入许可未确定的仓库。 |
| [scriptable-habit-tracker](https://github.com/seth-woo/scriptable-habit-tracker) | 点阵显示目标周期，颜色/标签/日期 | MIT，17 stars；重新实现日期算法，不将经过天数误作完成记录。 |
| [monthly-theme-widget](https://github.com/simonberner/monthly-theme-widget) | 午夜更新日期、每月主题 | MIT，4 stars；参考择时Timeline。 |
| [ios-scriptable-widgets](https://github.com/xditya/ios-scriptable-widgets) | 日历/时间/事件/提醒、月份进度组合 | MIT，2 stars；只借鉴声明式离线计算思想。 |
| [dawnly](https://github.com/theakhinabraham/dawnly) | 本地专注计时，根据结束日期派生剩余时间 | MIT，1 star；原项目依赖AppGroup/Live Activities，SunWidget应改为自有缓存与系统动态时间。 |

Stars和许可为本次GitHub API元数据快照，不是源码成熟度证明。若未来使用任何开源代码，必须先确认具体文件许可并保存相应声明；未获明确许可的项目即使公开可见也不复制代码。

## 3. P0 首轮可视组装原子（12种，拟议，待composition代码实际集成）

| 模块 | 场景 | 实现及更新方式 | 参数和验收 |
|---|---|---|---|
| 标题 Title | 组件名、今日焦点 | SwiftUI.Text | text 1…80字；组件层/实例层，不允许全局标题串改。 |
| 正文 Text | 便签、座右铭、状态、数据展示 | 实际文本 | 有界text、语义字号、限制行数；预览与桌面无裁切。 |
| 符号 Symbol | 日历、目标、天气、心情 | `Image(systemName:)` 运行时系统符号白名单 | name、色彩、尺寸；未知符号拒绝或明确替代，不复制外部图标包。 |
| 图片 Image | 原创角色、本地照片、插画 | PhotosPicker/Files显式选择，解码/缩小为合法资源 | PNG/JPEG单张≤256KiB、≤768px/400000像素，包≤1MiB；不读整个相册。 |
| 分隔线 Divider | 分区、卡片层级 | 原生Divider/Rectangle | 色彩、间距，无行为。 |
| 空间 Space | 留白、对齐 | 有界固定Spacer | bounded scale/spacing，不把后续内容推出边界。 |
| 线性进度 | 储蓄、目标、项目完成率 | `ProgressView(value:)` 或确定性路径 | finite value∈[0,1]，真实比例+百分比，不是装饰线。 |
| 圆环进度 | 习惯、预算、周期目标 | `Circle.trim` | 0/1端点真实空/满；避免iOS circular样式可能不定进度。 |
| 日期 Date | 今日日期、纪念日 | Foundation Calendar/DateFormatter；时间线按本地午夜更新 | locale、时区、格式；跨月、闰日；迟刷不假称实时。 |
| 星期 Weekday | 周历、工作日历 | 同一日历/时间线 | 星期起始/locale；匹配实际日期。 |
| 时钟 Clock | 数字世界时间 | entry timestamp+时区格式；候选系统择时请求 | 时区合法、12/24h及DST；只在动态API真机证实后称实时，不用固定Date(.time)冒充当前时钟。 |
| 倒计时 Countdown | 节日、下班、会议、专注 | `Text(timerInterval:pauseTime:countsDown:)` 或 SystemFormatStyle.Timer | 目标UTC/时区，start/end有序，过期停零不转为正计时；动态Text独立于timeline刷新。 |

12种核心均可使用公开系统框架与本地数据，不需要自建服务、API key、付费订阅或新entitlement；仍须本版编译、真实交互、桌面验证后才标记实现。主题颜色、系统字体、辅助功能优先，不依赖颜色唯一识别。

布局建议：纵向/横向/两列网格，间距2…16pt、背景纯色或2–3色渐变、有限圆角；至多12个模块、稳定UUID，可重排增删。优于第一版立即支持任意XY、递归场景：更容易适配小中大、限制内存、避免视觉错位。待实测再加入Overlay和网格权重。

## 4. P1 后续离线功能模块（均拟议）

| 优先项 | 渲染或状态 | 数据与边界 |
|---|---|---|
| 月历/周历 | 日期网格 | 7×≤6格，Foundation.Calendar、周起始和当前日；系统日历事件另需授权。 |
| 多事件倒计时 | 列表+动态时间 | `events[≤6]{id,title,targetUTC,timeZone}`；排序、过期策略，不常驻后台。 |
| 下班倒计时/时间进度 | 多段时程 | 季节工作时间、午休、节假日/调休、个人覆盖；编译成具体日期及区间；午休、非工作日停算，不实时JS。 |
| 工资估算 | 本地计算 | 月薪÷当月实际工作日÷每日有效390分钟，货币和日期；实际收入与估算区分，不能保证每秒更新；验证冬夏边界、调休、月薪归一。 |
| 点阵/月进度 | 日期/明确记录 | 31格或年度历日；习惯记录另存 `{civilDay,done}`，不是经过一天即完成。 |
| 本地清单 | 小规模状态 | `items[≤8]{id,title,done}`；静态读取后再用明确AppIntent勾选。无AppGroup时需设计扩展本地状态、冲突/重放及回传；不假称双向同步。 |
| 本地计数器 | 喝水/任务/打卡 | instanceID+moduleID+revision+有限数值；明确增减、撤销，防重复触发，实例隔离。 |
| 简单统计图 | 折线、柱、分段、小趋势 | `points[≤31]{day,value}` finite有界；Swift Charts或原生Path，真实数据、空值/单位/日期清晰。 |
| 时段换图/主题 | 晨间、上班、午休、夜间 | 原创图/颜色、时段枚举与固定资源引用；少量可预测timeline，iOS不承诺秒级切换。 |
| 完整姿态/粒子 | 原创雨雪/角色动作 | 已测16相位技术；每相位完整姿态与连续分布，静态回退，Reduce Motion/低电量降级。验60秒以上、多实例、内存，拒绝任意GIF和Canvas常驻。 |

现有WPACK已经可以配置静态便签、日期卡、数值目标、主题图文、手动天气、原创海报和真实内置雨窗；它们是原两种scene的模板变体，不是P0/P1新模块或真实数据集成。

## 5. P2 系统数据与平台功能（另行验证）

- **日程/提醒**：EventKit。App端按需请求读取，选择指定日历，只传少量快照（标题/时间/完成状态）及更新时间。完成提醒需明确操作；撤权清缓存请求刷新，但系统旧归档可能暂时保留。
- **天气**：独立provider，优先国内气象数据，核实际来源的稳定性、条款和数据授权。NMC网页接口可用不等于正式长期API。[WeatherKit](https://developer.apple.com/weatherkit/) 的调用额度依附Developer Program会员，不能列入当前免费签名能力。缓存带来源、更新时间、失效状态，数据未知便显示未知；定位按需授权。
- **健康**：HKHealthStore按类型只读授权和摘要，签名能力先验证；拒绝授权不能伪报0步/0心率，读权限不能简单区分无数据与未授权。禁止公开真实健康历史、定位、薪资或用户文件。
- **快捷操作**：本App深链/明确AppIntent；外部App仅官方支持且实际验证的链接，不枚举所有安装App，不制作虚假第三方通知红点或任意跳转代码。
- **锁屏/StandBy/Live Activities/控制中心**：各自family/target与物理测试，不把主屏能力扩大为永久实时活动或常驻后台。
- **系统玻璃**：按 [WidgetKit官方适配](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass) 设置containerBackground及fullColor/accented/vibrant适配。系统根据主屏外观替换或移除背景，本地SwiftUI磨砂或渐变不能当作独立Dock玻璃；不使用私有SpringBoard接口。

## 6. 具体数据结构与验收

拟新增 `composition` scene，兼容原式声明：

```text
CompositionSpec {
  layout: vertical | horizontal | grid
  spacing: Double (2...16)
  appearance?: { gradient: [ColorBinding] (2...3), radius: Double (0...32) }
  modules: [ModuleSpec] (1...12)
}
ModuleSpec {
  id: UUID
  kind: closed enum (12 P0 kinds)
  value?: BindingSpec
  caption?: BindingSpec
  tint?: BindingSpec
  image?: Data
  scale: small | medium | large
}
```

逐kind限制字段及类型，不允许任意执行表达式、脚本、文件路径、外链、未知嵌套键或越权API。标题绑定不可全局共享；其余仅schema明确声明才可继承。定时采用有界时间策略，不混用文字和任意数字转换。RenderPlan保留typed数字、时间、图像资源，通过同源验证器，而非截图。保留旧WPACK、UUID、缓存；新版scene旧解析器应明确拒绝而非静默白屏。图像、海报、动画互斥或有明确预算；包和发布≤1MiB、总缓存≤12MiB，资源先尺寸校验再解码，多实例内存另验。

**验收清单**：

1. 实际App工作台增删、重排、编辑、保存、再打开，数据一致。
2. 三层参数与同组件多个独立实例互不覆盖；非法类型/值、日期、重复ID、超限文件拒绝且原数据保留。
3. 旧项目实际渲染，新版错误明确提示。
4. 小/中/大、浅/深/系统着色、Reduce Motion实际效果与无障碍审查，不遮挡。
5. 实际Widget首次接力、缓存回退与修订证据；每种实时功能分别物理测试（时钟、倒计时、连续雨）。首次同步不能消除，直到配置桥及实际包传输实测成功。
6. 离线模块飞行模式从冷启动可用，日期/计时准确；网络数据断网时标注时效且不造数。

### Apple 原始技术文档

- [动态日期/计时器](https://developer.apple.com/documentation/widgetkit/displaying-dynamic-dates)
- [SystemFormatStyle](https://developer.apple.com/documentation/swiftui/systemformatstyle)
- [Widget时间线机制](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)
- [AppIntent实际交互](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)
- [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker)
- [ProgressView](https://developer.apple.com/documentation/swiftui/progressview)
- [Swift Charts LineMark](https://developer.apple.com/documentation/charts/linemark)
- [EventKit权限](https://developer.apple.com/documentation/eventkit/accessing-the-event-store)
- [HealthKit授权](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)
- [Widget定位](https://developer.apple.com/documentation/widgetkit/accessing-location-information-in-widgets)
- [Widget deep linking](https://developer.apple.com/documentation/widgetkit/linking-to-specific-app-scenes-from-your-widget-or-live-activity)

结论：首轮不是无限扩展模板商店，而是12种真实原子、布局容器、颜色与素材。先解决每种组件都必须重新绘制和编写整个小组件的问题，再引入计算、持久状态、数据源和系统授权。本文未进行本轮构建及真机测试，实施结果须另行验收。
