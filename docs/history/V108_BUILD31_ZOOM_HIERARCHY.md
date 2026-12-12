# Build 31 — pinch-to-zoom rendering stabilization

Baseline: Build 30. User confirmed import/recovery after a manual reset and seamless tile edges. This update does not change the Nextcloud protocol or document recovery/import behavior. A manual reset is not proof that the original sync corruption cause is fixed.

## Changes
- Shared power-of-two world tiles, from 16 to 2048 logical units, with typical core size at most 512 physical pixels. Large zoom-outs coarsen the grid after a 40% scale reduction; zoom-in refinement waits for the existing 200 ms idle latch.
- In-memory parent/child preview reuse is restricted to the same scene content/style snapshot. Existing cached images are borrowed, not duplicated. Missing regions use canonical vector fallback, with disjoint clips when possible. Existing exact disk-cache keys and guard-pixel compositing are preserved.
- Scene tokens change on content mutations, theme/density changes, and board image/index changes. Incremental edits retain existing exact tile caching. Preview metadata is bounded to 512 entries per scene and removed on image disposal.
- Tile admission checks protect visible resident images from unnecessary replacement when the shared 64 MiB budget is full. Prefetch avoids redundant post-frame callbacks.
- Both Notes and Creative Board use the hierarchy. Board camera-only gestures retain the spatial index and mark interaction to defer baking.
- Performance diagnostics add hierarchy preview counts and frame spans for matched zoom-in/zoom-out frame timestamps. The engine timestamp match may be unavailable on some devices; unmatched frames are not classified.

## Validation and limits
- Source preflight, Easy Writing Pad static checks, Python syntax, Dart delimiter checks, ZIP integrity and baseline preservation checks run locally. Four focused Flutter regression tests added; they have not been executed.
- Flutter/Dart and Android SDK unavailable locally. Full CI analysis/tests/APK build and physical-device testing remain required. No measured Build 31 frame rate or stylus latency is claimed.
- Hierarchy reuse is session-local; cold or evicted regions can still require vector rendering and async tile generation. During navigation, reused previews may temporarily be softer than the target resolution. No guarantee of zero dropped frames.
- Highlighters and other separate layers retain their Build 30 rendering paths. No intentional UI, signing, native ink, sync or file format changes.
