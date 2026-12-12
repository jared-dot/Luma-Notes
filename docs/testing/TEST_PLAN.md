# Before releasing v1.0.2

1. GitHub: analyzer, all Flutter tests, APK build and signing certificate verification. Install over v1.0.1 or prior v1.0.2 without uninstalling; verify data and credentials. Back up first.
2. Use disposable Nextcloud data. Upgrade all clients together. Test old inline notes and new attachment manifests. Open an unchanged file and inspect network activity. Edit one note, confirm only its manifest changes and identical blobs are not uploaded again. Verify on another device with empty cache.
3. Test slow/disconnected links, failures isolated to a single file, restart retries, true two-device conflicts and all three resolution options. Ensure newer edits are not overwritten. Delete a trashed note offline, reconnect, confirm root note removed and ledger retained. Test stale offline device. Server trash may retain copies. Remote attachment cleanup is intentionally not performed.
4. Test continuous and single-page edit, typing/ink, table/image reselection, drag handles, rotate, zoom and saved viewport on phone/tablet. Test scroll/view mode, keyboard, orientation, reorder/duplicate/delete/restore and thumbnails. Verify alignment across devices.
5. Import a large PDF (more than 20 pages), cancel midway, check memory and storage, annotate, sync across two devices, export. Validate images and media after restart.
6. Exercise Creative Boards: nested folders, links, groups, pen, lasso, cards, audio/video/files, templates, camera presets, lighting, printable shot list, PDF/PNG and independent sync. Verify old board conversion and links.
7. Verify local backup round trip, sorting, pinning, accent launcher variants, monochrome, theme, compact toolbars and sync popup on phone and tablet; test landscape and split-screen.
8. Known gaps in README must be reviewed rather than treated as tested successes. Automated test sources are included; none were run in the local environment.

## v1.0.2 display and gesture regression checks
- Phone and tablet: in both Continuous and Page by page, pinch from 100% down below 100% and back to 200%, then pan to each edge. Repeat in typing, handwriting and scroll/view modes. Canvas lock intentionally disables touch zoom. Verify that a two-finger gesture does not leave accidental ink or clear the redo history.
- Verify the three-dot menu contains view mode, Fit to page, Zoom in/out and Dark PDF pages; no persistent zoom row remains. Change modes and reopen a notebook to verify remembered zoom. Fit a tall PDF in portrait and landscape.
- Open an existing multi-page imported PDF, draw several strokes in quick succession, erase, undo, redo, and type: page image should not disappear or flash while editing. Confirm previously synced ink remains aligned and compare exported PDFs against originals.
- In dark mode verify header, toolbar, arrows, popup and ordinary default text are legible. PDF pages default to dark display; toggle Dark PDF pages off to restore original colors. Verify exports still use original colors and a view-only toggle does not create a document revision or re-upload PDF assets.
- Disconnect Tailscale/network during an upload. Verify a temporary DNS/transport error pauses sync and does not create a conflict or mark pending data synced. Reconnect and verify retry; manual sync should bypass connection cooldown. Verify genuine divergent edits still prompt for conflict resolution.
- Run `flutter analyze` and `flutter test` (including editor_display_test.dart) before APK generation; device tests above remain required.

### Header / board / stylus regression
- Check all library, note and board header circles in light/dark modes on phone and tablet. Verify same visible size and spacing, and sync tap / long press remain distinct.
- Open a board from Luna; verify one header and one Back button. Both Back and check save and return directly to Luna; repeat after opening a nested board. Create/rename/move a board folder from Luna and open its children; verify delete-with-contents uses the trash.
- In Select, Pen, Erase, Lasso and Connect modes, pinch in and out and pan with two fingers. Verify no unintended card move, ink, erasure, or connection; test after starting a drag. Check Fit board, Zoom in/out and Zoom to selection from the menu; check mouse wheel zoom and minimap.
- On Samsung Tab with S Pen, compare light/heavy ballpoint, fountain, calligraphy, pencil, and board pen strokes. Verify finger strokes stay uniform; toggle pressure sensitivity off, reopen, and verify persistence. Sync a pressure stroke and board to another device and compare display/export. Verify old ink and attachment/sync behavior remain unchanged.

