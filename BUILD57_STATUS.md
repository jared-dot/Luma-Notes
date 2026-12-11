# Build 57 — Windows desktop port candidate

## Foundation and scope

Exact recovered Build 56 archive (SHA-256 dca81c0fa327b88234e639e739277151ea99e4fd285499fd0878863b2485370e). Version 1.0.9+57. No replacement editor, dependency upgrades or document-schema migrations. Android package, existing signing workflow and Kotlin implementation preserved. The Windows runner is generated from the pinned Flutter template, then patched by `tool/prepare_windows.py` to compile the actual C++ platform services; no stub runner is substituted.

## Platform integration audit

| Area | Implementation | Verification boundary |
| --- | --- | --- |
| PDF | Windows.Data.Pdf inspect/raster worker, bounded PNG cache, first-page import validation, existing source and page references | Native compilation, fidelity, protected PDFs and large imports untested |
| Audio | WinRT MediaPlayer, metadata, prepare/play/pause/seek/status/release; Windows original file suffix | Codec support, audio timing and disposal on hardware untested |
| Clipboard | Win32 Unicode and CF_HTML, existing rich-text/list/table parser; shared text client | Other applications and clipboard contention untested; Board object clipboard remains session-local |
| Stylus | WM_POINTER history, normalized pressure, tilt/orientation and inverted-pen signal, touch suppression during active pen, cancellation | Shared Flutter GPU renderer, not a separate native front buffer. Pen drivers, tilt rendering, inverted eraser, palm rejection and latency unverified |
| Mouse/touchpad | Existing camera, desktop wheel handling, pointer-anchored Ctrl+wheel, Notes touchpad pan/zoom, Board shared gesture handling | Precision touchpad, touchscreen, mixed-input and pointer capture tests pending |
| Explorer | WM_DROPFILES and existing import pipelines, file type routing, bounded per-drop count | OS drag/drop targeting, multiple files and errors pending; not an OLE drag-out implementation |
| Windows storage | Application-support directory and existing secure-storage plugin; single-process vault mutex | DPAPI/plugin behavior and crash recovery unverified |
| Nextcloud | Existing same per-note sync engine, conflict UI, IDs, format and persistence; native Wi-Fi check for existing Wi-Fi-only setting | Real two-device online/offline/conflict round trips pending; Ethernet with Wi-Fi-only on can intentionally wait |
| Export | Existing exporters; desktop file picker plus explicit file write | End-to-end exports pending |
| Window | Standard resizable Flutter Win32 window; F11 fullscreen, original icon variants | Multiple monitors, DPI, fullscreen restore and taskbar icon testing pending |

Pinned plugin dependencies are unchanged: Flutter Quill, path_provider, flutter_secure_storage, file_picker, open_filex, url_launcher, image_picker and shared Dart libraries. Windows image selection uses file_picker, not the Android gallery path. Plugin registration/build and Windows codec compatibility need the Windows workflow. Android native ink, PDF, audio, clipboard, network and icon implementations remain in place. Windows does not invoke Android front-buffer operations; its actual live rendering uses the shared Flutter renderer.

## UI and animation audit

- Wide library: previously conditionally mounted sidebar; now shared clipped, reversible 300 ms width transition, keeping subtree mounted. Phone drawer motion retained. Hidden navigation is excluded from focus/semantics. Tablet create button remains bottom-right.
- Desktop note workspace: resizable browser sidebar, collapses to a rail or hides in narrow windows, stable editor child. Resize handle uses desktop cursor. Library cards support secondary-click actions. Existing Notes and Board toolbars and layout remain the basis; no new editor layout.
- Page sidebar: shared reversible sidebar motion. Pen popovers: reversible 280 ms fade/scale, keep mounted through close, anchor to pen tray; app/system reduced motion honored. Existing create-button feedback, anchored menus, navigation, glass material and toolbar transitions retained.
- Existing EWP, selection handles/loupe, modal routes, settings, page manager and toolbar transitions were not all redesigned or individually runtime audited. Some pre-existing immediate changes and responsive breakpoint changes may still occur. Complete animation parity and interruption behavior across all screens are not certified. No benchmark at 60/120 Hz has been performed.
- Shared tile viewport culling, admission, LOD, brush picture cache, save pipeline and history model preserved. Sidebar width changes still entail viewport layout; no device measurements yet. Backdrop blur remains the existing Flutter optical approximation, not a new Windows compositor shader.

