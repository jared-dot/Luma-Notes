# Notes 1.0.7+15 source corrections

Base: v1.0.7+14 in-progress source based on stable v1.0.7+13.

- 60%-width shared 3D tray scales width and height together; phone-style bottom toolbar on tablets and phones; Scroll/View hides edit controls, retains header and page buttons.
- Highlighter drawn behind text and regular ink; yellow default, same-color strokes grouped into a single alpha-composited path. Screen/multiply compositing preserves underlying dark/light PDF lettering.
- Pencil grain batched across multiple path segments for fewer canvas draw calls; active ink records original samples unchanged.
- Pinch zoom locks reference scale, scroll and focal coordinates at gesture start to avoid accumulation after rebuilding; cursor uses true status/header safe boundary.
- Native dry ink calibrated at 1.25 to reduce size discontinuity after Android wet preview.
- Hold to shape: line, ellipse, rectangle, triangle and common polygons; 500ms stationary end hold. Flutter paths preview the recognized shape during hold; Android native capture passes hold state to the release conversion (preview not supported while the Android wet layer is rendering).
- Modern page manager: single-column larger thumbnails, drag reorder with grips, per-page popup (open/duplicate/insert before or after/clear/delete), Undo delete, create and close; tablet slide-out panel and phone dialog.

## Device verification still required

Flutter analyzer, widget tests, release build, S Pen wet/dry thickness, pinch jitter, and pen performance have not been run here. Test portrait/landscape, tablets/phones, dense shading and multiple pages.
