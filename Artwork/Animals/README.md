# SunWidget 动物素材 · 原稿

## 独立实验 · 帝企鹅幼崽

[接住一片雪](EmperorChick/) 使用 C++ 曲面、绒羽和动作计算生成画面，Swift 导出 GIF 与 MP4。包含重建脚本、原图和后续方案，独立于 V1、V2 和应用资源。

## V2（0.5.1）

经视觉评审确认的虎、兔、龙样稿作为三种风格基准。42 张新静态图由生成式图像工具原创绘制，五张高精度源表按动物裁出、等比缩放、使用真实透明通道与统一画布封装。不是用旧矢量或程序拉伸绘制，也没有下载第三方图库。原图不在应用资源目录，最终按下述固定 PNG 格式放入应用。书面和视觉验证见 [当前素材图鉴](../../docs/animals/README.md)。

原始透明角色源表、批准样稿见 [V2](V2/)；旧 V1 绘图脚本继续保留，**不能重建 V2**。资产包装仅改变裁切、统一透明画布与编码，不生成新动作或摹画肢体。

## V1（0.4.1，历史稿）

为 SunWidget 原创的静态角色，未使用下载的图库或第三方角色。每个动物都有独立毛绒、像素、动漫图，没有借图片生成远端服务。当时包内只有最终 384 × 384 的透明 PNG；绘制工具、预览和验收记录不会进入应用。

| 画风 | 可编辑原稿 | 重建方式 |
|---|---|---|
| 毛绒 | [Plush/plush.py](Plush/plush.py)：每种动物的轮廓、缝线及材质纹理算法 | Python 3、Pillow、NumPy、Inkscape：`python Plush/plush.py --out /path/to/build/Plush` |
| 像素 | [Pixel/make_pixel.py](Pixel/make_pixel.py)：64×64 原始点阵及配色；[Pixel/check_pixel.py](Pixel/check_pixel.py) 检查整格和透明边缘 | Python 3、Pillow：`python Pixel/make_pixel.py /path/to/build` |
| 动漫 | [Anime/render_anime.py](Anime/render_anime.py) 的角色稿与 [Anime/Source](Anime/Source) 中可单独编辑的 SVG | Python 3、Pillow、Inkscape：`python Anime/export.py /path/to/build` |

输出目标建议使用空临时目录，和仓库里的正式资源独立比对，不直接覆写用户作品。源图的独立编辑与重新生成是两条路径；若要保留直接改过的 SVG，请同步回角色源稿，避免被生成器覆盖。PNG 编码字节可能随 Pillow/Inkscape 版本变化；不以相同字节作为跨工具链承诺。

目录：[`App/Resources/AnimalAssets`](../../App/Resources/AnimalAssets) · [验收与图鉴](../../docs/animals/README.md)