## Consolidation regression pass
- Apply filmmaking template: only the root is listed in Creative Boards. Enter each child and return to parent; close/reopen and verify viewport. Save a custom template, delete its original source, apply it twice and verify different child IDs and independent content.
- Delete child card with content, confirm, check Recently deleted; restore from library and check card and connectors. Repeat using library deletion of root and folder; undo inside board. Permanently delete on one device, sync both and ensure no resurrection. Confirm unrelated referenced boards are retained. Test old orphan records and custom colors matching old presets.
- Change every accent in light/dark mode; confirm existing theme-linked cards and covers change and custom cards/ink/swatches do not. Check document revisions are not changed merely by accent selection.
- Use pinch gestures at page 1 and deep inside a long PDF, including near gaps, zoom in/out repeatedly and pan, switch modes and rotate. Check focal position and ink alignment. Delete first/middle/last page and restore.
- At phone, tablet portrait/landscape and split-screen sizes verify drawer circle matches main header, page manager actions fit, toolbar centered. Test stylus strokes and board eraser accuracy; compare frame reports using the same document and device before/after. Do not interpret frame span as FPS or pen latency.
- Simulate a missing local blob with a disposable library; verify remaining notes load, damaged file/index retained and sync/cleanup blocked. Recover from original backup. Verify a new one-page imported PDF is not discarded.
- Run all Flutter tests and analyze; compile signed APK. Test one phone and one tablet with disposable notes first, including offline edits, DNS outage, conflict and attachment synchronization.

## Follow-up zoom regression
- Open a 40+ page mixed notebook at its last page with remembered zoom >100%. Enter scroll/view and pinch in/out repeatedly around text in the middle of the screen. It must remain on the same document point (except at scroll boundaries). Repeat near gaps, first page and last page; pan with two fingers, then lift one finger; no jumps or accidental ink. Repeat with the typing keyboard showing, handwriting/stylus-only and page-by-page mode, and using menu zoom/fit. Switch modes and reopen. Verify page selection, deletion/reorder, all existing element editing, PDF/ink alignment, tablet orientation/sidebar and scroll/view gestures. Run viewport_zoom_test.dart and the full existing test suite on GitHub Actions.

## v1.0.3 additions
- Compare S Pen dots, rapid cursive, circles and long pencil strokes on blank and 41-page PDF notes at multiple zoom levels. Check that previous ink, undo/redo, erasers and lasso remain correct. Record native/Flutter counters and frame timings; do not treat them as measured tip latency.
- Write quickly while automatic sync is enabled. Confirm all strokes persist after close/reopen and app backgrounding. Confirm idle save does not freeze the next stroke.
- Insert a table of arbitrary rows/columns. Edit individual cells, check outer border and absence of extra header/giant cursor, add/delete rows at a middle position. Tap X and use text-mode undo to restore the embed. Test image/audio transform handles.
- Import audio, play, seek, pause, change playback speed, rotate and resize, close/reopen offline. Sync to second updated device and confirm playback. Change accent and check playback controls. Export a PDF with audio and verify its label is visible.
- Test browser authorization with Brave Custom Tabs, then simulate an interrupted connection after grant. Retry without granting access again after credentials received. Test manual fallback. Inspect stage-specific errors. Verify existing cloud credentials and deletion ledger remain intact.
- Check default paper/PDF dark colors and custom paper in both modes, on phone/tablet.

# v1.0.4 additions (not yet executed)

