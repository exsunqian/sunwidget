# Build 43: approved afternoon motion intake

The three historical resource QA notes (Ox S01, Rabbit S02/S03) describe the **resource-only** branch bc98112. This note records the integrated behavior on the Build42 main source tree. The six introduced font/still files are byte-identical to that approved branch. Static catalogs, legacy art and user data have not changed. Signed physical-Home-Screen results remain a separate acceptance gate. No S04 original, sleep frames, additional animal actions, or invented pay are included.

| Actual state (China civil time) | Rabbit salary card | Rabbit countdown | Ox salary card |
|---|---|---|---|
| Missing schedule/unknown | Neutral eight-cel hop when awake; otherwise static. Data remains missing. | Same | Static |
| Before work / lunch break | Static | Static | Static |
| Working (including an actual overtime interval) | Existing salary/coin clip | Last 30 min of the **final actual shift** only: anticipation. Otherwise static. | Approved nine-cel coin/pouch clip |
| Actual after work or explicitly scheduled day off, 08:30–23:29 | Nine-cel seated game | Same | Static |
| Off duty 23:30–08:29 | Static, no sleep clip claimed | Static | Static |

Only the **plush** artwork is animated. Pixel, anime and unrelated illustrations do not fall through to plush. The explicit labelled preview remains a demonstration. Semantic switches use verified work readings, never text/appearance/names. A time-limited 36h schedule includes real final-shift anticipation boundaries before sorting and applying the existing 12-entry cap. Only the eligible countdown adds that threshold. If no schedule exists, neutral rabbit uses just sleep/wake phase boundaries, without generating fake dates, amounts, or earnings.

Independent verification on macOS and an actually booted iOS 27.3 simulator:
- 718 state/geometry/catalog-relationship assertions in the simulated process, including exact deadline, overtime, unknown, lunch, before/after work, late night, day off, sleep/wake, explicit previews, fit, 14 source animals and 3 finishes.
- 67 native resources pass checksum and reversible packing; 19 expanded motions; 42 static catalog images unchanged. Each of the new motions has nine independently drawn unique cels; the existing neutral hop has eight.
- Four color faces registered and rasterized in CoreText on macOS and on the iOS simulator (160/320px; 20 time slots each; 10/10 fallback digits and 40 actual GSUB timing checks per size/clip). The simulator 35-pose contact sheet was visually reviewed; neutral/anticipation show no coin, game uses a handheld, ox has a coin and pouch. No generated in-betweens or layers moved.
- Candidate simulator Debug App + WidgetKit extension build succeeded. Compare all six assets in its embedded extension to both the worktree and the source revision. This verifies the shipped resource files; it does **not** claim measured live Home-Screen frame rate or that an iPhone has been updated.

Reproduce the extended case matrix from repo root with Scripts/check.sh (or pass App/Resources/AnimalAssets as an argument to the compiled PetStateMotionChecks executable). For an iOS simulator CoreText reproduction, compile Scripts/check-native-pet-raster.swift for the simulator SDK, then use simctl spawn on a booted simulator with absolute paths for Resources/NativePetMotion and a separate output directory for each clip.
