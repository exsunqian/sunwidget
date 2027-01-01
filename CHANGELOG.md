# Changelog

## Unreleased — Role-independent day card and scene framing

- Rename the reserved salary component to 上班的一天 and migrate exact legacy default aliases in place; keep role choice independent, existing identifiers, private work/pay configuration and other custom names unchanged.
- Fit all 20 approved illustrations to their measured complete alpha bounds using an aspect-preserving transform shared by App raster, Widget poster and native clock glyph. The compact small salary header frees additional artwork room; entry/exit particles stay inside the slot, and bedtime 19/20 use identical framing. Unknown catalogs safely use their entire canvas.
- Recheck 300 complete daily schedules including weekend and holiday, actual makeup and late shifts, and 35 native event boundaries/deduplication. Scene archives and material bridges stay unchanged.

## Unreleased — Default shared work hours

- Provision the common work schedule once for clean and eligible legacy local states. Work components inherit Monday–Friday hours, winter (October 1) 08:30–11:30 and 13:30–17:00, summer (May 1) 08:30–11:30 and 14:00–17:30; official calendar and local exception rules remain authoritative. No default wage or overtime. Preserve existing shared settings and per-component overrides, mark explicit clears and private full-restore choices as settled, and enqueue only changed dependent work components through the existing durable bridge.
- The global parameters page identifies the shared schedule and both season intervals. 31 synthetic default/migration/publication/restore checks, 50 editable-builtin checks, 71 backup checks, and existing calendar/bridge checks passed. Build47 signed and installed under the isolated QA identity; actual first-launch UI validation is separate.

## Unreleased — GPT desktop motion and main icon integration

- Activate the existing native 100 ms date-text color-glyph carrier for all fifteen eligible GPT ambient/continuous scenes, retaining the matching original poster under reduced motion, low power, unsupported color, or failed font validation. Full App playback stays 24 fps; desktop time sampling is 10 fps, not a guarantee of OS refresh cadence.
- Add finite native event carriers for 01/10/12/18 and the 19→20 sleep continuation with stable timeline anchors and no replay on minute/hour rollover. Event delivery is opportunistic within WidgetKit; missed events must not fabricate new ones.
- Wire the main branch’s existing Glass Sunrise full-bleed artwork to the actual AppIcon instead of the obsolete sail. Main backup and city timeline fixes remain inherited; no main merge or third-party artwork publication.
- See [native GPT desktop motion](docs/GPT-DAY-DESKTOP-MOTION.md) for build, reproduction and acceptance limitations.

## Unreleased — GPT day-scene scheduling candidate

- Add an owner-local 20-episode GPT daily motion resolver with the existing effective work calendar, actual current pay-segment eligibility, last-shift countdown, weighted coverage and stable one-shot/sleep handoff. Normal complete workdays with eligible pay and observed boundary events can cover all 20 episodes; unavailable or inapplicable episodes are not forced.
- Keep full App episode PNG/timing pack and Widget poster-only projection in separate target-specific private resources. The approved source archive is not bundled or committed. Preserve glass material and work/pay business state. Native Widget multi-frame playback remains a separate device-acceptance gate.
- Python reference and exhaustive independent day simulations are validated; Apple toolchain builds and physical-device behavior remain pending until verified. See [daily motion schedule](Prototypes/AICompanionDaySchedule/README.md).

## Unreleased — Owner-local 2D AI companion foundation

- Replace the stock animal selector with ten AI-role identifiers, work/gaming and other separately approved scene packs, while retaining workday calculations, desktop identity, legacy saved settings and materials. Add local pack validation and import without bundling unapproved character art. See [AI companion local assets](docs/AI-COMPANION-2D.md). Native iOS build/device and final animation acceptance remain separate.

## Unreleased · Personal formal three-material deployment

- Added a local opt-in formal build path for ordinary, native transparent and native refractive widget kinds, preserving all prior signed identities and the original ordinary kind. Build/ABI/readback validation fails closed. The public default Debug and Release still compile out the private descriptor bridge. See [local build and acceptance](docs/PERSONAL-FORMAL-GLASS.md).

## Unreleased · Procedural emperor penguin study

- Add [the offline chick renderer](Artwork/Animals/EmperorChick/), source, reproduction steps, design notes and next experiments. Include four PNGs and a four-second GIF and MP4. Verified the four stills and all 100 rendered frames against the originals on macOS and decoded the exported video. The study stays outside app and widget targets.

## Unreleased · Backup recovery and widget scheduling

[Baseline review](docs/BUILD43-CODE-REVIEW.md) · [Fix verification and synthetic replay](docs/BUILD43-FIX-TESTS.md)

- Local private backups now check their structural limit before writing and verify the saved file before reporting success. An oversized legacy private project in the recovery window offers individual component restore with preview and confirmation. In this mode, global values and the shared schedule stay local to the destination.
- Restoring shared values or work hours invalidates stale manual snapshots of dependent widgets, including widgets created after the backup. Unaffected manual retries retain their staged identity.
- A city retained after changing to a composition no longer displaces the work, calendar or pet timeline. Switching back to a weather surface keeps the selected city.
- Regression coverage uses synthetic vault, relay and scheduling fixtures. These checks do not measure physical WidgetKit timing or signed Keychain delivery.

## 0.7.0 (Build 43) — library management and approved plush motions
- Integrate the previously approved nine-pose ox salary sequence, rabbit countdown anticipation and seated after-work game. Preserve the eight-pose neutral rabbit hop and all older assets. No new drawings, sleep sequence or S04. Plush motion follows actual valid work state; missing schedules and unavailable data are not converted to invented earnings or working time. [State table and raster verification](docs/BUILD43-MOTION-ACCEPTANCE.md).
- Simplify the small salary card around current status and amount. Preserve real pay and month-to-date data, missing-configuration states, original artwork placement and existing larger-family layout; no placeholder zero or inferred wage. [Small-card rendering QA](docs/COMPACT-SALARY-CARD-43.md).
- Open **管理**, choose **全选自建** or sweep across individual cards, then **删除 → 确认删除**. Built-ins stay visible and protected. Start on a selected card to deselect; scroll vertically to browse. Cancel exits without changes. The original deck, mixed sizes, Reduce Motion and single-delete shortcut remain available.
- Validate all selected identities and capacity together on the existing serial queue. Each successful removal retains its own durable deletion record. If a removal fails, show what was actually deleted and keep the failed and remaining items selectable. This is not a guarantee that iOS already removed a desktop snapshot.
- [Library management QA](docs/BUILD43-LIBRARY-QA.md): 24 durability and safety checks; 3 iOS 27.3 simulator interaction tests; physical-device/desktop receipt is a separate acceptance step.


