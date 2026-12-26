# 原动物前景 × 三种桌面外观，实验 build 6

## 已检查和仍须检查

- 独立开发应用，仅安装到自愿参加的已配对 iPhone。没有改生产 App 或主分支。现有实验的三种 kind 不变。
- 本地 Xcode 27.3 编译 arm64、codesign 严格校验和 PNG 资源检查是**构建证据**；不能代替 iPhone 主屏的画面、循环流畅性和触控验证。
- 桌面长按普通小组件→编辑小组件→背景颜色 HEX；试 B9D7C9、263D51，观察本卡是否变化，另两卡的材质应保持不变。若已经放置的旧静态普通卡不能编辑，请只重新添加普通卡。
- 小号：普通/透明/折射分别为小猪/企鹅/水獭。中号：每种材质下三只动物同时显示。3个中号可覆盖全部 9 组，不需要放九个组件。
- 观察至少两个完整周期：每只本体是否显示，猪币是否只下落入槽，企鹅脚/翅是否保持连接，水獭叶/眼/落雨是否自然，文字计时是否走动，玻璃是否保留壁纸纹理。换明暗壁纸以验证真透光；不必传个人壁纸。勾选「减少动态效果」仅显示第一帧是设计。
- 自动化验收不能代替真实桌面观察，尤其是嵌套两个系统 timer mask 在三种材质中的实际表现。

## 实现边界

- 这是视觉回归，不是三款完整 SWT 的移植。本次固定为工作小猪、踏步企鹅、中雨水獭三个对照场景，没有联网取天气或读取工资/排班。
- 用原 SWT 的透明前景、坐标和运动语义烘焙，移除会遮蔽系统材质的旧房间与河景。水獭原遮挡素材夹带蓝灰色河景，针对非毛发背景去色；雨改成独立、错相的直落线条。在同一两秒周期比较，不声称动作时长/每个像素逐帧等同原宿主。
- 16 张 RGBA 完整姿态/2 秒，按实际系统时间用互斥遮罩选择透明帧，避免同时显示多只。无 8fps 系统 SLA。普通接受 6 位 RGB；无效颜色回落 B9D7C9。玻璃两类不指定颜色；系统动态文字以遮罩呈现（非 RAW）。
- 源码轮廓：Scripts/bake-pets.py、bake-otter.py 从私有输入生成动画；Scripts/check-frames.py 做完整性与理想相位模型验证；Widget/HostWidget.swift 注册三种材料/两种尺寸与用户设置；原独立 lab 的 DEBUG 材质适配和 Bundle guard 原样保留，不面向公开商店包。
- 该独立包不包含原输入 SWT、个人工作参数、壁纸、账号或预置用户资料。

## Build 7 – 独立素材保持，不消失修复

Build 6 用户真机视频确认三个动物会整只闪一下：小号、三材质中号均使用互斥双计时遮罩；设备端这些遮罩实际并非原子切换，存在前一帧关闭、后一帧未开启的瞬间。不是 PNG 原件没有透明度，也不能说只是折射材质问题。

Build 7 增加始终可见的透明共同身体核心，并生成 alpha-correct source-over 补偿帧。没有直接叠加完整静态图，正常选中一张时能够重组原目标姿态（预乘 RGBA 最大误差低于一个 8-bit 色阶）。相邻补偿遮罩允许 40ms 交接防空档。无全背景色块、无工资或天气个人数据；依然保留 16 个原始姿态每两秒。缓冲区交接时可能出现很短的轮廓叠加或备用轮廓；必须实拍验收，不能仅据数学模型保证消除所有视觉抖动。

新增 Scripts/prepare-stable-frames.py 和 check-stable.py；Resources/StableAnimalFrames/ 为透明核心及补偿素材。普通色与三材质、折射计时 mask 保持原设计；工作包图层和签名独立。

## Build 8 – 单系统计时图层，杜绝整个运动姿态重影

用户 build7 视频证明整场景消失已大幅减少，但相邻双帧造成金币和身体局部重影，而且普通底色雨在薄荷绿色上不够清晰。build8 废弃全身双遮罩与共同裁剪身体方案，采用独立动作：

