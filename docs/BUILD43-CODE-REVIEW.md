# SunWidget 0.7.0（43）本机构建与代码评审

2026-12-29 · [exsunqian/sunwidget · main · 272a5ae](https://github.com/exsunqian/sunwidget/tree/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e)

以下发现和复现数据来自修复前的基线。三项问题均已在本分支修复，参见[修复后的测试结果与限制](BUILD43-FIX-TESTS.md)。

| 问题 | 修复提交 | 回归用例 |
| --- | --- | --- |
| P1 大型私密备份无法读回 | [9154b44](https://github.com/exsunqian/sunwidget/commit/9154b44395d6c845d3155174c7440b5d6aa36a7c) | [备份读回与逐组件恢复](../Tests/ProjectBackupChecks.swift) |
| P2 共享配置恢复后沿用旧快照 | [9154b44](https://github.com/exsunqian/sunwidget/commit/9154b44395d6c845d3155174c7440b5d6aa36a7c) | [依赖更新及独立班表](../Tests/ProjectBackupChecks.swift) |
| P2 城市设置抢占组合调度 | [551e26b](https://github.com/exsunqian/sunwidget/commit/551e26bf53f57800f523579ae71925265d7b96f8) | [组合布局与刷新边界](../Tests/CompositionChecks.swift) |

## 评审发现

### P1　大型旧数据的私密备份可以保存，却无法读回

[ProjectBackup.swift 第 53–64 行](https://github.com/exsunqian/sunwidget/blob/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e/App/ProjectBackup.swift#L53-L64) · [HostPersistence.swift 第 1083–1092 行](https://github.com/exsunqian/sunwidget/blob/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e/Shared/HostPersistence.swift#L1083-L1092)

宿主可以在恢复模式下打开不超过 160 万个 JSON 节点的旧数据。私密备份写入前只检查字节上限，读取时还要求节点数不超过 72 万。用户如果相信备份成功提示并清理原记录，可能失去恢复途径。

**本机复现**　用 36 个合成组件、每个 730 天的例外班表模拟旧数据。宿主成功进入恢复模式，备份箱保存了 6,642,119 字节、742,256 个节点的文件。立即读回得到「校验失败：JSON深度或节点超限」。这针对大体量旧数据，普通小型备份的现有测试通过。

**建议**　保存前按实际读取规则预检，并在提示成功前读回验证。对现有超限私密备份提供有界的分组件恢复或拆分路径，在写入宿主前继续执行正常容量限制。增加跨越 72 万节点的读写往返测试。

### P2　恢复全局值后，手动同步可能复用旧快照

[ProjectBackup.swift 第 116–155 行](https://github.com/exsunqian/sunwidget/blob/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e/App/ProjectBackup.swift#L116-L155) · [HostPersistence.swift 第 982–989 行](https://github.com/exsunqian/sunwidget/blob/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e/Shared/HostPersistence.swift#L982-L989)

全项目私密恢复会改变共享值，但只清除备份中直接列出的实例的暂存快照。之后创建的组件仍可受全局值影响。自动共享通道不可用时，手动同步可以继续发出恢复前的内容。

**本机复现**　在临时磁盘仓储中备份强调色 `#112233`，随后新建组件 B，将全局色改为 `#CC0000` 并暂存 B。通过实际仓储执行恢复，再手动同步 B，返回的发布 ID 和字节均与旧快照相同，颜色仍为 `#CC0000`。同一状态重新编译得到 `#112233`。成功执行自动发布准备通常会清除此暂存，因此重点影响手动回退路径。

**建议**　在合并完成后对比 `affectedRenderIDs(from:)`，若包含待发布的实例就清空 `pending`，让下次同步重编译。补测备份后新增的组件继承全局颜色和共享班表两种情形。

### P2　天气配置会跳过组合组件的班次刷新时间

[HostWidget.swift 第 139–173 行](https://github.com/exsunqian/sunwidget/blob/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e/Widget/HostWidget.swift#L139-L173) · [PackageImport.swift 第 348–359 行](https://github.com/exsunqian/sunwidget/blob/272a5ae73d14b0dbf56e5b93bcb74e5a7649837e/App/PackageImport.swift#L348-L359)

给「窗边听雨」选城市后，在工作台追加下班倒计时，组件转为组合布局，城市仍保留。时间线提供器发现城市就立即返回天气刷新策略，后续班次和组合调度不会执行。

**验证范围**　生产代码生成的快照同时带有天气站和班表。模拟上海时间 08:59 时，组合模块要求 60 秒后刷新。天气分支在无数据时请求 15 分钟后刷新，有数据时常规间隔可达 45 分钟。提前返回由源码确认，未实测桌面延误时长。

**建议**　让组合调度保留班次条目，合并天气与组合两者中更早的刷新时间。如果组合布局不显示天气，则跳过天气请求。补测跨班次、跨午夜和天气请求失败。

## 本机构建和验证

| 检查 | 结果 |
| --- | --- |
| Xcode 27.3（27C47），iOS SDK 27.3 | macOS 27.2.1，Apple Silicon |
| Debug · 通用 iOS 模拟器 | 通过，App 和扩展均为 arm64、x86_64 |
| Release · 通用 iOS 设备 | 通过，App 和扩展均为 arm64 |
| `Scripts/check.sh` | 退出码 0，含资源、班表、领域逻辑、备份、导入、组合、天气、App 与扩展类型检查 |
| 批量删除、异步仓储、持久化、共享桥 | 各 24、53、27、59 项通过 |
| 工作台保存权限、草稿写入、组件库几何 | 各 86、8、5,172 项通过 |

使用项目默认配置，未启用私有材质实验。首次在沙盒内执行时 SwiftUI 宏插件被阻止，改由本机 Xcode 正常执行后通过。两个 ZIP 均已通过完整性检查，包含无签名的 .app 和内嵌 .appex。设备包需要签名后才能安装。未安装或启动应用，未执行 UI 自动化、真机 Keychain 共享或 WidgetKit 桌面回执测试。

**编译警告**　`App/HostUI.swift:2876` 的类型选择器将非 Sendable 回调转为 Sendable，建议核实主线程隔离。该警告本身不能证明存在数据竞争。`App/WeatherLocation.swift:15,54,56,82` 调用了已弃用的地理编码接口。Release 还提示支持 iPad 时需检查支持的屏幕方向配置。

## 复查方法

从仓库根目录运行[复查脚本](../Tests/ReviewChecks/ReviewChecks.swift)。脚本使用临时目录和合成数据，打印当前分支的实测值。退出成功仅表示观察完成，正式回归断言在上表所列用例中。

```bash
bash Tests/ReviewChecks/run.sh
```

从仓库根目录可重跑构建和主测试。构建缓存存放在临时目录中。

```bash
buildroot="$(mktemp -d)"
xcodebuild -project WidgetHostMVP.xcodeproj -scheme WidgetHostMVP \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$buildroot/simulator" CODE_SIGNING_ALLOWED=NO build
xcodebuild -project WidgetHostMVP.xcodeproj -scheme WidgetHostMVP \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$buildroot/device" CODE_SIGNING_ALLOWED=NO build
./Scripts/check.sh
```