## 0.7.0 (Build 42) — isolated asynchronous host transactions, Stage A

- Move existing App storage, backup/import/file work, and host publication operations to one background serial repository executor. The MainActor applies the actual committed state, exact session/ordered completion and observed receipts only; a queued job is not a desktop receipt. Keep the existing schema 1, publication sequence, failure semantics, file limits, and signed feature boundary. UI forms keep edits or show truthful local completion/failure instead of dismissing on a speculative save.
- Freeze a confirmed command's actual component/owner and base declaration, including parameter definition, name, version and intended target. Validate against the latest durable state on the queue, and never let an unrelated or replaced record authorize it. Handle cancellation before admission separately from real completion after admission.
- Every Workbench draft save and close flush also uses a distinct owned-file command; the same executor reads existing validated state, compares component/owner/version/canonical declaration SHA and refuses stale or missing authority without creating a host state or draft. Failed saves preserve input; explicit discard is required to abandon unsaved input. No change to automatic animation, renderer, widget kind, personal glass experiment, resource assets, or backup/bridge schemas.
- Actual iOS 27.3 simulator: six preexisting synthetic components preserved byte-for-byte on upgrade, 100 actual HostStore assertions; 53 serial-repository, 86 authority and 8 actual owned-file assertions; eight preliminary normal-path tests and three final runtime tests, including exact JSON identity attack and 101/100 boundary, with final results all passing. Signed resources and public Release isolation preserved.
- Scope: reduce blocking of the App UI, **not** reduce full-state write count or guarantee faster bridge delivery. The terminal 512-deletion protection and crash-safe batch transactions remain separate research. No main-branch merge, CI execution or physical-device update. See [Build42 integration QA](docs/BUILD42-INTEGRATION-QA.md).

## 0.7.0 (Build 41) — isolated review-hardening candidate

- Independently reproduce and harden the four high-priority review areas: unified bounded durable-state validation with an explicit, strictly decreasing legacy recovery mode; immutable Workbench component ownership/version/declaration authority; validate actual resolved and encoded render plans before committing parameter, history, and publication mutations; strict verified deletion-file cleanup with exact receipts and bounded non-preview extension sweep. The latter improves pending deletion drainage, but intentionally retains the terminal 512-ID fail-closed cap until separate authenticated membership/incarnation research is complete.
- Prevent stale live queue retention after a verified newer relay, schedule bounded receive-failure recovery even with a still-valid older cached display, include gradient global dependencies, and use the same open regular file descriptor for bounded reads/imports. Current built-in globals collision was **not reproduced**: all three shipped built-in fields are local, and an incompatible legacy user field survives. Do not rewrite its identity speculatively. Shared work edits only affect actual inheritors; cancellable preview throttling reduces repeated work, not a claim of complete asynchronous publication batching.
- Bound carousel recovery and eliminate wide-card overlap under Reduce Motion. Actual square-to-wide native ID snapping failed one regression; corrected the accessible-only path with real edge spacers and absolute prefix-width offsets, still requiring physical center and idle identity, with no change to the ordinary 3D path. Retain real reference family fit, correct ordinary preview surface and frozen rain previews, prevent orphan draft resurrection, preserve all actual work interval edges with bounded continuation, guard cancelled weather selections and stream weather payloads with a 512 KiB maximum, require exact Objective-C DEBUG gate, and restore the default modern UI harness. Correct the 4 MiB package error and identify the exact custom field before removal.
- Final independent simulator validation: eight distinct successfully retested real UI methods (557.804s), exact six-record prior and five-record corrected in-place state preservation, corrected S/M/M/M/L/L and actual accessibility setting restoration; 5172 geometry, 27+59 storage/bridge, 75 independent workshop and 85 actual HostStore tests plus complete previous regression suite. Source and isolated simulator tests use only synthetic records; no main merge, CI, personal-device install, new artwork, new animation assets or private glass runtime changes. P1-04 physical Keychain/WidgetKit cleanup and its long-term capacity protocol, and full P2-13 crash-safe background/batch I/O remain explicit follow-up gates. See [Build41 integration QA](docs/BUILD41-INTEGRATION-QA.md).

## 0.7.0 (Build 40) — App interaction polish candidate

- Keep one unified library and the real small/medium ratios on a single scale. Improve continuous card depth, center settling, native Liquid Glass dock feedback, and accidental-delete protection. Add ephemeral App-only S/M/L reference viewing; never change an installed widget's actual family or create another component.
- Use native artwork zoom only in the fixed grid; the carousel retains the stable original real-art button and native push because the first combined simulator run exposed a failed center tap with the separated zoom source. Reduced Motion preserves accessible system navigation. Drag-delete still requires the named confirmation; a successful deletion focuses a surviving neighbor. Do not alter user state until a real save/confirmation.
- In the existing editor, use a fixed live draft preview and explicit reference size, original supported material choices, real animal art and motion choices, preset/custom colors, and local confirmation/error feedback. Component parameter previews compile from a validated copy of the resolved record; unsaved edits neither persist nor publish. Keep actual desktop refresh distinct from local save.
- Shared App-only motion tokens use bounded springs and discrete haptics, disable optional depth and scaling when Reduce Motion is enabled, and never add a polling loop or alter widget timer/font animation. Real iPhone haptics, true wallpaper glass, device refresh and frame rate require separate acceptance.
- Independent candidate on top of reviewed Build39, not a release or main-branch merge. Actual isolated iOS 27.3 simulator: ten final user-path tests, 625.169 seconds, zero failures; independent recording review of 678 true transition samples, no historical black rectangle. 4,621 geometry checks, full test suite, public Release, strictly verified isolated signed bundle and 105+111 unchanged resource hashes passed. Physical-device acceptance is separate. [Build40 integration QA](docs/BUILD40-INTEGRATION-QA.md).


## 0.7.0 (Build 39) — plush companion repair candidate
- Register independently reviewed Dragon and Goat salary events (eight preserved complete poses each). Repairs use only reviewed existing cel sources: Dragon fading reward edge, Goat soft alpha cleanup and common whole-series registration; zero newly drawn animal poses. Register existing, independently reviewed eight Snake neck-reach cels as explicit generic attention/exploration preview; never walking, blinking or automatic work/weather. Zero newly drawn animal poses. The original 13 approved new sequences and all 29 earlier native files remain byte-identical.
- Dragon runtime only: preserve all RGB/visible alpha>=8 pixels, suppress alpha 1–7 distant matte noise; measured foot and full-stage bounds restored without changing any source cel or shared renderer.
- Additional fonts/stills exist only in WidgetKit extension (no dual-target copy). Actual calendar automatically routes existing salary semantics; explicit action preview works without fictitious real-time credit. App static previews and all other existing schemas, storage and three-material experimental isolation remain unchanged.
- Candidate pending user physical acceptance; no CI.


