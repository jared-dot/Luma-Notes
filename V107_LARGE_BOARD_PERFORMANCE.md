# v1.0.7+13 — Full-bleed editors & midrange performance

## UI
- Board canvas extends to every screen edge behind floating toolbars and Android system bars.
- Shared `LunaGlassEdge(height:155)` fades ONLY top header, as in Notes.
- Removed the bottom `LunaGlassEdge` from Notes. No changes to bottom controls or the 3D pen selector.
- Headers and tools use `NativeInkUiShield` to keep S Pen pointer interactions safe.

## Rendering and memory
- `CreativeBoardData.visible` indexed visibility scan: linear for flat boards, bounded by ancestor depth for nested groups. No stale memo across edits.
- Indexed visible connections, with viewport-edge clipping preserved.
- Batched dot grid, adaptive dot separation for GPU-friendly midrange rendering.
- Low-zoom LOD for cards and editable vector ink strokes. Full detail at higher zoom and in export; document data unchanged.
- Native raster tile budget reduced to 12 MiB and 2x density. Worker only scheduled after panning settles (320ms).
- Image thumbnails capped at 800px and decoded-image cache bounded to 32 MiB. Three images decoded before each UI refresh.
- Viewport-bounded snap checks and lazy shot-list rows.

## Regression verification
Run `python3 tools/preflight.py`, `flutter analyze`, and `flutter test` in your normal build workflow; verify S Pen UI taps/drawing/eraser, lasso & selection controls, links, save/reopen, and a dense board with 200+ cards and ink.

Not a measured frame-rate benchmark; performance has not been validated on physical hardware in this environment.
