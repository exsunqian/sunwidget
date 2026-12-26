# Build27 独立极简组件库 UI QA

所有场景均通过 Xcode 27.3 / iOS 27.3 的隔离合成模拟器 App 执行。不含真实工资、城市、账户和桌面数据。QA 复制真实产品源至临时测试工程，使用独立 bundle 与 XCTest target，不触碰正式 App 或真机。系统已放置状态接口来自并行集成分支；新装没有已放置组件时不得出现“当前使用”。

## 验收记录

| 场景 | 耗时 | 真实结果 |
|---|---:|---|
| 最终 UI SHA fc5c4d7bf4ce81b08fea5ecb3d6615c6e9d2c0e7b29db0f536f2b46238d3791f，新装固定三内置 | 82.394s | 通过，零失败 |
| 18项混合，3固定内置＋15真实工厂合成组件（最终名称视觉抛光前的一致交互逻辑） | 125.938s | 通过，零失败 |

通过真实拖动 1→2→3（混合库再至4）、XCTest 实际卡片中心坐标≤4.1pt、原生选中标志、页码与编辑同 UUID 且停稳后解锁。新装进入水獭实际详情，内置菜单有重命名、复制、重置且无删除；返回保留原中心，网格返回第一项。18项统一库测试横向筛选9项、名称排序、搜索2项、原组件和副本详情、管理菜单及删除确认外部取消、网格往返、清除筛选恢复18项。无需复制内置；不重复 UUID；没有旧分段、箭头、索引条、尺寸标签、共享参数入口或技术等待提示；未登记桌面使用，不显示“当前使用”。真实截图检查中心展示原比例画面，方形和宽幅无外壳，三角角标位于画面内。侧卡可见实际内容而非外部空框。最终只隐藏非中心卡片的截断名称并调轻中心字重，不改已通过的混合交互逻辑。

真实屏幕录制和 XCTest 截图仅留本地验收，不发布。合成模拟器不为真实私有材质、桌面快照延迟、自动桥回执或已有组件放置状态提供真机证明。未执行真实删除，仅验证确认和取消；未新增动物动画。

## 可复现命令

使用 Tests/UIHarness/prepare.py 和 README 的隔离工程流程；从候选 HEAD 复制 MinimalLibraryUITests.swift 至临时根 UIRegression.swift，并在临时 App 的任务入口调用 CoverFlowFixture.swift 的 seedCoverFlowFixture(store)。唯一 QA bundle 上从无数据状态开始，运行：

```sh
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/MinimalLibraryUITests/testCleanMinimalLibrary -resultBundlePath "$QA/minimal-clean.xcresult" test
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/MinimalLibraryUITests/testExistingMixedMinimalLibrary -resultBundlePath "$QA/minimal-mixed.xcresult" test
```

仅临时 QA 工程使用合成种子和测试目标。勿将测试工具或截图纳入正式包。

另一独立验收路径的独立18页物理复测：使用与最终签包一致的 fc5c4d7... 运行源，在实际iOS27.3模拟器中横拖18/18项，逐页断言中心误差<4pt、选中UUID、准确 n/N 与唯一可编辑目标；最后页再拖停在18/18，准确进入最后自建详情并返回原中心。附加搜索测试的 XCTest 键盘 Search 控件被系统报告屏幕外（y1030），未得到有效点击，因此测试仅在这一与18页检查无关的额外操作中失败，删去重复键盘步骤后重新实际运行独立18页用例，55.688秒零失败；搜索、排序及管理已经由上述独立混合测试通过。无产品改动。系统放置的正例边界见 [公开组件放置QA](DESKTOP-PLACEMENT-QA.md)。
