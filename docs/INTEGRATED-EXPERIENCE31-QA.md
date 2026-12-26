# Build31 integrated independent acceptance

The separately reviewed global-parameter and homepage patches were applied cleanly atop Build30; no merge conflict or behavior change to the approved 30 renderer, real widget scale, navigation, signed identity, material gate, or existing resources. The requested neutral Edit capsule was implemented as Apple's regular native glass button with Dock-color text and disabled-state secondary contrast, not a simulated translucent custom fill. No new icon design was selected or integrated.

## Actual independent iOS27.3 synthetic simulator

A single arm64/jobs2 build was followed by one HostUI-only incremental compile for the final neutral button. Three actual XCTest routes, all zero failures:
- Global CRUD 44.555 seconds: create unique synthetic Key and label, unlinked state, change label without key change, terminate and launch, confirm persisted edit and delete.
- Daylight homepage 88.703 seconds: actual 3 built-ins and 2 synthetic components, theme-specific background, actual palette and scene note, square/wide centered focus and correct detail/return, grid rebuild, original pig to penguin and restore. The actual Edit capsule has a neutral translucent light glass surface and blue text, matching the Dock visual style; no solid blue pill.
- Actual dark OS appearance 18.875 seconds: three real built-in cards remain correctly centered and legible; the Edit capsule becomes a neutral dark glass surface with light blue text, matching the dark Dock. Restored the simulator's previous light appearance and shut down the isolated device.

Earlier independently reviewed homepage source also passed actual 3/8/18 synthetic component cases and color-change regression, and the isolated global editor passed its own CRUD and 27 model checks. This integrated run is separate real simulator evidence, not a claim about actual Home Screen or real user data. Recordings and screenshots stay private.

## Affected source and physical-SDK tests

Sequential -j2 final-source regression: 27 global parameter checks, 586 domain checks, 79 independent migration/cache, 44 fixed built-ins, 203 composition, all pass (939 explicit checks); 42 approved static catalog images, 29 original motion resources and 15 personal glass preflight checks also passed. Full Build30 script separately exited 0; this run targets all affected Build31 state and presentation paths. Actual public Debug and Release iPhoneOS builds succeeded; eight Mach-O files scanned with no experimental private glass implementation. Physical-SDK opt-in candidate's strict signature succeeded, both original isolated app IDs and profiles retained, exactly 117 prior image/font/package/icon assets byte-identical, no rejected icon change. Physical device unavailable, not installed or launched for this run.
