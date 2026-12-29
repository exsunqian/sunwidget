# SunWidget 最新架构设计

### 离线绘制实验 · 帝企鹅幼崽

[源码与绘制方案](../Artwork/Animals/EmperorChick/)位于 Artwork，未加入 Xcode 构建目标。C++ 在 macOS 离线生成静态图和逐帧 PNG，Swift 读取帧序列并导出 MP4 与 GIF。参考媒体保存在 `media/`，临时帧和可执行文件位于忽略的 `build/`。实验保持现有小组件渲染、时间线、资源清单和包格式不变。

### 备份恢复与时间线调度（未发布）

- 沿用版本 1 备份格式和字节上限。普通写入与外部设计导入保持 72 万 JSON 节点上限，只有本机私密备份可使用宿主旧数据恢复窗口（最多 160 万节点）。备份编码时检查结构，写入新槽位后读回比对字节并走实际解码路径，验证失败时仅清理新槽位。
- 超过 72 万节点的本机私密项目逐个选择组件，沿用单组件预览、可选新副本、二次确认和仓储事务。恢复时保留目标设备的全局参数和共享班表。每次提交仍受宿主容量和旧数据严格减量规则约束，不能据此把超限状态整库写回。普通项目仍支持整库合并。
- 暂存文件接力和自动发布队列使用同一组受影响的实例。合并共享值或班表时，备份之外的继承者也会失效，未受影响的暂存快照仍可重试。
- 组合布局仅渲染模块。新旧 RenderPlan 均保留已选城市，但组合预览和桌面时间线跳过天气分支，继续使用班次、日期与伙伴动作边界。WidgetKit 决定真实刷新时刻。
- 通过 `Tests/ProjectBackupChecks.swift` 和 `Tests/CompositionChecks.swift` 复查本机合成数据路径。真机签名共享和桌面调度须独立验证。

### Build42 · Background host transaction execution (isolated Stage A)

Keep all Build41 model, preflight, schema 1, Keychain transport, actual receiver and native material/renderer rules. Move the existing operations, rather than introducing a new transaction protocol:

- A process-local serial repository engine accepts immutable, typed domain commands. It re-reads the latest durable state, verifies the command's exact component/owner, version/name and relevant parameter definition, compiles/encodes affected actual render plans, and performs the original atomic persistence and publication actions. Actual receipts/read status travel with the commit result, not with speculative UI state. There is no separate write queue per view; host AppIntent preparation and backup/restore/file operations share this executor. A canceled job before admission does not execute; after admission the actual committed or failed result is returned. The UI cannot falsely roll back a committed command.
- MainActor owns the visible state, loading/busy/error context, current editor drafts and immutable captured confirmation. Two ordered completion gates separate repository-state advancement from newest user operation status; ignore duplicate/older or wrong-session completions, while accepting an eligible older actual success without erasing a newer failure. Preview computation on a copied render state is not durable mutation. Data reload and receipt lookup use actual returned snapshots. Save completion is local; desktop acceptance remains system-scheduled and receipt-dependent.
- Workbench-owned I/O has a distinct typed save, not the generic file operation. Under the same executor, before any draft write, load only an existing valid durable state without initialization/migration/publication, compare component UUID, current owner record UUID, editor base version and canonical declaration SHA, then write. Delete/reimport (same component UUID/version but different owner), updated declaration (including same-version hash mismatch), missing/corrupt state and obsolete drafts cannot authorize a late write. Both autosave and close flush use this path. Save failure retains edited text and actual error; explicit discard after outstanding draft I/O is the only dirty abandonment path.
- This is a same-process execution/response improvement, not a cross-process transaction redesign, batch writer, new schema or reauthorization protocol. Preserve 4/8/12 MiB existing plan/envelope/queue limits, bounded old-state recovery and 512-terminal deletion fail-closed behavior. P1 membership/incarnation protocol and Stage B durable batching require separate migration and physical-device validation. No additional static or animated animal resources are in this candidate.

[Build42 integration QA](BUILD42-INTEGRATION-QA.md), [repository proof](BUILD42-ASYNC-REPOSITORY.md), [App transaction and draft proof](changes/HOST-TRANSACTIONS42-APP.md).

### Build41 · Review hardening (isolated candidate)

Preserve the public/isolated material boundary, actual package/instance identities, and the validated native RenderPlan renderer. No new art, desktop pose algorithms, kind identities, entitlements or main-branch migration. The review is applied in four layers:

1. **Identity and transactional authoring.** The Workbench captures component UUID, real owner record UUID, base version and canonical declaration SHA, together with the exact confirmation snapshot. A delayed syntax/preview check cannot authorize writes. Advanced and visual edits, import, and actual parameter mutations share a serialized repository transaction. Before version history, durable state, or publication work is committed, affected instances compile with effective global/component/instance/work/appearance/weather values and their real receiver encoding is validated. Scope calculation includes color-gradient references and limits inherited-work invalidation to actual dependents. A bad proposal preserves the existing revision and queue.
2. **Durable state and bridge.** Canonical encoding and parsing enforce the same 720,000-node normal write/read budget with the existing byte cap. A validated historical file up to 1.6M nodes can be opened for backup/explicit strictly decreasing transaction only; no automatic migration or republish while above 720k, and no silent reset of larger unreadable data. Files are opened with no-follow/nonblocking flags; regular type, size, identity and modification checks apply to the same descriptor before bounded reads. Deletion signals use a bounded pending directory, consumed in rotating batches of 16 by actual non-preview providers, not just the selected component. Exact validated deletion envelope, committed tombstone pointer, real removal of every owned plan file and verified absence are prerequisites for ACK. Host retires a pending deletion only after matching receipt and verified envelope cleanup (or actual absence); a conflicting replacement keeps pending. A verified higher revision can retire an older *live* envelope without claiming that the older revision rendered. Retain the existing terminal 512-ID fail-closed ceiling; safe authenticated monotonic membership/incarnation, migration and replay prevention require a separate isolated proof and a real Keychain/WidgetKit run. No invocation means no verified cleanup, and no metadata/clock heuristic may claim receipt. Background/batched persistence remains separate: changed scope and cancellable previews reduce avoidable work, not crash-safe asynchronous transaction replacement.
3. **Presentation and timing.** Bounded carousel re-alignment releases requested identity on timeout without guessing a physical-center tap. Reduced Motion uses actual card-width slots and explicit physical edge spacers, no overlap or forced depth. An actual mixed-width native `viewAligned(alwaysByOne)` tap moved only partially and recovered to a disabled misaligned page; the accessible-only point-position strategy uses prefix widths and exact offsets with native free deceleration, followed by the same bounded actual nearest/center/idle proof. Normal 3D ID snapping is unchanged; no widened center tolerance or guessed selection. App-only preview motion permission distinguishes static artwork from explicit motion; ordinary follow-system fills share the renderer's true surface policy and reference dimensions share the renderer's 4pt inset. Drafts carry owner/base authority; unknown, corrupt, or legacy unattributed drafts are not automatically overwritten/restored. Timeline scheduling enumerates all valid work intervals in the bounded horizon and caps entries without dropping the last eligible boundary; continuation is requested before omitted entries, not a guarantee of OS timing. Weather selection generation invalidates stale requests; the native streaming receiver validates response/length and stops on the first byte above 512 KiB. Actual network and desk refresh remain external system acceptance gates.
4. **Build and verification.** Exact opt-in Swift and Objective-C DEBUG gates remain limited to the separate acceptance bundle; public Release excludes private descriptors. Modern AppMotion/Editor/PreviewFamily/MotionDeck UI harness is default; dedicated synthetic identity and fixture are required for Workbench integrity. Same actual signed assets and entitlements as Build40. No operation on the user's real data; no CI and no main merge. See [Build41 verification](BUILD41-INTEGRATION-QA.md), [storage](BUILD41-PERSISTENCE-REVIEW.md), [workbench](changes/WORKBENCH-INTEGRITY41.md) and [interaction/weather](BUILD41-INTERACTION-WEATHER-QA.md).

### Build40 · App-only interaction motion (candidate)

The presentation layer consumes the same one-component identity and exact validated RenderPlan. Existing storage, shared schemas, publication bridge, widget kind/material gate, WidgetKit renderer, animal artwork, and scheduler remain outside this patch. App-only motion has one language: selection, navigation, press and release tokens with explicit Reduce Motion handling and haptics only for confirmed discrete choices, not animation frames.

Library geometry is derived from physically measured slot distance and one family-aware scale (representative S 158×158, M 338×158, L 338×354). The default designed layout retains existing inferred small/medium presentation; explicit S/M/L is transient reference viewing, not a deployed WidgetKit family. Existing focus UUID, layout-epoch, physical-center and idle gates remain the authority for tap/drag and named confirmations. Zoom may target only the fixed grid card's real art, never the transformed scroll composition. The original true-art button and native system push remain the carousel path: the first separated zoom source failed a real center tap in the simulator, so it is explicitly removed rather than claiming an inaccessible transition works. Native TabView keeps one Liquid Glass dock. No new outer shell or nested paging.

An editor's hypothetical typed parameter is validated and compiled from a copied record, including the normal globals/component/instance/work/weather/appearance inputs; the preview stays in memory. The form's original save is the single authorized write/publication path; cancellation discards only drafts, local save acknowledgement does not imply instant desktop receipt. Preview reference dimensions fit the same renderer with explicit scaling; unsupported/non-plush motion remains still, and App does not claim real wallpaper refraction. No new asset copies or desktop animation resources.

Validation: ten isolated iOS 27.3 actual user-path tests, 625.169s/0 failures, 4,621 geometry checks, independent frame review and matching actual signed resource hashes against Build39; public Release independently compiled without private material markers. See [Build40 integration QA](BUILD40-INTEGRATION-QA.md). Physical desktop/material acceptance is a separate gate, not inferred from the App preview or simulator.


### Build37 · 桌面选择恢复与匿名诊断（集成候选）