## 0.7.0 (Build 38) — companion library candidate
- All 14 approved pixel and anime stills replaced; original plush art and existing native motion resources preserved. Desktop animal selection covers all 14.
- Thirteen reviewed plush clips registered (rabbit hop and salary; penguin, otter, snake, monkey, rat, horse, rooster and dog salary; penguin rain; otter anticipating after work; dog walk). Their 8–11 distinct full source cels map to twenty fixed 100ms playback slots; hold slots are not new drawings. Unknown or unsupported combinations are static. No new image generation.
- 2026-12-27: after explicit acceptance/merge, the formal Release app was upgraded in place to Build38 on the connected iPhone and its unchanged bundle identity, installed version and successful launch were verified. This is formal ordinary-entry installation evidence, not blanket device acceptance of all new poses/materials; private glass remains separately isolated. Three existing background paths and single-component data model unchanged.


记录面向用户的变更、兼容性和实测边界。按版本倒序排列；尚未验收的能力明确标为待验。

## [0.7.0 Build37 候选] · 2026-12-26

- Build35 新增普通小号真机曾出现编辑背面已选、前面仍提示“选择组件”。同一 Widget 代码的 Build36 原位升级后该位置恢复；随后同一位置依次显示计数（从 2 恢复备份到 1 后自动更新）、清单全部完成（100%）、打卡（1/7）和工作台右对齐的太阳图标。尚无证据区分系统归档/刷新延迟和实体查询失败，本分支不宣称已找到或修复根因。
- 实体查询改为只读目录，暂时不能取得标题时仍按精确、合法的配置 UUID 解析。不推断最近使用的组件。缺少选择/快照时提供匿名原因与有限系统刷新请求，正常组件、删除状态、三材质和用户数据不改。
- 图库预览不消耗真实组件的恢复预算；查询异常只返回固定匿名错误。工作台的保存提示、模板替换提示和参数说明统一使用“组件设置”，不再使用“实例”。不改数据模型。[集成检查、签包与实测详情](docs/BUILD37-INTEGRATION-QA.md)。
- **Build37 隔离真机回归：** 原位升级保留右对齐太阳和原中号透明玻璃三动物、计时展示。重新添加新的普通小号，未配置显示“选择组件”，选中随手计数后立即显示 1；App 加一次后桌面自动显示 2，随后取得绿色扩展接收回执，无手动同步或重加。已清理本次测试数据及测试小号，三个原内置精选与原中号布局保留。尚未覆盖异常注入、长期恢复调度、三款新模板全材质及系统文件导入导出往返。

## [0.7.0 Build36 候选] · 2026-12-26

- 修复真机备份恢复预览被首页 Dock 遮住的问题。独立全高弹窗顶部固定“取消 / 恢复…”按钮，长名单和大号字体仅滚动正文。预览明确范围、组件及影响；恢复仍需二次确认，保留原有隐私、安全预检、原子写入和过期拒绝。
- 本机 Xcode 27.3 真正的 390pt 小屏隔离模拟器：全部组件与单个计数两项入口共 149.475s、零失败；未滚动即可点顶部恢复/取消，单计数 1→备份→3、两层取消后仍3、明确二次确认才恢复1。辅助大字号（accessibility-large）复跑45.170s零失败：先滚动懒加载备份列表以选择备份，弹层展示后无需滚动，仍能确认恢复。所有输入为合成数据。完整本机检查退出0（备份54、核心586、领域/迁移/组合/模板测试等均通过）；公开 iPhoneOS Debug/Release 构建通过、8个 Mach-O 无私有实现标记，独立个人签包严格验签与 Build35 身份及权限完全一致。Build36 隔离真机另实测恢复预览、二次确认取消，以及确认恢复后计数 2→1 自动更新；不启用 CI。
- 其余 Build35 全部功能、公开/个人验收隔离规则和已批准图标不变。

## [0.7.0 Build35 候选] · 2026-12-26

- 新增三个可以直接创建的日常组件：随手计数、口袋清单、每日打卡。真实记录在 App 里编辑；桌面展示由系统刷新，不能把桌面当实时输入框。
- 高级工作台支持六类模块的单元格对齐，提供原生局部预览；又可以在「设置 → 本地数据管理」保存设计文件，或在本机留一份包含实际设置的私密快照。设计导出与私密备份不是同一件事。
- 沿用个人验收 App 标识、已批准的帆船图标及三种材质；不替换正式安装。以下三段保留各分支的具体变更与测试边界。此条为集成候选记录，不能视为真机验收或主分支发布。[查看集成检查与签包验收](docs/BUILD35-INTEGRATION-QA.md)。

### 开发预览 · 日常工具（P1）

- 「新建或导入组件 → 日常工具」可以直接新建随手计数、口袋清单或每日打卡。计数可加减，清单可增删及勾选，打卡按本地日期去重。
- 初始值为空或零，不写入虚构示例。三款均使用 App 内记录和桌面只读快照；受 WidgetKit 调度影响，更改不保证立即出现在桌面。原来的三款内置精选和材质入口不变。

### 开发分支 · 高级工作台模块对齐（2026-12-26）
- 在已有组件的高级工作台里，标题、文本、系统图标、日期、星期、时钟可独立选择靠左、居中或靠右；点选时直接预览该单元格，应用后在整张组件预览中查看并保存。选回原位置不增加配置字段。
- 对齐不会挪动相邻模块、改变尺寸，或修改用户的精品动物场景；桌面和工作台共用相同原生绘制逻辑。旧包继续使用原来的位置。
- 已验证模拟器保存、冷启后设置保留及实际像素位置。[测试范围与复现](docs/QA-WORKBENCH-ALIGNMENT.md)。

### 开发分支 · 备份与恢复（P1）

- 设置 → 本地数据管理 → 备份与恢复：可导出全部或单个组件的设计文件，或主动保存只留在本机的私密备份（卸载会丢，不能跨设备迁移）。恢复全局值和共享班表前会提示对其他组件的影响。先预览新增和将更新的组件，再确认写入；不会批量删除其他组件。支持把单组件备份另存为副本。
- 新增脱敏诊断 JSON，只含组件、发送队列等计数。此分支未合并，未安装到真实手机；边界见架构说明。

