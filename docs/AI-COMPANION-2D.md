# AI companion 2D scene system

This branch introduces the role/scene and owner-local import foundation. No actual third-party character material is bundled, and no animation artwork is represented as approved. When an exact scene is unavailable, the display explicitly says that its asset is not imported. This is not an animation quality or real-iOS-device acceptance.

## Roles and scenes

GPT dragon girl, Claude lady, Grok, DeepSeek fish, Gemini, GLM, Qwen, Kimi, MiniMax and Doubao are available as role identifiers. Work, gaming, rest, sleep, rain and idle have separate source packs. The workday engine retains its original schedule, salary, work-minute and estimated-income rules. Automatic role actions use the real work phase; an unknown schedule does not manufacture a work period. Manual office/gaming previews and a static setting are available; an absent gaming pack never substitutes office frames, old animals or generated silhouettes.

Legacy package IDs, desktop selection, actual parameters, appearance/material settings, custom artwork, history and backups remain readable. Recognized former stock animal art is not used as an AI scene placeholder. Exact, unedited former default titles on the three reserved component identities migrate once with revision history and validated republication; user-renamed or edited components are not renamed. New work declarations consist of a real work module in an AI scene, not an animal image. New weather declarations preserve the real location/observation settings. No old package bytes or authorized user custom images are silently deleted.

## Import private approved assets

Obtain actual pre-existing 2D art and individually authored animation frames with verified creator permission/license for this specific local modification. Confirm the scene and quality before importing. Do not interpret availability on the internet as permission, and do not commit owner-local frames or fonts into the public repository.

The local installer requires Python 3 and Pillow. Create a local folder of PNG files and a UTF-8 `source.json`:

```json
{
  "character": "gptDragon",
  "scene": "work",
  "sourceURL": "https://example.invalid/replace-with-verified-original",
  "author": "Actual creator",
  "license": "Actual verified permission or license",
  "fps": 12,
  "poster": "poster-original.png",
  "frames": ["frame-original-01.png", "frame-original-02.png"]
}
```

The example URL/author/permission are placeholders in documentation, not rights verification. Use 2–180 existing separate PNG frames, 1–24 frames/s, identical canvas, max 1024×1024, 1 MiB/frame, 32 MiB total. Each file is copied without modifying its pixels and checked with SHA-256. An existing scene cannot be overwritten silently.

```sh
python3 Scripts/install-ai-companion-pack.py /path/to/approved/source --owner-approved
python3 Scripts/install-ai-companion-pack.py Resources/AICompanions/PrivatePacks/gptDragon/work --verify
```

Both host and extension bundle the local `Resources/AICompanions` directory. Its `PrivatePacks` subtree is ignored by Git; an owner-local rebuild is necessary after installation. The host only displays the exact approved role and scene. Missing or damaged material falls back to an honest missing-source status rather than an animal.

An optional native-widget color glyph carrier accepts only a separately approved two-second loop. The source metadata must include `"widgetTwoSecondLoopApproved": true`, and the frame count / fps must equal two seconds. Run the same installer with `--native-widget-loop` in the first install. It replaces every legacy carrier bitmap with approved frame pixels and uses a unique font identity; it does not produce new art. If unavailable, the widget shows the exact scene poster, not another or artificially repeated animation. The carrier requires native iOS 27 hardware validation; do not claim desktop animation performance or compatibility from offline font tests.

## Verification

`python3 -B Tests/AICompanionPackChecks.py` checks authorization, malformed metadata, source path safety, canvas, preserved file hashes, scene isolation, overwrite prevention, tamper detection and optional native carrier bitmaps using only temporary synthetic fixtures. On macOS with the required SDK run `Scripts/check.sh` and the actual widget/device acceptance path. Neither static source parse nor pack verification substitutes for a signed application build, the expected material behavior or a real-device animation test.


## GPT daily motion test candidate

The 20-action policy reuses the validated WorkReadout work intervals, including overtime and explicit calendar exceptions. Daily slot selection is stable per component/role, guarantees applicable episode coverage in ordinary full workdays, and only claims one-shot events when actually played. A salary coin animation is an estimated positive-accrual cue, not a payment notification. The sleep entry leads to the continuous sleeping action without a fade or star effect. The 30-minute story bucket is not an OS refresh guarantee.

The existing coarse six-scene pack stays supported for other roles. GPT daily resource paths are separate, owner-local directories: `App/Resources/GPTDayScenesPrivate` (full unique alpha frames with ordered indices and posters) and `Widget/Resources/GPTDayScenesPrivate` (poster projection plus separately validated native date-text motion font companions). Both are ignored except the placeholder README and bundled **only** in their respective targets. No owner archive, third-party art, or credentials may be committed. The static Widget fallback selects the corresponding verified visible poster; native glyph playback requires real-device proof and cannot be inferred from App preview or the asset frame rate. See [native GPT desktop motion](GPT-DAY-DESKTOP-MOTION.md).

Use the executable Python reference, tests and synthetic fixture workflow in `Prototypes/AICompanionDaySchedule`. A real Apple SDK build, simulator integration, and actual signed device behavior are separate acceptance results.
