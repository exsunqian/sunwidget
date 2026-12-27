# Independent iOS simulator UI regression
Source baseline: 7e7e0d17be8570101655f143aac42847574e376c (identical source tree to local build 21), SunWidget 0.7.0 build 21. Only a temporary test target/project copy; no product files modified. Test bundle ID is unique, no physical device target.

## Default current UI harness (Build41 onward)

Create a disposable archive of the **current exact candidate tree**, then invoke
`python3 "$HARNESS/prepare.py" "$QA"` without pre-copying a test file. The script
includes AppMotion40UITests, AppMotionEditorUITests, PreviewFamilyMotionUITests,
and MotionDeckUITests; existing explicit standalone copies still work for
historical or fixture-based runs. It refuses preparation in the repository root.
Run `python3 "$HARNESS/check-default.py"` to validate assembly without an emulator.

Use only the named isolated synthetic simulator/bundle below. Run navigation,
editor, reference-size and reduced-motion scenarios on clean fixture state,
capture actual screenshots/transition recording, and restore system accessibility
settings; explicit user/device testing remains separate. No product XCTest code,
device installation, or GitHub Actions is introduced. The original exact
standalone baseline and fixture recipes below remain available.

## Reproduction on Xcode 27.3, an isolated iOS 27.3 simulator
Use a separate simulator without real data. The test creates fake local components, and does NOT insert a salary or use location. Do not run against a physical device or real app.
```sh
REPO=/path/to/sunwidget
HARNESS=/path/to/this/folder
SIM=isolated-simulator-uuid
QA=$(mktemp -d)
git -C "$REPO" archive 7e7e0d17be8570101655f143aac42847574e376c | tar -x -C "$QA"
cp "$HARNESS/UIRegression.swift" "$QA/"
python3 "$HARNESS/prepare.py" "$QA"
cd "$QA"
flags=( -project WidgetHostMVP.xcodeproj -scheme IndependentUIQA -configuration Debug -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath "$QA/build" -parallel-testing-enabled NO SUNWIDGET_HOST_BUNDLE_ID=com.example.sunwidget.uiqa.20261226 SUNWIDGET_WIDGET_KIND=com.example.sunwidget.uiqa.20261226.render SUNWIDGET_PACKAGE_UTI=com.example.sunwidget.uiqa.20261226.wpack "SUNWIDGET_TEST_DISPLAY_NAME=SunWidget 独立界面验收" CODE_SIGNING_ALLOWED=NO )
# On a clean synthetic QA app only. Do not uninstall original or customer builds.
xcrun simctl uninstall "$SIM" com.example.sunwidget.uiqa.20261226 || true
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/IndependentUIQA/testRealCreationAppearanceCopy -resultBundlePath "$QA/create.xcresult" test
# This test intentionally depends on the preceding scenario's two synthetic components.
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/IndependentUIQA/testCopyIndependentAppearance -resultBundlePath "$QA/copy.xcresult" test
xcrun xcresulttool export attachments --path "$QA/create.xcresult" --output-path "$QA/create-evidence"
xcrun xcresulttool export attachments --path "$QA/copy.xcresult" --output-path "$QA/copy-evidence"
```

## Results
- Creation / preset / wheel / appearance / rename / history restoration / copy / relaunch passed (112.338 secs, zero failures; 19 screenshots + AX trees).
- Copy appearance editing and relaunch passed (49.225 secs, zero failures; 5 screenshots + AX trees). Original ordinary #DBEAF8 + inherit + still unchanged; copy system #2A5042 + penguin + preview. Distinct component/record IDs, independent profiles and V3/V1 retained; preset summer first segment changed from 8:30 to 9:00 by real wheel controls, winter first segment remains 8:30. No private salary present.
- Initial automation switch tap on row midpoint did not activate switch. Corrected test to tap actual control, not product failure.
- Build 21 accessibility defect reproducible: library preview descendants expand the visible right-side card's AX button to x=-620.3 width1009.0pt on a 420pt screen. Synthetic AX center tap did not navigate. Actual visible title tap (282.8,509.2) navigated immediately. The follow-up test uses the title coordinate intentionally. Recommended product fix is a single named card AX element plus hidden decorative preview descendants and bounded content shape. Source: App/HostUI.swift:84–102, 391–398, 405–438. Another old string in Shared/NativeRenderer.swift:481 says “在本实例填写月薪后启用”. Reported to integration owner.
- In this unsigned simulator, Keychain bridge is not a real device proof; synthetic snapshots remain queued. Device auto syncing, latency, and independently selectable refractive glass are not passed by this suite.
- Verified signed build21 separately: main and widget bundles each contain all 14 PNGs, reversed CgBI pixels alpha max error 0 and premultiplied RGB max 0.996 due to rounding, strict deep codesign verified; private descriptor selector scan no match.
- No user data, no original app, no physical device writes. No source commit or remote push.