## [0.7.0] — 2026-12-26 · Build34 主分支验收记录

- 真机：隔离验收 App 原位升级至 0.7.0（34），安装及严格验签通过。系统搜索显示已批准的玻璃帆船图标，点击成功启动；三个内置卡片切换、正确居中与详情入口、外观三材质预览入口均实测正常。正式旧安装与数据未替换。
- 同日 P0 实测（Build31/33 同源功能）：新建临时自建组件无需手动同步即出现在桌面；修改颜色自动刷新；删除后桌面显示墓碑提示；三动物 15 个业务/天气状态 × 三种材质的隔离真机展示均已观察，验证了短时动态与完整状态。未将其宣称为长期帧率/功耗、所有网络城市或低电量场景验收。Build33 真机网格实名删除通过；连续长按拖删仅模拟器验证。
- 今日主要新增：单组件身份与可复制、可编辑的内置精选、无手动同步的自动数据桥、4 MiB 声明与快照容量、班表时间选择及月累计/半日假/加班、组件版本恢复、实际天气与完整动物状态、三独立个人验收材质入口、统一真实尺寸的 3D 组件库、全局参数新增、玻璃编辑按钮、拖删和新图标。
- 默认公共 Debug/Release 不开启实验私有材质实现；独立个人签名测试配置与普通公开构建明确区分。自动构建工作流保持关闭，不恢复 CI。
- 余项：长期稳定性/性能验证、更多实用精品模板、高级编辑与动画工具、其他动物 2.5D/动画、完整备份恢复及脱敏诊断、脚本生态与系统扩展。后续开发使用独立分支。

