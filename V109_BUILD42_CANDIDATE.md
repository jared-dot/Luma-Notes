# Build 42 candidate — validation incomplete

Base: v1.0.9+41. This source is a partial implementation of the requested rendering/history refactor, not a verified production release. No application feature was deliberately disabled to avoid a failing test.

## Changes
- Native dirty-region accumulation uses clipped bounds of changed confirmed/predicted strokes, removed strokes, and an explicit full reconstruction path. Native and Dart transaction phases track capture, commit, raster acknowledgment and cancellation; configuration changes cancel stale native previews. Flutter raster completion is not a physical display presentation fence. A two-second timeout prevents indefinitely retained overlays.
- Appended ink is recorded as a bounded, shared world-space picture over existing cached parent and child textures. Destructive edits use dirty holes. Cache memory budget adapts to physical screen dimensions (32–96 MiB); delta pictures have a separate 8 MiB limit and up to 32 entries per preview. GPU baking no longer awaits disk PNG persistence. Board bins are reused when their quantized coverage is unchanged.
- Notes routes more ordinary/native stroke, erase, lasso and attachment operations into DocumentTimeline; Easy Writing Pad eraser cancellation restores prior ink. This is not a complete per-document history conversion for Creative Board or Quill.
- Four new Flutter regression tests cover transaction sequencing, metadata preservation, cache memory budgets and parent/child preview compositing. The standalone Kotlin dirty-region geometry test contains seven assertions.

## Remaining acceptance gaps
- Actual Android compositor presentation acknowledgment, correct front-buffer reconstruction across driver behavior, native/Flutter brush parity, and absence of visual artifacts are unverified. Raster timing acknowledgment is weaker than a hardware present fence. Some viewport cancellation is mediated by region configuration; simultaneous pinch during native stroke is not fully implemented.
- Uncached regions and destructive edits can still invoke vector fallback during navigation. Spatial bins can rebuild on grid changes. Some allocations, content hashing and rendering work remain on the UI thread. Delta retention is bounded; retired pictures are released with preview eviction, not necessarily at the first successful replacement bake. Highlighter uses its existing separate path in Creative Board. Sustained 120 Hz is not verified.
- Creative Board still uses workspace history, Quill retains internal history, and all editing paths have not been proven to commit exactly one per-document transaction.
- Existing sync, document models, signing, native build preparation and shared toolbar source are unchanged. No migration or data reset is prescribed.

## Validation
Executed: `python tools/preflight.py` (passed); `python tools/check_easy_writing_pad.py` (7 passed); standalone Kotlin `NativeDirtyRegionTest` (7 passed). Flutter SDK not available; SDK download blocked by DNS. `flutter analyze` and `flutter test` fail to start (command not found). No APK compilation or device validation was performed. The four new Flutter tests and existing suite remain unexecuted on this candidate. Keep Build 41 for rollback; do not treat this candidate as CI-green.

Standalone Kotlin command:

```sh
kotlinc tool/native/NativeDirtyRegion.kt tools/native_tests/NativeDirtyRegionTest.kt -include-runtime -d /tmp/native_dirty42.jar
java -jar /tmp/native_dirty42.jar
```
