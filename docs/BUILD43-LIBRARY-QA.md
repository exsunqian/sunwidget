# Build 43: Library management
Scope: App-only selection UI and coordinated deletion on the established Stage A storage protocol. This is not a switch to a new crash-recovery database, a sign-off on live Home Screen acknowledgments, or a purge of other data.

**Four taps to remove all self-made widgets:** 管理 → 全选自建 → 删除 → 确认删除 N 个. Nothing is removed before the last step. Tap individual items, or swipe across them: starting checked clears, starting unchecked selects. Vertical movement browses, the row of protected built-ins never becomes selectable, and a stationary hold on a centered self-made cover enters selection with that item checked. Existing direct drag-to-trash still prompts for one item. A successful batch updates the library once.

## Verified in the isolated candidate
- 24 real-disk repository checks using a synthetic bridge publisher: nine durable deletions with exact tombstones; reopen; no fabricated receipt; no-op/identity/duplicate/built-in bypass failures; fourth-item transport failure leaves the other six in storage; terminal-capacity preflight rejects the entire batch before the first publish. 53 existing Stage A and 5,172 widget-size/focus geometry checks passed.
- Xcode 27.3 / iOS 27.3 Simulator, three actual UI tests, zero failures (75.212 s). Horizontally sweep three cards in each direction; cross a protected card without selecting it or a card outside the path; tap; cancel/reopen; select nine with one scoped confirmation; vertical browse across 30 cards without selecting; long-hold the centered card to enter management without editing it.
- Unsigned simulator: confirmation truthfully reported 0 deleted and retained all 9 because the real local sharing path was unavailable. It does **not** prove a physical-device Keychain tombstone or WidgetKit acknowledgment. Source, fixtures and tests contain no personal production inventory.

- Original normal 3D cover flow and mixed small/medium drag/tap/back navigation: 39.038 s with zero failures. Actual simulator Settings Reduce Motion enabled and restored; small → medium → small taps and neighboring medium/large frames, edit entry and overlap checks: 90.666 s with zero failures.

## Reproduce
1. Run \`bash Scripts/check-bulk-delete.sh\`, \`bash Scripts/check-async-repository.sh\` and \`python3 Scripts/check-library-motion.py\` on macOS.
2. \`python3 Tests/UIHarness/prepare-bulk43.py /tmp/sunwidget-uiqa-new\` prepares a disposable copy outside the tracked project. Use a dedicated test simulator with a fresh **com.example.sunwidget.bulk43** test app container, not the product app or a personal phone.
3. In that copy select scheme **IndependentUIQA**, simulator **iOS 27.3**, device architecture arm64, signing off, with build settings **SUNWIDGET_HOST_BUNDLE_ID=com.example.sunwidget.bulk43**, **SUNWIDGET_WIDGET_KIND=com.example.sunwidget.bulk43.render**, **SUNWIDGET_PACKAGE_UTI=com.example.sunwidget.bulk43.wpack**. Run the three tests serially (A, B, C). No GitHub Actions are required.