### Build21–34 开发过程记录（下列候选状态为历史记录）
- Build34：主 App 更换为获批的玻璃帆船图标。采用同一张 1024×1024 不透明原图，由 Xcode 生成各尺寸；保持现有小组件、数据与材质不变。
- Build33 候选：针对真机新建/搜索唯一项后卡面已显示但标题空白、编辑无法点击的问题，组件库滚动层以当前有序UUID为独立身份，隔离系统ScrollPosition写入，使用未透视固定槽与舞台同一全局坐标的实际距离（≤3pt）和当前挂载代次校验物理中心，新增/搜索/清筛选/排序/返回后重建证据并主动对齐。普通拖动和3D比例保留，编辑、实名辅助动作及拖动删除继续要求真实中心、idle及UUID一致；不因单项或旧选中值放宽安全门槛。最终独立真机尺寸模拟器焦点专项157.791秒零失败，实际非首新建返回、不同UUID唯一→唯一、空→唯一→清除、尺寸和排序、网格/标签返库、正常卡内滑动/邻卡误删保护与拖删取消均验证；原方宽拖动删除、真实仓储无共享授权安全失败、网格与内置保护专项69.526秒零失败。实际图片确认卡名、页码、编辑按钮恢复；隔离真机SDK编译及严格验签通过，原117资源与配置保持，已原位升级独立验收版33；iPhone实际新建→返回1/4标题与编辑正常、单项搜索1/1及正确详情往返、清搜索回1/4、邻水獭居中2/4、名称及最近排序、网格实名确认删除临时测试组件并回轮播1/3三固定内置全部通过。实际镜像操作接口未能执行持续长按后拖拽，真机拖删未验证；真实拖删模拟器通过，桌面墓碑接收回执未实测。
- Build32 候选（独立模拟器交互已验，待真机）：组件库首页：停稳的自建卡片长按抬起后可拖动到临时删除区，松手进入明确身份的安全确认；未到靶区、取消或中断不写入数据。普通横滑、点击、3D及真实小中比例不变；网格长按菜单和辅助功能提供安全删除入口，内置仍仅可重置。开始和释放均验证物理中心及实际UUID，排序/筛选/中心变化取消拖拽，确认对象实时捕获并二次核验；确认沿用原墓碑仓储与错误提示，不绕过共享授权；首页『已创建』提示绑定实际组件UUID，在详情删除该组件后自动消除。
- Build32 最终冻结实际 iOS 27.3 模拟器：真实方宽长按、无效放手、实名确认/取消、原仓储授权失败仍保留、网格及内置保护、重启专项72.363秒零失败；真实原猪换企鹅/恢复、原方宽进退、创建及取消删除后提示与组件仍一致76.738秒零失败。曾发现辅助用例错误期待内置按钮长按释放不打开详情；确认实际无删除后只订正测试，无产品源码改动。隔离真机SDK编译和严格验签通过，原两个provisioning配置、117项资源均逐字节相同。公开真机SDK Debug/Release编译和8个实际Mach-O私有实现排除通过；Domain586、独立迁移与缓存79、固定内置44项全部通过，原素材及材质构建门限检查通过。真实共享成功路径与桌面墓碑、成功删除创建提示仍需授权真机确认。
- Build31 整合最终独立真实UI验收：全局参数新增/改名/重启持久/确认删除44.555秒；日间5项首页/宽方焦点/编辑返回/网格/伙伴恢复88.703秒；系统真实暗色18.875秒，全部零失败。日夜实际中性Liquid Glass胶囊与Dock同质感、无实心蓝底。必要受影响域939项、15私有门限及原资源均通过；默认Debug/Release真实SDK编译和8 Mach-O排除私有实现、隔离签名严格通过。手机暂不可用，31未安装，未经批准图标完全不变。
- Build31 库唯一「编辑组件」使用与系统Dock一致的中性原生 Liquid Glass 普通胶囊，移除蓝色实底，保留Dock选中态蓝色文字、深色对比和禁用态次色；尺寸、位置及正确中心UUID/滚动期间禁用门槛不变。
- Build31 候选：参数中心的「全局参数」支持直接新增本机参数、编辑名称和值、确认删除；文本、数字、开关、选项、日期与颜色可从现有组件共享字段起步。明确显示实际使用、被覆盖、未引用或不兼容，不把未关联的值当作已经影响桌面。组件库采用随真实选中组件底色/强调色变化的浅色纸面或深色自适应背景，保留真实同倍率3D横滑、单编辑、单页码、稳定焦点、内置角标、网格/搜索/筛选/排序；首页补充真实组件总数、非交互场景速览及实际主题色，不造假工资、天气、已使用状态。Build30伙伴换图和原生进退修复保留，不合未经用户认可的图标方案。
- Build30 独立真机尺寸模拟器用户入口最终验收：实际五次方/宽卡进入退出71.712秒、三伙伴换图及恢复206.510秒、像素和动漫的实际换图及恢复125.928秒，全部零失败。逐张图面验原画风与业务一致；757实际导航媒体样本黑矩形0、白闪空画面0（29参考76样本中6帧黑块），真实push/pop中间帧经审阅。完整源码脚本退出0，公开Debug/Release实际iPhoneOS编译及8二进制私有实现排除、隔离签包严格检查均通过。
- Build30 修正伙伴换图和详情退场：组件的原始伙伴图片以42张已批准素材的内容摘要确定毛绒、像素或动漫画风；显式选择猪、企鹅、水獭时只换同画风原素材，沿用恢复原图，未知/任意导入图片原样，14种原主题不变。主App详情、组件库、缩略及桌面统一资源查找，不再把选择好的动物回落为旧动物或用毛绒替换像素/动漫。跨业务不伪造工作/天气动作；原毛绒相容场景的全身动画、玻璃遮罩仍保留。扩展仅额外复制6张已批准原PNG（原111项资源逐字节不变），不复制完整App素材目录。去除系统matched zoom对复合透视画面的快照捕获，详情进入/返回使用系统原生导航动画，横滑3D、实际尺寸/标题门槛不变。225新增目录/风格/未知/旧海报断言通过；实际签包身份与配置不变。用户真实数据、参数、组件UUID、自动桥、工作日及天气均不改。
- Build29 尺寸与标题修复：所有组件预览使用同一逻辑缩放系数，小号158×158、中号338×158，中心中号尽量占屏幕宽88%，小号约41%，绝不各自拉到同宽；可选网格也采用同一倍率。横滑舞台、实际图面基线和标题安全槽固定高度，选中对象变化或滚动期间立即隐藏旧标题，实际中心 UUID 且 idle 后仅渐显新标题，避免宽卡切方卡时文字穿入画面。邻卡靠近按真实相邻图宽计算，并保留实际可见触点；原透视/弹簧和辅助功能减弱动态路径保持。390pt独立模拟器37.850秒零失败，实测小号160.333×160.333pt、中号343.279×160.330pt且真实邻卡可点；420pt独立模拟器44.992秒零失败，实际色面518×518及1108×518像素，同上下基线，宽比2.139。宽转方30Hz采样显示旧标题完全退出后新标题只在同一安全槽淡入，无文字压图。仅App组件库展示改动，实际桌面Widget尺寸、材质、身份、个人数据与原动画不变。
- Build28 连续 Cover Flow：取消仅由可视边界决定的 scrollTransition，在同一全局坐标中计算真实卡片与固定视窗中心的连续距离，43°透视与缩放/纵深/水平靠拢由真实滚动插值，中心回正。邻卡实际触点驱动0.64秒弹簧程序滚动，真实拖动保留原生减速及邻项吸附；仅停稳且真实 UUID 一致才可编辑，减少动态时禁用自定义透视缩放和弹簧。中心原画面放大且宽幅原比例，方宽适配高度、角标按圆角缩放/内移，整组纵向平衡，无白壳/重复入口/新增装饰内容。去掉额外整卡透明造成的重叠透字，保留源 alpha，后景只轻微亮度/饱和度衰减；相同预览输入不因焦点变化重复编译，仍观察实际组件数据及天气状态。仅库展示层变更，原3固定与自建 UUID、所有数据、桌面kind/材质、自动桥与动画素材保持不变。最终同源独立实际连续交互及改色55.526秒、完整18页61.546秒、另一台普通48.104秒、真实系统减弱动态开关开启测试59.812秒均零失败；逐帧视频实证实际透视及缩放，不担保设备帧率。
- Build27 极简组件库：三固定内置和全部自建为同一横滑流，每个真实组件 UUID 只展示一次；默认内置优先，保留搜索、尺寸筛选、名称/最近排序与可选网格。原桌面画面的真实宽高比直接作为卡面，无外壳、外框及尺寸标题；内置仅画面右上三角角标，中心下仅名称、简洁 n/N 与单一编辑入口，完整管理放在详情菜单。实际使用状态由已放置组件查询提供，不将焦点或同步等待当作已使用。保留原有三维透视、中心沉降/光晕和真实滚动几何及 idle 门槛，减少动态效果保留基本横滑。独立 iOS27.3 模拟器最终新装三组件真实测试82.394秒零失败；相同交互逻辑在18项（3内置+15合成自建）完整测试125.938秒零失败，随后只微调侧卡名称可见性与中心文字字重。独立最终同源复测逐页横拖18/18、末页边界、准确详情及返回，55.688秒零失败。无动物姿态、业务数据、用户身份或材质变更。公开 WidgetCenter 配置识别通过72项合成身份检查；真实模拟器已添加并明确选择小猪，但其API返回1个本 App WidgetInfo、0个可解码 AppIntent，故不显示虚假的“当前使用”，真机读回仍待验。完整脚本、两个公开 iPhoneOS 构建与8个实际 Mach-O 私有材质实现排除扫描通过，独立验收签包严格校验通过（全部111资源与Build26一致）。
- Build26 最终展示微调：精选页移除重复的底部创建按钮，避免透过浮动标签栏出现重叠文案。顶部新建/导入入口和空自建状态保留，原画面及业务数据不变。修复录屏发现的跨来源真实位置/旧页不同步：独立最终模拟器59.738秒零失败，真实三次空自建往返、网格返回、精确几何与实际编辑对象一致；另一独立模拟器清洁库56.359秒及15个真实factory合成组件续段132.180秒均零失败，三轮非空来源返回和详情实测同ID。最终全量业务/资源/材质门禁检查、公开Debug/Release实际构建与8 Mach-O实现扫描、隔离签名均通过。
- Cover Flow：组件库默认原生横向 3D 卡片浏览，独立中心吸附、侧卡透视（33°）、回正缩放、轻柔中心阴影及对应配色光晕；宽图/方图按原逻辑比例显示，名称、状态和编辑/管理操作不挤入图面。支持左右滑动、前后箭头、序号跳转、可选紧凑网格及已有来源、搜索、尺寸筛选、排序。当前焦点用稳定组件UUID，筛选后无该项则首项；切换来源及网格回卡片明确对齐首项，详情返回保留原UUID。用真实滚动几何及idle双重门槛锁定编辑/管理，杜绝新滚动容器显示第一张却绑定旧页；固定内置直接编辑、重置，副本/改名/删除安全确认保持原业务路径。减少动态效果去除自定义透视/渐变动效与zoom；所有画面仍走原真实数据renderer、禁止假动物动作，无桌面/材质/工资/天气或存储行为变更。
- 三款内置精选成为固定可编辑组件：小猪存钱罐、小企鹅回家、水獭天气日记的原桌面 UUID 与组件 UUID 保留，重新打开 App 一次原子迁移后可直接编辑并自动发布；不再新增只读动物示例或要求先复制。旧用户创建的组件/副本、名字、位置、工资、班表、参数、版本与身份保留，重名的内置以“内置”后缀区分。内置可复制但不可删除；恢复默认设计保留名称、身份、版本历史、工资、班表、城市、全局值，只清当前组件设计、独立覆盖、自定义参数与外观。全局定义或敏感模块不可兼容时拒绝恢复。只失效本组件的待接力快照，保留其它组件正在准备的备用发布。旧最多56个用户组件的容量加3到59，HostState上限84MiB覆盖旧80MiB及默认定义。新增44项迁移、桥及缓存合成检查通过（包括保持旧56个组件与旧桌面UUID），既有361项领域回归通过；实际设备新宿主待验。
- App 天气预览修复：选城查询与库卡/详情预览共用同城有效观测，保存后立即自动读取，App 活跃期检查受原45分钟缓存/15分钟失败退避限制，重复城市不重复请求。保留真实温度及显式“预报”、陈旧/失效状态；未设置城市不联网。原央台接口与桌面时间线不变。
- Build25 候选组件库管理重做：独立「我的组件 / 内置精选」页签、固定搜索/尺寸筛选与排序、等高紧凑列表及真实长宽比缩略图、组件状态和直接管理菜单。固定三内置可直接编辑，恢复默认设计需确认且保留名称、ID、工资/班表/城市、全局值；不删除内置，也不强制复制。尊重减少动态效果设置。正常等待自动更新采用中性色，不制造警告；真实异常保留强调提示。修正天气功能说明与当前真实能力一致。 独立 iOS27.3 模拟器实际通过空库（54.676秒）、混合列表复制/取消/自动真实天气（补测78.451秒）与最终旧15组件迁移、减少动态、重启（42.176秒）验证；旧15份声明与记录逐对象全字段保持，新增仅三内置。最终全套本机校验及公共Debug/Release、隔离签名构建通过；真实桌面材质/同步仍须设备验收。
- Build24：首屏「内置精选」显示小猪存钱罐、小企鹅回家、水獭天气日记真实缩略图，一键点击整卡生成独立可编辑组件，进入组件详情；有已有组件时仍优先显示我的组件，顶部可直接跳转到精选。猪/企鹅使用真实工作模块与原毛绒，水獭保留原高精度素材但无默认城市、天气或伪实时数值。不会主动定位、联网或设置月薪；只读内置示例及既有用户组件/UUID保留。个人三原生kind的桌面编辑精简为组件、动物、动画，旧材质字段仅用于兼容解码，不再覆盖普通入口颜色。App外观页可选择三个内容预览并得到对应桌面添加引导；玻璃只预览前景，不模拟系统折射，不会改变已放置组件材质。普通色由此组件设置自动发布，玻璃忽略普通色；公共单kind继续提供普通/跟随系统选择。独立实际模拟器已有/空库两轮UI（79.290s/18.591s）通过，三卡实测可点，旧3→6组件重启保留；新增14+71工厂检查通过。真实签名私有配置摘要仅三项；默认公开Debug/Release完整编译和8 Mach-O扫描通过。
- Build23（个人独立验收，未合 main）：应用户选择，恢复三种独立原生桌面材质入口，普通、透明玻璃 Style1、折射玻璃 Style2；名称材质在前，共享单组件身份和自动本地桥。普通入口默认使用此组件自定义色，不继承旧跟随系统偏好；用户若明确选择普通入口的系统外观则仍尊重。两个玻璃入口忽略普通色与普通外观选择，不把同一个 kind 的不同参数伪称两种玻璃。已有0.7普通入口及UUID不变，更换独立材质需要加入对应入口。缺读回或无计划时透明占位并说明状态，不先绘制异色普通卡；系统仍可短暂展示旧归档，须真机回归。仅第三独立个人 Debug 双编译开关/精确签名身份/OS和kind、声明类ABI与读回允许私有描述符；默认Debug、Release仍仅普通，不包含实验私有逻辑。保留原 Style2 遮罩计时及全体原色动画。冻结源码本机2712项业务/资源相关检查、15项编译预检及第二位审核2026+1536项合成边界通过；独立公开模拟器UI烟测通过。独立签名与默认Release/Debug物理SDK构建通过，未安装本轮包。
- Build22：组件库卡片预览限制在实际边界，单个无障碍按钮只读组件名称及打开详情提示，不把内部工资值、缩放字体或超界子层合并为导航触区。新建提示区别已保存、待自动处理、已发送与扩展已接收；工资提示使用“此组件”。不改任何已存身份、发布桥、动画或材质。独立iOS 27.3模拟器XCTest复测原方卡、副本方卡与宽雨窗卡，三个真实AX触区均在可见屏幕内，中心点击进入各自详情；完整2699项源码回归及独立签名Debug、默认Release构建通过。
- 组件即独立组件，桌面只选择组件、动物、动物动画、材质四项；外观色/任意色及全局或此组件参数由 App 设置。复制创建新独立 ID，默认不带个人月薪，显式选择才在本机复制金额。旧多配置按实际继承和覆盖拆分且保留桌面引用 UUID，不改全局继承；历史版本仅记录声明，恢复不覆盖个人用值。
- App 保存后自动发送经过身份、修订、SHA256 和严格结构验证的本地快照；扩展自动收取、原子保存及回执，无健康桌面 R1/同步控件。安全回退入口和诊断留在 App；删除先发墓碑，旧缓存不允许重放。失败保留最后有效内容，真实完成以扩展回执为准；桌面刷新时刻仍由 WidgetKit 决定。
- 声明包、单渲染快照分别≤4 MiB（含JSON及扩展编码），共享队列累计原始快照≤12 MiB，扩展缓存≤24 MiB；单图≤1 MiB、1024²px、组合总解码≤2,000,000px。支持符合模式的 WPACK/JSON，不是任意 SWT 脚本或 ZIP。
- 三动物的完整姿态、时段及真实六类天气（含小/中/大雨独立连续雨纹）接入正式公开路径。自动/静止/低电/减少动态效果保持当下语义；非真实天气不假装雨天。中央气象台固定城市码接口、用户可手选或主动一次前台定位匹配，不对外发送坐标或薪资。无观测则明确预报；45分钟缓存、2小时陈旧、24小时过期，失败15分钟退避。
- 班表增加小时分钟选择及夏冬快捷项、部分日休假和加班（可选估算倍率）；今日及本月累计以实际有效工作日加权分母和常规/加班有效分钟计算，工资是估算，不代表真实发放。原月薪不入发布或导出，桌面快照仅含派生工时和估算。
- 自定义组合使用实际 WidgetKit 画布、保留文字/角色足底安全范围，不多余压缩。默认公开 build21 仍为单 kind，普通自定义色及跟随系统外观。Style1/2 的独立壁纸玻璃在单 kind 多配置真机实验中无法区分；不以绘制仿玻璃冒充系统材质；原实验私有调用仅独立指定 Debug 构建可启用。
- 本地合成研究证明同一桌面无需手动重添即可收到随机 1KiB、1MiB 及墓碑；用户另实测 4/8MiB 成功。本机 iOS SDK 27.3 的独立签名候选和默认 unsigned Release 完整编译通过，2699项领域、导入、组合、天气、姿态及独立迁移/缓存检查通过。真实宿主0.7的数据迁移、同步、材质和持续动态仍需真机验收。未安装正式包，未合并主分支。

