# Build 47 (1.0.9+47) — PDF recovery / library cleanup

Baseline: Build 46 hotfix. All previous source and tests retained. No Codex, dependency upgrades or signing changes.

## PDF changes
- Android `ACTION_OPEN_DOCUMENT` and `ContentResolver.openInputStream` replace the file-picker cache-path restriction. The picker accepts generic document MIME types because some cloud providers do not report `application/pdf`; actual bytes are validated. Native copying is bounded to 64 MiB, inspection to 5000 pages. Copy, inspect, permission, encryption, timeout, memory, raster and save errors have stage-specific codes. Android logs use `LunaPdf` without document paths.
- Cancellation is token-scoped; stream copying is interruptible; late temporary files are cleaned. Once durable saving begins cancellation is disabled. An already running native raster job may finish in the background, but a cancelled import cannot publish a note.
- Android renderer descriptors close even if construction fails; raster dimensions are bounded and explicit transform preserves the page proportions within pixel rounding. Raster cache version changes to avoid reusing stale PNGs. Flutter verifies the decoded first page and retries a bad cached PNG once. Inversion remains display-only.
- Both entry points prepare an immutable source / page descriptors and commit before presenting the result. A new library note uses the filename as its title. Editor append keeps existing edits and history; failed preparation does not insert pages. PDF-specific protected index publication restores the previous manifest (or removes the new one) on index-write failure. A rollback failure retains the old manifest backup. Immutable orphan page/blob files from a failed staging operation may remain for normal storage cleanup; originals are not overwritten. A process kill between separate filesystem commits is not an atomic database transaction.
- Error dialog offers Copy diagnostics. Later-page rendering remains lazy and can be retried. The first-page check does not guarantee all later pages rasterize. Password-protected PDFs are rejected with guidance to export an unlocked copy.

## Library changes
- Home pinned items and most-frequently-opened items in separate sliver sections, with no duplicates. Both notes and Creative Boards participate, frequency then recency then stable ID. Section grouping cached with library query result.
- Shared `LunaGlassEdge` fade in pinned library header; large title scrolls into compact title. Same controls, search and selection. Applies to library/folder/board screens using Library.
- Transparent Material/InkWell replaces the old enclosing Card in both grid/list view; cover painter, proportions, options, title, pin, sync and actions preserved. Grid delegate unchanged.

## Performance
- Existing Build 46 visible-first texture scheduler, off-isolate opening preparation, deferred disk writes, retained vector/texture fallback and hard pencil preserved.
- Hierarchy coverage invalidation now scoped to each preview scene; unrelated pages/boards no longer invalidate cached coverage calculations. Avoid sorting parent candidates and copying the tile queue per scheduler pass. Uncached regions still need retained vector fallback. No claims about measured frame rate or real GPU prewarming.

## Validation
- `python3 tools/preflight.py` and `python3 tools/check_easy_writing_pad.py`: passed.
- Python build scripts compile. Android generation smoke test on minimal synthetic scaffold passes; this is not Android/Kotlin SDK compilation.
- Standalone Kotlin PDF copy/header/dimension/cancellation tests: 15 checks passed. Baseline brush/sample buffer and dirty-region tests: 16 + 7 checks passed.
- Nine new Flutter regression cases in `test/build47_pdf_library_test.dart`, including PDF source limits, malformed metadata, cancel gate, diagnostic mapping, valid multipage persistence, failed index rollback, Home sections, transparent covers and scene isolation.
- Flutter SDK and Android SDK unavailable locally. Full Flutter analysis/tests and native release build pending GitHub Actions. Actual Android document-provider selection, PdfRenderer malformed/password-protected file behavior, first page decode, later pages, dark mode and performance require device QA. User's specific failing PDF/log was not available, so PDF import is NOT marked resolved.

## Device QA
Import a small locally stored PDF from Notes/Home, then append it inside an existing note. Check title, page count, visible content, annotation, dark mode, reopen and sync. Try the specific failing PDF from the original provider; copy diagnostic code if it fails. Try a multipage document and cancel during copy/inspection. Confirm Home sections and transparent covers in light/dark mode, portrait/landscape, and scroll collapse. Re-run dense-page writing/zoom performance reports.
