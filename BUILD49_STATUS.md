# Build 49 — PDF first-page isolation and shared Home pins

Baseline: Build 48 (Build 47 analyzer corrections and portrait/landscape writing-pad rules retained). No dependency, workflow, signing or storage schema changes. Version 1.0.9+49.

## PDF import
- Confirmed source-level issue: first-page validation used `NativePdfCache.provider`, serialized behind ordinary PDF page requests. The per-platform-call timeout did not bound queue waiting. This is a credible contributor, not a confirmed reproduction of the device failure.
- Import worker now uses the already-open Android `PdfRenderer` to render an independent bounded PNG preview (1024 or 1536 edge for the offered qualities). A 25-second main-looper watchdog reports exact native stage, page, dimensions and edge. It does not force-close a renderer inside native code; the worker cleans up when it returns. A busy guard refuses further imports until it does.
- Dart validates actual preview bytes with the Flutter codec and a separate 15-second deadline; errors retain a copyable stage/code. Temporary PDF and PNG files are deleted on failure or cancellation; the original PDF is committed only after successful decode and validation. Matching display-tier previews are promoted to the disposable cache. High-quality viewing retains the chosen quality and renders lazily.
- Ordinary page requests now include queue time in their deadline, drop expired work before entering Android, and refuse to queue more work behind a still-running native renderer. Native cache pruning is throttled on hits.
- Existing URI, validation, single original attachment, save rollback and dark-mode inversion preserved.

## Libraries
Home is the launch view and back destination for other library views. Search, selection and mobile sidebar are dismissed first. Pinned groups are only rendered when relevant items exist, using the existing shared per-document preference and each view's existing type/folder/search filter. Trash is not grouped; Home frequency/recency order and cover design are retained.

## Performance
Remove unnecessary canvas clip/save/restore work for cached tiles with no pending ink. Bound optional tile persistence retries; skip expired PDF queue jobs and redundant cache directory scans. Existing visible-first tile warming and retained vector fallback are unchanged; no claim of sustained 120 Hz or full GPU texture prewarming.

## Checks
Source preflight, orientation-aware writing pad audit, Python generator syntax, generated-scaffold smoke check and 21 standalone Kotlin PDF checks passed. Four Dart tests added and prior library widget test expanded. Flutter SDK/Android SDK are unavailable locally; full analyzer/tests, Android compilation and real-device PDF performance remain pending. Native Android watchdog and Flutter decode are not validated on a device. No Codex used.
