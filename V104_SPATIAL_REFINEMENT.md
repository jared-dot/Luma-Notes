# Notes 1.0.4+5 — spatial attachment refinement (partial)

Baseline: the fixed 53-file source archive, including the Quill history compatibility hotfix. Version, package, signing and build workflow are unchanged. This is a development build, not a claim that the approved refinement is complete.

## Source changes

- Consecutive standalone image, table and audio anchors are grouped in a spatial attachment band. Real child widgets are measured and positioned using their widths/heights, including rotated frame bounds and the real height of table content. Attachments that cannot fit alongside each other move lower. Horizontal drag preview participates in the same packing algorithm; a vertical drag keeps the old visual translation preview until drop. Dropping beside another attachment attempts to join its anchor band. There is no new on-disk format; existing `x`, `w`, `h`, `y` and angle properties and Quill anchors remain the source of truth. Existing attachment transactions and geometry history are retained. Read-only page rendering uses the same packing algorithm.
- Band membership refreshes when typing splits or joins adjacent anchor blocks. Layout lookup is cached per page/delta. Text-only edit events avoid unnecessary attachment scans.
- Touch input is excluded from the pinch tracker during an active stylus/native stroke. Duplicate stationary input samples are skipped in the Flutter fallback and Android native sample capture, preserving pressure changes. Native wet-ink rendering, brush selection and prediction stay in place.
- Idle save defers during pinch gestures; text edits and drag updates refresh the existing sync-idle timestamp. Image-cache results from an earlier memory-pressure generation are not reinserted into the cleared cache.

## Still outstanding

- Actual word-by-word rich-text wrapping around an attachment and full arbitrary page-coordinate element placement are NOT implemented. Flutter Quill still lays out text paragraphs and attachment anchor bands as separate blocks. Text above/below a band continues to occupy full width. Separate Quill paragraphs are not merged or replaced. The spatial band is a smaller compatible change, not the approved general-purpose text flow engine.
- The current notebook supports images, tables and audio; this change does not add a standalone text-box feature. The creative board is unchanged.
- Full palm rejection, native latency/pressure/eraser/lasso tuning, frame timing, large-document performance and fully asynchronous explicit saves are not validated or comprehensively changed. Existing lazy page rendering and background idle-save behavior remain.
- No Android APK was compiled or installed. The execution environment does not have Flutter or Dart, and external package download was unavailable. The included tests must run in CI. No device-level performance claims are made.

## Validation checklist

1. Run `flutter analyze`, `flutter test`, and the usual Android build workflow.
2. In a new note, insert two images and shrink them to fit together; move left/right, enlarge one until it must move below, then shrink again. Verify both remain selectable and no committed frames overlap.
3. Repeat with an editable table and an audio attachment. Add rows or long text to a table and verify the band responds to measured height.
4. Drag a separate attachment beside a band, move it to another page, undo/redo, delete, reopen, and verify the same layout. Type text between two anchors and verify bands separate without losing formatting.
5. Compare editor, page thumbnail, PNG/PDF export and cloud reopen. Test existing legacy notes with attachments and rotated images. Back up important notes before installing a development build.
6. On a stylus device, check stationary dots, pressure changes, slow curves, fast strokes, palm during a stylus stroke, pinch after a stroke, eraser, highlighter and lasso. Compare frame timings on a large note with the previous build; no measured gain is claimed yet.
