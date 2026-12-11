# Luna Spatial Editor — v1.0.4+5 (experimental renderer replacement)

Baseline: v104-refinement/Notes-source.zip. This revision replaces Quill's visual page renderer in the active editor and in ReadPage (thumbnails and image/PDF export). Quill is retained as a rich-text Delta model and formatting/history controller, not as a visible editor. Backwards compatibility is not a release requirement. Keep a backup of existing notes before testing; do not assume that older notes will render identically.

## Implemented in source

- `lib/spatial_editor.dart`: measured attachment frames, rectangle subtraction for each text row, collision-free placement, rich-text TextPainter fragments, caret hit-testing and selection painting, an EditableText bridge for keyboard/IME input. Standalone attachment anchor paragraphs are suppressed visually.
- `lib/editor.dart`: shared spatial renderer for active and read-only pages, actual attachment rectangle coordinates used for drag origins, `spatialY` persisted in attachment geometry and undo/redo snapshots, position updates while dragging/resizing, existing cross-page transfer actions connected to spatial coordinates.
- `lib/attachment_layout.dart`: retain legacy free Y coordinate if present during normalizing.
- Native ink, PDF, saving/sync, and existing UI are carried forward from the previous refinement. No additional native optimizations claimed here. Existing per-mode undo behavior retained rather than a new global chronological history.
- `test/spatial_editor_test.dart`: source tests for rectangle slots, placement, text reflow, hidden anchors and IME bridge. Existing regression tests remain in the archive.

## Verification and remaining limitations

The Flutter SDK and Android toolchain are not available in the working environment. Compilation and all Flutter tests are unverified. ZIP structure is checked separately. This is a first implementation, not a production-ready editor.

The geometry used for exclusion includes attachment controls/padding and rotated bounds, not only visible image pixels. Collision resolution may move an object to a nearby available gap. Rendering can extend the current page; automatic creation of subsequent pages is not implemented. The keyboard bridge and custom selection do not yet guarantee native selection handles, rich clipboard round-tripping, accessibility, bidi/complex-script shaping across fragments, correct IME candidate position, every Quill formatting feature, or keyboard scrolling behavior. The existing clipboard menu supports plain copy/cut/paste and explicit table paste. Checklists are rendered as markers, not a new interactive checklist implementation. Verify formatting, keyboard selection, existing table/audio/image controls, PDF sizing, sync and ink alignment before relying on this build. Layout caches selection-only paint changes, but full text layout can still run during dragging and typing; benchmark on real devices.

## Suggested validation order

1. Run flutter analyze and flutter test via existing workflow, then build the signed APK.
2. Create a new note, type a long paragraph, insert a small image, move it left/right/middle, resize and delete. Text should use free space and return to full width below.
3. Place a second image/table/audio element on the same row and verify no overlapping measured frames. Rotate and move between pages. Undo/redo, close and reopen.
4. Draw over text and attachments in pen mode. Check alignment at multiple zoom levels, pressure, eraser, palm rejection and lasso.
5. Verify keyboard composition, newlines, formatting, long-press selection and clipboard, large notes, thumbnails and PDF/PNG export. Test Nextcloud sync only after backing up notes.

No package ID, signing or version-code changes.
