# Build 45 — targeted stabilization candidate

Baseline: Build 44 hotfix (208 tests passed and zero analyzer issues in GitHub CI, Android APK built). Version: 1.0.9+45. No Codex used. Existing workflow and signing identity retained.

## Changes
- Dark mode pen preview: display-only shade lift, no white outlines on dark tips; selected ink value remains unchanged.
- Dense documents and frame overhead: per-page ink partition and retained pad-scene memoization, avoid repeated tile key work in paint, detached-cache reuse in baking, defer and coalesce tile persistence, avoid redundant zoom timers and JSON encoding for viewport configuration.
- PDF: use established file picker, validate and inspect cached input in native worker, load/hash asynchronously, verify first page render, commit imported note using prepared asynchronous save; use explicit RGB inversion for dark PDFs while preserving alpha and normal viewing.
- Note open: prepare independent editable record and history snapshot off UI isolate before entering editor; retain existing width/attachment migration and selected page.
- Shared library scroll: large scrollable title and compact header title transition; Home aggregates notes and boards, pinned first, then local open frequency and recency. Existing Notes library remains initial destination.
- Lasso: absolute local-coordinate delta and one bounds clamp. Caret: no collapsed-caret edge autoscroll; invisible hit area becomes visible during drag only.
- Added five targeted regression tests. Existing tests retained.

## Held for approval
1. Pencil texture. 6. Easy Writing Pad main overview scale. 10. Notebook cover design. Their implementations are unchanged in this candidate.

## Validation and limitations
Source preflight, Easy Writing Pad static audit and Android generator Python syntax checks passed locally. Flutter/Dart/Android SDK not available in this environment, so Build 45 analyzer, test suite, Kotlin build and device acceptance are pending. The exact cause of the reported device PDF failure has not been reproduced; test ordinary, large, and provider-backed PDFs and dark mode. Uncached tile vector fallback remains; no claim of sustained 120 Hz or complete removal of old-document latency. On-device trace needed to verify effects. Home opening counts are device-local, counted going forward; historical frequency cannot be reconstructed from last-opened timestamps. Pinning uses existing record pin status. Check header transition in phone/tablet layouts and note opening on large records. Test drag behavior at multiple zooms and page boundaries. Preserve original signing secret.
