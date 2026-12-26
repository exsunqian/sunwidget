# SunWidget 最新架构设计

### 小猪源纹理局部修正，渲染不变

Build13 锁定远眼及头部轮廓，使用原虹膜固定区域渐进显露，16原帧局部检查通过。普通、透明、折射路径及其他角色完全保持 Build12。独立实验分支保留，最终候选宿主需要再真机回归。

### 全尺寸原色整姿态折射验证

Build12 折射走 Build11 A 单个原色 sbix＋静态白 alpha mask；普通/透明仍直接原色字形，保持原16姿态、双秒表和独立雨幕。真实全尺寸3×3九组显示通过用户动态反馈，折射动物连续推进。小猪源眼部轮廓待修，长期稳定性、低电、减少动态及正式宿主集成仍待测试。独立实验不自动合主分支。

### 折射渲染路径隔离对照

Build 11 仅折射中号采用八路相同小猪的对照探针。单一路径必须证明彩色主体连续更新且保留真实玻璃；不以动态诊断角标、整身重叠或静态仿玻璃冒充。普通/透明仍采用 Build 10 完整单字形方案。

### 彩色整姿态字形与折射合成边界

Build 10 用 sbix 彩色位图＋GSUB 三字符连字，单秒表 Text 每两秒遍历完整动物姿态。本地轮廓原色和跨分钟渲染通过，实机普通/透明路径可推进，折射路径彩色动态字形冻结，而高频数字及雨遮罩正常。分开验证合成路径，禁止旧整身多遮罩交叠；实验代码不进入正式主分支。

### 单小数秒字形高频动效实验

Build 9 以公开 SwiftUI 小数秒格式驱动单一字形遮罩；同一时刻仅一枚金币、整幅等密度雨相位。完整动物轮廓固定，独立校验 20 秒和 10 小时两种计时格式。未恢复全身跳跃或踏步，目标 10fps 非真机结论。独立实验路径保留，不合并正式分支。

### 原子局部动效，不再整身多遮罩交替

Build 7 真机整体消失修正有效，交叠仍有重影。Build 8 维持完整动物身体；使用单时钟自定义字形选币位、局部动效覆盖和四组错相雨幕，明暗粒子强化对比。CoreText 实际合成验证通过，完整跳跃/踏步暂不保留，待真机验证；正式分支不变。

### 三材质动物透明帧交接修正

真实录像发现两独立定时遮罩交接可能同时关闭。回归 build 7 保留无条件透明核心，单帧以 source-over alpha 补偿恢复原姿态，短时相邻相位交叠抵抗系统合成异步；正交重组 p95=0/255。待真机检查重影与轮廓，不宣称已根除频闪。仍在独立实验路径。

### 动物原素材 × 三材质真实桌面回归

`Prototypes/DescriptorGlassDevicePets` 从用户此前原 SWT 生成 64 张透明 RGBA 前景帧，适配互斥遮罩；三种中号组件覆盖小猪、企鹅、水獭 × 普通、透明、折射玻璃。既有 0.6.0 不被覆盖。候选构建、签名与独立安装通过，视觉回归仍须实体手机。原包/个人参数不公开；代码和复现说明见[回归实验](../Prototypes/DescriptorGlassDevicePets/REGRESSION.md)。

### 独立真机玻璃／连续动效／实时计时验证通过（2026-12-26）