- 只有合法、明确的选择 UUID 才可以读取发布缓存和本地桥。App 组件库的“当前使用”与 provider 共用同一严格身份解析：显式选择优先，旧实例/备用字段仅在新选择不存在时使用，坏 ID 不回退到其他组件。实体重水化优先小型共享目录；必要时只读宿主原子状态文件的身份/名称投影，不创建、迁移、保存文件或同步发布队列。目录暂不可用也保留合法请求 UUID，并给出“待加载组件”标题；不使用任意默认组件。
- Provider 的 placeholder、snapshot、timeline，以及实体查询记录匿名原因（无名字、组件 UUID、个人值或原始错误）。成功回执与信封不存在、接收失败、缓存失败明确区分；接收失败保留已验证缓存。只有没有有效 plan 的参数缺失或等待接收路径，可由 WidgetKit 请求 15 分钟后复查，每种材质×组件尺寸×原因最多两次，耗尽后不自行继续调度。图库预览不消耗真实桌面预算；重复请求合用同一截止时间，达到两次后不再调度。冷却至少一小时才允许来自系统或 App 的后续外部触发新窗口。已有持久预算无法解码或内容非法时，按耗尽进入冷却。同一进程锁与有限固定键防止常规并发重复创建；不把这个请求预算当作系统刷新配额的保证。实体查询只读，不在 query 内优先发送积压队列；原有 App 自动发布及显式恢复发布路径不变，扩展复查仅尝试已有信封，不主动替主应用发送。不在扩展调用全量 reload，不承诺系统准时刷新。
- Build35 真机原先的选择背面已确认，但桌面仍出现“选择组件”占位提示。Build36 在未改变选择代码的情况下原位升级已使同一位置恢复，随后同一位置先后显示计数（通过本机备份恢复 2 → 1 自动更新）、清单 100%、打卡 1/7、工作台右对齐太阳。该证据支持区分系统重新归档和参数解析失败的必要性，并不证明具体原因。此次集成只提供预防、有限恢复和诊断；Build37 隔离真机正常路径已通过：升级保留原右对齐太阳及中号透明玻璃三动物、计时，新建普通小号未配置显示选择提示，选择计数立即显示 1，App 内加一次后无手动同步自动显示 2 并得到扩展接收回执。未注入异常或验证长时预算调度，不能确认根因、三个新模板全材质或系统文件往返。[集成检查与真机验收记录](BUILD37-INTEGRATION-QA.md)。

### Build36 · 独立恢复预览交互

设计导入与本机私密备份复用一个大尺寸 NavigationStack sheet。固定导航区承载取消和首步恢复动作，正文单独滚动，长名单与辅助字号不再把动作挤到宿主 Dock 下方。二次系统确认 Alert 在弹窗内呈现当前快照的影响，明确仅确认才写入；恢复执行期间禁止再次点按或拖拽关闭。每个打开的预览有独立展示 ID，确认回调须与当次 ID 一致，继续使用原仓储串行事务、全量校验、过期拒绝与原子状态保存，错误留在当前预览中。没有更改备份格式、私密值导出限制或桌面桥。

### Build35 · 三路集成候选

计数、清单、打卡基于声明式组件包，实际记录落在各组件自己的参数覆盖值，模板优先的界面不开放修改这些内部字段。通用工作台只向支持的模块写入可选单元格对齐，包导入、编译后快照和原生渲染共同理解同一字段。归档设计留存声明（包括布局与对齐），不携带实例实际记录；本机私密备份才可恢复那些记录。三路没有增加共享云端或后台执行能力。

本版本并列合入三份已验独立分支。公版 Debug/Release 和原有个人 Debug 验收构建仍沿用 Build34 的隔离规则，不引入凭据、用户项目、备份、截图或签名产物。真机效果须针对这一集成包另验。[Build35 集成检查与签包边界](BUILD35-INTEGRATION-QA.md)。

### 日常工具 · 数据与展示边界

- 三款实用主题均以普通独立组件添加，不作为第四款永久内置，不使用共享身份。沿用 schema v1 的白名单参数、普通原生组合与现有发布桥；无需外部服务或新权限。声明包只含空白默认值，日常记录存在组件自己的覆盖值。复制的记录与原件独立。
- 随手计数：0–999,999；口袋清单：最多 5 项、每项最多 32 字，保存一项时一并更新标题与完成位；每日打卡：按设备当前时区的公历日去重，仅保留最近 14 个打卡日期，展示最近一周，非无限历史。App 的操作在仓储事务内读取最新值并更新，沿用现有自动发布与回执。桌面仅渲染读数，标明打卡数据截至日期，不暗示 WidgetKit 实时刷新或桌面直接可点。

### P1 · 工作台单元格对齐
- 模块有可选的 `alignment: leading | center | trailing`。省略时按历史约定：标题/文本靠起始端，图标/日期/星期/时钟居中；逻辑方向可随系统从右到左布局镜像。对齐只影响单元格内部，单元格分配、尺寸预算、模块顺序及数据绑定不变。
- 配置包的模块白名单与已解析快照两处都校验可用类型。渲染由 `NativeModuleView` 统一实现，局部预览使用模块的回退值，整体预览和桌面使用已解析参数。其它模块拒绝该字段；未带新字段的包兼容本版本，新字段不承诺被旧版严格读取器接收。
- 尚未实现任意浮层或自由拖拽、层级叠放、动画状态时间轴。此次没有更改 WidgetKit 刷新机制、玻璃材质或系统动画能力，也不改变精品模板的默认编辑路径。


### P1 候选 · 版本化备份与恢复

- 设置 → 本地数据管理 → 备份与恢复。归档用专门 DTO 白名单，不序列化宿主目录；设计 .sbackup 含声明、默认值、名称、自带图片、稳定身份和外观，排除实际覆盖、工资、班表、地点、历史、桥接队列、签名和诊断。用户自己写入模板或图片的内容当然仍在设计内。系统文件面板不自动分享。
- 完整项目或单组件**私密快照**要单独确认，仅留 App 沙箱 Application Support，使用 iOS complete 文件保护，目录从系统备份排除。无网络、分享按钮或外部私密文件导入；卸载不能找回它。完整项目快照保留实际参数、实例与全局设置、工资、工作班表、天气站、定义历史及旧身份映射；此阶段不提供可跨设备迁移的加密完整备份；单组件快照不接管全局设置，继承项继续跟随本机全局配置。最多 8 份 / 192 MiB，满时需手动清理，不滚动覆盖。
- v1 文件带魔数、准确 payload 的 SHA-256、字节/节点/深度界限。校验和仅用于意外损坏，不证明作者身份。拒绝重复键、冲突 ID、保留身份误用、错误格式和未来版本。导入不会运行脚本。旧宿主工程先走原有迁移获稳态身份；.wpack 定义仍走原入口，不冒充备份。
- 下游恢复为**增量合入**而非抹机：同一 package/row 身份才可覆盖；备份外的本机组件、未提及的全局键保留。设计恢复保留本机实际值；私密恢复可替换该组件实际值，项目私密恢复还会设置共享班表和同名全局键，可能影响备份外仍引用它们的组件，预览和确认时都明确提示。先校验整个结果并列出每项，再明确确认，事务内重复检查基线及容量，原子写文件；保留本机递增发布修订，排队重建桌面快照，不导入旧回执或发布数据。不恢复过期删除身份；单组件可显式选择“恢复为新副本”，生成新身份、保留旧桌面的删除状态。
- 诊断是另一个不可恢复的固定结构 JSON，只有格式版本和四项计数；hostSent 是宿主已发送，不是扩展已看见。不含自由文本、时间戳、设备/组件 ID、位置、工资、名称或源数据。私密快照与桌面自动同步是两个不同的功能。本分支不启用 GitHub Actions，也不做真机更新。


### 0.7.0 Build34 · 主分支验收边界（2026-12-26）

本版本冻结于已批准图标的 Build34 源码；主 App 原位升级独立个人验收包并验证系统图标、启动、真实小中号卡片与详情入口。此前同源 P0 已进行真机新建、修改和删除的自动桌面接收闭环，三材质 × 15 场景采用隔离合成输入观察短时渲染；不代表完整长时间功耗、FPS 或低电/减弱动态场景。公共 Debug/Release 不包含启用的实验私有材质实现，个人签名配置与普通公开构建隔离。用户个人值、身份、签名凭据及真机壁纸不进入公开仓库。未来变更以独立分支、手工本机测试和更新日志为准。

### Build34 · 主 App 的桌面图标

主 App 的 Debug 和 Release 以 `App/Assets.xcassets/AppIcon.appiconset` 为唯一的主图标来源；未在 Widget 扩展中单独嵌入。由 Xcode 的 asset catalog 编译器生成显示图标及主包的 `CFBundleIcons`，不在源 Info.plist 手工列举文件，也不预裁圆角。切换桌面材质不改变 App 图标，既有组件的数据格式与标识不变。

### Build33 · 组件库实际固定槽几何与挂载代次

真实iPhone发现新建后实际卡面居中但名称与编辑锁定，搜索仅一项仍不恢复。原 ScrollGeometry 聚合 offset/inset/stride→index 依赖滚动事件重复计算，重排/新增/过滤几何值可能不变，无法证明新UUID实际中心。组件库改用当前有序包UUID给真实 ScrollView 重建身份；系统原生 scrollPosition 只写子视图本地scrollID，父centeredID只由当前挂载代次或明确有效目标更新，避免销毁中的旧滚动回写。外层未变形固定槽测其实际 global midX 与同一舞台 global midX 的差，每份证据携带order+index+UUID+epoch；过期身份/数据拒绝，最近真实项决定页码，距离≤3pt才是物理中心。证据状态只在最近/对齐身份变化时写入；首次出现、返回与有序列表变化开启新代次及锁定，显式无动画请求当前可见合法目标，必要时仅闲态限时重试；最终只能根据真实物理证据与idle发布焦点，不以单项或猜测UUID强制解锁。退出/重排时旧子不再写焦点。原真实卡尺寸、连续3D visualEffect、滚动吸附及副卡触点不变；拖删全事件继续要求物理UUID且失配取消、确认前后原仓储墓碑保护不变。

