# Build42 — isolated P2-13 Stage A, integration proof

## Exact scope and frozen runtime

- Basis: reviewed Build41 snapshot 6a2dd2bed198d4e4203029cf9f8d53dcacb557d1 (same tree as remote Build41 72592c1e3ce2e63c5ca5a5b815224d42edfdc2c8).
- Product runtime frozen at 584b63b748249965920207e57d6ed0ccf48d63cf, tree 3c94d6631696213296b43e17cbae4c115f5fd410. Subsequent changes only document proof and improve the synthetic test driver. Actual signed candidate and public build both compiled this frozen runtime.
- Modify App/repository transaction execution only, preserving schema 1, effective-plan validation, identity/records/history, materials/animation/renderer/widget identifiers, privacy/backup format, actual publication and Keychain bridge ordering. No new animal art or fonts.
- The old terminal 512-ID protection remains fail-closed; P1-04 membership authority and P2-13 Stage B batching are separate research, not this branch. No migration to schema 2 and no irreversible protocol cutover.

## Actual source and domain runs at final frozen runtime

| Check | Result |
|---|---|
| Existing full Scripts/check.sh (iOS 27.3 source-only typecheck and old logical suite) | Passed |
| Reviewed persistence/bridge regressions | 27 + 59 passed |
| Real serial background repository and owned file queue | 53 passed |
| Workbench authority, effective RenderPlan/encoding and UI result ordering | 86 passed |
| Exact production Workbench owned-file source, real durable state and file writes | 8 passed |
| Library geometry and identity structural gates | 5,172 passed |
| Default/UI-harness recipes, explicit manual suite and refusal on product root | Passed |
| Actual synthetic iOS HostStore proof app (including old owner/new row, same-version SHA, missing state, no file resurrection) | 100 passed |

The final same-queue owned save is not merely a local UI check. It loads the current durable state without initialization, migration or publication, then verifies owner row, component UUID, base version and canonical declaration SHA. Tests actually stage an old owner, delete and reimport the same component UUID with a new owner, submit a late old draft, and prove no file or data change. Accepted current owners still save. A failure leaves the editable document intact. Before-admission cancellation does not write; after admission a real outcome returns.

Synthetic 52-work-component fixture (1,963,028 bytes, 213,316 JSON nodes): synchronous reference 0.4841 s versus same write on the asynchronous executor 0.4829 s; MainActor heartbeat 64 samples, maximum interval 7.669 ms. Independent repetition 0.4917/0.4870 s, max 7.626 ms. These are genuine local Mac file-workload timings, not a physical iPhone or Keychain/network benchmark. Full-state write frequency is unchanged; no claim of better batch throughput, actual WidgetKit refresh latency, or hardware frame rate.

## Actual isolated simulator workflows

All fixtures were synthetic and isolated from ordinary and personal-device bundles. An independently inspected actual Build41-to-final-Build42 in-place upgrade used six already populated components (three built-in plus three created); the whole durable state file remained exactly identical, SHA-256 aab675f250caae4c562dd0fb067136ebeca031dada969c14d276b9d9dd785051, preserving all declarations, actual values/appearance, identities, history and revision. No reset-and-reseed after the candidate install.

Eight real user-path methods on the preliminary integrated runtime 3eecc1b (prior to the final owned-file guard, which changes only Workbench draft authorization, not these tested path implementations) succeeded, total 405.020 s:
- Reduce Motion actual two already-existing wide cards: 58.414 s.
- Appearance draft cancellation/save: 97.541 s; parameter draft cancellation/save: 56.778 s; global create/rename/reopen/delete: 33.168 s.
- Complete backup file recovery: 35.410 s; single-counter restore/cancel: 88.438 s.
- Habit entry: 15.031 s; checklist: 20.240 s.

Actual persisted synthetic values matched the visible actions: restored counter 1, habit day and completed Book checklist; no private salary or location fixture. No test equates local saved status or queue state with a desktop receipt.

Final frozen runtime real wide-card test succeeded in 55.732 s, preserving exact selected UUID and restoring the actual system Reduce Motion setting. Actual legal same-version JSON from B pasted into A was denied in the real editor and retained as an unsaved invalid draft under A; B remained unchanged (70.018 s). For the footer test, the first run actually exercised 101-character rejection and cancellation; it failed at an unreliable native Select All menu when reentering for 100 characters. This original failure is retained. A subsequent test-only input correction uses a real text field, requires its actual initial data, verifies clearance and verifies the exact entered value before all original render/transaction assertions.

The corrected real footer UI succeeded in 55.311 s: 101-character rejection left the editor and saved preview intact, cancellation restored the original, 100 characters saved and were reread exactly, and the exact named custom-field removal confirmation could be dismissed while preserving its value. Final frozen-runtime real tests total 181.061 s (wide card + JSON identity + footer), all three passed after retaining and correcting the test driver failure. Across the eight preliminary and two additional final distinct scenarios, there are ten distinct verified user paths; the wide-card path was repeated against final runtime.

## Actual package and compatibility boundaries

- Personal isolated signed Debug and default public Release both compiled for iPhoneOS 27.3.
- Strict signature verification of actual host and widget, including deep verification; Build41-to-42 host/widget identity and entitlements equal. All 105 host and 111 extension resource file SHA-256 hashes equal, including built-in packs and asset catalog.
- The two actual public Release Mach-O executables contain none of the isolated private descriptor class/method/availability marker names. Personal experimental three-kind material configuration remains separate and opt-in. Public build stays in its original supported configuration.
- Independent reviewer inspected actual source, re-ran final 53+86+8 checks, decoded prior/final state, verified signed/public outputs and resources, and examined actual screenshot/recording evidence of navigation, editor preview/cancel, save, backup, practical templates and reduction of motion.
- Physical iPhone test was not available. No install, uninstall or changes to an existing personal device or ordinary app. Native wallpaper materials, actual Keychain bridge receipts/tombstone cleanup and longer-term system WidgetKit scheduling still require real-device acceptance. No merge to main and no CI execution.

Reproduce source checks with Scripts/check.sh, Scripts/check-review-storage.sh, Scripts/check-async-repository.sh and the exact validation sources described in [repository QA](BUILD42-ASYNC-REPOSITORY.md), [App integrator QA](changes/HOST-TRANSACTIONS42-APP.md) and [UI harness](../Tests/UIHarness/README.md). The platform UI harness is a distinct synthetic target, not a shipping test fixture.