## Build 22 targeted accessibility regression (passed)
Run the same harness on the current build 22 candidate commit (e.g. archive HEAD after verifying build 22), replacing the build 21 commit in the archive command, keeping the unique simulator-only bundle. After the creation test has created two synthetic cards, run:
```sh
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/IndependentUIQA/testPatchedCardHitTargets -resultBundlePath "$QA/card-ax.xcresult" test
```
The tested code fingerprints are HostUI.swift SHA-256 3fdd814c07578fa33c104d02d49c70accb9a364cb3a7200252a5af7dbff2618c and NativeRenderer.swift d0a68659d842f150e6057bcc9a3bba76735497f2edc33b9188ceaf2a5d77013f. Build 22 (47.744 seconds, zero failures); exact accessibility names and actual center taps succeed, with frames bounded to the 420pt screen: original (18,332,185,210.67), copy (217,332,185,210.67), newly imported wide rain card (18,417.67,384,248.67). All three navigate to the intended detail and return. No duplicate preview labels or former instance wording on the card. Simulator screenshots/AX are actual locally generated test artifacts, not real device proof.

## Build24 featured library and legacy material-choice regression

Only on the isolated synthetic simulator identity above. To reproduce the existing-state upgrade, use the build 21 archive and creation/copy/patch-card tests above to create three synthetic components. Then overlay the current build24 source in a fresh temporary project with the **same** test bundle identity, and run:

```sh
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/IndependentUIQA/testFeaturedExistingComponents -resultBundlePath "$QA/featured-existing.xcresult" test
# Clear ONLY the synthetic simulator test app; do not remove a real-device installation.
xcrun simctl uninstall "$SIM" com.example.sunwidget.uiqa.20261226 || true
xcodebuild "${flags[@]}" -only-testing:IndependentUIQA/IndependentUIQA/testFeaturedEmptyFirstScreen -resultBundlePath "$QA/featured-empty.xcresult" test
```

Independently observed: existing-state run 79.290s, zero failures; original three components remained, all three actual featured card center taps navigated into the proper independent component details, pig/penguin work settings and otter weather settings opened with no private data configured, new pig ordinary color #2A5042 persisted, six components after relaunch. Empty-state run 18.591s, zero failures; all three card buttons immediately visible and hittable without using the new-component wizard, pig center tap created the first component. Public simulator does not attempt private descriptor mutation: actual personal build24 AppIntents metadata was examined in the signed physical-SDK bundle and exposes selectedComponent plus animal/petMotion only; legacy materialChoice and other fields remain decodable. Public build continues to expose its valid ordinary-system preference.

## Cover Flow UI regression
Use the same isolated simulator-only test target and build flags above. Copy CoverFlowUITests.swift to the temporary root UIRegression.swift and append CoverFlowFixture.swift to the temporary host App entry, invoking await seedCoverFlowFixture(store) in .task on HostUI. Do not include the fixture in the product. Start with only that QA app's temporary data removed. Run CoverFlowUITests/testCleanFeaturedCarousel, then CoverFlowUITests/testExisting15CoverFlow; the latter seeds the 14+1 genuine factory components with deterministic synthetic names, not a salary or a physical location.
The two scenarios cover native drag and center page position, initial/last endpoint, arrow/index navigation, correct selected edit, actual featured management, optional grid round-trip, mixed-size selection, filtering, sort and search. Preserve test attachments only in local QA storage; do not publish personal data or screenshots. The library uses still original widget previews, not a new animal animation or simulated system wallpaper material.
Observed independently: 15 actual mixed synthetic components passed 85.194 s with the first functional Cover Flow (same scroll/selection logic); final refined art shell and real clean three-component test passed 39.791 s. The second independently isolated iOS 27.3 simulator verified final center error under 4 pt, visible neighbor tap only centers, end restraint, re-entry to same ID and featured menu boundaries. No actual user data or Home Screen installation performed.

### Build26 final independent physical-focus regression
Use a fresh isolated simulator-only host identity com.example.sunwidget.coverflowqa and the existing temporary test target; copy CoverFlowIndependentUITests.swift to UIRegression.swift (no synthetic fixture needed). Build SDK27.3 as above with the matching unique host/kind/UTI and run CoverFlowIndependentUITests/testCenteredFeaturedDeckAndActualGestures. Do not install or remove any real-device app.
Actual final test 59.738s, zero failures: every centered button lies wholly inside screen with horizontal center error <4pt; the actually visible side card tap centers, never opens; swiping beyond the third card stays on third; detail return keeps the same identity; featured management offers reset, not delete; three times explicitly returning from non-first featured card through the empty My Components section and grid→card rebuilds select the physical first card and matching page, and actual edit opens that identity. The old focus mismatch was caught in recorded frames and is fixed through explicit reinitialization plus native physical-offset/idle interaction gating. All assertions apply only to the local synthetic simulator.

