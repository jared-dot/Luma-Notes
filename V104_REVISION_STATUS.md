# Notes v1.0.4 (build 5) — revised performance and attachment build

Base: previously supplied v1.0.4 Notes-source.zip. Android package, version, dependencies, signing certificate and build scripts are unchanged. Existing functionality retained in source. No runtime or Flutter build verification has been performed.

## New in this revision
- Local content-addressed page files: multi-page records and idle editor saves write a compact local manifest plus immutable page blobs. Identical pages reuse existing files. Writes are staged, checksum-verified on reload, and committed by atomic manifest replacement. Missing or corrupt page files are protected as unreadable records, not interpreted as deletion. Older inline manifests are readable. The normal Nextcloud record format and export backup format remain unchanged.
- Worker-based startup loading and attachment hash/cache reuse. All records are still hydrated at startup, but expensive reading/checksum/Base64 work runs in a worker isolate. View-position writes are debounced, and ordinary page/mode navigation no longer forces a synchronous notebook save. Close/lifecycle safety saves remain synchronous.
- Separate per-page ink refresh; completed ink cache compacts overlapping raster batches at the same density when the merged image fits the existing memory budget. Cache generation is delayed while drawing, zooming or transforming. Original vector data is retained. Offscreen editor sessions can be released under memory pressure; this may reset those sessions' Quill undo history.
- Library filtering and sorting results reused across sync-only notifications; error records show a warning icon. Page-manager preview snapshots are bounded and reused until an edit. Page deletion clears associated editor caches.
- Element geometry and table row/column/cell edit history is bounded and page-specific. Cell typing is coalesced. The toolbar attempts attachment undo/redo when text and item state match; Quill retains its text/anchor undo. Cancelled gestures restore previous geometry. This is not a unified chronological document-wide history.
- Floating attachments reject new/increased overlap with other floating attachments using rotated bounding rectangles, and their visual bounds are clamped or rejected when they cannot fit the paper. This is conservative bounding-box collision handling, not arbitrary text wrapping or full inline-element collision handling.
- Explicitly removed attachment anchors are pruned from saved snapshots, not from the active editor's undo data; legacy orphans not known to be deleted are retained. Restoring an anchor before closing can restore its data on the next save.

## Still incomplete / unverified
- Full native Jetpack Ink/front-buffer rendering, motion prediction, native historical sample replay, and Samsung Notes-equivalent responsiveness. The current Flutter ink engine remains. Actual S Pen latency, raster performance and high-refresh behavior require device tests.
- Fully lazy notebook/attachment hydration; per-page storage writes are incremental, but idle save still snapshots, hashes and serializes the complete notebook in the worker. No independent crash-safe per-stroke journal. Some metadata and safety saves are synchronous.
- Complete free-form text wrapping, collision handling with inline text/objects, cross-page drag, comprehensive document-wide undo/redo, rich-text cells, real audio waveform and recording. Conservative collision detection can reject legitimate rotations when bounding rectangles overlap.
- Historical unfinished features remain documented in V103_STATUS.md and POLISH_STATUS.md. The earlier V104_STATUS.md describes the base archive, not all changes in this revision.

## Compatibility and precautions
Export a full backup with the existing app before installation. New local page manifests are read by this build but not by earlier APKs (including the earlier build 5); do not downgrade without a supported restore procedure. Cloud data remains in the existing interoperable format; update both devices for consistent attachment layout. Temporary page files are cleaned at startup. The Storage Clean action can remove unreferenced local page blobs when no note is open and no sync is running; it does not delete cloud attachments. No credentials or private signing key are included in this archive.

## Validation
ZIP integrity, lexical delimiter scan of Dart files, Python script syntax and byte comparison of unchanged build/signing/dependency files. Five new regression tests are included; none were executed here because Flutter/Dart SDK is unavailable. GitHub Actions must pass analysis, tests and APK compilation before installation. See TEST_PLAN.md for actual device acceptance tests.
