# Notes 1.0.9+44 — recovery candidate

Based on the supplied Build 43 source archive. Android package and signing certificate are unchanged. All 16 reported items have source-level changes or mitigation paths; this is not a claim of completed device verification.

| Issue | Source change and remaining validation |
|---|---|
| 1 | Hold tile LOD during gestures, retain append-only fallback pictures and defer bake; cold/uncovered regions still require vector fallback. Profile dense pages/boards. |
| 2–3 | Native commit acknowledgement retry, pending-stroke reprojection, shared pressure/opacity changes. Highlighter live input uses Flutter compositing instead of an independent Android overlay. Raster timing is not a presentation fence. Validate all brushes and overlapping alpha on Android. |
| 4 | Easy Writing Pad relative default 3.2× (80% of 4×); test orientation/coordinate mapping. |
| 5 | Deterministic fine graphite grain and textured dots; check visual quality and frame time. |
| 6–7 | Selected-style caret height, adaptive pen UI contrast; test empty text and both themes. |
| 8 | Recover invalid/missing legacy board viewport; actual affected legacy file not supplied. |
| 9 | Independent adaptive color-picker overlay; check keyboard/rotation. |
| 10 | New photos flow with text, including page migration. Explicitly positioned/legacy photos remain floating until selected and switched to Move with text. Validate actual multi-page edits. |
| 11 | Android HTML clipboard with bounded exact Delta for Notes copies, list HTML parsing and compound history. Mixed objects across different notes and non-Android rich clipboard are not fully supported. |
| 12 | Isolated PDF import jobs, cancellation, size/page caps and bounded waits. Android document provider I/O cannot always be interrupted immediately. |
| 13 | Same-page caret dragging; cross-page dragging and edge scrolling require verification. |
| 14–16 | Floating library plus, Android Import PDF menu, Notes heading. |

Regression tests added for flow anchors, atomic splits, geometry, compound history and rich clipboard. Original source tests retained; version test updated.

Local checks passed: Python preflight, Easy Writing Pad static checks, Python syntax, Git whitespace check, standalone Kotlin brush math/sample buffer (10 assertions) and dirty region (7 assertions). Flutter SDK and Android SDK unavailable; analyzer, full Flutter tests, Android APK compilation, 120 Hz performance, pixel parity, device gestures and affected legacy board recovery are unverified. Do not publish until CI and device tests pass. No private signing bundle is included.

## CI hotfix — Build 44
Original CI: analyzer reported no errors, 207 Flutter tests passed, one clipboard round-trip failed on empty attributes; APK compilation not reached. The decoder now passes null for empty sanitized attributes, including external HTML text. The toolbar popup dismissal layer excludes the tray itself and closes when the tray is dragged; existing toolbar regression now checks actual hit targets and stationary color picker opening. The missing generated lint include and reported redundant imports/cast/null check are corrected. Existing tests retained. Build number stays 44 because the prior CI run produced no APK. Full CI must be rerun; native/device limitations above still apply.
