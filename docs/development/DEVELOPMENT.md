# Notes — Development guide

Local-first notebooks and Creative Boards, built with Flutter. The tracked Git repository is the source of truth: `lib/`, `test/`, `tool/`, `tools/`, `pubspec.yaml`, documentation and `.github/workflows/`. Android and Windows CI build directly from the checkout. Preserve Git history and repository secrets. Never commit generated platform builds, private signing files, vaults or passwords.

## Local Windows development

Install Flutter **3.38.5**, Python 3 (for developer bootstrap and audit scripts), Visual Studio 2022 Desktop development with C++, and a Windows SDK. Python is **not** needed for the PowerShell repository updater or for end-user installation.

```powershell
flutter config --enable-windows-desktop
python tool/bootstrap_platform.py windows
flutter pub get
python tools/test_build62_infrastructure.py
python tools/preflight.py
python tools/check_easy_writing_pad.py
python tools/check_windows_port.py
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build windows --release
```

The bootstrap creates missing generated platform scaffolds using the pinned SDK. It installs the tracked native sources and refuses to overwrite stale generated platform trees. Native source and scripts under `tool/` are canonical. If regeneration is required, back up signing material and move the old generated directory aside. Keep the resolved lockfile under review to pin transitive dependencies.

Run `build/windows/x64/runner/Release/notes.exe` with adjacent DLLs and data. The CI package includes required MSVC runtime files.

## Android development

Use Flutter 3.38.5, Java 17 and Android SDK. Run `python tool/bootstrap_platform.py android`, `flutter pub get`, the applicable source audits, `flutter analyze --no-fatal-infos --no-fatal-warnings` and `flutter test`. Android release compilation is `flutter build apk --release` after restoring the permanent signing material. The CI workflow requires `NOTES_SIGNING_BUNDLE` and verifies the original public certificate before and after signing. Application ID `com.luna.notes`, versionName `1.0.9`, versionCode `64` for Build 64 Hotfix 1.

## CI and release gates

The existing [Android workflow](../../.github/workflows/build-android.yml) and [Windows workflow](../../.github/workflows/build-windows.yml) run on the configured branches and can be started manually. Both retain analyzer and full regression tests before release compilation. Do not disable or bypass failing tests.

- `Notes-Android`: signed `Notes.apk`, SHA-256 and available build provenance.
- `Notes-Windows-x64`: `Notes-Windows-x64.zip` and SHA-256. `Notes-Windows-build-evidence` contains release evidence, including on failures.

The Windows workflow uses the pinned, hash-checked official SDK archive. Optional signing uses `NOTES_WINDOWS_PFX_BASE64` and `NOTES_WINDOWS_PFX_PASSWORD`; without credentials the executable is unsigned. See [release integrity](../releases/SECURITY_RELEASE.md).

Before distribution, inspect CI output and release evidence, verify hashes and signing, install an update over a backed-up existing installation, open representative notes, validate synchronization and conflicts against a test account, and exercise Windows and Android input and layout variants. The current validation state is recorded in [Build 64 Hotfix 1](../history/BUILD64_HOTFIX1_STATUS.md). Historical Build 64 implementation details are retained in [BUILD64_STATUS.md](../history/BUILD64_STATUS.md).

## Windows operation and performance

Extract the complete portable release. Keep adjacent DLLs, data and icons. The vault is separate from the executable, under the application-support directory. F11 fullscreen, Ctrl+Shift+F Editor Focus, Ctrl+S save, Ctrl+Z/Y undo/redo, Ctrl+F find and Ctrl+wheel cursor-anchored zoom are supported in their applicable contexts. Back up important data before changing versions.

To measure performance: open Settings → Performance diagnostics, choose an interaction, start recording, return to the workspace and perform a representative workload, then return to diagnostics and stop. Wait for timing batches to drain and export. Record the nominal display mode, adapter, source build and workload. Use independent PresentMon or ETW capture to measure actual presentation cadence; framework intervals and display refresh alone are not displayed FPS. Repeat the same workload across builds.

## README visuals

The `assets/readme/` directory contains compressed static source-informed illustrations with synthetic sample content. They are not runtime screenshots. See [artwork provenance and capture instructions](../../assets/readme/README.md). Keep real future captures anonymized and label their device, theme and build where useful.

Created by Jared Alasa-as. Based in part on Saber; see `LICENSE-SABER.txt` and in-app licenses.
