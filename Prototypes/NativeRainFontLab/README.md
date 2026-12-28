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

## Apple SDK result and byte-preserving resource retry

Grok #18, commit e86ae52: Xcode 27.2 built the isolated app and embedded extension; Apple CoreText actually verified 40/40 temporal glyphs, 20/20 distinct color poses and 10/10 fallback aliases for A/B/C and both D strikes. Four real Simulator Home Screen widgets appeared without a placeholder, but all art and ordinary timers remained static for 33.51 seconds. Xcode copypng rewrote all three loose PNGs, and the foreground had 16,291 differing decoded pixels. Thus B/C/D did not reach the tested glyph path. A's font passed the gate but did not move. No native motion or physical device proof.

Disable PNG compression and text stripping explicitly in both widget build configurations; the strict original file SHA and image size gate are unchanged. Check all seven extension resources byte for byte after a clean build before claiming the A/B/C/D path is active. Do not accept converted PNGs or substitute their new hashes. Use new public Clock control (no artwork, no custom font, same .never entry provider) to distinguish Simulator live-date scheduling from font playback. It reports timeline vs snapshot, entry time, a standard timer and a system-font stopwatch. Compare actual changing regions separately. If both stock clocks freeze, the experiment cannot establish a font playback failure; if stock clocks tick but only art is frozen, investigate the system glyph path. Do not infer actual iPhone behavior from either result. No private API, fallback policy or production settings changed.