Final integrated Cover Flow physical/focus QA: clean featured test 56.359s PASS; mixed 15 synthetic factory components first phase confirmed real gesture/filter/sort and valid retained search result (2/2 is valid when matching the selected copy), then final test explicitly selects the original and continues via testMixedContinuation, 132.180s PASS including three nonempty source round trips and actual correct detail. The full test source retained here includes the revised search assertion. Separate independent empty-source test 59.738s PASS as above. See docs/COVER-FLOW-INDEPENDENT-QA.md.


## Build27 minimal unified carousel
Copy MinimalLibraryUITests.swift into the temporary isolated target as UIRegression.swift. Include CoverFlowFixture.swift only in the temporary test app via its existing await seedCoverFlowFixture(store) launch hook. Reuse the synthetic QA app and SDK flags above. Run MinimalLibraryUITests/testCleanMinimalLibrary first against a freshly installed QA-only bundle; then testExistingMixedMinimalLibrary. Main product targets must not include fixture or XCTest. See docs/MINIMAL-LIBRARY-INDEPENDENT-QA.md for observed results and limitations.

### 独立 Build27 全18页物理复测

复制 `MinimalIndependentUITests.swift` 到独立临时工程的 `UIRegression.swift`；仅该工程将宿主 bundle 改为 `com.example.sunwidget.minimalqa`，并将临时注入的 `CoverFlowFixture.swift` 中 QA bundle 白名单改为同一值，种子仅为15项真实工厂合成自建（与三个固定内置合计18）。执行 `-only-testing:IndependentUIQA/MinimalIndependentUITests/testUnifiedAllEighteenPhysicalPages`，无真实用户数据。搜索/筛选及管理菜单仍由独立的 MinimalLibraryUITests 测试实际用户入口；附加键盘 Search 曾被 XCUITest 返回屏幕外的 AX 位置，不作为18页检查的一部分。

### Build28 真实连续交互复测

沿用 Build27 独立 synthetic com.example.sunwidget.minimalqa 临时工程与 CoverFlowFixture。将 ContinuousFlowIndependentUITests.swift 与 MinimalIndependentUITests.swift 合并到该临时工程的 UIRegression.swift（只需一次 import XCTest）；运行 -only-testing:IndependentUIQA/ContinuousFlowIndependentUITests/testActualClickAndDragMotion 及 -only-testing:IndependentUIQA/MinimalIndependentUITests/testUnifiedAllEighteenPhysicalPages。前者真实邻卡点按、慢/快拖曳、最终正确编辑返回及实际普通色改为合成值后预览更新；后者真实横拖18/18。仅隔离模拟器可录制真实屏幕，不将录屏、签名证书或用户配置入库。系统减弱动态效果验证另由独立 MotionDeckUITests 复核。

### Build29 common real widget scale and isolated caption

Run CommonScaleIndependentUITests/testCommonWidgetScaleAndTitleTransition in the temporary simulator-only com.example.sunwidget.minimalqa target (copy just the test to UIRegression.swift; clean synthetic host state so the first three cards are the fixed built-ins). It uses actual visible side taps and native dragging, asserts equal small/medium height and 338/158 width ratio, the 84–91% viewport cap for medium, physical focus and the exact edit identity. In the separate com.example.sunwidget.uiqa.20261226 temporary target run TrueSizeDeckUITests/testActualScaleAndStableTitles with only three fixed components for slow/fast square–wide transitions and the actual reverse-caption scenario. Capture the real screen during the latter; neither recording nor personal data belongs in the repository. See docs/COMMON-SCALE-COVER-FLOW-QA.md.

### Build30 companion overrides and native navigation snapshots

In the separate synthetic simulator-only com.example.sunwidget.uiqa.20261226 target, copy PartnerNavigation30UITests.swift to UIRegression.swift. Before running B, use the existing TodayAcceptanceUITests synthetic workflow or create an independent approved pixel Tiger partner named QA-Daily and copy named QA-Daily 副本 through the actual App UI; no personal wage or location data is needed. Run C (testCNavigationNoFlashActualUserLoop) with continuous simulator screen recording, then A and B against the same compiled binary, without rebuilding if unchanged. Tests use actual visible taps, settings selection/return, navigation, screenshots and stable identity rather than relying on stored enum changes. Independently examine intermediate frames and actual picture pixels; a terminal screenshot alone cannot detect a black matched-transition snapshot.

### Build31 integrated globals, paper library and neutral Edit capsule

