# Deterministic art preparation (optional developer tools)

These scripts are source for the reviewed code-only art preparation. They do
not run during the App or Widget build. They use Python, Pillow, NumPy and
SciPy with local source imagery, no generation service or network. Supply
the exact original source archives and an output directory that does not
already exist. Review derived art and run the strict catalog/projection
checks before admitting any generated pair.

- sheep_idle_eyelid.py: local static Sheep.png and intact room ZIP. One
  fixed body, ten eye shapes. No limb or body transformation; same full
  body placement, per-eye Bezier shading and local facial fur redraw.
  Example: python sheep_idle_eyelid.py --source path/to/Sheep.png --room-zip
  path/to/SunWidget-Pig-Depth-Layers.zip --output path/to/new-candidate
- rabbit_anticipate_poses.py: original S02 independently authored sprite
  sheet and room ZIP. Extract complete poses; fixed support and scale.
  Use --source, --room-zip and --output; then rabbit_anticipate_props.py
  with --old, --empty-office and --output to replace the provisional
  desk with the reviewed genuinely empty office source.
- penguin_leaf_rain.py: archived 384px independent whole pose ZIP with
  --source-zip and --output; no upscaling. Procedural continuous rain,
  sheltered face and one downward drip. Fixed background and alpha.
  A single visual rain intensity is not a complete rain-level library.

Output directories contain evidence, pairs and GIFs for review only.
Do not copy them wholesale into the shipped catalog. No desktop animation
proof is implied. Exact input/output checksums are in the review JSON.

- pig_idle_eyelid.py, rabbit_idle_eyelid.py, penguin_idle_eyelid.py use the role-specific original static art with the same CLI flags as the sheep tool. These render local eye motion, not full-body poses; penguin has one visible eye. Preview encoding uses a fixed global palette to avoid unrelated color flicker.


- rabbit_penguin_collect_coin.py uses --source-dir (four exact local archives:
  rabbit_payday_frames.zip, Penguin-salary-plush-frames.zip,
  pig-salary-png-poses.zip and SunWidget-Pig-Depth-Layers.zip) and --output-dir.
  Restores complete independently authored animal bodies, independently
  composites a fixed external dish, one coin and post-deposit sparkle prop,
  and writes ordinary/transparent pairs and evidence. It does not draw new
  bodies or make extra body poses out of prop-only slots. Both stories are
  one-shot 2s; no GIF rewind, no native qualification. The individual frame
  and source archive SHA records remain in review JSON, not a build input.

- penguin_anticipate_clock.py takes --source (corrected original nine-pose character sheet), --fixed-evidence (approved empty desk/clock and room), --output. Each complete independent source pose is registered at the same scale and near-foot contact; never moves separate feet/wings. Fixed furniture, two-second subtle look at clock loop, three review previews with one palette each. No native qualification.