## [0.6.3] — 2026-12-26 · 原生全画布与自动休息动作
- 已知原三动物场景使用真实桌面组件边界。普通背景静态海报铺满原画布，不再内框；透明/折射保持壁纸可见。未知/用户自定义组件仍按原系统安全边距。动物以各完整姿态的 alpha 边界定比例、共享足底，文字统一基线；中号保持数据左/动物右。材质本身与用户颜色不变。
- 企鹅自动模式按原示例真实文字、工作主题的已有班表显示原动作：工作踏步，下班/午休/周末显示真实原企鹅坐沙发打游戏、自然双眼眨动和手柄手部运动。已知班表切换边界提前给 WidgetKit 有限 timeline，用户不需选动作预览；明确睡眠或未知状态不强制播放。新增休息字体与静态首帧，原三组字体/水獭雨纹完全不改。
- 独立验收版 build20，正式默认材质私有API仍关闭；不改变已存组件/实例ID、名字、工资算法和数据。独立验收版已在 iOS 27.3 真机通过本轮回归：三种材质前景动画、主体尺寸和企鹅自动模式均获用户确认；正式安装未替换。

- 经用户明确确认合并主分支；保留本机手动构建及校验，移除 GitHub 自动构建/测试工作流。透明与折射仍仅限隔离、显式开启的个人 Debug 实验；默认 Debug / Release 不启用私有材质接口。以下较早版本的候选状态为历史记录。