Use the single standalone IntegratedExperience31UITests.swift as the temporary UIRegression.swift in the isolated com.example.sunwidget.uiqa.20261226 simulator target (do not also compile the other standalone test sources with duplicate class names). Build once with -jobs 2 ONLY_ACTIVE_ARCH=YES ARCHS=arm64; the synthetic fixture used for this run has 3 fixed built-ins and 2 previously created synthetic components. Run GlobalParametersUITests/testGlobalCRUDThroughParameterTab, PartnerNavigation30UITests/test31HomeDayAndNavigation, and PartnerNavigation30UITests/test31HomeDark against the same final build; for the dark test switch the simulator's actual system appearance and restore its previous appearance afterward. No real user data or physical-device controls. Use the actual screenshots to verify glass button and Dock rendering and the stable real centered card. See docs/INTEGRATED-EXPERIENCE31-QA.md.

### 组件库首页拖拽安全删除验收
在独立模拟器临时项目中使用 `LibraryDragDeleteUITests.swift`（复制为 UIRegression.swift），并将 `DragDeleteFixture.swift` 的定义仅追加到临时 App/WidgetHostApp.swift，HostUI(store:store) 添加 `.task{await seedDragFixture(store)}`；产品目标不含样本或XCTest。专用 bundle `com.example.sunwidget.dragqa32`，匹配 kind/UTI，清除仅该 synthetic QA app，先构建后运行 `-only-testing:IndependentUIQA/LibraryDragDeleteUITests`。配合实际屏幕录制核对手势过程。验证普通短拖横滑及方宽比例、预览拖到无效区还原、拖到靶区弹出正确组件名、取消保留、中心点击进退及网格长按菜单/内置只可重置；确认删除调用正式仓储，如无真实共享Keychain授权必须显示失败且保留；有授权时只删除选择的组件。测试不能代替当前实际用户桌面墓碑回执。

Build32 最终测试先运行 `testShelfAndGridDeletionSafety`（真实72.363秒），再在同一合成两自建数据的测试 App 运行 `testZOriginalPartnerNavigationAndCreatedNotice`（76.738秒）。第二用例会创建名为“存钱小屋”的额外合成组件；重跑两条前只清除专用 QA bundle，避免重复名称。两个最终用例零失败；内置长按释放可沿原生按钮进入详情，禁止的只是拖拽删除。截图和录屏不进入公开代码。验收边界详见 `docs/DRAG-DELETION32-QA.md`。

### Build33 实际固定槽焦点回归
在同一专用合成模拟器项目里将 `LibraryDragDeleteUITests.swift` 和 `FocusRepair33UITests.swift` 拼接为唯一的临时 `UIRegression.swift`，保留上一节专用 `DragDeleteFixture.swift` 的临时入口注入（真实产品目标不得含它）。使用Xcode 27.3，-jobs 2与arm64先构建一次；分别在清理过同一个合成QA bundle的状态下执行 `FocusRepair33UITests/testInventoryReplacementAndPhysicalIdentity` 与 `LibraryDragDeleteUITests/testShelfAndGridDeletionSafety`（真实157.791秒、69.526秒，零失败）。第一项经实际向导新建额外合成组件，二者不共享残余测试数据。详见 `docs/LIBRARY-FOCUS33-QA.md`。

### Build40 App interaction continuity and motion (isolated candidate)

Use a newly created iOS 27.3 synthetic simulator (e.g. iPhone 17e); no real phone, personal salary, city or installed widgets. Run `AppMotion40UITests/testActualNavigationAndTabContinuity` in the isolated `com.example.sunwidget.uiqa.20261226` harness from a clean copy of the exact source tree, before introducing any synthetic user-defined packages. Capture the **actual** simulator display throughout with `simctl io <SIM> recordVideo`; the test attaches native screenshots and AX trees. The same test can be run against Build39's frozen source for visual comparison. It checks actual small and medium screen geometry, physically centered identities, accurate navigation via both the center card and its single Edit button, and tab return to the same component.

The `MotionDeckUITests` exercises actual side-card taps, fast/slow drags, end constraints, physical Edit identity, original color persistence, and the real system Reduce Motion switch (restoring its previous value). To exercise safe deletion, append `LibraryDragDeleteUITests.swift` / `FocusRepair33UITests.swift` independently and inject only their `DragDeleteFixture.swift` in the temporary QA project using the matching dedicated simulator bundle identity. Do not put the fixture or XCTest target in the shipped App. Treat a simulator's real shared-keychain unavailable response as the designed fallback, not a successful device tombstone acknowledgment.

Record ordinary and reduced-motion behavior separately. Inspect actual intermediate push/pop frames for the historical Build29 black rectangle, and do not infer device frame rate or optical glass effect from a simulated screen. App-only S/M/L reference previews do not constitute verification of the installed desktop family. Physical haptics, system wallpaper refraction, automatic desktop snapshot receipt and real device performance still require separate on-device acceptance.
