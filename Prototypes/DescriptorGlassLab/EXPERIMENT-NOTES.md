# Descriptor Lab: isolated simulator experiment only

User authorized simulation only; no physical iPhone, no ordinary SunWidget, no changes to other apps or the system, no installation into the QA simulator.

## Build and guard

Standalone minimal app and extension: com.example.glassdescriptorlab.20261225 / .widget, two new kinds `com.example.glassdescriptorlab.control` and `com.example.glassdescriptorlab.experimental`. No imported data, network, App Group or personal information. Both views use the same transparent containerBackground and removable(true), with two color circles and system timer.

Build Debug only for iphonesimulator. Extension Swift source deliberately errors for non-simulator. ObjC observer compiled only for TARGET_OS_SIMULATOR && DEBUG && GLASS_LAB_OBSERVE. Runtime checks exact bundle identifier and iOS 27.3. Method signatures and class ownership are verified before wrappers are installed. Other kind values are forwarded unmodified; if unexpected class/signature, observation is inactive. No XPC / NSCoder / Swift private opaque ABI invocation. The lab's original Objective-C source was not copied from unlicensed projects.

- Default GLASS_LAB_MUTATE=0: observe and forward original parameters.
- GLASS_LAB_MUTATE=2 / =1: simulator opt-in only; original style setter gets modified parameter only when exact experiment kind is present before setter and incoming style equals default 0. For all other kinds and values it receives original arguments. Boolean setters remain untouched. Getter is read only after verified method signatures and exact experiment kind. This is unsupported private runtime behavior, not a production solution.

Dedicated test device: previous shutdown iPhone 17e, iOS 27.3 simulator (24C64), separate from existing QA. All `simctl` and Xcode commands specify that dedicated UUID. No signing credentials, personal wallpaper, local data, or account contact.

## Actual observations