## [0.6.2] — 未合并 · 三材质动物动效集成候选
- Build 19：独立验收安装名和桌面组件库名称明确标为「SunWidget 验收版」「验收版 · 普通/透明玻璃/折射玻璃」。正式与默认开发包仍叫 SunWidget；保持现有测试 bundle、kind、组件实例、资源与版本号不变。
- 将经过独立实验真机检验的单动态彩字姿态（0/1 直接、2 白 alpha mask）接入原宿主。只有原三款插画 SHA / 对应精品毛绒工作主题识别通过时才播放；静态、低电量、减少动态效果或字体缺失时保留完整静态。每个桌面位置可在编辑中单独关闭动物动画。
- 小猪左侧远眼采用固定原轮廓与局部开合（build13 修复）；企鹅、水獭、雨纹沿用已验证位图，原文本、参数、班表和收入算法不变。水獭仅在原雨天图示相容时播放，不变成联网天气。
- UI 说明普通背景自定义色、候选材质和动画配置；正式 Release / 默认 Debug 仅普通背景，不暴露实验私有接口；独立候选仍须真机验收，未安装、未合并。

## [0.6.1] — 未合并 · 桌面背景候选
- 普通背景沿用既有组件颜色，或在「编辑小组件」为该桌面位置选择 5 个预设色/输入六位十六进制 RGB。自定义优先、输入无效则回到预设或原主题；不改其他实例。
- 专用开发候选另外提供「透明玻璃」「折射玻璃」两个桌面组件种类。保留实例选择与同步逻辑；扩展的同步/回退事件会重载对应系列。Release 和普通开发包不注册实验材质，不包含私有调用。
- 在具备材质的桌面位置，内置小猪、企鹅、水獭使用原有高清透明前景，避免旧全幅海报遮住壁纸；普通默认仍保留原海报。导入图片按实际内容显示，不做自动抠图。
- 折射模式中通用倒计时与下班倒计时采用日期遮罩，避免直接渲染的动态数字冻结。工资仍是班表估算，静态插画不代表动物正在运动。此分支未替换正式安装、未合并。

## [0.6.0] — Unreleased · 精品模板优先

- 新建入口优先呈现「下班回家」及「存钱小屋」两套固定排版主题；可换 14 种动物、3 种画风与 4 套配色，再创建并进入实例设置。
- 专用 `petScene` 有界布局只允许一个下班倒计时/工资估算模块和一张本机插画；按小/中/大尺寸划分数据和插画区域，保留图片原样，角色静态，不伪造动画或账户金额。
- 新装空库不再自动导入旧示例；旧项目不变，示例可主动导入。
- 组件详情提供主题设置，保留组件/模块/实例 UUID、班表及覆盖值；只按明确选择更换组件共享的插画与默认配色。高级编辑仍可主动切换普通布局与使用模块、JSON、导入。
- 原有 WPACK、组件和实例无自动迁移；新布局由旧版无法识别时正常拒绝。桌面仍使用已验证的显式文件接力，不承诺独立原生玻璃、背景自动同步或连续动物动画。
- 独立候选，未合并。

## [0.5.2] — Unreleased · 真机试用反馈修正

- 组件详情、实例详情、工作台提供直接改名入口；组件名、实例名和画面中的文字独立，已有 UUID、独立参数及图像保留。
- 新建空白组件从空白声明画布开始，不再带入“你好”等演示文案。第一次增加模块替换内部空白占位，后续保持所选内容；既有组合不自动删减。
- 工作台增加小/中/大三档代表性桌面尺寸预览；组件库、详情与缩略使用一致的代表性 WidgetKit 内容边距和收据栏预算，过载提示不会暗中丢弃模块。
- 保存宿主和扩展接收是两个环节。新增最近一次同步尝试阶段、分类错误及已请求修订；R1 旧快照到重新编译、校验接收 R2 的合成回归通过。未证实实际传输故障原因，仍需显式公开系统接力，不承诺后台自动发布。
- 独立候选，待真机验收；不合并主分支。

## [0.5.1] — Unreleased · 高精度动物素材