### 组件库首页 · 拖拽安全删除

自建中心停稳卡片使用单指连续长按识别，压住0.38秒且初始位移≤10pt才进入临时拖动，普通快速横向滚动与点击走原物理焦点逻辑。手势坐标、临时删除靶区同一全局几何；真实比例缩略预览和底部区域仅为宿主的覆盖层，不重排舞台、不修改组件声明。拖动命中靶区有触感与颜色提示；开始/移动/释放均要求精确物理中心、已选UUID一致、滚动idle与无程序导航。父级再验证起始完整可见顺序、筛选/排序/搜索、包名及当前UUID，变化立即取消，不允许拖动时其他管理路径或重排。手势状态非持久，结束命中只以实时仓储UUID及当前包名进入单一安全确认；确认时再核保护身份和名称不变；最终仍由 HostStore.deletePackage → HostRepository.deleteComponent 原子墓碑预检和持久化控制，失败显示真实错误而不虚报删除。网格长按菜单及无障碍动作复用同路径；内置UUID不能进入删除，提供原重置确认路径。不得由拖动直接触发同步或删除。创建提示绑定真实创建包UUID，只有包仍在仓储时可见；独立删除通知无创建UUID，避免详情删除后残留旧创建提示或错误清除新删除提示。

### Build31 · 自定义全局参数注册表与真实选中场景首页

- Build31 库唯一「编辑组件」使用与系统Dock一致的中性原生 Liquid Glass 普通胶囊，移除蓝色实底，保留Dock选中态蓝色文字、深色对比和禁用态次色；尺寸、位置及正确中心UUID/滚动期间禁用门槛不变。

HostState.userGlobals 是可选、本机专用的有界注册表（最多64项）。参数键与类型创建后固定，仅模板字段显式允许全局继承、键/类型匹配且值符合字段约束时，投影到对应参数ID。先保留组件独立覆盖和旧版精确ID全局值，再使用新增全局参数，最后回退字段默认值；未关联条目不进入模板、渲染快照、桌面桥或版本记录。删除与旧版迁移不修改本机工资、共享班表或独立设置，宿主只将实际受影响的继承字段列入桥队列。所有值本机保存；只有命中已选择组件且用于渲染的值才进入原受限数据桥，不发送网络。

组件库依实际当前组件声明、有效参数和普通配色读出纸色与强调色，构成全屏低对比自适应纸面渐变，浅色保持控件清晰，深色独立处理；标题副标取真实内置/自建数量。非交互场景速览仅由声明/当前组件的业务能力与实际配色确定，不读取或虚构此时工资/天气结果。该区在滚动舞台外，原WidgetKit预览几何、真实材质、3D距离插值、稳定UUID/页码/编辑、30原生push/pop和资源解析均保留；尊重减少动态设置。不改变已存组件或动物素材。图标不采用未批准方案。


### Build30 · 统一伙伴图像解析与原生详情导航

Theme/组件声明仍存原始图片及完整业务模块；无需迁移、重编码、修改图片、改变所选种类/画风的参数。共享 NativeCompanionCatalog 只将42个已批准图像 SHA256 映射到固定种类与画风，未知字节即不识别；显式伙伴覆盖仅三种猪、企鹅、水獭，沿用组件时其它11种或任意图完全不改。跨主题覆盖不改变业务读取和原布局；仅符合原毛绒及实际业务阶段才进入已有原色全身动画，像素/动漫不跳成毛绒。原三个已识别毛绒场景海报允许在前景区显式换成中性透明伙伴图，保留时间/天气/来源信息；同类及沿用仍走原动作路线。共享的 Bundle URL 解析优先对应 AnimalAssets/Plush、Pixel、Anime 子目录，扩展已在根目录的三个毛绒图保留；仅新增6个现有像素/动漫 PNG 文件复制phase，整个42张目录仍App专用。缓存限9张及6MiB，并不接触私有数据。展示型缩略副本保留 appearance（不向外发布）。时间线只为相容的可播姿态排相应边界。

库及详情使用同一现有 native renderer；删除库 grid/deck 的 matched transition source 与详情 zoom，避免系统捕获带投影/3D复合结果时出现矩形快照黑背。原生系统 push/pop、系统 Reduce Motion、实际横滑及中心UUID/编辑对象门槛保持；不引入自制全屏闪帧或新层。见 [伙伴与导航独立QA](COMPANION-NAVIGATION-QA.md)。


### Build29 · 真实小中组件共用比例与标题安全槽

库预览沿用 WidgetKit 小号158×158、中号338×158逻辑几何；一个有界缩放系数供两者共用，通常以可用 viewport 宽88%除以338为上限，同时考虑纵向安全高度；因此小号约41%屏宽，两个图面等高等基线。固定滚动槽距独立于可视图宽，真实可点击卡面不等于隐形布局槽；图面允许超出槽但不割裂，邻卡水平靠近依据实际当前与相邻图宽安排，中心完全回正。可选网格同样由单一缩放系数确定两个真实图面，不拉伸小号。舞台高度固定，不因当前卡宽度而变动；标题/使用状态单独限高裁剪，滚动或程序请求失配时立即移除旧名，仅停稳、物理中心UUID一致后延迟60ms显示新名称，普通动画仅淡入新文字，减弱动态立即显示，无旧字符串动画叠层。仍保持原组件、独立三材质、真实数据桥及工作/天气/动物渲染边界。见 [尺寸与标题独立QA](COMMON-SCALE-COVER-FLOW-QA.md)。


### Build28 · 实际连续滚动几何与原画面重心

库仍为单条 UUID 去重真实组件流。原生横向 ScrollView/LazyHStack 保留 viewAligned(center)、alwaysByOne 邻项吸附及 scrollPosition 固定身份。旧 visibility phase 无法保证完全可见卡之间的过渡：改用 visualEffect 中卡的未变换全局中心X与固定 viewport 的全局中心X之差 / 实际步距，作为连续归一化距离；中心零偏差，邻卡呈连续旋转（43°/步）、水平靠拢40pt、缩放到0.76及深度沉降21pt。源透明度不变，避免邻卡透字；后景亮度−0.04及饱和度至0.94，深度主要来自实际透视与体积。侧卡点按用 ScrollViewProxy.scrollTo 的0.64秒阻尼弹簧执行真实移动，拖动保持原生手势及减速；减少动态效果改为普通位移/短线性接近，无自定义透视、放大或弹簧。滚动几何回调只产生最近和精确对齐 UUID 变化而非每帧重建业务；独立的物理偏移≤3pt、scroll idle、无待定程序目标且所选ID一致才开放编辑，失配有idle限时校正。稳定卡片的等值预览输入避免焦点更新重编译，真实HostStore与天气观察仍更新内容。

实际画面扩大，自适应方、宽原始比例；内置角标与原圆角尺寸联动保持完整文字，阴影不截断，画面名称/状态、n/N和唯一编辑均在同一居中组，宽卡减少多余高度，按安全区域的可用高度平衡上下间距，无额外白外壳或新增列表内容。附加 “当前使用” 仍按 Build27 公开实际身份确定，未知不显示。数据、声明、所有原图/动画、桌面材质、桥及Release安全隔离与Build27相同。实际模拟器独立回归和录屏证据参见 [连续交互QA](CONTINUOUS-COVER-FLOW-QA.md)。


### Build27 · 统一极简组件库展示层

一个真实组件对应一个稳定 package UUID。库的内容将固定精选与自建按 UUID 去重合并，默认内置优先；搜索、尺寸筛选和排序作用于同一集合，不改变组件身份或历史。原 WidgetKit 预览由现有 HostCompositionSample(forceStill) 绘制，保持其宽高比，直接作为展示画面，不增加第二层白框、尺寸壳或比例变形。内置三角角标仅属于库预览，不进入桌面渲染。焦点项显示名称、真实系统放置状态（未确认不显示）、n/N 和唯一编辑入口；详情菜单承接重命名、复制、恢复或删除确认。无用户数据、材质、动物动画或天气查询改动。可选网格复用同一画面、UUID 和导航。

SwiftUI 横向 LazyHStack、scrollTargetLayout、viewAligned(center)、scrollPosition(center) 与对称内容边距确保首末中心；有限侧卡透视/缩放/沉降、中心阴影及对应颜色柔和光晕保留原生连续滑动。真实滚动偏移计算物理中心，须 UUID 一致、误差≤3pt、idle 才开放编辑；邻卡点按只聚焦。过滤后保留仍匹配的中心，否则对齐首项；网格返回首项，详情返回保留实际 UUID。减少动态效果取消本层自定义透视/zoom/显式动画，身份和选择不变。使用状态由独立系统 WidgetCenter 放置读取层提供，查询失败、不匹配 UUID 或未知配置不显示标签；不写入用户持久数据。UI验收仅通过独立合成 iOS27.3 模拟器，不代表实际桌面状态或刷新时机已核实。见 [极简库独立UIQA](MINIMAL-LIBRARY-INDEPENDENT-QA.md)。

- **当前使用的证据边界：** App 活跃时仅使用公共 `WidgetCenter.shared.currentConfigurations()` 与 `WidgetInfo.widgetConfigurationIntent(of: HostWidgetConfiguration.self)`，按已注册精确 kind、family 与新/旧 UUID 同本机当前组件映射，临时保存匹配组件ID集合。失活、错误、未知、删除项或不能解码的配置一律无徽标，中心选中与自动桥回执绝不参与判断。已经实测公共模拟器放置并选择固定小猪后返回1个本App WidgetInfo，但无法解码，其已选择实体不可确认；72项纯身份测试通过，真机读回需实测。详见 [公开组件放置QA](DESKTOP-PLACEMENT-QA.md)。