## Actual validation in the development environment (Linux)

- Source preflight: PASS, version 1.0.9+57.
- Easy Writing Pad static audit: PASS, 8/8.
- Windows static source audit: PASS, 11/11 checks. These are source contract checks, not runtime validation.
- Python syntax and both workflow YAML syntax checks: PASS. Synthetic runner preparation fixture: PASS (not the real Flutter SDK template). Existing Android workflow compared byte-for-byte: unchanged.
- New Flutter tests: four cases covering pen pressure clamp, file routing, reversible sidebar/state retention and reduced motion. Written but not executed.
- Flutter/Dart SDK, Windows SDK and Visual Studio C++ compiler unavailable here. Flutter formatting/analyzer, full regression suite, Android APK build, Windows native build, portable package startup and device tests NOT RUN. Both workflows gate release artifacts on actual builds/tests.
- No physical Windows pen/touchpad/Android verification. No proven performance gain or release-quality certification. No Windows executable built in this environment.

## Known inherited and new limitations

Build 56's long-paper conversion, handwritten auto-extension, cross-page visible-target restrictions, text anchor edge cases and same-page-only IME preservation are not extended by this port. Native Windows pen front buffering, predicted ink, fully equivalent Android native-to-Flutter handoff and independent native dirty-region rasterization were not ported. Shared Flutter dirty-region/tile behavior remains. Cross-app Board object clipboard, unrestricted edge-scroll dragging and full desktop context-menu/animation coverage are not complete. The native media/PDF worker is bounded but serial, so a long PDF task may delay audio requests; shutdown may wait for an active native request. Windows unsigned portable distribution is not an installer and has no Authenticode signature.

## Release gates / manual matrix

1. Run Android and Windows workflows against this exact ZIP; inspect analyzer, complete regression suite, native compiler/linker and packaging logs. Confirm Android APK certificate matches existing signing identity. Extract portable ZIP on a clean Windows 10 and 11 x64 machine and launch with all assets and CRT DLLs present.
2. Library/sidebar and page sidebar rapid open/close, pen and color popup rapid reversal, modal open/close, document navigation and EWP transitions. Resize repeatedly across narrow/wide thresholds, maximize/restore/F11, test multiple monitors at 100/125/150/200% scaling. Verify focus order, hit testing, keyboard accessibility, hover/tooltip and reduced-motion settings. Test Android phone/tablet sidebar and pen tray regressions.
3. Notes/Board/EWP: mouse, touch, touchpad and hardware pen; pressure/tilt/eraser, palm contact before/during/after pen, capture loss, cancellation, scrolling, focal zoom, lasso, transforms, undo, page flow, cross-page transfers and cursor loupe. Verify no duplicate/disappearing strokes. Repeat dense-page performance recordings and compare equivalent viewport/zoom/cache states.
4. PDF import/render/cancel/reopen, photos/crop, audio import/play/pause/seek/release, file picker/export and Explorer drops. Test malformed and oversized files, locked paths, Unicode filenames and clipboard from Office/browser. Verify note contents after restart.
5. Backup first; sync existing Android notes to Windows then edit/save/sync back. Exercise offline editing, simultaneous edits/conflicts, folder/attachment changes, history, paper overrides and account reconnect. Verify no data loss and identical document IDs/content; test termination during save and clean recovery.
6. Record actual frame timings at 60 Hz and high refresh where supported, memory after repeated opens, long input sessions, resize and sync under load. Inspect native pen diagnostics and confirm no starvation, resource leaks or rendering regressions. Only then label as release-quality.
