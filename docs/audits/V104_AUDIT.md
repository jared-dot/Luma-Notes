# Notes v1.0.4 (build 5) — audited native-first revision

Base: Notes-v1.0.4-about-clean/Notes-source.zip. This is a source-only replacement; keep the existing workflow, package and signing secret. The Settings acknowledgment row remains removed; source attribution and both Saber license files remain unchanged. No legacy migration was added or automatic user-data deletion introduced.

## Pass 1 — build and dependencies
- Existing pinned pubspec, signing certificate reference and restore script unchanged. Existing tests retained byte-for-byte. Four regression cases added in `test/audit_v104_test.dart`.
- Checked Jetpack Ink 1.0.0 authoring and stock-brush signatures against Android's API reference, including start/add/finish/cancel, brush creation and the motion-event transform. This is a reference check, not dependency resolution or a Kotlin Android type-check.
- Python scripts compile to bytecode; `prepare_android.py` ran successfully on a synthetic clean Android scaffold. Generated manifest and resource XML parse, 10 launcher aliases, adaptive/monochrome resources and native source copying were checked. All four generated Kotlin files passed the installed Kotlin compiler's PSI syntax parser. All Dart files passed a lexical delimiter check.
- Flutter, Dart and Android SDK are not installed; the SDK download host was unreachable. No APK or test execution is claimed. GitHub Actions remains the required actual build gate. Last available build log from the earlier native-first source stopped at automated tests, before Android compilation.

## Pass 2 — rendering, input, attachments
- The native custom pencil/calligraphy preview previously allocated a bitmap covering the entire visible page for every pen-down. It now allocates 256-by-256 tiles only where needed; active custom preview tiles have a 64-tile / 16 MiB budget, excluding delayed disposal and GPU copies. Vector fallback preserves preview geometry if tile allocation fails. Pen samples and the editable document are retained; completed ink is still cached by the native raster worker.
- Native overlay no longer receives ordinary Flutter touch events; MainActivity remains responsible for dispatching eligible stylus input. Region updates are serialized, coalesced, cleared on pause and retried after a temporary failure. Recoverable native stroke errors use a cooldown instead of permanently disabling the bridge. Missing plugin still uses fallback. Stock-brush wet preview now respects configured opacity.
- Diagnostics distinguish native committed strokes/samples from Flutter input and expose custom wet-preview tile counts and allocation fallbacks.
- PDF source extraction deduplicates in-flight extraction and uses unique temporary paths; invalid descriptor markers reject instead of being misread as Base64. Empty page-cache files are regenerated. Failed image decode offers a retry that evicts the disposable raster file; original source remains intact.
- Audio preparation callbacks check player identity; released or replaced players cannot complete the new player's request. Players pause at Activity pause; temporary audio file cleanup also runs if platform release fails. Negative durations are clamped. In-flight PDF import is canceled on Activity destruction.
- Memory pressure releases additional disposable ink and attachment hash cache references. Full original images, vectors and attachments remain available through the document records.

## Pass 3 — storage and Nextcloud
- DAV upload confirmation compares full wire record structurally, using conditional ETags as before, without downloading and Base64-hydrating all media again. Reordered JSON keys no longer create false verification failures. Copies and JSON encoding/decoding of DAV manifests are moved to a worker isolate. Actual downloads still hydrate and validate attachment hashes. Existing conditional writes and explicit deletion ledger are retained. Deletion ledger verification also ignores JSON key order.
- Immutable-upload hints no longer immediately persist the entire index or invalidate library sorting. They remain safe to lose, because conditional immutable uploads can be repeated. Attachment cache writes use unique staging files. No remote attachment garbage collector was added: it needs an across-device safety design.
- An unchanged open note with a matching DAV ETag can be recognized as up to date; changed remote content is still deferred while the note is open. Successful conflict resolution clears retry/error state. Last successful sync is not updated if conflicts remain.

## Known remaining work (not implemented or proven here)
- The architecture is still hybrid: Jetpack Ink handles live stock brushes, native Canvas handles live custom brushes and native raster workers generate completed ink caches. Flutter handles text/layout, selection, erasers, some rendering and export. A completely native document renderer, persistent Jetpack mesh renderer and complete tilt-aware geometry are not implemented.
- Full lazy document hydration, page-only serialization (rather than just incremental disk writes), complete text wrapping around arbitrary positioned attachments, unified cross-tool undo, and elimination of synchronous close-save remain incomplete. No regression tests were removed to conceal this.
- Actual tablet/phone performance, pressure and gesture behavior, visual wet-to-dry matching, Android SDK compatibility, large PDFs, Creative Board navigation and two-device Nextcloud operation require device testing. No guarantee of Samsung Notes-equivalent latency or a mistake-free build.

## Device acceptance checks
1. Build: pass Flutter analyze, all existing/new tests, Kotlin compilation, signed release APK verification; if any step fails, use exact logs. Do not bypass tests.
2. Tab S8: write quickly for at least a full page with each pen on blank paper and a freshly imported 41-page PDF. Record UI/raster timing, native confirmed samples, preview tile peak/fallbacks, compare early vs late writing; ensure no missing ink, sharp corners preserved, no wet/dry flicker. Recheck after memory pressure and switching apps.
3. Verify finger zoom/pan, table cell vs border selection, audio seek and image resize/rotation, keyboard dismissal, portrait/landscape and board drawing/navigation. No interaction test here has been run on hardware.
4. Test PDF import, reopen, page navigation, dark mode, export and deleting an imported page. Verify source stays on Nextcloud until all references are removed; use a disposable test note.
5. On two devices running this same build, test sync/login, rename, edit, attachment upload/download, conflict, deletion and restore. Verify explicit remote note deletion and no missing-local resurrection. Keep original PDF separately.