### Build26 历史 Cover Flow（被上方统一极简外观取代）
组件库默认卡片横滑，不再将不同尺寸的实际组件图混排为长列表。每个真实组件的稳定 package UUID 同时为滚动目标、焦点与导航源。使用 SwiftUI horizontal LazyHStack / scrollTargetLayout / viewAligned(center) / scrollPosition(center)，首尾对称内容边距，限制每次惯性至相邻项；交互 scrollTransition 对整张卡做连续有限透视、缩放与垂直沉降，不改变任何动物帧、工资计算或天气数据。只在中心停稳时打开详情，邻卡点击先定位；统一使用原有 HostCompositionSample(forceStill) 和实际逻辑宽高比，方/宽壳有独立高度，名称/状态在壳下。光晕读取现有已解析背景值，不额外编译或查询天气。我的/内置切换及网格回卡片重建时明确采用可见首项；详情返回保留同UUID，搜索、筛选或删除导致焦点消失时选首项。SwiftUI onScrollGeometryChange 通过真实contentOffset加leadingInset及固定目标步距，验证物理中心误差≤3pt；仅实际中心UUID与当前选择一致且idle才解禁编辑/管理。若原生绑定未移动，idle延时再校正到实际物理项，避免首卡配旧页码或编辑错误对象。可选紧凑网格与中心索引，默认永远为 Cover Flow。实例唯一、三内置固定UUID、旧选择字段、数据桥、签名和材质门禁保持不变；减少动态效果取消本层透视/zoom/显式动画，不取消选择能力。屏幕布局与手势测试在两个独立iOS27.3模拟器，见 [Cover Flow 独立QA](COVER-FLOW-INDEPENDENT-QA.md)；桌面真机体验以实际设备为准。


### Build25 历史列表管理架构（已由上方 Cover Flow 替代）
- Build26 精选页仅保留顶部新建/导入入口，删除与浮动底栏视觉冲突的重复CTA；空自建引导、稳定身份及真实天气路径不变。
- LibraryPage separates custom components from three editable fixed featured identities. New installations without custom components default to Featured. Search, size filters and recent/name/size sorting affect only the view. A single LazyVStack uses same-height rows: the 106 x 72 thumbnail lane fits the original widget proportion using HostCompositionSample, no stretching or independent weather fetching. Menu targets remain 44pt; row center opens detail. Reduced Motion disables explicit transitions.
- HostStore is the sole persistence and reset authority. Featured reset restores design and independent settings with confirmation, preserving name, original desktop identity, private pay/schedule/city and global values. Featured entries cannot be deleted. Explicit independent copy and confirmed deletion for custom components remain unchanged. Acknowledgement denotes extension receipt, not a guaranteed visible home-screen render. User data, private art sources and device recordings are not committed.

## 0.7.0 — 单一组件及自动本地发布（最新候选）

下述为最新版合同；后文旧版本用于回溯，不代表当前 UI 或容量。

### Build24：可用内置组件和明确的材质交互

- **一键就绪：** 首屏直接放置三款精选的真实可使用缩略图（并非单独制作的假UI）。用户有现存作品时优先显示我的组件、首屏提供内置精选跳转；空库不再只显示新建向导。点击整个精选卡创建一个全新的普通组件UUID和原发布桥身份，展示真实详情及对应工作/天气设置入口；现有同名组件自动区别命名，副本彼此独立。内置只读样本的保留身份不改变；不在启动时静默写入新组件或个人数据。
- **预设数据安全：** 猪、企鹅生成原高精度毛绒动物与今日收入/下班真实工作模块，尚未配置时如实显示，不写原示例数值或默认月薪。水獭使用原高精度天气图和原生识别，去除旧示例城市、温度和降雨文本，默认不请求位置或天气；由用户在此组件明确选择城市并启用天气才请求。精选缩略图编译不读个人班表、薪资和定位。既有用户组件及共享数据不动。
- **三入口而非无效下拉：** 个人验收的 AppIntent 参数摘要只包含组件、动物、动画，材质由选中的真实 WidgetKit kind 固定；旧 materialChoice、颜色和旧ID字段保留兼容解码，历史任何系统外观偏好不再压住个人普通入口组件颜色。既有普通kind / 已绑定UUID原位不变。公共单kind仍具有普通及跟随系统的有效外观选择。三个入口共用组件身份、自动桥和实际刷新请求。
- **真实预览/添加：** App 的外观页可选择三种内容预览，普通颜色直接反映编辑草稿；玻璃只显示透明前景示意，不用图片伪造背景折射，不声称从 App 改变已添加的 kind。说明如何在系统添加相应普通、透明或折射入口和选择同一组件；保存只调整普通色、动物/动画等共享配置，新颜色自动送达原普通入口。用户自带的不透明图片可能遮住背景，WidgetKit 调度由系统决定。

### Build23：个人选择三个独立原生材质入口

- **入口与身份：** 公共发行仍一个普通 kind。第三独立 0.7 验收使用原 com.example.glassdescriptorlab.device20261226 App 及其扩展，旧 .sunwidget07.render 普通 kind 保留，追加同一基底的 .clear (Style1) 与 .refractive (Style2)，名称为「普通 · 0.7 验收」「透明玻璃 · 0.7 验收」「折射玻璃 · 0.7 验收」。三个入口共享同一个 HostWidgetConfiguration、SingleComponentEntity、组件UUID、快照缓存与真正的扩展收据；所有 kind 均请求更新。它们不是新建三个组件，个人选择切换材质需重新添加目标入口。旧 0.6.3 玻璃验收和正式安装不被替换。
- **普通外观：** 此组件的普通 RGB 色、色板和原背景优先；个人三入口的普通默认不继承旧组件的「跟随系统」设置。Build23 曾保留桌面四项配置并允许旧显式跟随系统；Build24中已隐藏个人无效材质菜单并忽略该旧显式值，最新合同见上。玻璃入口不受普通外观/普通配色影响。旧公开配置解码、普通 ID 和历史字段保持。
- **精确实验门槛：** 两个编译开关 SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG SUNWIDGET_ACCEPTANCE SUNWIDGET_GLASS_CANDIDATE 与 GCC_PREPROCESSOR_DEFINITIONS=DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=1 必须一致。Xcode preflight 要求 Debug、iphoneos 物理设备 SDK、该独立 host/extension、同一 kind 以及隔离 UTI；不符停止构建。运行时只允许实际 OS 27.3.0 及精确进程/plist/同一 kind、之前验证的可变描述符类和方法签名。仅本扩展内、仅两个实验 kind、仅系统默认 0 值，实际 setter 同一对象读回 Style1/2 后按 build 记录可用。普通和其他未知 kind 完全不动。默认 Debug/Release 无私有编译代码；测试文件/README不提供个人签名资料。
- **无假玻璃/过渡：** 真实透明原图、同一角色姿态和数据，Style2 维持已经单独实验过的日期与彩色字形遮罩。无计划占位和等待读回时采用不带普通填色的透明容器；未验证材质明确显示待确认，而不是把错误普通色闪帧当玻璃。系统若仍显示旧快照/空窗无法从宿主保证不发生；实际壁纸与材质过渡须真机验证。用户自己导入的完全不透明图片也会遮挡真实壁纸，不自动抠图。公开包的普通/系统外观与私有实验严格隔离。
- **复现：** 默认公开构建继续正常；仅授权的独立个人 build 使用上述双旗及基底身份/独立UTI（签名由本人开发者团队提供）。纯策略与构建预检在本地测试脚本中验证，不能替代iPhone真实三材质、三动物、工作日/计时/刷新检查。用户可移除旧实验桌面位置并选择同组件，不需要手工同步或重新创建。



Build22：组件库的视觉样张不单独参与无障碍树，固定裁切在真实卡片边界；导航卡片是唯一名称、打开详情提示与点击动作，不暴露金额或内部超界文本给导航节点。实际自动队列/回执决定创建提示，不把宿主保存误称为桌面接收。独立模拟器实测宽420pt：原方卡(18,332,185×210.67)、副本(217,332,185×210.67)，宽雨窗(18,417.67,384×248.67)均能以准确名称的AX按钮中心点击进入详情；未运行真实用户数据。