- 以已确认的虎、兔、龙视觉样稿重制十二生肖、企鹅、水獭的毛绒、像素、动漫三套静态角色，共 42 张透明 PNG；保留原 3 个完整组件场景及已有组合的内嵌图像，不改变脚本、交互或系统动画。
- 三风格统一透明画布、水平中心与站立基线；独立审查浅/深底色及 96px 预览。[实际素材图鉴](docs/animals/README.md) 和 [原稿及素材处理](Artwork/Animals/README.md)。
- 新资产总 7,091,035 字节；每图仍不超过 256 KiB。原版 1 MiB 包体预算保持不变，单图和三种风格混合实例离线导入导出回归通过；未执行 iOS 27 真机验收。
- 修复 Xcode 27.3 对动物素材网格中缩略图表达式的类型推断超时：将卡片抽为独立 SwiftUI 视图并显式指定插值类型，保留原像素风格和其他画风各自的插值、尺寸、筛选、插入及替换行为。Mac 本地 iOS arm64 Debug 全量签名编译通过（0.5.1／14，含 App 和 Widget Extension）；设备安装及视觉验收待进行。未主动触发 GitHub 自动构建，主分支未改。

## [0.5.0] — Unreleased · 工作日组件候选

- 新增 **下班倒计时、今日工资估算** 两种可组装模块、两份配方和[可导入示例](Examples/Workday/README.md)。模板不带个人班次或薪资。
- 新增共享/实例独立的季节班表、有效时段、整日例外及本机月薪输入；按中国大陆实际工作日及调休计算。未配置、无有效工日、未知年度按不同状态处理。
- 桌面使用 14 日有界快照，明示估算及数据到期，减少个人输入在扩展侧的留存；同一日的重试保持幂等。保存更改后仍使用现有同步入口，未承诺秒级金额刷新，也未做本版真机验收。
- [架构和隐私边界](docs/ARCHITECTURE.md) · [核查记录](docs/WORKDAY-WIDGET-QA.md)。保留 0.4.1 的 42 张动物素材，未更动主分支或签名。

## [0.4.1] — Unreleased · 动物素材分支

- 毛绒、像素、动漫三种画风，每种包含十二生肖及企鹅、水獭；总共 42 张原创静态透明 PNG。它们是图片素材，不是 42 种新模块或动画。既有 3 张整幅场景插画保留。
- 工作台支持按动物/画风筛选、预览真图及逐张插入或替换；同一作品可混搭，已有组合的原模块、参数与顺序不变。非组合场景转换有确认、预览与撤销。
- [素材图鉴与验收](docs/animals/README.md) · [原创绘制源码](Artwork/Animals/README.md) · [编排与导入边界](docs/changes/ANIMAL-SHELF-EDITOR.md)。只提交到独立开发分支，未合并主分支；未针对这版安装真机或验证桌面刷新。
## 此前的工作日历领域原型 · 独立实验分支（当时未接入桌面）

- 新增本地公历、可配置季节班次、全日覆盖、闭市边界和可选工资估算的纯 Swift 原型，以及独立可执行回归测试。只覆盖明确发布的 2026/2027 中国大陆调休安排，不猜未知年份。
- 不在 App/桌面增加入口、摄取系统数据、记录个人配置或安装到用户设备；该原型不是可交付的排班组件，也不是工资单或法定计薪公式。

## [0.4.0] — Unreleased · 组件生态

- 组装库从 12 种增至 17 种：新增公历月历、本周日期、月度日期点阵、手填趋势线和正负柱图。保持每个作品最多 12 个模块；密集布局会出现尺寸提示，狭窄单元显示可读摘要。
- 新增 8 个可编辑配方、3 套离线配色、2 张静态底纹，另有 [5 个可导入的独立示例](Examples/Daybook/README.md)。[编辑操作及配方列表](docs/changes/ECOSYSTEM-EDITOR.md)。
- 图表接受 1–31 个手填有限数值，折线只在点之间连线；正负柱使用可见零线。不会读取银行、健康或日历事件。编辑器和桌面通过同一原生组件显示，日历类按入条时间和本地时区计算。
- 详情、兼容边界与验收入口见 [架构](docs/ARCHITECTURE.md)。发布在独立候选分支，尚未安装到用户真机；不声称准点刷新或已得到真人验收。

## [0.3.0] — Unreleased

- 扩展严格声明式组合模块：标题、文本、白名单系统图标、本地图片、分隔/间距、线形与环形手动进度、日期/星期、刷新时刻、目标倒计时。稳定模块ID、纵向/横向自动换行/双列、可选渐变；尺寸不足明确提示。
- 工作台支持模块新增、配置、顺序调整与聚焦的可编辑模板库。模板数值仍为用户手填样例，不冒充已接入系统数据。
- 保留原 v1 metric/rainWindow 包、旧已接收快照与身份。新增组合是 v1 的受限扩展；旧版二进制可能拒绝新组合，不承诺降级兼容。
- 组合声明/已解析计划分别进行严格字段及数量校验，限制单图256KiB、总包与发布各1MiB；无任意脚本、网络、文件路径或后台实时执行。
- 日期/星期与刷新时刻使用系统 timeline 时间；倒计时使用公开系统 timer，结束停零，不保证每秒刷新或实际 iOS 渲染精度。旧显式首次同步仍需用户动作。
- 增加组合回归测试、公开 macOS CI 和模块研究文档。当前候选尚未经新的 iOS SDK 完整编译与真机验收，CI结果如实记录。

## [0.2.1] — Unreleased

- 品牌名称统一为 SunWidget。
- 为公开源码加入可移植的构建配置；原用户的应用/扩展/组件类型身份通过被忽略的本地覆盖配置保留，不修改业务实例标识、数据结构或缓存路径。
- 新增架构设计、贡献规范、回归检查入口和严格的 Git 忽略规则。
- 本次改名候选不代表新的物理设备安装或桌面功能验证。

## [0.2.0] — Development baseline

- 新增两级桌面组件与实例选择、内置只读默认示例、缓存实例选取。
- 主 App 与桌面提供单次组合式同步动作；物理设备上普通实例首次接收仍需点击。App 起点是否完成整个扩展接力尚未证实。
- 新增声明式可视工作台、JSON编辑与素材管理。
- 增强三层参数、六类值、自定义字段与颜色选择；标题不能跨组件全局共享，旧值迁移保留。
- 独立 Debug 配置文件探针仅使用合成17B数据，实际系统配置选取和传输尚未验证。

## [0.1.0] — Development baseline

- 实现本地声明式组件与 RenderPlan 编译、独立实例、公开 IntentFile 显式文件接力、缓存原子提交/回退和原生渲染。
- 物理设备上已验证有用户主动操作的真实组件快照递送及雨窗短时约8fps；长时间动画和独立玻璃效果待验。
