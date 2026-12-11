# Notes v1.0.7+14 — unified toolbar, compact pens and highlighter

This remains **version 1.0.7**, with Android build code **14** (updates +13).

- **Same phone-style editing toolbar on tablets:** Remove separate tablet top editing toolbar from Notes and Creative Board; preserve their original existing icons, commands and context-sensitive selection / pen controls in one bottom position.
- **Scroll / View:** Hide editing controls, pen selector and selection bars on both devices while Scroll / View is selected; keep top navigation, and keep Notes page next/previous/selection controls. Header Scroll / View action restores the previous mode.
- **Shared 3D selector, 60%:** Keep all five original 3D instruments and the color wheel/back arrow, with the artwork, rounded glass background and height scaled proportionally to 60% of available screen width, capped on tablets. The separate configuration popups remain usable.
- **Highlighter:** Default to yellow (`#FFEB3B`) for new presets, upgrade legacy black/white default presets without replacing other custom colors. Render highlights below typing, PDF annotations/objects and regular ink on Notes pages. Render saved board highlight strokes behind other objects, links and ink; merge strokes by matching settings into single paths to avoid alpha stacking. Saved highlight strokes stay vector/editable and native foreground caches exclude them.
- **Dense drawing performance:** Batch graphite specks into a few draw operations in Flutter and cap Android's native graphite grain workload per sample. Incrementally record and compact long live pen segments into retained pictures, including the Creative Board's live drawing layer. No source points are discarded.
- **Previous v1.0.7 functionality retained:** S Pen UI hit-test shields, finger drawing preference, Area eraser, repeated board Paste and nested-board Copy as Link, sync, navigation and AMOLED theme fixes, large-board visibility optimizations and full-bleed editor background.

**Verification:** `python3 tools/preflight.py` passes, with a Dart delimiter scan and ZIP CRC check. Flutter analyzer, Flutter widget tests, and physical S Pen/frame-time measurements are **not** available in this environment. This is source for testing, not a measured performance claim or guaranteed APK build.
