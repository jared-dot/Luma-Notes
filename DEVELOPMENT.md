# Notes — Development guide

Local-first notebook and spatial canvas inspired by Samsung Notes and Apple Notes, built with Flutter and based in part on Saber. Android and Windows share the document format, handwriting, rich text, Creative Boards, Easy Writing Pad and optional per-note Nextcloud synchronization. Work in progress. This guide describes the Git-based development workflow introduced in Build 62.

## Development: normal Git repository

The repository now tracks `lib/`, `test/`, `tool/`, `tools/`, `pubspec.yaml`, documentation and `.github/workflows/` directly. Both workflows build checked-out files. The old `Notes-source.zip` is no longer a build input. Keep the existing Git history and repository secrets.

For a one-time migration from the old archive-only repository, clone or open the existing repository, check that unrelated changes are committed or backed up, create a branch, and copy the Build 62 source tree into its root (including hidden `.github` and `.gitignore`). Do not replace `.git`. Remove the obsolete tracked source archive with `git rm Notes-source.zip` if it is still tracked. Review `git status` and `git diff --stat`, then stage and commit the source and workflows. Push normally, review the branch and merge when ready. Both workflows run on pushes to main/master or manually via Actions. No force-push or history rewrite is needed.

### Local Windows build

Install Flutter **3.38.5**, Python 3, Visual Studio 2022 Desktop development with C++, and a Windows 10/11 SDK. From the repository root in PowerShell:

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

The bootstrap creates only the missing platform directory from the pinned SDK in a temporary directory and installs the tracked native source. It never overwrites `lib/` or `test/`. The generated `windows/` and `android/` scaffolds are ignored; native source and integration scripts under `tool/` are canonical. If native preparation changes, move the generated platform directory aside after backing up signing material, then rerun bootstrap. Do not manually edit generated platform files without moving the change into the canonical source. Commit the first successfully resolved `pubspec.lock` (not available in the previous source archive) to pin transitive dependencies.

Run `build/windows/x64/runner/Release/notes.exe` with its adjacent DLLs and data. For distribution use the CI portable artifact, which includes the required MSVC runtime.

### Android

Use Flutter 3.38.5, Java 17 and Android SDK. Run `python tool/bootstrap_platform.py android`, `flutter pub get`, the source audits, analyzer and tests. The existing `NOTES_SIGNING_BUNDLE` GitHub secret remains required for a release APK; the workflow verifies the original public certificate before and after signing. Do not commit signing files or passwords. Application ID `com.luna.notes`, versionName `1.0.9`, versionCode `63`. Use the signed CI artifact to update existing installations without clearing data.

## GitHub Actions artifacts

- **Build Notes (Android)** → `Notes-Android` containing `Notes.apk`, SHA-256 and build evidence.
- **Build Notes (Windows)** → `Notes-Windows-x64` containing portable ZIP and SHA-256. Separate `Notes-Windows-build-evidence` contains available audit records, including on failed builds.

Both jobs run source checks, Flutter analyzer and all tests before release compilation. Windows uses the pinned, hash-checked official SDK archive; the application source is not extracted from an archive in CI. Optional Windows signing uses `NOTES_WINDOWS_PFX_BASE64` and `NOTES_WINDOWS_PFX_PASSWORD`; without credentials it remains unsigned. See [SECURITY_RELEASE.md](SECURITY_RELEASE.md).

## Windows use

Extract the portable release to a writable folder and run `notes.exe`. Keep its DLLs, `data` and `icons` alongside it. The vault is in the application-support `Luna Notes` directory, separate from the program. F11 fullscreen, Ctrl+Shift+F Editor Focus, Ctrl+S save, Ctrl+Z/Y undo/redo, Ctrl+F find, Ctrl+wheel zoom. The three-pane workspace, collapsible Library, independent document list, floating bottom editing controls and horizontal page navigator are retained. Use Settings to configure Nextcloud; back up important documents before changing versions.

Performance diagnostics: choose an interaction, enable recording, perform the workload, return and stop, wait four seconds, then refresh/export. Compare the same dense document, monitor, zoom range and input sequence across builds. Framework frame cadence is not presentation FPS. Windows reports the embedder's DXGI adapter and current monitor's nominal mode when available; use an external presentation trace for actual displayed cadence. See [BUILD62_STATUS.md](BUILD62_STATUS.md).

## Credits and previous revisions

Created by Jared Alasa-as. Based in part on Saber; see `LICENSE-SABER.txt` and in-app licenses. Earlier status reports remain in the repository, including [Build 61](BUILD61_STATUS.md), [Build 60](BUILD60_STATUS.md), [Build 59](BUILD59_STATUS.md) and [Build 57](BUILD57_STATUS.md).
