# SunWidget 最新架构设计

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