- Build 5 / 1.0.4 update on existing installation, About and signing identity. Backup first. Use disposable test notebooks.
- Phone and Tab S8 landscape/portrait: insert image with known aspect, select/deselect repeatedly, drag horizontal and vertical, resize from all three diagonal corners, side stretch, bottom stretch, rotate through 90/180/270 degrees. Confirm handles match direction, no keyboard or scroll, no flicker. Reopen and verify positioning; export and compare. Test rotated hit bounds and overlapping text explicitly (known incomplete).
- Table: tap each cell including empty cell space; keyboard should appear and cursor stays in cell. Tap each grid line and border; only selection controls. Drag every handle while keyboard is visible; keyboard must hide and stay hidden. Top-right floating menu should be separated from X and not alter table geometry. Try row and column changes, deletion and Quill undo.
- Audio: import an MP3 from the file picker; duration should appear when metadata is available, otherwise unknown until play. Play, seek, pause, speed, rotate, resize, reselect. Confirm no keyboard. Sync image/audio/table placement to upgraded second device and check export.
- Performance: reset diagnostics and record 600 samples for each screen separately (library scrolling, blank note writing, full page writing, page 41 of PDF notebook, large board, attachment manipulation). Record UI build and raster mean/p95, storage wall time, native/Flutter counters. Compare first and fifth minutes; no claim of 120 Hz until measured. Test pressure, highlighter overlaps, pencil texture, zoom and undo after caches build; memory-pressure fallback must preserve original ink.
- Worker save: write rapidly, pause briefly then write again; close or switch pages while an idle save is in flight; reopen and verify latest edits. Test concurrent sync, offline changes and backup. Stale staging records must not overwrite a newer revision. No per-stroke crash recovery guarantee.

## Revised v1.0.4 acceptance checks
1. Export a full backup before installing. Keep the older APK only for reference; do not downgrade after the local page manifest upgrade without a supported restore procedure.
2. Open the 41-page PDF notebook. Edit one page, wait for idle save, close and reopen. Verify all untouched pages and attachments match. Force-stop only after the save has completed and reopen. Confirm two-device sync, backup export and restore as copies still contain all pages.
3. On Tab S8, record diagnostics separately for the library, a blank page, a densely written page, a PDF notebook, and a populated board. Compare UI and raster percentiles using the same refresh rate, tools, zoom and workload. Write continuously for several pages; check for skipped marks and increasing lag. Native Ink equivalence is not an acceptance claim for this build.
4. Move, stretch, resize and rotate each attachment, including near paper edges. Check cancel, selection, keyboard suppression, X deletion and undo/redo. Try overlapping two floating objects. Verify existing inline text is not silently lost; full text wrapping remains unsupported.
5. Edit multiple table cells, insert/remove rows and columns, then undo and redo. Interleave text edits and object edits; confirm history does not unexpectedly alter unrelated content. Check grid-line selection vs cell focus.
6. Delete an attachment, save, undo before closing, then save and reopen. Verify restored media is playable/visible, and test Nextcloud independently. Confirm storage cleanup preserves all still-referenced pages and media.
7. Verify local and cloud records, settings, About, Creative Boards, login, paper/zoom behavior and phone/tablet portrait, landscape and split-screen regressions.

## Native ink revision (1.0.4+5)
- Build in GitHub Actions; ensure AndroidX Ink and motion prediction resolve and compile. Run existing tests plus native_ink_test.dart.
- Tab S8: open a disposable blank notebook, choose opaque ballpoint and enable Native Android ink under Stylus settings. Write fast cursive, short taps, dots, curves and long strokes. In diagnostics verify Jetpack Ink strokes and confirmed samples increase; compare predicted events and native errors. Zero predictions can be legitimate depending on device.
- Write several full pages and a 41-page PDF; repeat at different zooms, on later pages, in continuous and page-by-page view. Check accurate positioning, native-to-dry handoff, no duplicate or missing strokes. Compare UI/raster frame timing, save times and library scrolling before/after.
- Test rapid pen lifts, cancellation, palm contact, navigation, rotation, background/foreground, dialogs and toolbar hit testing. Compare native mode off/on. Verify highlighter, pencil, calligraphy, eraser, lasso, undo, export and Nextcloud round trip remain intact.
- Creative Board: write on zoomed and panned canvas, verify minimap excluded, undo and reopen. Test touch and stylus switching.
- Large notebook: edit one page, verify staged save and unchanged page file reuse, then exit and reopen. Test interrupted save recovery on disposable data.