- 小猪、企鹅、水獭原绘制的完整身体与真实四肢轮廓永远显示。原眼睛/翼部/叶面动效从原素材组成，实际独立覆盖仅在身体原有完全不透明区域内，任何组合都不改变角色轮廓。避免覆盖致双腿或耳朵。
- 取舍：这是材质与动效基础真机回归，并不是原三款 SWT 动画全量移植。完整跳跃、踏步、荷叶连续摆动暂不使用；保留小猪落币和眨眼、企鹅眨眼和轻微翼部变化、水獭眨眼、叶面闪光和连续落雨。时间为一个原生数字每秒一步，不宣称 8fps 角色动画。
- 金币相位由 **同一个**系统计时 Text 的最后一位字形原子切换，四个不重合位置只能显示一个；最后一个位置被原角色投币口的身体遮挡；每五秒一轮。故不可能有旧币和新币同时通过两个不同的遮罩。相位为一秒一个，为稳定性优先，尚须真机核查。
- 背景雨幕由四组不同列的原生自定义字形，每个字形都有同等数量的粒子。错相每 0.25s 有一组直落变化，无完整雨幕开/关阶段。每条粒子一边深青一边亮青，比旧薄荷浅色更易辨识。暗/浅色玻璃均需观察。雨幕位于动物下层；不穿角色和荷叶。 
- 新资源：Scripts/make-atomic-font.py、make-atomic-parts.py、check-atomic.swift、check-atomic-parts.py；Resources/AtomicAnimalParts/；Resources/Pet*-Regular.ttf。使用原实验合成字体模板；字形 LSB 调整到实际 xMin 后通过 CoreText 注册和栅格坐标验收。不要复制/private 用户素材或证据到公开分支。
- 实际 CoreText 检查：7个字体加载成功，0–9映射正确；8个数字各在互不相交的四个金币槽一处、2个空白；四组雨所有字形有效像素计数严格不变（384、392、376、288）；所有动作补丁都在原身体不透明范围内。普通背景对比预览 atomic-final-proof.png。真机安装包 build-pets-v8-final，早期 build-pets-v8 因字体位置偏差淘汰。 
- 三种材质、普通 HEX 自定义、折射动态计时均维持原验证机制。减少动态模式不显示动态图层，完整角色始终可见。

## Build 9 – 单时钟小数位实验（目标 100ms）

Build8 真机确认动物轮廓无整场闪烁，但落币约1Hz，雨约3次变化/秒。保留完整身体与局部动画策略，试用公开 SwiftUI `Text(.currentDate,format:.stopwatch(startingAt:...,maxPrecision:.milliseconds(100)))` 作为单时钟字形蒙版。正常秒表数字和蒙版秒表均可见用于录屏核验。一个数字逐时选择单枚币的原轮廓，金色场沿用原金币颜色轮廓，9个垂直下落位置+1个空位，最后自然被原身体遮挡。整个雨幕10个完整字形相位均保留均匀密度，暗青/亮青双边色不改变；相位递增时直落，不位移整幅图。局部眨眼由慢计时门控短促小数字形。实际全身大幅跳跃/踏步仍未恢复。

新源码：Scripts/make-fractional-assets.py、check-fractional-assets.py、check-fractional-layout.swift、check-fractional-long-layout.swift；Resources/PetCoinFast-Regular.ttf、PetRainFast-Regular.ttf、PetBlinkFast-Regular.ttf，Resources/AtomicAnimalParts/coin-fast-texture.png。此前 make-atomic-font.py 提供本项目原创字体生成器，check-atomic.swift 扩展测试新3字体。转移代码不需原用户录屏或个人数据。
CoreText 实测新 glyph 无错误，9个位置垂直递增、每相位只有1枚、全部10幅雨幕相位互异，雨 total alpha 最大/最小=1.0009068。实际 macOS SwiftUI 小数秒表布局在 20秒、10小时起点验证。早期 build-pets-v9 使用9字宽，10小时会换行，已改17字宽、强制单行与末位裁切，最终使用 build-pets-v9-final；10h字形实测正常。 
**这仅证明本地构建和真实 SwiftUI/CoreText 格式、图形正确，不证明 WidgetKit 真机允许10Hz。** 请观察同一屏三材质标题右的蒙版秒表和 RAW10 直接秒表：数字实际小数位是否连续；记录至少10秒，逐帧核验真实落币速度、雨密度、身体完整性和玻璃。若 WidgetKit 对小数位降频或静态快照，不可直接宣称成功。

## Build 10 – 原色完整姿态的单原生动态字形

