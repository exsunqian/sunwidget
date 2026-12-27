# Storage protocol research (isolated)

This directory is a **non-shipping** experiment on the frozen Build42 source, with synthetic local data only. It does not modify the host or extension, enable CI, change any signed identity or run a real Keychain operation. The research target is macOS Swift with the checked-in Build42 model sources. Nothing here is included in the application or widget build target.

- P1-04 studies replacing the bounded historical terminal tombstones with forward-only complete revocation authority and verified real-file garbage collection. The proposed shared transport is a disk-backed mock, not device Keychain.
- P2-13 studies batching the internal publication work of **one already-durable business command**, without combining separate user commands or changing the v1 wire schema. It uses actual product domain/plan codecs with mocked shared-file publication and process-fault injections.
- The isolated gates specify remaining migration, replay, privacy, disk-space, old writer, actual device and receipt boundaries in detail. A research result does not authorize production migration, reverse downgrade, application install, real Keychain access, or a main-branch merge.

All inputs are generated from synthetic fixture code in a scratch directory. The entropy PNG is merely deterministic diagnostic data for real size/validation boundaries, not artwork. Do not commit generated plans, backup snapshots, executable files, temp roots, derived build outputs or device logs. State and publication source data in production may contain personal information and must not be copied into this research workflow.

The final isolated Stage B proof has 100 named assertions, independently rebuilt and repeated against the final integrated Build42. The V2 namespace-corrected same-source final run completed 185 named checks, including actual durable lifecycle, migration and capacity tests, and was independently recompiled against the fully integrated Build42 and repeated 185/185; capacity also repeated 32/32 at the canonical physical root. Prior independent failed alias-path capacity evidence is retained. See the detailed per-probe reports and assertion-only evidence logs. These counts are not production tests; do not sum repeated runs as extra coverage.

## Reproduce on macOS

From repository root (explicit local operation, not CI):

    bash Prototypes/StorageProtocolStudy/run-isolated.sh compat
    bash Prototypes/StorageProtocolStudy/run-isolated.sh stage-b --skip-benchmark
    bash Prototypes/StorageProtocolStudy/run-isolated.sh stage-b --only-benchmark
    bash Prototypes/StorageProtocolStudy/run-isolated.sh v2

The wrapper creates fresh scratch directories, compiles the actual checked-in Build42 source, generates legal synthetic capacity fixtures, and preserves only local scratch output for review. Stage B full-drain benchmark and V2 lifecycle are intentionally resource-consuming; avoid competing benchmarks. The V2 inner runner checks all five suites with the fixture. The public branch includes no compiled executables, user files, real device identifiers or generated fixture payloads. The native tools use a local macOS SDK (Darwin, Foundation, CoreGraphics/ImageIO) and do not need an iOS device. Actual iOS signing, Keychain, WidgetKit, memory and scheduling are separate pre-production acceptance gates.