- **身份和迁移：** 一个用户组件对应一个内部发布 UUID；保留旧 Package/Instance 结构只为迁移和 WidgetKit 已有桌面选项。旧包一对多时第一项保留原包 UUID，其余创建独立包，所有原实例 UUID、修订、水位、私有月薪/班表、自定义类型和有效覆盖保留；全局继承不复制固化。旧包无实例时生成一项，重复加载幂等。复制生成独立 UUID，名称唯一；明确允许时才复制本机私有金额。组件删除先通过共享授权送达墓碑，扩展按修订拒绝旧数据重播。
- **声明与历史：** 声明/图片和本机参数分别存储，版本历史每组件最多5、合计8 MiB；只有有效声明保存产生版本，恢复仍用同一组件身份并保留当前参数、班表和薪资，不恢复不再合法的字段。敏感数据和其原始月薪不进入历史、导出或诊断。全局参数与此组件参数覆盖；自定义字段只属于该组件。
- **自动桥：** 主 App 保存 -> 受限编译 RenderPlan -> 本机专用 Keychain Sharing group -> WidgetKit 扩展校验 envelope 身份/修订/SHA256/声明 -> 原子缓存/收据。组名称与 host bundle 对应，SecItem device-only AfterFirstUnlock、不可同步 iCloud。目录元数据独立，无实际工资；回执只包含身份、修订、摘要、删除状态与时间。发送者不删除未收到或别的组件快照；原子出错保留稳定缓存，较大队列等待，不驱逐别的桌面。失败诊断/显式文件接力作为 App 内安全回退。首次配置和修改不要求健康小组件点同步；刷新请求不是 WidgetKit 准点承诺，已归档旧快照须等系统再次取用才能显示新值或墓碑。冷启动/回前台重新评估实际工作域，超过48小时的工作快照重新发布。
- **容量：** JSON/WPACK包及渲染计划分别4 MiB编码上限，Keychain共享队列原始计划12 MiB、单个envelope最多8 MiB（含base64），扩展缓存24 MiB，宿主状态上限80 MiB。所有图片单帧 PNG/JPEG、编码≤1 MiB、1024×1024像素上限、组合总解码≤2,000,000px；有限条目和 JSON 节点、严格 schema，SWT/任意脚本/ZIP未支持。合成探针已证实当前 Personal Team 双签名进程同设备共享1KiB/1MiB随机快照和扩展真实收据；用户本人报告4/8MiB及墓碑通过。不能据此担保任意大量组件并发或iOS未来配额。
- **桌面：** 一个正式 WidgetKit kind，按系统尺寸添加；配置仅组件、动物、动画、外观。旧隐藏组件/实例/色值用于向后解码，旧已摆放桌面 UUID不变。自定义组合实际画布、图像按比例；文字角色不压盖。普通支持自定义六位 RGB 和色板，跟随系统采用当前系统外观，非针对某个桌面强制玻璃。独立 Style1 和 Style2 依旧是隔离实验 kind 级能力；单kind/多配置真机验证两种请求仍同一个 Style2，无法公开承诺一入口三种真实材质。无计划占位采用清透容器而不是错误普通实色；系统重配置时仍可能短暂展示旧归档或空内容。
- **动画：** 完整透明彩字姿态：猪工作/午休/夜眠，企鹅踏步/游戏/睡眠，水獭日照/阴云/雨/雪/风/夜与未知静止。真实班表工作及加班最高优先；非工作时北京时间23:30–08:30可睡，旧手动示例按原文字，不假造班表。实际有限 timeline 提供班次/睡眠边界，自动、静止及省电同场景；十二生肖等其它材质是静态插画，不冒充全姿态。参考同步姿态字体与雨级遮罩见 [资源清单](NATIVE-PET-MOTION-ASSETS.json)；不包含用户原 SWT 或实录。
- **固定内置目录与兼容迁移：** BuiltinCatalog 的三组固定 package/desktop UUID（原动物102/103/104）在一次 HostDiskStore 原子事务中以已有真实主题声明落盘，featuredCatalogVersion=1 后多次启动不重建。旧用户副本及引用不合并、删除、改名；新内置若撞名加“内置”后缀。初始化不设置私人金额/城市/定位/班表；继承已定义全局设置仍按原规则。Keychain目录、快照和扩展缓存仅接受精确一对固定身份，不接收外部同ID包覆盖或内置墓碑。旧桌面直接使用同一id接收真实快照；暂未同步只提示状态，不显示旧假数。旧雨窗仍兼容已摆放但不再是新选择项。内置恢复默认保持名称/UUID/业务设置/历史及其它组件的待接力快照，恢复声明和本地外观覆盖；不兼容全局定义或业务模块拒绝，不丢原值。用户创建上限等价56+3固定，宿主84MiB；4MiB包体、12MiB共享队列、24MiB扩展缓存不变。
- **Build25 独立QA：** 实际模拟器库管理、内置固定身份、旧15组件逐字段迁移保留、当前天气自动读取、取消删除和减少动态分支均通过。复现见 [组件库管理独立QA](LIBRARY-MANAGEMENT-INDEPENDENT-QA.md)。仅合成用户白名单/公开杭州天气请求；独立签名与默认公开实际构建验证不代替真机桌面测试。
- **App 天气预览：** App-only HostWeatherPreview @MainActor 共享只读展示状态，由 HostCompositionSample 统一注入已有 WeatherReadout；选择城市即时查询，保存后及 App 前台低频检查。城市码去重；有效缓存先显示、失败不丢有效读数，过期不展示，未配置不请求。WeatherService 仍负责原网络、缓存、预测来源和退避；扩展继续独立使用既有时间线。不改变 RenderPlan、Keychain桥、工资/定位权限。
- **天气：** 仅用户明确启用并选择站码后，App或扩展定期访问中央气象台公开站点接口；默认无GPS，无API Key，不带工资/身份/原坐标。可主动一次Apple系统粗粒度前台定位，仅建议省市选择。缓存45分钟、2小时陈旧、24小时清除、失败退避15分钟；不明示实际观测的显示预报，未知静态。网络不可用保留有效缓存并标时效，WidgetKit调度非SLA。
- **工时：** 旧工作日逻辑及法定节假日表保留，新增部分日常规段、加班独立段和用户倍率0…10默认1。月薪除当月实际有效常规工作日（部分日按该日常规工时比例折算），按日内有效分钟派生；当次加班只追加额外估算、不抬高分母。午休、未上班、下班、休息日不累计常规时间；跨月仅按当前月份。桌面14日有界快照可含今日/当月/加班派生，原月薪字段和用户编辑资料不进入 RenderPlan。派生金额可能等于原月薪数学值，不宣称金额不可推断；仅本地共享，不上传。
- **签名/验证：** 默认正式 Debug/Release 不包含私有玻璃调用；专用隔离个人实验另需显式开关、精确身份/系统/读回校验，不合入公开发行。合成数据研究不是实际真实宿主验收；真机应验证保存后同已放置组件更新、复制隔离、旧数据升级、删除墓碑、3–4MiB包、班表/天气、三尺寸及连续动作、减少动态效果/省电与本地收据。不得提交个人签名材料、真实参数、原始导入或设备录屏；CI不重新启用。


### 0.6.3 全画布/自动动作（独立验收版 build20，2026-12-26 已验收）
- HostRenderWidget 禁用默认内容边距，已识别的三款原海报、毛绒小猪工资和企鹅下班主题使用完整原生画布。未知和自定义组件依旧手工恢复 WidgetKit widgetContentMargins，仍使用原排版、边界和收据。已知画布的只读卡预留12pt，带同步按钮的小号/方形卡预留26pt，错误与按钮同时出现预留38pt；中号控件固定在左侧数据列。普通静态方形海报不再被二次圆角/内缩；中号平方画保留整幅在数据列旁，必要处无缝延展配色。玻璃不加全幅不透明底；原壁纸材质机制不变。
- NativePetStagePlacement 以所有不透明像素的源 union bbox（含金币极限、毛边）计算安全缩放，主体占短边约 48%–60%（因动作/长宽比和可用文字安全区自然变化），同一规格共享足底位置，不裁剪源角色或把整张透明图硬拉大。整体原色字体/时间相位方式与 Build19 相同。
- NativePetAction 新增 penguinRest。原企鹅工作与休息姿态不同，各只有一套完整原色彩字；原休息游戏素材为源授权设计中的企鹅、手柄、沙发与毯子（去无关灯台/地毯以保持主体尺寸）。实际工作读数映射上班时踏步、午休/下班/休息日游戏；未知/明确睡眠保持静态。针对该原下班主题，只在已有缓存班表边界预设最多8个/36h 真实状态时间线 entry，系统管理实际投递，不伪造状态或增加工资刷新频率。
- 资源新增加休息彩字和真实首帧两项；原小猪修复、企鹅踏步、水獭与雨纹均逐字节保留。未访问或发布原 SWT、用户录像/参数。已签名验收版本不替换正式用户App，名字保持 SunWidget 验收版。

- 本轮 iOS 27.3 真机回归：此前独立实验验证三动物×三材质动态；宿主 build20 用户确认普通和折射企鹅的自动态，以及全尺寸前景显示、透明小猪与折射水獭动效。不是所有自定义组件、长期帧率及全部设备的认证；正式安装未替换。经用户确认合并主分支，保留实验编译隔离与默认 Release 安全边界；不运行 GitHub 自动构建或测试，本地 `Scripts/check.sh` 与 Xcode 验收仍可手动执行。

下述旧版本候选说明为历史架构演进，若与 0.6.3 冲突，以本节为准。

### 0.6.2 动效集成（独立候选，正式真机宿主待验）
- Build 19 专用 Debug 签名命令额外传入 SUNWIDGET_TEST_DISPLAY_NAME="SunWidget 验收版"，主 App 和扩展的 Info.plist 显示名都据此区分；正式 Release 和默认 Debug 保留 SunWidget。三个 gallery 名称仅在专用编译开关且实验 bundle/kind 精确匹配时使用「验收版」前缀，旧组件 kind 和 bundle ID 不迁移，不更改数据或动画资源。
- 受控 NativePetSpecies 以已批准图片内容 SHA 识别三种固定动物，动画资源位于 Resources/NativePetMotion；无新增持久化 schema 或 WPACK/RenderPlan 字段。桌面配置增加可空 DesktopPetMotion，旧组件默认自动，已确认原三个示例也可明确选择动作预览；只替换绘制插画区域，不修改缓存收据、组件/实例全局参数。
- 使用系统日期秒表 Text 小数100ms、固定 en_US_POSIX 格式、GSUB 尾三字符连字，每两秒20槽映射16幅原完整姿态。普通/透明直接彩字，折射使用已实测 A 路线：同一彩字、静态全白透明度遮罩，无多整身图层；水獭雨幕是独立单字形遮罩，不涉及身体。此为经测试的系统更新效果，并非精准10Hz服务承诺。降低动态/低电量/缺字体/其他系统着色模式回退完整静态。
- 三种动物动画仅作用于原识别到的画面；精品小猪工资主题仅实际工作时、企鹅下班倒计时主题仅工作/午休阶段，其他阶段/动物/画风/自定义图不改原静态插画。工资按原班表和缓存刷新，绝不假秒级到账；原静态企鹅的下班休息示例默认静态，不冒充踏步；动作预览单独标注非实际状态。原水獭天气文本和位置由现有包参数决定，雨幕是本地图示非实时天气。
- 实验 Build12 中号9组合真机可动，Build13 修复猪远眼：20字形位图与源16姿态相同，局部 x111–125/y63–96 之外完全不变。原正式宿主采用独立签名 ID，仍须选真实组件/实例、核验全尺寸与日常数据。普通/透明直接彩字不依赖私有 API；独立透明/折射**材质选择**依赖先前实验描述符；此功能不属于正式发行包。详见 docs/NATIVE-PET-MOTION.md。
- 不包含用户提供的 SWT、录屏、实例数据、签名配置；编译时只引入三组派生姿态字体、独立雨纹和静态首帧。公开发布须另核对素材授权和分支，未自动推送。