Build9 真机录屏确认三种材质 RAW10 和 masked 小数显示以及雨幕约10Hz，未见整个动物消失；进一步恢复之前验证版16张完整透明动作帧，而不回退到逐帧多遮罩。用 Apple CoreText 可识别的 sbix 透明 PNG 彩色字体，OpenType GSUB liga 将最后三个字符“秒个位 + 小数点 + 小数位”原子映射为一个完整姿态字形。偶数秒10个时隙、奇数秒10个时隙；20时隙覆盖原16帧（四个时隙重复原帧），保持 build6 的2秒整体周期。每个组件角色只有**一个**原生动态 Text，不使用双遮罩堆叠、静态备用共体或重复全身。小猪/企鹅原透明姿态不重画；水獭保留同样的身体/叶子/眨眼/叶尖水滴，独立移除先前低对比绘制雨线并使用 build9 经真机验证的双色高速原子雨遮罩。普通材质 HEX 自定义、另两种玻璃的 widget kinds 均延续既有实验。

本地验证：CoreText 实测3个字体具彩色字形 trait，秒表 GSUB 60/60实际形态映射正确；三组20状态所有源透明 RGBA 转 CoreText 预乘像素 p95=0 最大<1/255；macOS 实际 SwiftUI 动态秒表原色 glyph 60/60和 CoreText 相同，像素误差0。指定紫色文字前景不会染色。动态实际预览 ligature-dynamic-proof.png；对照不同自定义实色和模拟透射底色图仅是本地合成，不等同真机材质。新路线上没有完整身体的交叠窗口；真机仍需核验系统刷新策略、彩色 Text在各材质是否原色保留和连续运动。低电、减少动态效果、长时间连续、多壁纸稳态之后补验收。

复现：
1. 保持3份已授权原SWT作为本地输入，不提交公开仓库。原生成路径 Scripts/bake-pets.py 和 bake-otter.py。
2. Scripts/make-color-fonts.py 生成单小数位 sbix 原色验证字体；Scripts/make-ligature-poses.py 调用它以及生成的 Scripts/bake-otter-actor.py，生成 Resources/PetPose{Pig,Penguin,Otter}-Regular.ttf。后一组才是本次已编译测试资源。
3. Scripts/check-color-font.swift、check-ligature-poses.swift、check-color-poses.py 逐个 CoreText 与实际 SwiftUI 动态渲染比对。仅保存自主生成素材结果，不放入真实用户录屏或原输入文件。
4. Widget/HostWidget.swift 将 ColorFullPose 接到3种背景 widget kinds，Widget/Info.plist 声明字体，PBX 打包3个PetPose字体。build10严格签名通过，App 3.3MB。

## Build 11 – 折射材质彩色动态字形冻结的独立归因探针

Build10 真机稳定8.5秒：普通与透明的猪/企鹅约55–69个有效图像变化，折射猪/企鹅只有一次与全屏底色变化同步的变化；但折射 RAW10、MASK10、小数雨幕均持续接近10Hz。确认折射对彩色 sbix 直接文字的归档/合成路径不同，不是设备所有刷新停止，因此不重复把原方案交付为三种材质已通过。

普通、透明模块不改。折射中号临时换八个同源小猪比较，不是正式UI：
A 全白静态 mask；
B compositingGroup；
C drawingGroup；
D 动态 mask，主区域恒白，只有上方不接触猪/金币的窄边变化，RGB不被遮盖；
E 单个彩色 sbix 当作 alpha mask（橙色轮廓 diagnostic，不是成品颜色；判断其 alpha 是否实际更新）；
F 单个 COLR/CPAL 矢量彩色位图转绘字形（256色自适应调色，1秒10帧诊断，不承诺原精度与周期）；
G 透明 overlay；
H widgetAccentable(true)。
禁止把 A/B/C/D/G/H 的计时或边角变化误当角色运动；逐格检查 body 与金币。F 在Mac CoreText/SwiftUI 实际以彩色渲染且毛绒仍可辨；真机能否更新未知。任何候选不允许以不透明背景板或双全身叠加冒充原玻璃。

新增 Scripts/make-vector-color-probe.py、check-vector-color.swift、Resources/PetVectorPig-Regular.ttf、PetOpaqueFast-Regular.ttf；Widget/HostWidget.swift 新诊断布局，Info.plist/PBX 资源声明。build11 编译和 strict 签名通过，4.3MB。真机验证前不合生产。

