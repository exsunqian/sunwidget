# P2-13 Native Swift publication-batch proof

Run from the research checkout with `../run-isolated.sh stage-b --skip-benchmark` for the native fault matrix, or `../run-isolated.sh stage-b --only-benchmark` for the 52-row benchmark. The wrapper uses exact checked-in Build42 sources and generates valid synthetic capacity plans in a temporary root. Nothing is linked into the App or Widget.

The locally frozen Swift and runner hashes are c385f076d30514c07fef8566d07f4aae13d8b2b1bdc5b4b5b8fe9a414d266555 and c0fc642af48f02379ddf7a377fffb6e9d8d325f20f9498af4a81e826a4109ae4. These exact files reproduce the experiments. Local executable hash is not an expected cross-compiler executable hash. Original 78-check and sleep-interrupted benchmark logs are retained in evidence only; they are from the preceding prototype, not its shipping safety status.

## Actual final tests

The independent reviewer then rebuilt these exact two research files against the **fully integrated Build42** tree 8dbc418f50ad05b89983962d08cd3d202391d35f (local source b7156c7), including actual App/ProjectBackup and Shared code, and ran the complete 100-check matrix again in a separate scratch directory, exit 0. The independent executable SHA256 was 9165ba13296c30f3b192701258d73003c99e1382a7b4c9ffccc9cc48b5b32729; compiler rebuilds need not match binary bytes. The independent assertion log is included, not its synthetic state files.

100 native orchestration assertions passed on the isolated Mac. These include 18 main and 5 invalidation independent child-process exit points, actual stable inode record-lock behavior, before/after durable host state, exact prior staged publication bytes and IDs after restart, partial send, capacity and readback, real Build42 identity/definition/100–101 character/owned draft/backup/explicit day boundary behavior, valid old-reader and invalid old-writer changes, malicious staged links/unknown/corrupt files, legacy >720k state, actual legitimate near-limit plans, and exact 3×4 MiB receiver boundary. ACK is not mocked as actual desktop receipt.

The initial 78-check version failed independent inspection of a missing-active-journal boundary. The corrected version validates existing orphan state before cleanup: unsafe absence after actual send, after persisted revision, or with only the prepared checkpoint remaining refuses the next pump and next confirmed edit, preserving surviving bytes and inodes. Retire old artifacts under the still-durable journal/checkpoint, then retire journal, then clean the exact successor checkpoint. Real same-value command is a no-op that keeps prior exact refs. New legitimate commands conservatively invalidate still-unsent refs (including unrelated rows) after a real durable business commit; previously verified sent refs are folded first. That safe but inefficient choice is **not** selective stage retention.

## Final measured 52-row workload

Same actual 1,961,142-byte / 213,260-node synthetic business state and all legal plans matched across old style, one large batch and bounded 8-row batches, except separate intentional publication UUIDs. Each confirmed user business mutation remains an independent durable transaction. The old-style algorithm uses the same native POSIX file IO harness and real product `prepareBridge` with two host writes per row, plus business/footer writes; this is not a measured original iPhone Keychain task.

| Measurement | Old style | 59-row batch | 8-row batch |
|---|---:|---:|---:|
| Host-state replacements | 106 | 3 | 15 |
| Host-state logical bytes | 208,785,310 | 5,902,568 | 29,544,572 |
| All logical file replacements, including stage/journal/checkpoints/bridge | 158 | 111 | 147 |
| All logical file write bytes | 209,002,370 | 10,245,690 | 57,536,982 |
| Single local Mac mock elapsed seconds | 39.6213 | 5.5124 | 20.2844 |
| Actual MainActor heartbeat max gap | not sampled | 6.511 ms | 9.796 ms |
| Peak process RSS bytes | 107,905,024 | 136,052,736 | 247,660,544 |

All logical write volume is reduced by 95.10% or 72.47%, not by a 35× reduction in *all* IO calls. The old host-only and total-file metrics differ. Batch59 and batch8 timings were measured in a single final run without the preceding sleep interruption, on this native mock. The benchmark full-drain operation holds one lock; separate actual bounded-pump interleaving regression demonstrates that a bounded invocation can release it. Do not claim the full-drain benchmark measured real input interleaving.

In actual near-limit tests, two complete host-state checkpoints plus up to 12 MiB raw stage files consumed 40,288,871 logical staging bytes and peak native RSS 499,236,864 bytes. This is **not** a safe default iPhone memory budget. Production requires careful memory/space profiling, streaming and avoidance of redundant decode, actual private file protection and backup exclusion, actual Keychain receipt/queue and WidgetKit recovery, and device acceptance. Process exits+POSIX fsync/rename do not prove physical power loss; old writers cannot safely run mid-flight. No production code, UI, bridge schema, tombstones, build targets or installed phone changed.