## Native-first revision additions
- Import a 41-page PDF: verify import produces the original PDF blob once plus page descriptors, not 41 images. Scroll and zoom, switch dark mode, open page manager, export PDF and PNG, and reopen offline.
- Sync a new PDF notebook between two devices running this same build. Verify original PDF transfers once and annotation changes do not reupload it. Delete a page and restore it; delete all references and confirm the source is removed from the saved record. Never test new records on an older APK.
- Test fast handwriting, dots, loops and pen lifts on Tab S8 with all five freehand brushes, including translucent pens, at multiple zoom levels. Verify native-to-completed handoff, cached geometry, pencil texture, pressure, erasing, lasso, undo and export.
- Write several pages without leaving the editor. Compare UI and raster frame timing, native sample counts, memory and cache behavior against v1.0.3; use a release APK, not a debug build.
- Test native Creative Board ink while panning, zooming and moving/erasing cached strokes. Verify card cache eviction does not alter exported vector geometry.
- Test repeated attachment selection and resize, large images, app pause/resume, network loss and memory-pressure recovery.
- Four new Dart regression tests cover PDF descriptors, single-blob storage, orphan-source pruning and missing-source rejection. Run all Flutter tests and Android release compilation in GitHub Actions before device installation.

## Native-first audit additions
See V104_AUDIT.md for exact changes, local validation and the five device acceptance checks. New `audit_v104_test.dart` cases cover wire-manifest confirmation without attachment re-downloads, malformed PDF references, source checksum validation/atomic extraction, and non-invalidating upload hints. Run all existing and new tests; no test was removed or skipped. Native preview tiles and their peak/fallback counts must be measured on Tab S8.

## Attachment flow and clipboard regression (v1.0.4)
- In a 3-page note, insert image, audio and table between formatted paragraphs. Resize/stretch/rotate each applicable object at different zoom levels. Check that typed text above/below never overlaps the settled object, and that selection controls do not shift the document. Check rotated hit testing and export.
- Drag each object to the next visible page, previous visible page, or viewport edge. Also try More > Move attachment to page and the table menu. Check that the source anchor is gone, target has exactly one record, original bytes and cell formatting are retained. Undo and redo; test after text edits, page reorder, cancellation and reopening. Do not assume unified history.
- Tap image/audio body and each handle while keyboard is open. Keyboard should close; table cell taps should open it, table lines/handles/menu should close it. Verify bottom stretch doesn't scroll. Test in continuous and page-by-page modes, portrait and landscape, on Tab S8.
- Copy a styled HTML table from a browser/spreadsheet (bold, mixed spans, colors, alignment, multi-line content) and paste normally; try explicit Paste table for TSV. Verify same Luna controls as manually inserted table. Edit styled cells, insert/delete rows/columns, duplicate, move, save, reopen and sync across devices. Test large and merged-cell tables within documented limits; compare export to editor.
- Ensure native ink/PDF and Nextcloud regression suites still pass. Profile resize responsiveness on a busy page; measure UI/raster times and memory.

