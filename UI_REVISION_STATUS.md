# Notes 1.0.4+5 — approved UI revision

Base: v1.0.4 attachment-overhaul. Only lib/editor.dart, lib/main.dart and lib/board.dart changed in application source. Native Android sources, dependencies, package ID, permanent signing scripts, storage/sync, attachment importer and renderer code are preserved.

## Implemented in source
- Common anchored glass route for existing menus and selectors, including Sync. Common opening/closing scale and fade, tap-outside barrier, safe area, available-height sizing, current glass preferences and reduced motion. For performance, one clipped panel blur per route replaces the prior whole-screen blur plus panel blur. The dim barrier remains; full-screen settings and form dropdowns remain ordinary controls.
- Icon-based repeatable zoom with fit, and note view mode controls. Other commands retained.
- White or black opaque headers with a 22dp fade at the scrolling viewport edge, without changing existing editor header/button geometry or applying an extra blur.
- Style panel: four rows, original source controls and options except the extra visible font-family row (now long-press size); matching 44dp size and neighbor controls, scrollable nested size list, grey selected pill and accent check. Main panel scrolls only when screen constraints require it. The existing source has three list types, not the fourth alphabetical list in the approved illustrative preview. That type is not added. Line-spacing selection uses the Quill line-height attribute. Toolbar checklist removed, Style checklist retained.

## Not implemented
- True side-by-side line wrapping around attachments and automatic text pagination. Quill 11.5.0 lays embeds out as blocks; a production solution needs changes to its text shaping, caret mapping, selection/hit-testing and pagination. Existing block reflow is retained rather than adding a visual-only workaround that would desynchronize the editable document. No claim of completing these items.
- Exact pixel matching and device rendering are unverified. Native code was not changed in this revision.

## Validation
Dart lexical delimiter checks, archive integrity, source diff comparison, fresh minimal Android scaffold generation and 34 generated XML parses passed. Ink-strokes 1.0.0 dependency remains present. Three new widget tests are included. Flutter/Dart SDK and Android SDK unavailable here; dependency source download failed DNS. Full analysis, test execution, native build, and actual device checks are not performed. No signing material embedded.
