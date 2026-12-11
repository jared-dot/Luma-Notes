# Notes 1.0.9+36

Build 35 plus document-level selection for continuous notes. A transient range projects into independent page renderers; it is not stored or synced. The existing selection overlay tracks endpoints on different pages, including edge-scroll. Select all, text-only copy/cut/paste, IME replacement, keyboard deletion and toolbar formatting route through the document range. Changes preserve embedded anchors/private line breaks, mandatory Quill terminators, and existing page ink and attachment payloads. Automatically split paragraph boundaries are considered when copying and replacing. Explicit page breaks remain physical pages. The existing document timeline handles undo/redo.

Clipboard is plain text (same as the spatial editor's existing copy action); rich text already in the document is retained outside the edited selection. Floating objects are selected with their normal object controls, not text selection. Cross-page selection is implemented in continuous view, not across hidden pages in page-by-page view. Device behavior and IME composition still need QA.

Six new tests cover range projection, clamping, text replacement, anchor protection, paragraph boundaries and projected spatial render selection. Static source checks only; Flutter analyzer, test execution, APK compilation and hardware testing unavailable here. Build 35's other changes are retained.