### Popup / header regression (approved UI revision)
- Test on narrow phone, tablet portrait, landscape, light/dark, keyboard shown/hidden. Verify no overflow or extra blank scroll in the main Style panel when adequate room exists; constrained screens can scroll as fallback.
- Font size button matches adjacent buttons; select 16 and another value, scroll list, reopen at selected size; verify grey pill, accent check, long-press for font family, and existing size options. Check no toolbar checklist duplication and checklist still formats text. Verify line spacing and color selections preserve selection and formatting.
- Open/close Sync, more, insert, pen, shape, table menu, notebook info, Style, font size, colors and Creative Board menus. Verify dismiss-outside, disabled actions, nested popups, appearance sliders and Reduce motion/transparency. Verify a single panel blur per route and no full-screen blur.
- Verify repeatable zoom in/out/fit stays open, displayed scale updates, view modes, page controls and export options remain functional. In continuous view and single-page mode check all header buttons and scroll, pinch and stylus interaction at the gradient edge.
- Verify white/black header fade on library/folders/trash, Settings, note and board. The overlay must not capture pointer input. Preserve existing navigation, header geometry, content and bottom toolbars apart from the redundant checklist.
- Run `flutter test test/popup_v104_test.dart` plus existing full suite. These tests are included but not executed in this environment.
- Tight side wrapping and automatic text flow across pages remain unimplemented; do not mark them verified. Block flow and cross-page attachment transfer are still available from the previous archive.

## v1.0.4 spatial attachment band refinement
- Run `flutter test test/spatial_attachment_band_test.dart` along with the full suite.
- See `docs/history/V104_SPATIAL_REFINEMENT.md` for the implementation scope, unresolved text wrapping, and manual acceptance checklist.

## v1.0.5 fixed-page and unified-history checks
- Run `flutter analyze` and `flutter test` (including `test/page_flow_v105_test.dart`); build signed release APK.
- Create a fresh note, type/paste enough styled text for several pages, confirm dimensions never grow; verify text and caret continue on the next sheet. Delete from earlier pages and confirm text pulls back and empty auto pages disappear without moving ink.
- Move, resize and delete small right/left objects; verify words flow next to them and below. Add multiple objects to a crowded sheet; verify overflow object moves to a continuation, and tall/rotated items fit. Check editable large tables and audio controls.
- Type, insert an image, draw a stroke, resize the image; undo and redo in both toolbar modes in reverse/forward chronological order, checking pagination is included in the same action.
- Test IME composition, text formatting, selection, cross-page Backspace and scrolling, manual page breaks, reopening, PDF/PNG output, sync between devices, and Tab S8 pen latency/palm rejection. All are pending device verification.

## v1.0.5 glass/desktop refinement
- Long press, drag both selection endpoints around attachments at multiple zoom levels; verify accent handles and menu never overlaps selection or IME; try copy/cut/paste/select all and empty page paste.
- Scroll content behind both translucent edges and floating centered controls in both themes; verify caret visibility and page navigation at low/high zoom. Select/deselect a table and confirm unchanged wrapping.
- Open/close phone library sidebar by button, backdrop tap, swipe left and Android back; verify reduce-motion setting.
- On Windows test window resizing, collapsing sidebar, switching notes, Ctrl shortcuts, mouse selection, right click and Ctrl+wheel zoom; confirm local save before switching. Native Android-only features remain unported.


## v1.0.7+15 manual regression tests (device-required)

- On both phone and tablet in portrait and landscape, confirm exactly one bottom editing tray; use Scroll/View and verify only header and Notes page navigation remain, then restore editing using header Scroll/View button.
- Check the five original 3D pen illustrations, wheel and back button at 60% responsive width and scaled height, S Pen and touch hit targets on narrow phones.
- Draw dense graphite in a long sequence, continue handwriting and pinch with two fingers; verify no zoom drift, lock-up or sample loss.
- Compare stroke thickness mid-draw and after lifting on native S Pen with pen and fountain, at low/high zoom and after reopen.
- Overlay same-color yellow highlighter lines; ensure overlap does not darken and that text, PDF letters and normal ink remain legible above highlights.
- Hold straight, rectangular, elliptical and polygonal shapes for 500 ms; test Flutter preview and native S Pen commit, cancel/restart mid-stroke, and undo/redo.
- Open a 40+ page note: verify real thumbnails, no modal overflow, drag reorder, duplicate, insert before/after, clear, delete and undo delete; ensure selected page and all saved content survive app restart/sync.
- Type near top after multiple zoom changes and keyboard show/hide; verify caret stays below translucent top header and page navigation remains reachable.

