# Build41 工作台与参数事务修复 (隔离候选)

基线：远端 `e43146063d57ce3e797fb52203bb9cc77bcc42ee` 与本机 e9b3d03 树 `9e8ec2a0c35f761304dd6adfa258e4e93ba91000` 一致。本文仅说明 C 组 App 入口及共享颜色/布局修改；B 组仓储事务、文件读取与预算变化单列、A 组最终集成，未合主分支。

- **P1-02**：工作台、JSON、可视、格式化、确认和主题替换统一使用不可变 `WorkshopSaveAuthority`：组件声明ID、真实内部记录UUID、基础版本、原始规范声明SHA。保存确认冻结准确字符串及本地附件快照；380ms校验只决定预览，不授权写入。最终仓储 update 事务内对当期真实状态再次确认这四项，不接受草稿中自选的新身份。A→B相同版本、删除同ID再导入、原声明同版本异内容均拒绝；不擅自清理已有工资/班表/独立参数。
- **P1-03**：参数草稿复制实际记录并利用真实全局、实际覆盖、班表、天气及外观编译、编码和解码完整发布计划，不写档、不排队。保存及恢复继承前同步重新校验；B组 `HostRepository.update` 最终在同一事务提交前验证所有真正受影响实例。保存错误不关闭编辑器、不报告成功。工作台也校验真实记录和声明默认。101字符footer即使满足160通用字段约束，发布计划仍拒绝，100通过。
- **P2-05**：实际用户文件导入有 security scope，删除 URL 元数据→再次 open 的双路；共享 `AtomicFiles.readChecked` 使用一个 fd，typed超限/非普通文件映射原用户提示。草稿读取复用同一安全读。
- **P2-08**：普通组成实际内边距4pt作为共享常量，S/M/L判断与真实renderer一致；伙伴场景使用实际完整画布。PocketMonth在原错误118×104时拒绝而真实150×150容纳。
- **P2-09**：公开普通跟随系统的 light/dark/fullColor底色与桌面共用纯 `DesktopSurfacePolicy`，保留个性固定三种入口的选择规则。素材背景和文字使用同一解析色。App只能示意当前App明暗下普通内容，玻璃仍不宣称可预览真实壁纸。
- **P2-11**：本机草稿有归属真记录UUID+基础版本+原声明SHA，只有完全匹配才能自动恢复。无法核验或历史无owner/SHA草稿保留且不自动套至另一组件，明示选择清除；无法解析的文件不得被新草稿覆盖。删除成功后清对应草稿，导入同UUID的新记录清除旧草稿，删除/导入失败不触碰。崩溃窗口仅依有效删除墓碑+owner精准清理，不以丢失主文件或空记录推断允许删除未确认草稿；已消费墓碑后无法确认的孤立文件保留，不会自动恢复。
- **P2-13**：文本/数字参数的预览使用当前编辑key的可取消150ms短延迟，色板和开关没有人为延迟；结果仅作显示，保存/恢复每次同步验证当前输入。工作台格式化/可视更新避免不必要的第二次全量预览。没有修改已经验收的组件/动物动画或桌面刷新策略。
- **P3-01/02**：组件包超限提示根据实际4MiB；单图仍1MiB。自定义字段删除弹出准确组件及字段名，由捕获记录ID和完整字段定义确认，不跟随当前列表选中项。
- **P1-01/P2-01 UI**：B报告旧数据需减量模式时显示清楚提示，不声称写入完成；新真实回执高于旧自动快照时报告其修订号及旧快照过期，仍以待发送为优先；不将较新回执误报为旧快照精确接收。

## 验证范围与复现

- 本次 Mac 本机纯合成实跑：`Tests/WorkshopAuthorityChecks.swift` 75 条通过，其中包括同版本注入拒绝/ID复用、原声明SHA、有效附注101/100、真实4MiB/+1导入、symbolic link、FIFO有界拒绝、实际容量、48项普通底色矩阵。读写对象仅合成仓储模型/临时导入文件，既不读取个人状态也不写手机。
- `App/Tests/WorkshopProof.swift` 增补实际 HostStore/仓储入口 A→B 与 before/after 完整状态、草稿文件归属、错误文件保留、准确删除墓碑，以及101失败/100成功回归，需在最终合并的 B+C 源码、独立模拟器样本执行。可复制临时工程并用该文件替换 App/WidgetHostApp.swift、指定 `DEBUG WORKSHOP_PROOF`，从该独立容器 Documents/checks.txt 获取结果；不将证明App作为正式包。
- `Tests/UIHarness/WorkbenchIntegrity41UITests.swift` 与 `WorkbenchIntegrity41Fixture.swift` 是额外真实UI回归，不加入产品目标。复制临时工程，沿用 IndependentUIQA harness，专用 bundle `com.example.sunwidget.workbenchqa41` 及同前缀 kind/UTI，临时 HostUI 入口附加 `.task{seedWorkbenchIntegrity41(store)}`。执行 `WorkbenchIntegrity41UITests/testFooter101RejectedAndCancelPreservesSavedValue` 和 `WorkbenchIntegrity41UITests/testWorkbenchIDSwapRejectedViaActualEditor`。只注入 synthetic A/B，分别V1并固定测试包UUID，无薪资及位置。两测试实际执行的通过状态必须由集成组报告，不以源码或类型检查替代。
- 无正式手机安装、无真实个人数据操作、无自动GitHub CI、无独立私有玻璃接口变更。合并及真机由协调者另行确认。

## 最终集成追加验收

真实合并后的 iOS 27.3 专用 Proof App 实跑 85/85 PASS；真实 UIKit JSON 编辑器原生全选、清空确认和合法同版本 B ID 输入、禁止保存、打开原 B 验证 V1 不变（70.606s，0 FAIL）。真实参数原生全选输入、101拒绝取消、100保存重开、实名字段确认后点击弹层外取消，字段仍存在且原值 `kept`（61.295s，0 FAIL）。首轮硬件快捷键选全与弹层取消AX失败记录保留，最终不以修正源或语法错误代替真实输入。未装用户真机。