1. Observation-only build succeeded (build-observe.log). On first registration at 22:19:37, control and experiment each had `style kindBefore=<2/1> kindAfter=<2/1> value=0` followed by `removable ... value=1`. No transparent setter observed (lifecycle-observe.log). This proves this version's exact kind present before style setter and subsequent removable flag, removing the need for an XPC descriptor callback hook.
2. Style2 simulator build succeeded (build-style2.log). At 22:21:41 only experiment default style was changed from 0 to 2, readback 2; control remained 0, both removable flags remained 1 (lifecycle-style2.log).
3. Apple XCUITest actually added both independent widgets via ordinary Home Screen picker. Test passed (placed-style2.xcresult/placement-style2.log). Screenshot `style2-home-current.png` shows left experimental true wallpaper-dependent glass, geometrically distorted default-wallpaper border and material highlight while right control remains opaque white. Both report fullColor BG on and normal colored app icons. No shader, gradient, bitmap wallpaper, or fake blur was supplied by code. The effect is system-composited.
4. 6.787s XCUITest sample AX clock values: Experimental 0:08→0:15, Control 0:36→0:43. However original visible screenshots `screenshots-style2/BFB801E3-866B-4213-8778-2293744A6888.png` and `B3F7DBC4-FA7F-4498-BDEE-C34863E851FD.png` are byte-identical with SHA256 131a4a5c2c9ab594b2ff7211497b41188b11c390bd5ddf8bf2c017e8db19b943, showing 0:00 vs 0:32. Since both test/control visible framebuffer remained cached, neither a fully working visual timer nor a differential permanent freeze has been proven by this comparison. Physical-device risk remains.
5. Related private API risk: [iOS27beta extension crash](https://github.com/pookjw/ClearAndBlurredWidgets/issues/5), [timer report](https://github.com/pookjw/ClearAndBlurredWidgets/issues/7), source lacks explicit license. No unlicensed code copied or executed. [Apple App Review](https://developer.apple.com/app-store/review/guidelines/#software-requirements) requires public APIs. This simulator probe intentionally cannot ship. Any physical follow-up requires separate explicit approval and new risk review.

Additional results appended after movement/wallpaper/style1.

## Style 1 and unresolved experiments

- Style1 build succeeded (`build-style1.log`). At 22:33:58, `lifecycle-style1.log` independently shows experiment requested=0, forwarded=1, readback=1; control style stays 0, both removable=1. The existing independently placed kinds remained on the actual Home Screen after this update. `style1-home.xcresult` testCurrentHome passed 1/1; logs and exported screenshots verify both kinds are present.
- `screenshots-style1/7C80AFE2-13B0-4E52-8692-4C3B85A6DC49.png` shows left experiment almost completely clear with a subtle native rim and immediate underlying wallpaper, right white control. Colored icons and circles remain full color. Style1 has much less optical deformation than style2, and style2 is the closer visual match for the Dock's refractive treatment in these samples. This is observational classification, not a documented API contract.
- At t0/t7, style1 AX timers experiment 0:06→0:14, control 0:07→0:14. The 7.744s-apart screenshots remain byte-identical (both SHA256 dd6db3de7f6ad78a74195636603141568b2f7b4a1e1304c347090149d7fc3129), including control. Thus likewise no conclusive visual timer continuity/freeze distinction. The two styles have native appearance proof, not animation proof.
- Movement/wallpaper trial `move-grid-style2.xcresult` not successful: the test could not identify a hittable widget element for drag, so position change unverified. A synthetic mathematical grid image was imported into the dedicated simulator's Photos, and the ordinary share sheet's wallpaper editor launched, but no confirmation was completed; screenshot still shows default wallpaper. Neither claim verified. No personal wallpaper accessed. Do not conflate these exploratory steps with a pass.
- No physical iPhone experiment, production source changes, remote push, or QA simulator modification was performed. Do not enable these unsupported runtime methods in a production binary. Before any future device experiment, separately review physical-device-specific signatures, rollback, crash/restart and animation behavior, and obtain explicit approval for that risk. Existing public host/widget paths remain separate.

## Source and evidence inventory for review

Original source is limited to these files (paths relative to this directory):

- `DescriptorLab.xcodeproj/project.pbxproj` and `DescriptorLab.xcodeproj/xcshareddata/xcschemes/DescriptorLab.xcscheme` (standalone test project scaffold)
- `Config/Project.xcconfig`
- `App/Info.plist`, `App/WidgetHostApp.swift`
- `Widget/Info.plist`, `Widget/HostWidget.swift`, `Widget/DescriptorObserver.m`
- `UITests/PlacementTests.swift`
- `EXPERIMENT-NOTES.md` (this document)

Observation-only historical source is preserved as noncompiled `Widget/DescriptorObserver.observation.txt`; optional synthetic mathematical test image is `synthetic-grid-wallpaper.png`. Reproduction starts with default observation flag, and uses Xcode's explicit dedicated simulator destination for test runs. No build outputs, simulator data, developer certificates, provisioning profiles, personal paths, unlicensed third-party source, or raw device/runtime identifiers belong in a public research branch.

Evidence for local review: `style2-home-current.png`, `screenshots-style1/7C80AFE2-13B0-4E52-8692-4C3B85A6DC49.png`, `lifecycle-observe.log`, `lifecycle-style2.log`, `lifecycle-style1.log`, `placed-style2.xcresult`, `style1-home.xcresult`, `move-grid-style2.xcresult` (exploratory failure). Preserve locally; exclude raw SDK/compiler logs and build caches from a public commit. See the prior [descriptor investigation](../../docs/GLASS-DESCRIPTOR-RESEARCH-27.md) for background. No undocumented ABI is assumed beyond verified Objective-C method encodings.


Public research evidence (resized original simulator screenshots, no real phone or personal wallpaper): [Style 1](proof-public/style1-home.jpg) · [Style 2](proof-public/style2-home.jpg).
