# Luna Notes v1.0.8+18 — Easy Writing Pad four-pass implementation

This change builds on v1.0.8+17 and replaces the initial empty writing surface with a **document-linked, magnified writing pad**. It retains the approved Notes/Creative Board layout, header and toolbar styling, and v1.0.8 navigation/selection features. The scope is the Notes editor Easy Writing Pad, not Creative Board.

## Pass 1 — Document rendering and fidelity
- A repaint boundary encloses the **actual rendered active note page**. Its layers include paper styles, PDF backgrounds, formatted text, tables, images/attachments and completed handwriting; the target highlight and editor UI are outside this capture.
- The floating pad shows a low-resolution page context immediately after capture, plus a separate higher-resolution crop of the current writing region. Changing the target updates the crop without re-rendering a whole long document.
- Page-context captures are limited to approximately two million pixels and 4096 pixels per axis. Focus captures are bounded to the source region at up to 3× pixel density, reducing GPU and memory pressure on midrange devices.
- Completed ink updates trigger focus recapture; idle page-context refresh follows. Late-rendered assets get a delayed refresh. Original vector stroke data is unchanged.
- Live pressure width preview is calibrated to the same normal pen/pencil pressure factor used by the finished stroke renderer; exact native Android pixel-for-pixel parity still needs hardware validation.

## Pass 2 — Window and target geometry
- The **floating Easy Writing Pad window** is draggable from its header and resizable using the bottom-right grip; the controls use the app's existing frosted styling.
- The **source/target rectangle on the page** can be dragged and resized independently. Target size varies with magnification; the document's own zoom is not changed.
- Supports 2.5× / 3× / 4× magnification, bounded target coordinates, per-line and horizontal navigation, automatic advancement at the right edge, and viewport adaptation after phone/tablet rotation.
- Ink and erasing are written in the existing normalized-x / absolute-y page coordinate format, integrated with note saving and ink undo history.

## Pass 3 — Input routing and pressure
- Native S Pen capture is excluded from the floating controls and target handles so stylus events reach Flutter. Stylus pressure samples are preserved in saved ink data.
- When **Draw with finger** is disabled, finger drags inside the pad pan the source region rather than create strokes. The S Pen still writes. The existing optional finger-drawing preference remains available.
- Selected ink color, tool type, opacity, and width are passed through, including custom highlighter color; the pad's highlighter preview uses the app's dark/light blend rules.

## Pass 4 — Regression and build checks
- `tools/preflight.py` passes and `tools/check_easy_writing_pad.py` passes source integration assertions.
- Automated Flutter tests in `test/easy_writing_pad_test.dart` cover mapping, pressure, finger-versus-stylus behavior, move/resize gestures and displaying rendered image captures. Tests have been included **but cannot be run here** without the Flutter SDK.
- ZIP archive integrity and source structure are checked before delivery. No APK build or on-device S Pen/frame-time test was possible in this environment.

## Device acceptance checklist
1. Open a page containing formatted text, a table, an image, PDF background and existing handwriting; verify all are shown underneath the magnified pad at several target locations.
2. Drag and resize both the floating pad and the highlighted source rectangle; rotate a phone/tablet and confirm controls remain onscreen.
3. Write with S Pen at 2.5×/3×/4×, check pressure/width while writing and after pen lift, and verify saved document placement and undo/redo.
4. Toggle finger drawing off/on; verify finger panning, palm rejection, and eraser/highlighter behavior without drawing through controls.
5. Test a long page with dense strokes on a midrange device; inspect frame time and memory while dragging, writing and scrolling.
6. Reopen and sync a modified note, verify original text/attachments and edited ink remain intact.

**Verification boundary:** This is a substantial functional implementation of the requested Samsung Notes-style workflow, but exact proprietary Samsung Notes parity, native stroke appearance, and smoothness have not been proven on hardware. Do not describe the device acceptance checklist as already completed.
