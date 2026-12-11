# Build 20 — additional four-pass optimization
1. Shared live ink: avoid recursively nested picture prefixes in both editors; retain flat vector chunks. Board dot preview respects pressure and new pressure strings retain full precision.
2. Rendering: cache immutable brush properties per Notes renderer; reuse padded board viewport and skip connector indexes on boards without edges.
3. Board overhead: root-only visibility fast path, reuse minimap visibility and paint objects. Existing vector and card LOD retained.
4. Static preflight and Easy Writing Pad integration audit. Flutter/device checks remain pending.
Tradeoff: flat chunks increase picture count for exceptionally long individual strokes; no measured FPS claim. Board still uses its own brush geometry, so full pencil/fountain/native parity remains outstanding. No format schema or UI changes.
