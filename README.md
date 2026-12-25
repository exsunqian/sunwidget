# SunWidget

SunWidget 是一个本地优先的 iOS 原生小组件宿主。它使用 SwiftUI、WidgetKit 和 App Intents 管理、预览和配置声明式组件，目标是在不依赖服务器的情况下让用户创建自己的桌面小组件。

当前为 **0.4.0 开发候选**（新增公历视图与手动图表，等待完整 SDK/真机验收），不是完整 SWT 兼容宿主。在物理设备上已验证显式文件接力和短时原生雨窗动画；首次选择尚未同步的自定义实例仍需点击 “同步一次”。不可把上述实验推断为任意动画、脚本后台执行或完全自动发布。

## 功能

- 组件库：本地新建、审核导入 .wpack/.json、预览及导出。
- 工作台：可视编辑、受限 JSON 源码、静态素材及原生样式；组合库共有 17 种可复用积木，包括月历、周带、日期点阵及手填折线／正负柱图。
- 试用路径：工作台 → 选择模板或添加模块 → 编辑数列／主题 → 预览；也可从 [独立示例包](Examples/) 导入验证。月历无需日历授权，示例数列不代表实际个人记录。
- 三层参数：通用共享、组件共享、实例独立；仅声明允许的同类型参数继承，实例可新增自定义类型。
- 桌面两级配置：组件 → 实例；既有已接收缓存直接显示，内置只读示例拥有独立身份；新用户实例首次同步以主屏实际接收回执为准。
- 本地安全校验：有界输入、声明式模式、原子缓存及失败回退；不执行任意 JS，不读取未经授权的系统数据。

三个动物示例是静态原创素材及示例值；并未实现实时工资、气象或角色动画。雨窗有完整的16相位数据，系统主屏采用已验证但非标准持续动画能力的公共动态 Text 字体遮罩技巧，系统负载、减少动态效果和未来 iOS 更新仍可能使其降级。

### 动物素材（0.4.1 开发分支）

在工作台打开「模块库 → 动物素材」：14 种动物各有毛绒、像素和动漫三份原创图。可将不同画风分别加入同一组合，也可从一个已有图片模块内单独替换。它们是本地静态图，不是动画。查看[两页素材图鉴](docs/animals/README.md)或[绘制源码](Artwork/Animals/README.md)。

## 启动开发

需要 macOS 上的 Xcode 27.3（或支持相应 SDK 的更新版本）。打开 `WidgetHostMVP.xcodeproj`，选择自己的签名 Team；公开默认 bundle 标识只是示例，可复制 `Config/Local.example.xcconfig` 到未纳入版本管理的 `Config/Local.xcconfig` 后填写自己的唯一标识和 Team。

App 与 Extension 的身份、Widget kind、文件类型都由同一个配置派生。已有开发安装若需就地更新，必须在本地配置保留旧标识与签名 Team；不要卸载、重建实例身份或改变现存 Widget kind 来“升级”。公开默认配置不会使用其他人的签名身份。

    xcodebuild -project WidgetHostMVP.xcodeproj -scheme WidgetHostMVP \
      -configuration Debug -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath build/Simulator CODE_SIGNING_ALLOWED=NO build

签名安装需要用户为自己的设备授权。个人免费开发团队的能力、配额和签名有效期受 Apple 约束。本工程未要求 App Group 或自建服务器，不会自动创建开发者账号/购买订阅。Debug 版的独立实验组件只允许合成17B文件；Release 编译排除该探针。

## 测试与文档

- [本批组件选型与公开资料](docs/ECOSYSTEM-RESEARCH-2026-12-25.md)
- [最新架构设计](docs/ARCHITECTURE.md)
- [更新日志](CHANGELOG.md)
- [开发与贡献约定](CONTRIBUTING.md)
- [动画技术参考与许可声明](docs/ANIMATION-ATTRIBUTION.txt)

`./Scripts/check.sh` 可运行领域、导入和组合模块校验；工作台独立测试源码位于 App/Tests；构建/测试报告留在本地。模拟器通过不等同物理桌面通过。不要提交签名材料、设备截图、原始日志或实际用户数据。