## v1.0.8+34 — mandatory list and Easy Writing Pad regression checklist

All three formatting modes (numbered, bullets, checklist) must pass the same
checks. A passing static check is not device verification.

- [ ] Toggle the list button on an empty page or empty line: `1.`, `•`, or an unchecked box appears immediately, without typing; the mode is active.
- [ ] Type text, then press Enter: a new marker appears immediately and numbering advances correctly. For a checked task, the new task is unchecked.
- [ ] Backspace at the beginning of an empty first or later list item: removes the marker, not the previous item. The private IME guard never appears in exported/saved text.
- [ ] Press Enter on an empty list item: exits the list per Build 33 behavior. Press Backspace on the resulting blank line: returns to the previous list item. Press Enter again: continues that list.
- [ ] Tap an existing numbered, bulleted, checked or unchecked item: its toolbar mode activates; tap a plain paragraph: the mode deactivates. Toggle an active checked or unchecked item off using the checklist button.
- [ ] Check two-digit numbers, mixed styles, empty lines, selection, undo/redo, saving, reopening, pagination, attachment wrapping and Android IME composition. Verify lists are not renumbered unexpectedly.
- [ ] Repeat with Samsung Keyboard, Gboard and a physical keyboard on phone and tablet.
- [ ] Open Easy Writing Pad: main page stays fit-to-width with scrolling only; pinch cannot zoom it. Verify actual fitted page scale and device DPR determine overview quality. Compare the same page with pad on/off on narrow phone, large tablet and landscape.
- [ ] Confirm handwriting, highlighter, PDF, images, text and tables remain legible; magnifier stays at fixed 4x with synchronized triangular resize handles and the existing area limit.
- [ ] Write dense graphite at low zoom and inside pad. Verify no flicker, unexpected recentering, broad cache invalidation, visible tile seams or persistent blur. Test rapid opening/closing and orientation changes; export performance report with build number.
- [ ] Close pad: normal zoom and Build 31 caching return; test Creative Board independently. Test save/reopen and Nextcloud on disposable notes without clearing app data.
- [ ] Run full `flutter analyze` and `flutter test` (including v108_build33_regression_test and v108_build34_regression_test), then signed release build. Do not skip failed tests.

## 1.0.9+35 regression checks (source changes, execution pending)

- [ ] Create a new notebook on a tablet; add handwriting, typed text, images, a text box and a table in the same region. Sync to a phone and verify the same relative positions, proportions and wrapping. Edit on the phone, then sync back. Repeat with an existing notebook whose stored `paperWidth` differs from 400. Confirm stored widths and ink coordinates are not rewritten. Legacy pages missing a width use a known width in that note or 400; verify manually if original geometry is unknown.
- [ ] Close a new untouched untitled note; it should disappear. Close an older blank note; it should be recoverable in Recently deleted. Repeat using system Back and with sync in flight. Confirm named blank notes, empty list markers, PDF pages, drawings, and attachments are retained. Confirm rapid last-second typing is saved before cleanup.
- [ ] Rename a note and board in the library grid and list layouts; verify cloud sync and title in editor. Open the Creative Board title popup and verify editable name, folder and timestamps in the existing glass popup style.
- [ ] Simulate one HTTP 423 followed by a successful PUT and a persistent lock. Confirm the same conditional revision headers and body are reused, no remote unlock or overwrite is attempted, the local note stays intact, and the status clears after successful verification. Confirm a changed ETag is still treated as a conflict/revision change.
- [ ] Open an untouched note: Continuous is the default. Switch explicitly to Page by page, close and reopen; the choice persists. Verify existing explicit preferences remain intact.
- [ ] On phone/tablet, verify all five original 3D pens appear to the left of the tools. Single tap selects; double tap opens pen/eraser settings; the color picker remains inside those settings only. Scroll the tool area horizontally, checking keyboard, Easy Writing Pad, canvas lock, lasso, shapes, insert tools, and board Select/Pan/Connect/Insert. Confirm a stylus can tap these controls.
- [ ] Undo/redo with the view zoomed in, including an edit already on screen, an edit off-screen horizontally/vertically, and another page. Preserve current zoom; do not recenter the orthogonal axis unnecessarily. Verify Creative Board does not recenter an already visible object.
- [ ] Repeat prior Build 34 list tests and Easy Writing Pad/LOD performance tests. No changes to the cache engine, native bridge, or existing spatial editor/list implementation in Build 35.
- [ ] OPEN ISSUE: native drag selection across page boundaries. Requires document-level range ownership across the independent Quill controllers. Not implemented in Build 35; do not mark as passing.

