# Office motion: isolated WidgetKit proof (not a shipped feature)

One independent ordinary widget kind, suffixed `.ai.whiteDragon.office`, exposes a small and medium desk scene from the *local Debug proof only*. There is no change to paid-work timing, existing widgets, the zodiac dragon, pet actions, the clear/refractive descriptor, or any imported WPACK. No AVPlayer, private hooks, 3D runtime, data handoff, or per-frame timeline entries. The medium label describes the scene, not a payroll/working status.

## Pipeline and boundaries
96 local 800×660, opaque, 24 fps original render frames → sample 40 complete poses at 100 ms intervals across all four seconds → lossless 224² bitmap glyphs, packed in one named sbix font plus one static RGB poster. The full field of view is preserved; extend outer background rows only for square padding. Use raw PNGs, not a re-render of the model and not a motion video inside the widget. Original RGB background is intentional. Do **not** use it to demonstrate native glass/transparency.

The existing SwiftUI native stopwatch view requests tenths; a GSUB substitution uses both seconds digits plus the tenth. Registered color face and Core Text samples are checked before motion. Quiet/gallery snapshots, Reduce Motion, low power, non-full-color rendering and failed font validation show the independent still; missing all assets shows an SF Symbol. The existing renderer owns clip/alignment. A daily timeline updates the optional date on medium; it does not drive motion. The OS may pause/downsample; requested tenths are **not measured Home Screen fps**.

Public source contains no model, film, character textures, derived private font or images. Original art and model redistribution rights are not established. Keep real assets and private derived builds **outside all repositories**, and never distribute/install to third parties. Do not merge the experiment into main or enable it in the existing production scheme. The base project has no references to test assets and no new entry absent its explicit experimental build condition.

## Reproduce safely
Requirements for offline preparation: Python 3, Pillow, fontTools; shaping audit also needs the standard HarfBuzz dynamic library. Use Xcode with iOS SDK 27+ for simulator/Apple checks. From this checked-out branch use:
```sh
python3 Scripts/bake-office-scene.py --fixture --output /tmp/office-proof-assets
python3 Scripts/check-office-scene.py /tmp/office-proof-assets
python3 Scripts/prepare-office-scene.py --assets /tmp/office-proof-assets --output /tmp/sunwidget-office-lab
cd /tmp/sunwidget-office-lab
swift Scripts/check-office-coretext.swift /tmp/office-proof-assets/SunSceneOffice-Regular.ttf
xcodebuild -project WidgetHostMVP.xcodeproj -scheme WidgetHostMVP -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```
Real private use: substitute the prepared three-file private asset folder for the synthetic fixture, or run `--frames /path/to/96-local-frames` instead of `--fixture`. Verify the exact filename sequence `frame_0001.png … frame_0096.png`. Output destinations must be new. Generated local build is a **separate, git-free copy** with its own application & widget IDs, tests only; a deliberate compiler error rejects Release there. Normal project builds remain unmodified. The published repo requires no Python dependencies for a normal Xcode build.

## Verification checklist
- Linux: verify 40 unique glyph bitmaps, static fallback, exact frame index selection, font bounds and byte digests; HarfBuzz shape all 1,800 complete/short stopwatch cases. This is **not** Core Text, simulator, or device acceptance.
- Cloud Mac can test only the synthetic fixture. Do not upload a private character font into an Issue, a CI artifact, or an external build service.
- In a private simulator or owner-approved phone, select “办公桌前 · 私有试验” from the independent OfficeMotionLab. Observe two complete 4 s loops and the minute boundary; verify face, hands and desk legs are uncropped. Compare normal, Reduce Motion and low power; check the separate still and no stray digits/flashes. Lock-unlock, remove/re-add if verifying a system refresh. No existing widget should change.
