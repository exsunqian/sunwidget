# Build41 交互、气象与时间线修复

基线为远端 Build40 `e43146063d57ce3e797fb52203bb9cc77bcc42ee`（本地 `e9b3d03ef8f6da97f532fefeb82a3ef1df348871`，源码树 `9e8ec2a0c35f761304dd6adfa258e4e93ba91000`）。此项不改动桌面动画资产、原生三材质、数据桥或用户配置格式；由集成工作树另行验证整体构建与设备安装。

| 问题 | 原因 / 基线复现 | 修复及边界 |
|---|---|---|
| P2-06 | 原恢复任务第二次超时仅在 physicalID 有值且与 nearest 一致时清 requestedID。无实际中心时请求永久阻塞后续校准。 | 原850ms等待+一次无动画对齐+550ms再检保留，超时撤销请求；没有实测中心则标记自动纠偏耗尽、提供“重新对齐”。新手势/手动请求重置代次。所有可编辑条件仍依赖有效当前代次、物理中心、真实选择一致与idle，不能因超时自动启用错卡。 |
| P2-07 | 原 Reduce Motion 390pt宽时M卡343.2pt，固定stride 249.8pt，两张不变形M实例重叠93.4pt。 | 无动态模式采用每个真实卡宽+4pt间隙，首尾分别按自身宽度补齐；常规的连续3D透视和原S/M/L逻辑尺度不变。 |
| P2-10 | 原静态预览只给 petMotion .still；legacy rainWindow的16帧雨窗并不读取该值。 | 新 `desktopVisualMotionAllowed` 环境默认 true，并统一控制宠物字形、legacy雨窗；App库卡、缩略图及Workbench小素材预览明确 false，显式动态预览和桌面原许可保留。数据时间、倒计时仍按原来机制显示。 |
| P2-12 | 合成8段班表基线实际编译：仅8条工作边界，5段起始消失，却追加了之后睡眠时间。 | 在36小时最多覆盖3个民用日、每天8段（16个起止+午夜）的有限51次严格向前迭代中先收集全部边界；然后与睡眠边界并集、去重、按时间排序、取最早12条。如有截断，在最后已交付时间请求续刷新，工资刷新取两者较早；仅条目上限早于工资到期时保留其末条预计算边界，工资到期优先或平局则保持严格小于刷新时点。WidgetKit刷新仍非实时保证，不改变薪资金额计算。 |
| P2-14 | 原省份A慢返回可覆B站点列表，定位匹配的 await 之后仍可覆盖手选城市。 | 每个用户选择/禁用/退出取得新代次，省、城市和定位经每个 await 后必须仍匹配。选省先清城市，定位候选目录到达才原子设置该省和候选站点；失败保留尚未变更的选择。每个定位使用独立 CLLocationManager 和 geocoder，身份及请求代次验证，取消旧权限或地理编码回调；仍前台显式授权，不保存坐标、不发坐标至NMC。 |
| P2-15 | 原 URLSession.data(for:) 完成全量下载后才检查512KiB。 | 在响应头即核验HTTPS、官方主机、200状态、声明长度；AsyncBytes边收边计数，未知/错误/压缩后长度也不能突破512KiB，第一个超量字节停止并取消底层task。保留无跳转、ephemeral缓存/失败处理和12秒资源超时；不改变NMC天气档位。 |
| P2-16 | 原基线实际前检：双候选宏+正确身份但没有Objective-C DEBUG时错误返回0；Objective-C实现实际上要求 DEBUG。 | 候选额外必须恰好一个Swift DEBUG、一个Objective-C DEBUG=1，拒绝缺失、重复、错误值和隐蔽覆盖；普通构建规则仍不启用候选宏。 |
| P2-17 | 原独立临时UIHarness只能手工复制旧 UIRegression.swift，默认未包含Build40新测试。 | 若未预置手工测试文件，prepare.py默认集合为AppMotion40/AppMotionEditor/PreviewFamilyMotion/MotionDeck；保留显式自定义/历史fixture方式，拒绝在产品源码根目录生成测试target。 |

## 已执行的独立验证

- `python3 Scripts/check-library-motion.py`：4767项真实提取纯Swift几何、可编辑身份、超时恢复、删除后焦点，及结构门槛。含注入无中心/旧中心/不同中心/有中心状态，验证超时解除请求但不错误编辑、自动重试耗尽、自主重试与有效证明后开启。
- `Tests/PetStateMotionChecks.swift`：342 PASS（原动画映射、安全边界、密集班表延续和32种动效许可组合）。实际编译原基线的密集班表对照，证实8个边界、第五段缺失、后续睡眠错误提前纳入。
- `Tests/WeatherChecks.swift`：52 PASS（原解析场景 + 合成流512KiB精确允许、超量/未知长度/错误长度首个溢出时停止消费、头部拒绝、官方HTTPS/状态、选择代次乱序/禁用）。不实际联网、不实际定位；源码核对真实连接使用 `bytes(for:)` 与实际底层task取消，所有回写受代次约束。
- `Scripts/check-personal-glass.sh`：23 PASS；`Tests/PreflightIndependentChecks.py`：7680组合 PASS。基线缺Objective-C DEBUG却错误放行已实际复现。单元/源码验收不能代替集成Release实际二进制私有API扫描。
- `Tests/UIHarness/check-default.py`：实际临时项目组装默认测试、显式历史自定义保留、正式源码根拒绝，通过。四套UI测试按系统SDK及XCTest Swift overlay完成源码类型检查通过；App/Widget iOS 27.3 SDK源码类型检查通过。
- 新 UIHarness `MotionDeckUITests/testReducedMotionStillUsable` 扩展了临时M/M、L/L实际轮播覆盖；`testReducedMotionExistingWidePair` 专门对已有Build40 Synthetic QA-Drag-Wide+内置水獭做真实M/M、邻卡点击、详情进退及系统设置还原（缺少合成fixture则明确跳过）。这些真实UI用例需要集成代理执行，未在本分支启动模拟器或安装设备。
- 所有已通过的旧资产未重绘、未改动；未执行GitHub Actions、设备安装、远程推送或合并主分支。真正系统Reduced Motion视觉、定位授权和OS网络取消行为、桌面材质及同步仍需集成验收。

### 实际集成回归后的补正

首次完整旧UI用例在实际系统 Reduce Motion 下，三精选方→横场景失败。真实截图/AX中企鹅框 x114.8–275.5，水獭框 x279.5–622.5，可见 x279.5–390，实际tap约 x335 y330，确在水獭上。录屏显示请求发生但只移动一部分，后续重试仍非物理中心，正确禁用错误编辑并出现“重新对齐”。并非点错，不改测试容差。两张原生同宽组件此前实际测试正常。

只在减弱动态路径取消可变宽度下不可靠的原生 view-aligned ID anchor：明确前后内容间距，用 ScrollPosition 的绝对中心偏移（所有前置卡宽及实际间距、首尾半宽）驱动显式选择与物理近邻修正，避免和 ScrollViewReader 同时写；正常透视路径保持原 viewAligned/ID 方式。依然需要当代真实距离≤3pt、闲置与选择一致才可编辑；不放宽判据。SDK源码和 5172 纯几何/状态检查通过。UI测试实际系统设置恢复改为 XCTest teardown block，确保失败时仍尝试还原原值。须重新实际运行原三精选和旧State真实宽宽用例，不以数学检查冒充UI通过。
