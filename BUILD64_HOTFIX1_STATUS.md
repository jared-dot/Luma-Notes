# Build 64 Hotfix 1 — release candidate, validation pending

Baseline: `6f1a840ee73fbfaa6303cc618a65bc39b4ca6183`, version `1.0.9+64`. Both CI jobs (Android 48921261219 and Windows 48921261187) were inspected. Each passed source preflight and 321 tests, with one failing test: `test/build47_pdf_library_test.dart:115`, which expected a `PinnedHeaderSliver` on the 900×800 tablet layout. Release compilation and artifact upload were skipped. The corrected hotfix retains build 64 since those runs produced no release artifact; confirm no other build 64 APK has been distributed before release.

## Fix

The approved tablet Library now places its header outside the scrolling collection and uses one full-workspace gradient; the phone still supplies a pinned header to `libraryScroll`. Replace the obsolete tablet widget-type assertion with a full-width gradient check, while retaining the original gallery, selected navigation, filtering, back, and responsive transition assertions. The original test now checks the phone pinned header explicitly. Add a focused widget regression that creates 24 synthetic notebooks, verifies real scroll movement with fixed Search position in tablet and phone layouts, verifies gradient coverage, stable gallery column count during tablet collapse/expand and no overflow. No application source, version, native code, workflow, signing or test-runner settings changed.

## Additional review

Build 64's draft ledger, sync eligibility, smooth wheel motion, native wheel classification, diagnostics and rendering policies remain in source. Existing tests cover draft promotion/discard/reload/manual sync, reduced motion, scroll target reversal and cancellation, and the prior desktop workspace. Source review confirms the intent and existing coverage, not actual physical-device behavior. Retain safeguards on failed saves and shared blobs. Untouched/edited/nested drafts, crash recovery, conflicts, keyboard/pen interactions and Windows touchpads still need device verification; unsaved data after a crash is not guaranteed recoverable. No unrelated renderer or SDK rewrite was attempted. Diagnostic capture reports session state, elapsed time, callback counts and sample counts; actual presentation rate and GPU utilization remain unmeasured. Review Build 64's detailed source status separately.

## Documentation

Rebuilt public README and 12 compressed static, source-informed WebP illustrations (hero plus 11 views) with synthetic example content. Original application logo and license remain. No real runtime screenshot or animation is claimed. Generator and capture guidance are included. Older README-only artwork is retained to avoid deleting a potentially referenced asset without a full checkout-wide reference audit. Development and security docs now describe direct-source builds, build 64, verification gates and current limitations. Public release draft included separately.

## Validation

Confirmed the failed jobs and exact source failure. The one-click package validates baseline Git blob hashes, source replacement anchors and payload integrity before applying changes. The packaging/static checks performed in the assistant environment are not Flutter analyzer/test runs. GitHub source was readable through the connected repository; direct cloning fails DNS in the execution environment and Flutter/Dart and Windows PowerShell are unavailable. The new Dart tests, app builds, physical-device layouts, actual scrolling cadence and final security evidence remain unverified. No release readiness claim is made. The updater must be run locally on the matching clean Git checkout, then review and push through GitHub Desktop. No auto commit, push, tag or release publish.

## Release acceptance

1. Run `flutter test test/build47_pdf_library_test.dart` and `flutter test test/build64_hotfix1_library_test.dart`, then full source preflight, analyzer and regression suite.
2. Run both existing Actions release jobs on the exact hotfix commit; confirm signed Android APK verification, Windows package, checksums and evidence.
3. Use test documents for tablet/phone and Windows interaction checks (sidebar, search, scroll, page manager, pens, editing, draft discard/promotion, crash recovery and Nextcloud conflicts). Test mouse and precision touchpad separately, reduced motion and high-refresh modes, record comparable diagnostics and independent presentation tracing.
4. Review release metadata, signing state, dependency findings and any Defender evidence. Verify README rendering and links in GitHub. Publish only after essential validation passes.