### 0.6.1 三类桌面背景（开发候选）
- **边界**：iOS 按 widget kind 缓存材质，不是同一已摆放组件随意切换。普通沿用原 kind；两个隔离开发候选分别追加 .clear 和 .refractive。用户在组件库先选择材质、再选组件和实例；更换材质需要另添目的种类。全局桌面图标不需要改变。
- **普通色的优先级**：桌面编辑中的六位 RGB > 桌面位置的预设 > 当前实例/组件/主题颜色。两个新的 Intent 参数都可空，老配置、WPACK、哈希与磁盘缓存不迁移。涉及真实全幅插画时，三个受支持的内置示例改用单独透明角色。其他自带不透明背景的照片不伪称透明。
- **候选隔离**：仅在 Debug、明确提供 Swift 和 ObjC 的 SUNWIDGET_GLASS_CANDIDATE 开关，且 iOS 27.3.0 真机、精确的测试 bundle/kind、精确类和方法类型匹配时，复用独立实验的描述符材质。只在专用扩展进程处理自己的两个 kind 的默认值；不修改系统进程、权限或签名，无新 entitlement。不匹配、未获材质读回、Release 或普通安装均回普通；不面向 App Store 分发。
- **渲染**：系统材质承担壁纸显示，前景使用真实透明 PNG 或原图限幅；无壁纸截屏、无预渲染假折射。日期组件在 Style 2 使用 SwiftUI 的日期 Text 作为 alpha mask，提供辅助功能的原始可访问文字；0/1 使用系统直出。工资估算按既有调度更新，不提供伪秒级增长。
- **实测区分**：独立实验上 Style 0/1 的 raw 与 mask 计时正常；Style 2 的 raw 冻结而 mask 可走。该结果不能自动证明宿主三种动物×三材质全部通过，须分开记录。
- **编译入口**：本地独立 Debug 候选使用项目公共 scheme，并额外设置 Swift 条件 `DEBUG SUNWIDGET_GLASS_CANDIDATE`，ObjC 条件 `DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=1`，专用 host id `com.example.sunwidget.materialcandidate.20261226`、kind 末尾 `.render`，以及独立 `.wpack` UTI。不要在公开发行或日常安装启用此构建。

### 0.6.0 精品模板优先（用户 2026-12-25 确认）

默认从主题模板创建：经过设计的完整场景、固定视觉层次、少量可理解的配置项。动物/材质/配色为主题素材，组件选择器名称不等于画面标题。班表和工资继续由已有实例私有设置管理，不在模板内写入个人值。高级工作台保留受限声明式布局、模块组合及 JSON 编辑；并非默认入口。将来若实现自由画布，应另行设计约束布局、对齐及层级模型，不将现行顺序堆叠包装成自由编辑。


首批两个主题使用受限 `CompositionLayout.petScene` 合同，固定 [工作数据模块, 图片模块]，由专用几何划分不同尺寸的数值/插画空间。工厂以真实本机 PNG 构造便携声明，任何动物与配色选择都保留素材大小/包体预算；没有个人参数时如实显示未设置。主题配置更新原包而非替换实例标识，原独立覆盖保留；高级编辑先显式切换通用布局才能任意增加、重排或删除模块。

SwiftUI/WidgetKit 负责原生容器、系统接口和渲染；可独立演进编辑器、声明结构、纯逻辑模块，但更换语言不能突破系统刷新或材质限制。

### 0.5.2 真机反馈修正（独立候选）

组件库名称、实例名称、渲染内容分别维护，重命名不变更 UUID。新建空白包采用现有 composition 声明的一枚不可见空白占位，首次插入替换占位；既有实例不自动删除模块。工作台与详情显示代表性 WidgetKit 小/中/大尺寸而非将编辑画布放大作为桌面验收；按约 16pt 边距及 14pt 收据栏预算渲染，实际设备由系统决定。仍采用有界顺序、换行或双列布局，并非自由画布。

宿主最近同步尝试只存本机、实例标识、时间、分类及修订；不持久化原始错误或私有输入。已发起系统文件接力不是扩展接收。0.5.1 真机可见旧 R1 与新宿主预览不一致，以及密集小尺寸布局不适配；合成测试验证 R2 快照链路，但并未确定系统是否执行过该次同步。无 App Group，不宣称后台自动同步。

### 0.5.1 高精度动物素材更新（独立开发候选）

资产仍保持原 14×3 固定枚举、目录层级、静态透明 PNG、256 KiB 单图与 1 MiB 组合包限制。只更换素材库 PNG，不变动原三个整幅场景组件、已保存组合中的内嵌原图、数据结构或签名；既有作品可由用户主动在素材库替换图片。高精度图像为生成式绘画的原稿按格裁出、等比封装的本机静态图，并无联网生成、任意脚本、自动换肤或新增桌面动画。实际视觉图鉴与离线回归见 [动物素材](animals/README.md)。
工作台网格保持同一个素材索引、缩略图缓存、选择与编辑管线，单个素材卡片的渲染抽取为 `AnimalShelfTile`，用显式的 `Image.Interpolation` 避开 Xcode 27.3 的类型推断超时。此处不改变素材画风、选择语义、数据结构或桌面刷新机制。0.5.1（14）已在本机 iOS 27.3 SDK 通过 arm64 Debug 签名构建；此结果不等同于真实桌面视觉及交互验收。

### 0.4.1 动物素材扩展（独立开发候选，基于 0.4.0）

主 App 的 Xcode Copy Bundle Resources 通过单个目录引用保留 `AnimalAssets/{Plush,Pixel,Anime}/{Animal}.png` 的层级。固定枚举定义 14种物种、3种画风；用户搜索词和私有参数不能拼接任意文件路径。目录仅在主 App；桌面扩展不单独复制素材、不访问图库、网络或外部文件。
工作台以缩略图展示可读的真实 PNG。选中时读取并检查头部、文件大小与解码后的图像，再将实际图片字节放入 `ModuleSpec(kind:.image)`。已有组装只追加或只替换选中的图片，不动原图层顺序、ID、参数或其他实例。旧场景须先同意转换，兼容字段/海报可迁移；不将原雨窗效果声称为图层保留。
沿用既有 `WorkshopCodec → PackageImport → WidgetCompiler/RenderPlan → NativeModuleView` 管线：包在离线设备上仍然可重开；独立的图片标识与原图字节随导出保留，无远端资源URL。入包 ≤1MiB/每图≤256KiB/最多12模块预算不放宽。该能力不负责连续动画、第三方角色素材或桌面原生玻璃。验收证据见[图鉴与检查](animals/README.md)。


**维护基线：0.6.3（20）精品模板、原生动物动效与三材质隔离实验。** 0.2 的历史保持不变；完整 Apple SDK 本机签名编译通过，独立 build20 已完成上述范围真机验收；尚未替换正式 App。不是所有功能已经完成的声明。

## 一、模块及执行边界

```mermaid
flowchart TB
  subgraph H["主 App：自己的私有沙箱"]
    direction TB
    LIB["组件库 / 工作台 / 文件导入导出"]
    PARAM["三层参数 + 自定义 typed 字段"]
    STATE["HostStore / HostRepository<br/>组件、实例、参数、暂存"]
    COMPILE["SchemaValidator + WidgetCompiler<br/>RenderPlan v1 声明快照"]
    PREVIEW["NativeRenderView<br/>App 内真实预览"]
    HOSTACT["StageAndPublishIntent（主 App）<br/>用户明确动作"]
    LIB --> STATE
    PARAM --> STATE
    STATE --> COMPILE
    COMPILE --> PREVIEW
    COMPILE --> HOSTACT
  end
  subgraph OS["iOS 公开 App Intents / WidgetKit"]
    direction TB
    SELECT["系统配置：组件 → 实例<br/>IntentParameterDependency"]
    RELAY["系统 OpensIntent + IntentFile<br/>仅显式同步路径已验"]
    SYSTEM["WidgetKit 归档 / 系统桌面渲染<br/>刷新由系统控制"]
  end
  subgraph W["Widget Extension：独立私有沙箱"]
    direction TB
    RECEIVER["ReceiveRenderPlanIntent<br/>身份、大小、SHA256、Schema 校验"]
    CACHE["WidgetRepository / PlanCache<br/>按实例 UUID 原子提交、回退"]
    BUNDLE["本机内置只读示例<br/>固定独立 UUID"]
    TIMELINE["TimelineProvider<br/>只读已校验快照或内置"]
    RENDER["NativeRenderView<br/>静态、系统材质、16相位雨场"]
    RECEIVER --> CACHE
    CACHE --> TIMELINE
    BUNDLE --> TIMELINE
    TIMELINE --> RENDER
  end
  STATE -. "仅建议合法实体身份；非数据通道" .-> SELECT
  SELECT --> TIMELINE
  HOSTACT --> RELAY
  RELAY --> RECEIVER
  RENDER --> SYSTEM
  SELECT -. "新实例无缓存时：一次同步" .-> HOSTACT
```

主 App 和 Widget Extension **不共用任意可读写文件路径，也不共享代码执行进程**。正式 Release 不采用 App Group、服务器、越狱、私有接口或未经授权的沙箱路径；隔离的个人 Debug 材质实验例外见 0.6.1 的严格编译和运行时边界。两目标复用同一模型、校验和渲染源码，独立打包固定示例资源。

## 二、声明模型与渲染管线

当前并非 ScriptWidget/SWT 完整兼容引擎。没有承诺运行任意 JS/JSX 或读写任意文件。

