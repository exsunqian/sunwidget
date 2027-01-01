# GPT day-scene native desktop motion

The isolated 0.7.0 Build45 candidate inherits main `dd1979f`, including backup recovery `9154b44` and composition-city refresh `551e26b`. The actual AppIcon uses a 1024×1024 opaque raster of the existing `Artwork/SunWidget-Glass-Sunrise/SunWidget-FullBleed-1024.svg`. It does not replace the old signed formal app, nor change its installed identity or publish private art.

## Rendering

- App renders the full approved 24 fps alpha frame catalogue. Native WidgetKit renders the matching poster when dynamic presentation is unavailable; it never runs an application video player, continuously reloads its timeline, or alters device security settings.
- The desktop reuses the existing public SwiftUI current-date stopwatch text and native CoreText color glyph rendering. Fifteen ambient/continuous actions are sampled at real 100 ms source times without spatial deformation; a bounded terminal hold aligns the loop to an exact divisor of 60 seconds. The core is not sped up. Font and sidecar are immutable owner-local assets, hash-checked and capped at 10 MiB each. Actual SpringBoard update cadence is not guaranteed.
- The finite path adds 01, 10, 12, 18 and 19 using stable real events, not delivery/re-render time. The finite glyph sequence must not repeat at minute or hour rollover. 19 continues into 20. A delayed/missed event must not replay from the beginning; financial cues refer only to positive verified estimates, never actual salary receipt.
- Ordinary material is the public Debug test scope. Material behavior outside ordinary requires the existing owner-authorized formal workflow and separate device verification.

## Reproduce and verify

Keep the approved owner-local App and Widget projection packs. Generate fonts using `Scripts/build-gpt-widget-motion.py` and `Scripts/build-gpt-widget-once.py`; use their `--help` entry points and `Scripts/check-gpt-widget-motion.swift`, `Scripts/check-gpt-widget-once.swift` for native offline verification. Do not commit generated third-party frames, private fonts, manifests or signed builds.

Build45 was actually signed with Xcode 27.3 and installed under the isolated GPT QA identity. The real iPhone showed changing reading and gaming poses on the Home Screen; the new icon appeared in the native search/configuration UI. The 71 synthetic backup regression checks passed. Mac CoreText verified 28,500 loop time strings and frame raster equality for all 15 fonts. Five finite fonts passed 90,000 time strings and 476 byte-identical source rasters at two sizes. These offline results do not themselves prove all five event triggers on a real device, true 10fps presentation cadence, independent glass materials or long-duration stability.

Build46 was signed and installed successfully on the same isolated QA identity with all 20 native font companions; the existing scheduled reading widget continued to visibly change frames. `Scripts/check-gpt-widget-events.py` passed 35 synthetic checks against actual Swift event and workday helpers, including deduplication, overtime sleep and actual estimate increase. The original formal Build42 remains installed. The true transparent and refractive kinds are retained in the inherited formal path, but require valid same-identity provisioning and explicit owner-authorized in-place deployment; they are not enabled in the ordinary QA build.
