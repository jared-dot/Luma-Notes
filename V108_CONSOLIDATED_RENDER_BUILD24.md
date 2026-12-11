# Notes 1.0.8+24 — consolidated rendering update

## Scope
This candidate starts from Build 23, retains the native front-buffer preview and motion prediction, and addresses settled-content replay. Original document, sync, signing and UI configurations are unchanged. Cached pixels are disposable, never authoritative saved ink.

### Settled content and LOD
- `lib/settled_tiles.dart`: shared asynchronous `Picture.toImage` pixel-tile cache, quantized physical resolution, 768-pixel edge cap, 64 MiB estimated resident image-handle budget, LRU, one image job at a time, interaction deferral, frame-timing backoff, and stale-result disposal. Engine-owned display-list/GPU allocations are not included in the budget.
- Dense pages (24 strokes or an individual 512-sample stroke) retain spatial bins, update append-only bins incrementally, and reuse rendered tiles. A compatible append is displayed over the existing image immediately and merged when idle. Erasing, undo, transformed strokes and reorderings fall back to the canonical vector painter. Rendering does not apply a new pen-up width multiplier.
- Dense mixed-content boards use ordered ordinary-content tiles, including text/card/image content and ink. Highlighter blending, containers and connectors remain in the original background pass. Selection/connect/lasso uses the original ordered painter. Board point arrays are immutable and have cached signatures; saved serialization is unchanged.
- The cache uses Flutter's rendering infrastructure, not a new native C++ compositor. Tile generation is asynchronous but can still consume raster resources; no claim of isolated GPU work or a guaranteed frame rate is made.

### Native stylus
- Retain Build 23 native front-buffer rendering and prediction at supported writing scales. Confirmed samples are now published in immutable 64-point blocks with a virtual predicted tail instead of copying all points each move. Only actual input is persisted. Board regular pen uses the shared modern brush path for new ink. Older calibrated strokes are not rewritten.
- The current native handoff still acknowledges the first Flutter frame, not a proven physical display fence. Pixel-perfect transitions and touch-to-photon latency remain device checks. Low-detail zoom, highlighter and Easy Writing Pad native support remain as in Build 23; highlighters deliberately retain their grouped blend path.

### Other document content
- Independent text and paper repaint boundaries; existing retained spatial text layout, image LOD, table rendering and paper/grid LOD remain.
- Actual native PDF page raster resolution now follows quantized zoom, with deferred updates and previous preview retention; older embedded PDF page images use the asynchronous attachment decode pool. This is page-resolution LOD, not a new PDF region-tile renderer.
- Thumbnail handwriting and text use overview LOD. Easy Writing Pad's source page requests precision ink, and its captures and settled tile jobs are kept apart where possible.
- Notes scrolling, pinching, ink and Board gesture paths defer new tile jobs, note layout and debounced saves during interaction. Existing background sync safeguards remain. Explicit save/close behavior is unchanged.
- Diagnostics report cache draws, incremental builds, memory estimate, failures, evictions, stale jobs and last dense-scene stroke/sample/tile count in addition to existing native and Flutter frame metrics.

## Validation performed in this environment
- Existing source preflight and Easy Writing Pad source-integration audit.
- Delimiter and relative-import checks on source, Python script syntax, ZIP integrity, version synchronization and signing file equality against Build 23.
- Extracted native immutable sample buffer and predicted-tail implementation compiled with Kotlin/JVM and tested across block boundaries and append isolation.
- Added Flutter unit tests for resolution tiers, append detection and immutable board sample serialization. Existing tests retained. Flutter SDK, Dart SDK, Android SDK and physical devices are unavailable; the new Flutter tests, full Android compilation, pixel comparison and device profiling have NOT been executed.

## Release gate / remaining limitations
The 120 Hz target is a frame budget of 8.33 ms, not a measured result. Explicit pixel caching, high-zoom fidelity and zero visible pen-up jumps require real-device verification. A completely native settled compositor, native highlighter/Easy Writing Pad, blend-aware highlighter textures, PDF region tiling, minimap/thumbnail image caching, full persistent board hit-test index and adaptive frosted-glass blur are not introduced here. Some old vector fallback paths are intentional to protect blending, edit correctness and export quality. Do not advertise guaranteed 120 FPS or zero dropped frames.
