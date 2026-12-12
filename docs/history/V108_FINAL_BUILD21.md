# 1.0.8+21 — final-source candidate, passes 9–12

## Pass 9: CI diagnosis
Provided Build 20 GitHub Actions log: Flutter analyze completed with 12 nonfatal warnings/infos; 115 tests passed, 1 failed. `test/easy_writing_pad_test.dart:79` expected 32 but received 22. Finger pan (25,3) at 2.5x moves target (-10,-1.2); right button adds (32,0). Corrected assertions independently test pan, stylus not moving the target, button movement and cumulative result. No tests skipped or disabled.

## Pass 10: shared vector path retention
Both editors use the same bounded LRU highlighter path cache (256 paths / 64,000 samples per editor). Completed path geometry is reused without explicit raster switching; original grouping/blend rules and pressure data remain. Oversized paths bypass retention. Clear caches on existing invalidation and memory pressure paths. Notes culls offscreen highlighters before renderer allocation. Board keys include geometry hash and rect; it still hashes visible samples, and group paths are still assembled on repaint. Existing lazy pages and projected card LOD remain; no new all-element LOD engine.

## Pass 11: live ink overhead
Remove unused recursive picture compaction in both editors, preserving flat vector chunks. Reuse board wet/dry pressure-segment routine; parse stored board pressure values once per cache miss. Notes lazily allocates brush-specific paints/nib geometry. No native Kotlin changes, no pen width/schema changes, no UI changes. Full cross-editor brush geometry parity remains outstanding (notably pencil/fountain/native).

## Pass 12: validation
Version, About and static checks updated to 1.0.8+21. Added two cache regressions covering LRU, sample budget, oversized paths and clear. Three obvious nonfatal analyzer warnings addressed. Existing tests preserved. Source preflight and Easy Writing Pad static integration audit pass; ZIP integrity and local import checks pass. Flutter/Dart not installed and SDK download unavailable; new analyzer, Flutter tests (118 expected), Android APK and on-device tests not executed. Do not label release verified until CI passes and pen-up/FPS checks are done on device. Signing certificate and Android preparation scripts unchanged.