## Build 12 – 恢复正常三动物×三材质布局，折射候选A

Build11 真机稳定7.67秒逐帧核查八格确实产生身体与币位置变化（不是计时变化）：A70/B71/C62/D67/E58/F85/G64/H67个有效RGB ROI变动。A、B、C、D、F、G、H原彩色正确显示，E仅单色轮廓诊断。这意味着 build10 的折射冻结并非所有彩色字形必然冻结，需进一步排除大小或展示层级。八格探针前景与是否显式标 Accentable 的差异也可能影响 WidgetKit 归档，因此此版本不声称静态白遮罩为唯一根因。

Build12 普通和透明仍沿用 build10 ColorFullPose 单 Text，折射采用实机A成功路径的 **ProbeGlyphText + 静态纯白 mask**，不附加 widgetAccentable(false)；维持同一个 PetPose 原始彩色 sbix 原姿态，单一 Text、单层白 mask，不叠加静态动物、不重绘、不改变源帧或2秒周期。所有中号恢复 build10 三列、同字号/同正常尺寸，小号保持各自角色。水獭原叶/眼/滴水与双色10Hz雨仍通过原路线，普通自定义HEX和折射两个秒表保留。旧build11诊断布局安全备份在 revisions/build11；vector、opaque实验字体留在本地，不打包 build12。

变更：Widget/HostWidget.swift 模式材质分流（明确 refractive）；Widget/Info.plist/PBX 移除仅诊断字体；App/WidgetHostApp.swift 更新说明。没有修改原资源或原素材。build-pets-v12 已编译且 strict codesign 检验通过，version12，3.3MB。仍须实机 3个中号覆盖全部9组合，逐帧确认普通/透明原动作无回退、正常尺寸折射角色真的动且雨对比正常；不可只看 RAW10。确认通过后再做长时、其他壁纸、耗电及降低动态效果等产品化测试。

## Build 13 – 仅小猪远眼眼眶修复

Build12 三种材质用户确认正常，且折射实际动效已再录屏验证。随后用户指出猪自身左眼（画面右侧、远端）的眼睛上边轮廓在睁眼时外飞。逐帧原合成检查定位：原 SWT 的 far-upper.png 含粉紫头部外侧皮毛，而非纯眼睑；旧 bake-pets.py 随睁眼额外 y=-12 移动补丁，造成第03~13帧外凸。近眼本身无同类错误。

用原本自然睁眼的完整头部轮廓作为每个远眼帧统一固定 alpha；闭眼像采用原静态皮肤与眼睑，不移动裸蒙板；原固定瞳孔只在原眼眶内部逐行渐开/渐闭，透明边缘和身体根部均固定。近侧眼、金币轨迹、跳跃时间轴、身体、脚、颜色和其它动物不改。比对修复前后160×160的16帧，全部可见变化限定 x111–125、y63–96（仅远眼）；实际480坐标逐帧远眼 alpha 完全等于统一的自然睁眼轮廓，不存在飞出轮廓的像素或内部透明洞。暗瞳从10像素渐增至79再回到闭合，功能未删。原 CoreText RGBA 预乘 p95=0、max<1色阶，SwiftUI 动态格式20状态与色字逐像素相同。 
只重制 Resources/PetPosePig-Regular.ttf，最终 SHA256 7eaf231af8049d38547e2457498f56775abfd7a251965b836290a833588bb381。另两彩色字体、双色雨纹 PNG、PetRainFast 字体经实际 build12/build13 签名包内逐字节 cmp 完全一样。PNG 原姿态和最新字体源在独立项目。build13 version13 已签名构建；无独立额外真机安装。
复现：`python3 Scripts/bake-pets.py` 中的固定远眼合成；`python3 Scripts/make-ligature-poses.py --pig-only` 重制单猪字体；`python3 Scripts/check-pig-eye-fix.py` 验证前后范围与固定alpha（需本地 build12 参考）。`swift Scripts/check-ligature-poses.swift` 与 `python3 Scripts/check-color-poses.py` 继续验原色和完整状态。源码及原图备份 revisions/build12，放大对比 pig-eye-before.png 与 pig-eye-after.png。不要公开原SWT/私人录屏。正式宿主可以单独采用新字体，不需要先装独立实验包。
