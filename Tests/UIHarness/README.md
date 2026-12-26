# Independent iOS simulator UI regression
Source baseline: 7e7e0d17be8570101655f143aac42847574e376c (identical source tree to local build 21), SunWidget 0.7.0 build 21. Only a temporary test target/project copy; no product files modified. Test bundle ID is unique, no physical device target.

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
