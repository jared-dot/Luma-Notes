# Luna Notes v1.0.8 (+16) — Approved Changes and Verification

This archive contains the complete Flutter/Android source and is based on the v1.0.7+15 source. It preserves the existing bottom editing toolbar, five 3D pen tools, color wheel, frosted-glass styling, current document format, Nextcloud integration, and Creative Board features.

## Implemented in this source

- Connected Undo/Redo header pill on Notes and Creative Board. The pill hides during Scroll/View.
- Notes three-dot menu: Page Manager, Scroll/View, Previous/Next plus current/total page count, Add Page and Remove Page. The old bottom page-navigation pill is not displayed; the duplicate Add Page action was removed from the bottom insert menu. A removal confirmation, last-page safeguard, and restore-last-removed-page action remain.
- Creative Board Scroll/View in three-dot menu, hiding its editing toolbar while retaining header controls.
- Phone and tablet use the same contextual bottom editing toolbar. Phone duplicate sidebar trigger removed; Creative Board phone minimap moved clear of the bottom controls.
- Selected attachment and lasso-ink actions in Notes: Copy, Lock/Unlock, Delete. Locked objects persist. Selected Creative Board cards: Copy, Lock/Unlock, Delete alongside previous actions; card locks persist in board data; long-press a locked card to offer Unlock. Notes attachments offer long-press Unlock.
- Floating Paste + X control with repeated pasting for Notes attachments/ink and existing Creative Board objects. Creative Board nested-board cards keep Copy-as-Link behavior.
- Easy Writing Pad: magnified independent writing surface with vector coordinates and stylus pressure recorded into the note at a page anchor, a simple horizontal auto-advance and page-position movement buttons. Drawing through the dialog is shielded from underlying native ink. This is an initial implementation, **not full Samsung Notes feature parity**: there is no live magnified rendering of the existing document content beneath the pad or native wet-ink preview inside the pad.
- Whole-scene rendering first-pass LOD: visible-region text/attachment culling, cached vector-stroke bounds, high-zoom vector ink instead of lower-resolution stroke bitmaps, reduced-detail Creative Board content and zoom-tier image decoding, fewer board raster tile builds when too distant/near.
- Existing 60% responsive five-pen selector and previous performance/highlighter fixes retained.
- Header title ellipsis and editor typing-caret protection below the translucent top header preserved and expanded.
- Tablet Page Manager uses a one-column side gallery; phone uses a centered gallery.

## Verification and remaining risks

`python3 tools/preflight.py` runs without Flutter. The ZIP also needs to pass `unzip -t` or zipfile CRC validation.

**Not verified in this environment**: `flutter analyze`, `flutter test`, Android GitHub Actions APK build, S Pen input on actual phone/tablet, frame-rate improvements, device-specific popup positioning, and sync behavior.

### Known limitations / follow-up test targets

- Easy Writing Pad is a preliminary page-anchored vector writing surface, not yet a faithful copy of Samsung Notes' magnified document viewport and auto-advance behavior.
- Zoom-dependent LOD has a first pass for all key content categories, but benchmarked native handwriting/raster-width parity and flawless frame pacing are not guaranteed.
- Verify lock and long-press interactions, page navigation/undo, stylus palm rejection in popup UI, long titles, narrow portrait layouts, and large boards before public release.