## 1.0.9+36 — cross-page text selection
- Continuous notes: long-press a word, drag either selection handle to the previous or next page, including beyond the visible viewport. Hold at an edge to scroll. Verify highlights on intervening pages, including a reverse drag and a partially selected first/last page.
- Repeat with mouse drag, phone and tablet, zoomed in and fit-width, and with the keyboard open. Confirm the clipboard menu stays in the visible area. Select all should select text on all pages of a continuous note. Explicit page-by-page mode retains page-local behavior.
- Copy across an automatically split paragraph: do not insert an artificial newline. Copy across an actual page break: retain a newline. Check emoji and non-Latin input.
- Cut, paste plain text, type to replace, and press Backspace/Delete. Check the caret and undo/redo as one action. Existing handwritten ink, PDF backgrounds and floating image/table/audio anchors must remain in place.
- Apply bold, italic, list and other formatting across the selection; verify all selected text and unchanged content outside the range. Test formatting and cancel/reselect without losing the selected range unexpectedly.
- Confirm that switching editing mode, navigating to a different page, page management and undo do not leave stale selection handles or an active edge-scroll timer.
- Repeat the Build 35 sync, geometry, toolbar, and Build 34 list/LOD regression checks. No changes to ink caches, native renderer or sync transport are intended.

## v1.0.9+37 regression cases (requires Flutter/device)
- With automatic sync in progress, choose Keep Local. The choice must wait for the running pass; successful conditional upload and readback clears the conflict. Simulate transient socket errors, lost response, DNS outage, HTTP 423 and a newer remote ETag. A persisted Keep Local choice retries only the reviewed ETag; a newer cloud revision requires review. Confirm local edits survive.
- Select across pages with image, table and audio anchors. Verify highlighting, copy/cut/paste within the same editor, undo, and locked attachment retention. External clipboard remains plain text.
- Add an attachment to a numbered/bullet/checklist paragraph at the final caret; verify paragraph attributes are retained. Continue numbered lists across page boundaries and inspect thumbnails and PDF exports.
- On phone/tablet/desktop, verify 3D pens on the left and two rows of buttons, minimize handle, circular tool and reopen. Verify automatic collapse after a completed stroke, no interference with the Easy Writing Pad, and header mode toggle in both editors. Check narrow screens and landscape.
- Crop a new photo in Notes and Creative Board; cancel must leave the document unchanged, full-photo choice must retain original bytes. Crop coordinates and output aspect must agree.

