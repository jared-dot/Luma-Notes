# v1.0.8+17 — GitHub Actions viewport regression test fix

**Evidence:** `logs_126222092474.zip`, `apk/8_Analyze and test.txt`:
103 tests passed, one test failed at `test/viewport_zoom_test.dart:33`.
The failure said the old finder `find.byTooltip('Scroll / view')`
matched zero widgets. v1.0.8 intentionally moved that action to the three-dot
menu, so this was a test locator regression, not an assertion proving zoom
mathematics failed.

**Fix:** Open the actual `More options` button, check `Page 40 / 40`,
scroll to and select the `Scroll / View` menu entry, then perform the
original pinch zoom and focal-point assertions. The production editor
code is unchanged except for the About screen build number update.

**Version:** `1.0.8+17`. `pubspec.yaml`, `lib/main.dart`,
and `test/about_test.dart` are synchronized.

**Verification:** source preflight/ZIP integrity only; Flutter SDK is
unavailable here. Run the existing GitHub Actions workflow to confirm.