| 层 | 源码 | 当前职责 |
| --- | --- | --- |
| 应用 | App/HostUI.swift、App/Workbench.swift | 组件库、视觉编辑、JSON源码、素材、参数及发布状态 |
| 导入 | App/PackageImport.swift | 受限 .wpack/.json 文件选择、大小及结构校验、导出包定义 |
| 声明与编译 | Shared/WidgetModels.swift | ComponentPackage、InstanceRecord、ParameterDefinition、RenderPlan、SchemaValidator |
| 持久层 | Shared/HostPersistence.swift | 版本化宿主状态、原子写入、一份待处理发布 |
| 配置与接力 | Shared/PublicationIntents.swift | 两级公开 EntityQuery、显式 StageAndPublish / Receive / Rollback |
| 缓存 | Shared/WidgetCache.swift | 每实例快照摘要/修订、校验、原子缓存、上一版回退 |
| 渲染 | Shared/NativeRenderer.swift、Widget/HostWidget.swift | 同源 App 预览和 WidgetKit 渲染、完整雨帧 |
| 隔离探针 | Shared/ConfigFileProbe.swift、Widget/ConfigFileProbeWidget.swift | Debug-only 合成17B文件配置试验 |

`ComponentPackage v1` 是当前实际 WPACK JSON 声明：稳定组件 ID/版本、名称、typed 参数定义、绑定模板及可选的受限图像字节。它经过严格 SchemaValidator；不含可执行任意 JavaScript。组件的原始声明与保存的实例参数是宿主来源。

`WidgetCompiler` 依据参数覆盖、绑定及模板编译出 `RenderPlan v1`。RenderPlan 可视为第一版精简 **Widget IR**：它含组件与实例身份、修订、已解析的标题/值/辅助文字/颜色、模板种类、静态素材、允许的雨强和显式帧数据。当前种类为 metric 与 rainWindow。不是完整的任意布局/脚本 IR。

正式扩展只允许受验证的 RenderPlan；不会在 WidgetKit 内执行未知脚本。预览只读同一声明/编译结果，不能将 App 内预览帧率当桌面能力证明。

## 三、参数三级作用域及兼容性

- **通用共享**：只有 schema 明确允许共享的同 typed 字段，才可在多组件共用（如颜色）。没有宿主全局值时，各组件使用自己的声明默认。
- **组件共享**：该组件所有实例继承，修改不会越界到其他组件。
- **实例独立**：可继承或覆盖已声明字段，也可新增唯一的 typed 参数（文字、数字、开关、选项、日期、颜色）；仅模板或后续受控 API 主动引用才会影响渲染。
- 优先级只适用于同一合法字段：实例覆盖 > 组件共享 > 明确可继承的通用值 > 定义默认。恢复继承表示删除本层覆盖，不是把字段改为空字符串。
- 标题绑定禁止全局继承。旧版合法数据经过原子迁移：已有实例/组件覆盖保持，旧全局标题迁入缺省组件层；仍被其他合法非标题定义使用的全局字段保留。
- 不将不同组件同名字段无条件合并。组件、实例 UUID 与序列化结构稳定；更名、更新及本地品牌变更不重建已有身份。
- 编辑校验拒绝无效值、超限输出、孤立覆盖与保存版本冲突；错误不悄悄截断金额或替换雨强。

## 四、桌面配置和真实跨进程发布

```mermaid
sequenceDiagram
    actor User as 用户
    participant OS as 系统配置/App Intents
    participant Host as 主 App
    participant Ext as Widget Extension
    User->>OS: 选组件，再选实例
    OS->>Ext: 配置中合法实例 UUID
    alt 固定内置示例或已缓存实例
        Ext->>Ext: 本地编译只读示例/验证已有缓存
        Ext-->>User: 渲染
    else 首次未同步的真实用户实例
        Ext-->>User: 显示“同步一次”
        User->>OS: 主动点击同步
        OS->>Host: StageAndPublishIntent
        Host->>Host: 当前已保存状态 → RenderPlan + SHA
        Host-->>OS: OpensIntent + IntentFile
        OS->>Ext: ReceiveRenderPlanIntent
        Ext->>Ext: 目标身份/大小/内容/SHA/修订校验+原子提交
        Ext->>OS: 请求 reload timeline
        OS-->>User: 新内容及已接收修订摘要
    end
```

实际同一设备已经证明：合成文件4KiB、128KiB、1MiB及4MiB可经一次用户主动 App Intent 接力；真正本地组件计划也成功送达并渲染。当前产品故意采用更保守的 1MiB 发布限制，不把4MiB合成试验当生产内存预算。

0.2实际物理设备观察：普通尚未同步用户实例选中后仍提示首次同步，用户点击一次后出现组件；因此**不能宣称完全免同步**。App 按钮起点已由模拟器原生按钮测试证明宿主发起，但是否经系统实际送达扩展尚未证实。公开 WidgetConfigurationIntent 配置不是执行任意 AppIntent 的业务回调；普通 AppEntity 查询可传/重解析身份，但不是跨沙箱任意数据传输。

四个固定只读内置实例分别使用独立身份，使扩展在无需宿主状态或缓存时拥有直接渲染路径；物理设备完整选取此分支待独立验证。实际用户实例从自己已校验数据渲染，绝不以示例冒充当前用户设置。

Debug-only “实验·配置文件接力”尝试通过公开 IntentFile 动态选择携带17B合成文件。已通过 SDK 编译及元数据检查，实际系统下拉与长效传输**尚未通过真机验证**，不是生产方案。

## 五、数据完整性与安全

- 只接受受限声明文件/JSON。拒绝未知顶层字段、非法类型、重复键和过深结构；不执行任意脚本，不导入 ZIP/SWT 作为可运行源。
- 明确文件与资源大小、像素、帧数、实例/组件数量及缓存限制；先验后写。临时文件有界读取后不保留系统临时 URL，不请求原地打开。
- 双方使用同一 build-time 配置校验各自真实 bundle 身份。数据接力仅接受系统指定目标，并对摘要、字节数、声明结构、身份和修订再校验。
- 每一成功收据对应实际验证并持久提交的快照；失败保留已校验上一版。不把宿主“已发起”当接收。
- 普通导出是项目定义、默认值和必要素材，而非全局/实例实际私有参数。公开示例的城市、天气、金额都是示例，不是已授权用户私有数据。
- 删除宿主实例不保证扩展旧快照立即清除，系统可能继续显示原缓存；当前尚无完整扩展清除流程，明确提示边界。
- 真实实例路径、Team、设备身份、签名配置、日志和个人数据不进入公共源码。

## 六、渲染及平台能力

| 能力 | 现状 |
| --- | --- |
| 原生 App 玻璃控件、声明式预览 | 已实现；真实模拟器 UI 已验 |
| 原生 WidgetKit 全彩/系统着色适配 | 有渲染路径；不同壁纸、clear和tinted、独立折射效果待真机验证 |
| 16相位原生雨窗 | 通过公开动态 Text 字体遮罩的短时实机观察，约8fps；长期稳定、系统降频、电量、辅助功能与多个实例仍待测 |
| 任意逐帧/GIF/Canvas 桌面循环 | 常规公开动画方法曾出现静态画面；不保证连续实时 |
| 刷新 | Timeline 和 reload 请求由系统调度，不保证每秒更新 |
| 猪、企鹅、水獭角色 | 现有静态示例，非成品实时角色动作 |
| 系统天气/工资/日历/健康 | 设计需求，未实现真实数据接入 |
| JS/SWT 兼容 | 后续候选，不能将当前 WPACK 声明能力称作任意脚本执行 |