## v1.0.9+38 regression cases (supersedes the older toolbar gestures)
- Type `1. ` or another positive integer followed by a period and space at the start of a plain paragraph. The typed prefix becomes a real numbered list. Dates, decimals, inline numbers and already-formatted lists are not converted.
- Create a numbered item long enough to cross two or more physical pages. Only the first fragment has a marker; continued fragments keep their indentation. A real Enter creates the next number. Repeat for bullets, checked and unchecked checklist items, including after inserting an attachment and when exporting or viewing thumbnails.
- In both editors, tap the small handle INSIDE the frosted tray to minimize, drag it to reposition, and verify that the circle can be dragged separately and tapped to expand. Check animation, screen edges, rotation, narrow displays and automatic collapse after a completed stroke. Dragging does not also toggle the tray. Drawing outside the tray remains possible.
- Tap a different pen once: selection changes immediately. Tap the selected pen once: settings (including color swatches/wheel) open immediately; tap again to dismiss. Repeat with S Pen, finger and mouse, including eraser settings. No double tap is needed.
- Verify the 24 dp tool icons in two rows with no horizontal scroll; the Style/Insert pill has only its central divider unless additional selection actions are present. Creative Board header toggles selection/drawing, not keyboard, and no separate Pen button remains in the board tool row.
- Repeat Build 37 sync and cross-page selection checks and all Build 31/34 cache and Easy Writing Pad checks. This release does not alter the sync transport or drawing cache algorithms.

## Build 39 — mandatory regression matrix (device verification outstanding)

- Sync: seed two independent deletion revisions, and test absent/absent, absent/tombstone and tombstone/tombstone. Reconcile without a user prompt; never auto-discard a live note in a deletion-versus-edit conflict. Confirm stale badges clear on subsequent sync, and genuine conflicts still work. Test downloads during simultaneous remote edits, attachment transfers, and HTTP 412/404 races; retain local edits and retry a stable revision.
- Toolbar: compare tool icon sizes on phone/tablet, portrait/landscape, Notes and Creative Board. Ensure the pen settings popup, toolbar and insertion menus are above Easy Writing Pad and remain tappable with S Pen.
- Pad: scroll until target is fully offscreen, then confirm target follows visible paper; do not auto-advance when writing near its right edge. Pan and vertically scroll landscape tablet overview; pinch/double-tap must not zoom overview. Test 2x/3x/4x shortcut, continuous selection resizing, fixed 3:1 aspect, independently resizable bounded writing window, high-DPI 2 MP limit, and exact source-coordinate mapping. Confirm all document elements remain visible.
- Ink: compare wet/dry/native-on/native-off for each pen, with pressure on/off, finger and stylus, at each zoom tier. Inspect pencil dots, texture gaps, tile boundaries, highlighter blending, fountain nib direction, and repeated 30–60 second uninterrupted S Pen strokes. Verify immediate live erasure in both pad and page, with one undo entry per erase gesture.
- Lasso: select and translate dense drawings while zoomed out/in; confirm only selected region moves, other textures remain cached, and undo restores placement. Repeat with highlighter, rotated/locked ink, and Creative Board. Check resize and rotation separately.
- Cross-device: open the same persisted page on both devices with differing screen sizes and system font scales. Verify text line breaks, list continuations, objects, ink registration, pagination and zoom across sync and reopen. Do not silently migrate legacy misplaced ink without the original geometry.
- Stress: draw and immediately pinch out/in repeatedly without waiting for cache warmup. Check native and Flutter renderer paths, Notes and Creative Board, performance exports, p95 frame spans, cache hits and seams. Do not claim zero lag until measured on target hardware.

## Build 43 architecture follow-up
- [ ] Flutter analyze and full Flutter test suite; no skipped tests.
- [ ] Draw, erase, move, rotate, delete, paste and undo/redo on each board; navigate to another board and return. Cancel each provisional gesture.
- [ ] Alternate typing, handwriting and attachment edits on multiple Notes pages; keyboard Undo/Redo and header Undo/Redo follow the same transaction order.
- [ ] Repeat immediate draw/pinch/pan on dense pages and infinite boards; test both warm and cold tiles.
- [ ] Compare native enabled/disabled, pressure on/off, finger and stylus for all brushes in Notes, Board and Easy Writing Pad. Inspect highlighter overlaps, long strokes, edge clips and pen-up handoff.
- [ ] Native overlay presentation and cancellation under actual 120 Hz display composition.
