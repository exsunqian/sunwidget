# Independent material candidate QA (Build 23)
No user data, private absolute paths, actual wallpaper file, or iPhone control. These pure synthetic tests do not call the private interface.

Run from repository root:
```sh
QA=$(mktemp -d)
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/MaterialIndependentChecks.swift -o "$QA/material"
"$QA/material"
python3 Tests/PreflightIndependentChecks.py .
```
2026 pure policy combinations passed and 1536 preflight combinations passed. Exact host/kind/extension identity, iOS27.3.0 and opt-in are all required, per-material descriptor readback must match, wrong/nondefault flags and generic release/simulator routes are excluded. Old ordinary kind unchanged. Build23 retained the explicit ordinary follow-system override for compatibility; Build24 intentionally ignores legacy explicit and component system preferences in the personal three-kind path, because the stand-alone fixed ordinary kind must honor current App color. Public single-kind behavior is unchanged; the old intent fields remain decodable. These checks don't certify private API stability or its wallpaper output.

Unsigned public iOS 27.3 simulator UI smoke regression passed 28.251s, one test zero failures: existing three synthetic components persisted across the update, public settings remain ordinary/follow system rather than claiming private glass; changed ordinary preset color from #DBEAF8 to #FFF2DD, saved and relaunched. Signed final candidate independently verified strict signature, exact isolated app and extension identities, version23, all 29 approved resources per bundle unchanged from signed22, no new entitlement, private implementation tokens present only in the isolated extension's actual debug dylib. Public simulator app and extension executable + debug dylib contained no private implementation tokens. Same component UUID, catalog, and cache across three kinds; Host and explicit fallback Intent reload all three kinds; single atomic pet color glyph and Style2 mask + separate rain mask and masked countdown unchanged. No-plan or unconfirmed glass uses clear requested background with explicitly unverified placeholder; system's own wallpaper timing remains real-device acceptance, not a simulated assertion.

The final physical SDK unsigned public Debug (six Mach-O including debug/preview dylib) and Release (two Mach-O) builds also passed an independent full binary scan: no private implementation tokens; only the ordinary default kind is built. The signed isolated extension alone contains the opt-in implementation.