参考 Apple [WidgetKit 更新机制](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)、[App Intent 可配置小组件](https://developer.apple.com/documentation/widgetkit/making-a-configurable-widget)、[IntentParameterDependency](https://developer.apple.com/documentation/appintents/intentparameterdependency) 与 [OpensIntent](https://developer.apple.com/documentation/appintents/opensintent)。动画算法参考及许可另见 ANIMATION-ATTRIBUTION.txt。

## 七、后续规划

1. 完成普通实例和内置示例的真实系统配置回归；优先尝试合并进现有保存/同步动作、验证公开配置文件路径。没有证据不声称全自动。
2. 完整扩展快照清除、失败/中断恢复、缓存容量与真实双实例验证；长时雨场与材质系统模式验收。
3. 扩充版本化 IR：受控布局/完整姿态帧/数据状态，不通过随意移动裁剪图层模拟动物动作；可移植、离线安全。
4. 真实工作时间与节假日、天气与数据时效等能力逐项引入；按需申请系统权限、默认不上传用户数据，网络失败时明确缓存是否过期。
5. 在安全审查后有选择地研究已有 SWT/JSX 和可复用运行时的许可、受限执行与兼容范围。来源不明脚本不默认执行。先做可靠数据/渲染接口，不假设 JavaScriptCore 自动成为强安全沙箱。
6. 锁屏、StandBy、Live Activity、健康、快捷操作等作为后续独立版本及能力验证，不向首版承诺。


## 八、0.3候选：有界组合组件 IR

组合组件复用原包模型与 RenderPlan 验收链。旧模板保持 `metric` 与 `rainWindow`；新 `composition` 使用可选 `template.composition` 和对应已解析计划可选字段。不修改 UUID、Widget kind、同步机制或存储目录。旧版二进制不一定能读取新组合，升级后的解码器支持既有包/计划。

- 有序模块列表1–12项、独立UUID；纵向、横向自动换行、两列；spacing 2–16、圆角0–32，2–3个颜色参数绑定形成局部 SwiftUI 渐变。
- 12类模块：标题、文本、限定SF符号、原生单图、分隔、间距、线形进度、环形进度、日期、星期、刷新时刻、目标倒计时。数值进度有限0…1，不把文字百分比当数值或编造实时数据。
- 三层参数沿用 typed `BindingSpec`；各类有字段白名单与语义域校验。标题不能全局共享；用户自定义参数必须与所绑定类型匹配。ID重复、未知字段、恶意嵌套、越预算阻止发布。
- 图片单帧PNG/JPEG且≤256KiB/768px/400,000像素，每包与计划≤1MiB（包括所有图片和 base64 膨胀）。组合与旧背景海报、雨窗帧互斥。无URL/代码或任意文件访问。
- 日期/星期和“刷新时刻”采用真实设备当地时区/locale与 timeline entry 时间；刷新时刻请求约每15分钟，跨日请求午夜。系统自行决定实际调度。目标为固定UTC ISO8601秒级字符串，使用原生动态倒计时到期停零，过期快照刷新后显示“已到期”。真实系统动态更新待验。
- 共享 NativeRenderView 不运行任意JS，按尺寸计算整体布局；过密时显示可操作提示，绝不悄悄抛弃模块。使用系统着色时降级为语义色，梯度不是独立壁纸玻璃折射；任意用户配色、动态字号、所有尺寸的实测仍需验证。
- 新工作台模板可编辑/重命名/调整顺序；当前模板是本地手动参数例子，不代表工资、健康、天气、日程等数据已自动接入。

研究及优先级详见 [MODULE-RESEARCH.md](MODULE-RESEARCH.md)。脚本/URL、任意系统接口、真正动态天气/健康、长时动画与其它未验证能力继续保留为规划，不计这次功能交付。

## 0.4 · 离线日期与图表
- **数据来源**：三个日期模块只读取 WidgetKit entry 的时间和设备时区、用户设置的一周首日，明确使用公历。月表依当月天数生成四至六行；本周可跨月跨年；点阵只表示本月日期，绝非打卡或日程。以本地民用日的末端请求刷新，兼容夏令时；系统决定实际执行时刻。
- **手填数列**：在模块尾增加可选 `samples: [Double]`，仅适用于 `sparkline` / `barChart`，1–31 项、有限、绝对值不超过 1e12。与已有绑定的可选说明和颜色并行，但数列本身不绑定账号、权限或实例参数。本版本不导入外部图表 SDK。
- **相同入口**：工作台／受限 JSON → `ModuleSpec` 字段校验 → `ResolvedModule` 二次校验 → 原子 PlanCache → 主应用和扩展共用 NativeRenderer；不插值出假数据。单点折线为一个点；常数线居中；柱子按含零范围比例映射，零值不画假高度。
- **退化**：空间不足时提供可读日期／末值摘要或明确提示，不裁去尾部模块。深浅／系统着色使用语义色，静态无动画、无定时器；读屏说明包含日期或手动数列数量、极值、末值。
- **兼容**：旧 v1 包、快照与原有 每个作品最多 12 个模块的限制不变；旧宿主不识别新 kind 会拒绝，不承诺向旧客户端导入。工作日／薪资（见 [后续设计](SCHEDULE-MODULE-DESIGN.md)）及系统日历授权未实现。

[选择/实现依据](ECOSYSTEM-RESEARCH-2026-12-25.md) · [配方与工作台](changes/ECOSYSTEM-EDITOR.md) · [例包](../Examples/Daybook/README.md)

## 0.5.0 · 本地工作班表、下班时间与今日工资估算

`工作台／.wpack` 只声明 `offDutyCountdown` 或 `earnedToday` 及通用显示样式。两种类型都不接受工资、工作日、例外日期或执行代码。主 App 的参数中心保存共享班表；实例可继承或覆盖工作班表，月薪是独立、显式选择启用的本地输入，不跨实例复制。编辑器模板不注入假数。

域层固定北京时间（Asia/Shanghai），支持 1–12 个季节、每日 1–8 段非跨午夜的有效时段、ISO 工作星期和整日例外。先核实官方年度覆盖，再处理本地例外、调休和普通星期。日薪 = 月薪 / 当月实际工作日；今日估算在有效时段累计，午休/节假日暂停；休息、未配置、显式零元、全月没有工日、未知年度是不同状态。倒计时则按墙上时钟到实际下班点，包含期间尚未结束的休息。

`HostStore → WidgetCompiler → WorkReadout → 既有 AppIntent / PlanCache → NativeRenderer`。对包含工作的作品，主 App 从操作发生日生成最多 **14 个连续自然日**的本地快照（未知年份前截断）；不含真实月薪、例外原因或全量班表。仅经本实例启用的薪资模块会发送可派生收入的日额，不是匿名数据：结合工日可推断原薪资。普通组件与只显示下班时间的模块不会传工资。工资界面按 WidgetKit 条目生成时刻计算、标为估算；有效工作期间向系统建议最多每 15 分钟刷新，另请求班次边界/午夜。系统可能延迟；下班倒计时使用有结束时间的原生 `Text(timerInterval:)`，不是高频 JS/后台循环。

过期需显式同步更新未来窗口，不读主 App 容器，不猜测日期。含工作数据的快照不保留“上一版”，不能在桌面回退；成功同步后旧敏感快照移出索引、清理可删的旧文件。断网可用。改/清工资后需要重新同步；失败不算撤回，iOS 仍可能显示之前的系统快照，不能承诺立即抹除。工资路径标为隐私敏感，不等于加密或设备解锁后自动遮挡。

[调休数据与来源](SCHEDULE-MODULE-DESIGN.md) · [本机配置和实例](changes/WORKDAY-EDITOR.md) · [示例包](../Examples/Workday/) · [验收范围](WORKDAY-WIDGET-QA.md)

主应用的个人设置保存在沙箱 Application Support 的结构化文件中，不是应用层端到端加密。软件不主动上传工资或班表；是否随系统备份取决于设备设置。参考 [Apple：Using the file system effectively](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively)。

### Build38 companion library candidate
The static catalog recognizes historical exact byte hashes and the 28 confirmed replacements. Existing user snapshots remain valid, with no forced migration. App and widget embed the same approved catalog. Known plush action routes match animal and real semantic state (work phase or selected-region weather) before playing; unsupported combinations are static. Rabbit hop and dog stepping are explicit generic previews, not a fictitious payout. Each reviewed 8–11-cel sequence is uniformly downsampled on its registered fixed canvas and encoded in the proven sbix/GSUB route, including the existing refractive mask and independent weather rain masks; source SHA256, original durations and 20-slot mapping are recorded in COMPANION-MOTION-LIBRARY.json. No layer movement or interpolated frames and no changes to salary/weather data, identities, bridge, or existing 29 motion resources. Device/three-material checks are separate from art QA.

Build38 formal deployment note (2026-12-27): after explicit merge consent, the original formal Release identity was upgraded in place to Build38 on the connected iPhone. Installation/version and app launch were verified, with no delete/reinstall. This proves formal app deployment, not private-material or every motion combination acceptance.

Build38 timing refinement: 2s native sequence; short periodic clips repeat two complete calibrated ten-slot cycles, preserving close-to-source rate. A one-shot salary illustration preserves approximate event tempo then holds the final calm cel. Explicit scene preview routes the selected supported action as labelled illustration without changing underlying calendar/weather or amount. Automatic mode remains strictly truthful; preview can demonstrate a known legacy scene with no live data.

### Build39 incremental companion repair
Two previously rejected clips (Dragon/S01 and Goat/S01) passed independent visual review after repairing existing full-pose sources without redrawing any animal pose. Art evidence maps 8 independent cels each to exact 20-slot paths preserving contact→credit→reward→rest. New assets are packaged only in WidgetKit extension; static App preview still uses the validated 384px species art. Existing color-font ready() lazy registration, original two render paths for ordinary/clear and experimental refractive, previous fonts, static catalog, and data/identity schema remain unchanged. The verified runtime canvas is 160×160 RGBA; 8–16 unique poses mean ~0.78–1.56MiB decoded raw pixel data per active clip, 20 slots at most ~1.95MiB raw if duplicated, not a measured process-memory peak. No eager registration or predecode; dual-target copy removed for new assets only. No compressed bitmap representation in this candidate until the independently isolated CoreText experiment is validated on actual device. Default public Release retains only ordinary entry; exact opt-in Debug isolation still required for private native glass.

Dragon/S01 runtime edge correction: removed only alpha1–7 remote noise outside the 2px neighbourhood of visible alpha>=8; every source PNG, RGB and visible RGBA are unchanged, same slot mapping. Recomputed only DragonSalary measured bounds; no global layout or geometry rule changes. Individual diff evidence in native clip manifest.

Snake G02: reuse eight original complete independently drawn coil-reach poses only for explicit generic attention/exploration. New Codable/AppEnum attentionPreview retains all historic raw values and cannot route salary/weather; unmatched species/static/nonplush never fall back to a wrong pose. UI visibly labels generic non-scene preview. New runtime only distant alpha1–7 cleanup outside 2px safety band, matching Dragon rule, originals unchanged, per-pose evidence recorded. New font/still extension-only.

### Build 43 — selecting and deleting self-made widgets
The library's management sheet owns a transient UUID set; opening, swiping, cancelling and dismissing never modify a widget. The standard shelf retains its mixed-family cover flow and Reduce Motion path. The management grid classifies a horizontal pan separately from vertical browsing. Its initial cell determines select versus deselect; one gesture visits each identity at most once and skips protected built-ins. Tapping and the select-all control are alternatives to dragging.

Confirmation freezes the selected package/owner identities, versions and names. A single admitted operation on the existing serial repository queue preflights the complete plan (including tombstone budgets) before any relay. Each item retains Stage A's publish-tombstone → durable per-item save → owned draft cleanup ordering. A transport/disk failure stops the operation and reports the durable prefix; the failed item and suffix are not silently removed. After a successful prefix, dispatch one catalog/reload pass and apply one final observed state to the UI. A sent deletion is not a WidgetKit receipt. There is no change to schema, terminal deletion bounds, widget kinds or formal signing, no promise of all-or-nothing crash recovery, and no Storage V2 dependency.

The same candidate also integrates approved plush resources in the widget extension only: explicit breed/action routes choose native cels from validated work-calendar states. The small host still catalog remains static, and the pixel/anime catalog never falls through to plush. See the [actual state and raster checks](BUILD43-MOTION-ACCEPTANCE.md); visuals use the previously approved poses, not new generated art.

For the small salary card only, the compact text treatment stays in the native renderer. It consumes the existing schedule/earnings read model without mutating data, the desktop animation surface, artwork position or framework. Missing earnings are not a numeric zero. Larger families retain their existing layout. See [compact salary card QA](COMPACT-SALARY-CARD-43.md).