Style 2 真机在 fullColor 下独立呈现壁纸折射，三种材质连续遮罩动画均通过。Style 2 普通 Text 计时冻结，但 Color.primary + Text 遮罩的两种计时正常，Style 0/1 直接计时正常。本次结论以独立 Debug 实验为限，不代表生产或 App Store 审核通过。建议分离三种 widget kind，玻璃数据据实使用遮罩与连续动画；待后续独立集成和真机回归。详见[最终实机验收](../Prototypes/DescriptorGlassDeviceMaskedTimer/DEVICE-EXPERIMENT.md#最终实机验收2026-12-26-0909北京时间)。

### 原生玻璃连续动画真机通过

Style 0/1/2 均通过雨景、透明圆点连续动画对照；Style 2 原生壁纸折射确认，但直接 Text 数字计时冻结。`Prototypes/DescriptorGlassDeviceMaskedTimer` 对照普通计时文本和数字遮罩，待验证。见[统计及边界](../Prototypes/DescriptorGlassDeviceMaskedTimer/DEVICE-EXPERIMENT.md)。

### Style 1 真机实时数据路线

独立 Style 1 更通透且用户已确认实时计时与进度条更新；Style 2 深色玻璃仅低频时间线推进。`Prototypes/DescriptorGlassDeviceMotion` 复用公共定时字体遮罩机制验证连续动画和透明前景。仍为独立研究，不是生产验收。见[说明](../Prototypes/DescriptorGlassDeviceMotion/DEVICE-EXPERIMENT.md)。

### 真机玻璃视觉成功，动态限制待查

真机独立 Style 2 显示原生玻璃外观，对照与图标未变；用户观察计时不动，尚不能作为动态小组件生产方案。`Prototypes/DescriptorGlassDeviceTimer` 检查两类系统计时、进度条及时间线，另备 Style 1 对照。详见[诊断](../Prototypes/DescriptorGlassDeviceTimer/DEVICE-EXPERIMENT.md)。

### 真机 Style 2 候选（2026-12-26）

与强制原值观察工程并列，`Prototypes/DescriptorGlassDeviceStyle2` 仅在设备实验中可编译，严格限定私有描述符的实际类型、kind 和原值；未改正式宿主。真机外观尚待验收。[详情](../Prototypes/DescriptorGlassDeviceStyle2/DEVICE-EXPERIMENT.md)。

### 独立真机观察实验（2026-12-26）

`Prototypes/DescriptorGlassDeviceLab` 仅独立 Debug 真机使用，默认且强制观察，不改变描述符参数。与正式宿主及模拟器工程隔离。编译、签名、独立安装、信任后启动已通过；运行时和桌面材质尚待验证。详见[实验记录](../Prototypes/DescriptorGlassDeviceLab/DEVICE-EXPERIMENT.md)。

### 独立材质实验室（仅模拟器，2026-12-25）

`Prototypes/DescriptorGlassLab` 是与生产 App 分离的模拟器工程；不被宿主或普通 Widget Extension 链接。以严格运行系统/Bundle/类/方法签名/实验 kind 检查的私有描述符 setter 观察方式进行有限实验，默认不赋新值。Style 1、Style 2 均已在 iOS 27.3 模拟器普通图标外观下显示独立材质；后者有更明显折射。当前证明的是按 widget kind，而非同 kind 的任意实例独立材质。动态计时可访问性信息推进但可见帧缓存导致动画未验收；移动、换壁纸和物理设备未验证。禁止将其作为生产私有接口方案，不得未经用户另外确认安装到实际手机。详见[独立实验报告](../Prototypes/DescriptorGlassLab/EXPERIMENT-NOTES.md)。

**维护基线：0.3.0 候选源码。** 0.2 的真实历史保持不变；本次组合模块代码已新增，完整 Apple SDK 编译与真机验收尚待 CI/设备。不是所有功能已经完成的声明。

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

主 App 和 Widget Extension **不共用任意可读写文件路径，也不共享代码执行进程**。当前架构不采用 App Group、服务器、越狱、私有接口或未经授权的沙箱路径。两目标复用同一模型、校验和渲染源码，独立打包固定示例资源。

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

## 独立材质实验 B（不改变生产数据流）

每个 B 探针用独立的泛型类型标记固定材质，满足 Widget 无参初始化要求；无论系统何时重新创建，三个 kind 与 B0/B1/B2 的映射均不变。

手动编译条件 + Debug → 额外注册 B0/B1/B2 三个单独 kind → 同一透明前景 + 原生空/玻璃/模糊容器 → WidgetKit/桌面系统决定实际合成。没有壁纸数据桥。只读描述符可见性不参与渲染逻辑，Release 不包含该探针。详见[验收矩阵](experiments/GLASS-INDEPENDENT.md)。
