# Native rain glyph isolated lab

Four variants; no private glass descriptors, no production target, no AppGroups, no Keychain, no app data, no networking or background loops. Source images are approved v2 sheep rain 12 actual body poses and 20 display slots, NOT 20 new body poses.

- A: complete ordinary 160 px original single PNG strike (baseline)
- B: 320 foreground, full PNG fallback glyphs + one verified static ordinary backdrop
- C: 320 foreground with sbix dupe alias + same background
- D: 160+320 foreground dupe, same background

The widget displays only after checksum and actual color font verification, fullColor and accessible motion gates. "Glyph requested" is NOT live proof. On other rendering modes/failure, use the exact approved static image. No special glass support is included here.

Build without signing or installing (Xcode iOS SDK 27.x):
    xcodebuild -project SWNativeRainLab.xcodeproj -list
    xcodebuild -project SWNativeRainLab.xcodeproj -scheme SWNativeRainLab -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/rain-font-lab-derived CODE_SIGNING_ALLOWED=NO build

Only after explicit permission to install this isolated experimental app, compare 30 seconds of each variant at matched sizes/wallpaper on actual iPhone. Observe actual distinct slots and frame interval, lock/unlock, Low Power, Reduce Motion, memory, ordinary mode; do not claim transparent/refractive.

## Reproduce offline font data
Run make-sheep-native-lab.py from this folder with the repository root and a new output folder outside the checkout. The generation needs Pillow/NumPy/SciPy and RAQM. make-native-rain-xcode-lab.py produces a new separate source folder using that lab output. This committed project includes the exact selected four verified assets and is ready for separate Apple SDK testing; no production build phases change.

Grok #17 found the Widget protocol requires init(); the explicit default initializer and parameterized initializer now coexist. All four variants are still explicitly instantiated. Rebuild before any CoreText or device claims.
