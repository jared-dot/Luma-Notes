# v1.0.6 — targeted pen-control fixes

Based on v106-eraser-fix source. Preserves existing editor and Creative Board toolbar icons, 3D pen-tip artwork, frosted tray, and responsive layout.

- Eraser is accessed through shared pen tray; tap selected eraser again for Stroke / Area and Clear drawings.
- No colour picker for eraser.
- Dark-mode pen-tip contrast improved without replacing the existing pen artwork.
- Default ink for new presets is black on light and white on dark according to stored theme preference; existing custom presets are not overwritten.
- Creative Board lasso selection now reveals existing selection context and supports dragging a previously selected object; tapping blank space clears the selection while keeping lasso active.
- Creative Board standalone toolbar already excludes Erase and retains Select / Pan / Pen / Lasso / Connect.

Known limitations: Creative Board area eraser still uses whole-stroke deletion and needs proper segment-splitting; this package does not claim Samsung Notes parity there. Flutter SDK was not available to compile/test the source in this environment.
