# Notes 1.0.9+43 — Build 42 architecture follow-up

This is an unverified candidate, not a certified final release. The original Build 42 candidate is the base. Increment the Android version code so the APK can update an installed Build 42 candidate without changing signing.

## Changes

- Creative Board uses per-board chronological transaction stacks, storing append commands for strokes and guarded changed-record patches for other mutations. Cancelled provisional edits restore their original workspace; camera-only changes do not invalidate the world index or create history entries. Selection rotation replaces immutable stroke data instead of modifying immutable lists.
- Editor-owned Quill controllers delegate Undo/Redo and availability to the existing document timeline. Their internal history recording is suppressed. Standalone Quill controllers retain normal local history.
- Board world-space cell membership is retained across camera movement and revisited zoom levels, with intersecting append invalidation. Notes keeps up to four previously used tile grids and extends each on append. The board preview scene survives content index replacement, with affected regions invalidated rather than discarding the whole scene. Stable board append avoids rehashing every old card.
- Cache misses retain recorded fallback geometry to avoid repeatedly generating the same vectors; deferred GPU baking and queued disk persistence from Build 42 are preserved.
- Shared Dart/Kotlin pressure normalization, width, pencil width, and highlighter alpha formulas. Native input uses the hardware-reported pressure range when available. Primitive sample buffer grows without truncating long strokes; confirmed samples only are persisted. Reuse native and Dart paint/path/graphite scratch buffers. Native highlighter damage covers the old and new tail, not the full clip; full reconstruction still redraws the path. Multi-finger input cancels native capture (the existing consumed gesture is not replayed to Flutter).
- Preserve all original tests. Add six Flutter tests for per-board history, redo invalidation, cross-board conflict safety, world-cell cache invalidation, Quill transaction delegation and shared brush scalar fixtures. Add standalone Kotlin scalar/sample-buffer tests.

## Actual validation

- Python source preflight: PASS.
- All seven static Easy Writing Pad integration checks: PASS.
- NativeDirtyRegion standalone Kotlin assertions: 7 PASS.
- NativeBrushMath and 20,000-sample buffer standalone Kotlin assertions: 10 PASS.
- Flutter SDK unavailable; download host DNS resolution failed. Flutter analyze/test and Android compilation are NOT verified. No physical-device test executed.

## Remaining limitations

- Native handoff still relies on Flutter raster completion, not a confirmed Android display-present fence. Pixel-exact native/Flutter geometry, highlighter blending with underlying paper/ink, long-stroke display behavior and 120 Hz performance require device validation.
- Newly encountered or invalidated tile regions may still record synchronous vector fallback pictures to avoid temporarily missing content. New LOD grids and destructive edits can still rebuild membership; board transformations still need a retained transform-only path for all operations. Some hot-path allocations remain (including input snapshots and new cache misses). This does not claim zero synchronous fallback, zero allocations or a full physical presentation handoff.
- History is per document/editor session. Cross-board inverse patches refuse stale revisions, and explicit page restore remains a separate action. All editing permutations, cancellation and text grouping still need full Flutter/integration tests. Do not treat the six added tests as passed until executed.

The sync protocol, document schema, original signing certificate and Android build preparation script have not been changed. No YAML changes needed for the existing workflow. Retain the prior source as rollback.
