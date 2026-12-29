# SunWidget

SunWidget 是一个本地优先的 iOS 原生小组件宿主。它使用 SwiftUI、WidgetKit 和 App Intents 管理、预览和配置声明式组件，目标是在不依赖服务器的情况下让用户创建自己的桌面小组件。

当前 **0.7.0（26）开发候选**。一个组件独立配置，可复制、恢复声明版本及自动本地更新。采用原生 WidgetKit 尺寸，真实六类天气及三动物多时段完整姿态，支持班表、部分请假、加班、今日／月累计估算。单 WPACK/JSON 声明及快照各4 MiB。普通背景可自选RGB，跟随系统使用真实系统外观；个人隔离Debug验收可选择普通、透明玻璃、折射玻璃三个独立原生 kind；公开正式单 kind 仍不含独立玻璃，默认不启用私有接口。自动本地数据桥在合成的独立真机实验中已验证，当前真实宿主待真机验收；显示时刻受iOS调度。不执行任意SWT代码。

上一版 0.6.3 的独立 iOS 27.3 真机三材质和原小猪／企鹅／水獭动效已通过回归；本轮改动需重新验收。

## 功能

- 组件库：「我的组件 / 内置精选」管理页，默认左右滑动的原生居中3D透视卡片，亦可切换紧凑网格；搜索/筛选/排序。三个内置（小猪、企鹅、水獭）是固定可编辑组件，直接配置后桌面使用同一组件；可复制为独立组件、确认恢复默认设计，不删除原内置。旧用户作品保留。支持本地新建、审核导入 .wpack/.json、预览及导出。
- 工作台：可视编辑、受限 JSON 源码、静态素材及原生样式；组合库共有 19 种可复用积木，包括月历、周带、日期点阵、手填折线／正负柱图、下班倒计时及今日工资估算。
- 试用路径：工作台 → 选择模板或添加模块 → 编辑数列／主题 → 预览；也可从 [独立示例包](Examples/) 导入验证。月历无需日历授权，示例数列不代表实际个人记录。
- 参数：全局与此组件独立配置；旧多实例按有效设置拆分，老桌面选择有效。组件可添加自己的声明字段。
- 桌面配置：个人三原生kind仅组件、动物、动画，材质在添加时选择；公开单kind还可选择有效系统外观。普通颜色在App设置，保存后自动尝试本地发送；已接收为准，实际刷新由系统决定。
- 本地安全校验：有界输入、声明式模式、原子缓存及失败回退；不执行任意 JS，不读取未经授权的系统数据。

三动物主题使用完整姿态原生彩色字形和透明静态图。非工作时按实际班表与睡眠时段变换动作；水獭在用户选城市并启用真实天气后使用中央气象台数据，App组件库和详情共用同城真实查询缓存；桌面独立读取。天气无有效观测时明确标注预报/过期，不假装实时。其他动物样式仍为静态插画。动态Text驱动的短循环受系统负载、减少动态效果及未来系统版本影响，不宣称任意实时动画。
默认模板使用精品主题，通用组装和 JSON 保留为高级编辑。

### 工作日组件（0.5.0）

在工作台选择「下班倒计时」或「今日工资估算」。在全局或此组件设置工作时段、部分日和加班；如需金额，在该组件中启用并填写本地月薪。下载 [两个示例包](Examples/Workday/) 或阅读 [工作日与隐私边界](docs/ARCHITECTURE.md)。不连接银行或日历账号。桌面含最近同步起连续14日内派生班表及估算，原始月薪留本机 App；派生数据本机通过专用 Keychain group 共享，不上服务器。App 数据可能随系统备份；Keychain流转不可同步、设备专用。

### 动物素材（0.4.1 开发分支）

[帝企鹅幼崽 · 接住一片雪](Artwork/Animals/EmperorChick/) 是独立的纯代码绘制实验，包含静态图、透明图、[GIF](Artwork/Animals/EmperorChick/media/Penguin.gif)、[高清 MP4](Artwork/Animals/EmperorChick/media/Penguin.mp4)、源码和后续绘制方案。尚未接入小组件。

在工作台打开「模块库 → 动物素材」：14 种动物各有毛绒、像素和动漫三份原创图。可将不同画风分别加入同一组合，也可从一个已有图片模块内单独替换。它们是本地静态图，不是动画。查看[两页素材图鉴](docs/animals/README.md)或[绘制源码](Artwork/Animals/README.md)。

## 启动开发

本分支的备份恢复与小组件调度修复见[代码评审](docs/BUILD43-CODE-REVIEW.md)和[测试记录](docs/BUILD43-FIX-TESTS.md)。

需要 macOS 上的 Xcode 27.3（或支持相应 SDK 的更新版本）。打开 `WidgetHostMVP.xcodeproj`，选择自己的签名 Team；公开默认 bundle 标识只是示例，可复制 `Config/Local.example.xcconfig` 到未纳入版本管理的 `Config/Local.xcconfig` 后填写自己的唯一标识和 Team。

App 与 Extension 的身份、Widget kind、文件类型都由同一个配置派生。已有开发安装若需就地更新，必须在本地配置保留旧标识与签名 Team；不要卸载、重建实例身份或改变现存 Widget kind 来“升级”。公开默认配置不会使用其他人的签名身份。

    xcodebuild -project WidgetHostMVP.xcodeproj -scheme WidgetHostMVP \
      -configuration Debug -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath build/Simulator CODE_SIGNING_ALLOWED=NO build

签名安装需要用户为自己的设备授权。个人免费开发团队的能力、配额和签名有效期受 Apple 约束。本工程不要求 App Group 或自建服务器；自动本地桥需要同一开发团队授予两个签名进程专用 Keychain Sharing group，不会自动创建开发者账号/购买订阅。Debug 版的独立实验组件只允许合成17B文件；Release 编译排除该探针。

## 测试与文档

- [本批组件选型与公开资料](docs/ECOSYSTEM-RESEARCH-2026-12-25.md)
- [最新架构设计](docs/ARCHITECTURE.md)
- [更新日志](CHANGELOG.md)
- [开发与贡献约定](CONTRIBUTING.md)
- [动画技术参考与许可声明](docs/ANIMATION-ATTRIBUTION.txt)

GitHub 自动构建和测试工作流已移除；本机仍可按需手动执行构建与检查。`./Scripts/check.sh` 可运行领域、导入和组合模块校验；工作台独立测试源码位于 App/Tests；构建/测试报告留在本地。模拟器通过不等同物理桌面通过。不要提交签名材料、设备截图、原始日志或实际用户数据。
