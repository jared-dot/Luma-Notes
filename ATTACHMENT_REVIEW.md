# v1.0.4 — attachment flow and clipboard review

Base: audited-build-fix v1.0.4+5. Native Android ink, PDF renderer, sync engine, package identity, signing resources and existing tests retained.

## Changes in this source
- Replace one-pixel floating anchors with layout-aware inline blocks. Reserve projected rotated bounds; text following the object starts below that block. Dragging along the page reorders the block at a paragraph boundary; the horizontal alignment remains adjustable. Legacy free-position coordinates are converted to flow placement when opened.
- Cross-page transfers move the anchor and content record together, with validation before applying changes, rollback on errors and attachment transaction undo/redo when the relevant snapshots still match. Drag onto another visible page or to the top/bottom viewport edge; alternatively select the object and choose Move attachment to page in the editor menu (also available in the table menu).
- Shared insert, remove, duplicate and move operations for images, tables and audio. Preserve attachment bytes and IDs during moves. New IDs for duplicates. Use raw-pointer ownership of transformation handles and update the affected object's geometry notifier during movement. Suppress parent keyboard focus for attachment selection and transformations; table cells keep their separate editable focus.
- Read-only page and export previews use the same attachment block layout. The original media data is unchanged.
- Android clipboard reads HTML and plain text; HTML tables and rectangular TSV become standard Luna tables. Cell text, common inline styles, cell colors, alignment and mixed styled runs are retained where provided in the clipboard. Editing a cell adjusts formatting ranges. Table row/column operations preserve cell-style positions. Import guard: up to 200 rows, 50 columns and 2 MiB clipboard text/HTML. No new foreign table widget. The html package was already a resolved transitive dependency of the pinned Quill version; it is now explicitly declared.

## Known boundaries
- This is full-width block avoidance (text above/below), not tight left/right text wrapping. Quill cannot natively flow individual lines around arbitrary floating shapes. Moving vertically snaps to paragraph boundaries; it is not arbitrary free-coordinate placement. Old free-position objects may change vertical placement to avoid collisions.
- A large attachment/table is not automatically split across pages. Cross-page drag, scrolling and rotated hit testing are device-test requirements. Use the explicit page transfer menu if dragging is difficult.
- Clipboard fidelity depends on the supplied payload. Common inline HTML styling is supported; external CSS, exact column widths, merged cells (expanded to ordinary grid cells), formulas and embedded media inside cells are not preserved exactly. Surrounding non-table HTML in a mixed table paste is imported as plain text. TSV has no formatting metadata. Existing normal non-table paste is left to Quill.
- The attachment transaction history is not a unified chronological undo stack for text, ink and objects. Transaction undo is guarded against replacing later unrelated edits; those edits may need undoing first. Full auto-pagination, tight wrap and whole-document undo remain larger editor changes.
- No new remote deletion or sync format changes. Cross-device testing remains necessary. Back up the current PDF and annotations before testing.

## Verification performed locally
- Dart lexical delimiter checks across all source and test files; not Dart type checking.
- Python build script syntax, generated Android scaffold, XML and Kotlin PSI syntax checks (not Android API type checking).
- Six new Flutter test cases covering flow insertion/removal, rotated dimensions and following-text layout, clipboard formatting, TSV and merged-cell normalization. Existing tests kept. Flutter/Android SDK unavailable locally; none of the new tests or APK compilation has been executed here.
