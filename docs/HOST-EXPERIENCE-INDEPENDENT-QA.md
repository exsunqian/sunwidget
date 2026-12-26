# Independent 0.7 host migration and desktop-cache regression

Scope: synthetic fixture only, independently compiled against the integrated 0.7 host model, persistence, state/weather and cache source. No real host data, credentials, device screenshots, salary, calendar, or location was inspected. The domain/asset-only branch does not include the integrated host migration code; run this test after merging that host code. This is a native macOS model/cache execution, not proof of installing the full iOS candidate or exact WidgetKit refresh cadence.

## Reproducible test

From the integrated repository root, using the installed Swift 5-compatible compiler:

```sh
set -eu
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
xcrun swiftc -swift-version 5 \
  Prototypes/WorkdayDomain/WorkCalendar.swift \
  Shared/WorkdayBridge.swift Shared/WeatherReadout.swift \
  Shared/WidgetModels.swift Shared/HostPersistence.swift \
  Shared/WidgetCache.swift Shared/PetStateMotion.swift \
  Tests/IndependentHostMigrationChecks.swift -o "$TMP/check"
"$TMP/check" "$TMP/run"
```

Observed result using the integrated candidate's source at review time: **INDEPENDENT HOST MIGRATION/CACHE: 79 PASS**.

### What is exercised

- The maximum prior-era population shape of 24 distinct templates, 32 existing desktop instances grouped under one of them, and 23 originally unused template declarations migrates into 55 one-to-one independent components. Every original declaration ID, every original desktop UUID, its revision and legacy package alias is preserved; names are uniquely disambiguated rather than silently discarded. The selected component ID is retained.
- For all 32 existing desktop instances, effective parameter values before/after migration are identical, including explicit old per-instance overrides, old component overrides and still-shared intended global values. All newly independent components are marked for automatic bridge publication, and disk migration is idempotent after saving.
- Changing just one ordinary independent component marks just its UUID dirty; automatic staging emits the same desktop UUID, greater revision number, original alias, and an envelope validated against its SHA and publication identity. Commit of that newly staged plan to an actual isolated local cache changes the same prior instance's display, without changing the other cache's receipt hash/revision.
- Deleting an independent component in the model removes only the selected declaration/instance; a matching authenticated tombstone removes only that isolated cache entry and refuses stale payload replay. Other live component content remains unchanged.
- Private example work schedule overrides and synthetic salary remain scoped to their original instance UUID, not implicitly copied to the other migrated component. A countdown/earnings declaration without authorized salary has no monthly derived amounts; a permitted salary and actual per-instance schedule compile to their corresponding private render snapshot.

### Source-level findings and release boundaries

- Normal desktop content uses the full renderer with no receipt badge or manual sync button. Read-only selection uses a single logical component entity backed by the original instance UUID. New copy operation creates new UUIDs, copies explicit independent settings and preserves intentionally global inheritance, does not copy local salary unless explicitly checked. Host edits use a disk transaction then the local bridge; extension verifies identity/hash/revision before replacing the cached snapshot. Failed delivery must keep prior content or an explicit unavailable state, not falsely report actual on-home-screen rendering. Actual signed bridge and end-to-end installation are distinct real-device tests.
- Per-device signed transport and extension cache have finite aggregate capacity even when an individual package fits. Delivery can pause until queued payloads are consumed; report this honestly and prioritize actual selected components. A successful host write is not proof of a WidgetKit display refresh. For deletion, prevalidate the prospective local transaction before emitting the external-to-host-container tombstone, and retain prior local component if publishing is unavailable; do not claim atomic cross-process transactions without a receipt.
- Weather-backed cards must derive actual visual rain state from the chosen city's condition rather than always drawing the legacy rain sample, and show the source and age. Historic widget identities remain unchanged, and normal public releases must not claim unsupported independent system glass.
