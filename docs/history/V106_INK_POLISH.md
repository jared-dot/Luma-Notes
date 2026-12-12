# Luna Notes v1.0.6+8 — Ink handoff and undo/redo polish

The v1.0.6 source archive now includes additional rendering and navigation changes requested after the original v1.0.6 packaging.

## Ink handoff

- Keep at least 8 newer strokes in cached Flutter vector pictures while background rasterization processes older 8-stroke batches. This delays conversion of fresh ink without increasing raster work during the stylus gesture.
- Rasterize bounded tiles at display-appropriate pixel density instead of scaling all tiles down to satisfy a hypothetical full-page bitmap allocation. The existing 16 MiB total tile cache, 4,096 px tile-side restrictions, asynchronous Android worker, and vector fallback remain.
- Apply high-quality sampling for cached tiles.
- Align native pencil cache rendering with Flutter's pressure-dependent width, opacity, and grain rules (previous native pencil worker used a constant full-width base stroke).
- Apply a small, consistent dry-stroke weight correction for native Android wet-ink pressure pens (pen/fountain only), including Flutter replay and cached Android rasterization, to reduce visible thinning at the native wet-to-dry handoff. The same correction is used for native Creative Board ink capture.

## History navigation

- On Notes undo/redo, compare the outgoing/incoming document frames to identify the page and last affected handwriting point, attachment, or approximate text position. Restore that page and scroll toward the change only when it is outside the visible safe area. This avoids an unnecessary viewport jump if the edit is already visible.
- Creative Board undo/redo now follows affected ink cards or changed objects, including changes on a different board, and centers the board camera on the item.
- Undo/redo content and serialization formats remain the same; focus metadata is derived on demand, not written to notes.

## Testing notes and limitations

- This is a source-level refinement. Android, Windows and Flutter SDK tooling were not available in this container, so **no compilation, automated Flutter test execution, or on-device visual comparison has been completed**.
- Samsung Notes has its own renderer and hardware integrations; identical line fidelity/latency cannot be claimed. The new wet/dry width correction is a modest initial approximation and should be compared on the actual tablet (especially pen vs fountain pen and different pressures).
- Larger tile density may increase background worker time for older strokes, but tiles remain under the same 16 MiB cap and background processing is deferred while drawing. If it exceeds the cache budget, older strokes remain vector, not flattened at a visibly low resolution.
- Native wet strokes may use an AndroidX stock brush whose pressure profile is not perfectly matched by Flutter's dry path. Additional per-device calibration would require profiling the strokes on hardware.
- Flutter history focus uses real stroke coordinates; for rich text its fallback is approximate until an actual rendered caret position can be measured.

Existing v1.0.6 status and limitations remain applicable. This revision keeps the public version v1.0.6 but increments the Android build number to +8, allowing an update over the earlier +7 build.
