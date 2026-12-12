# Notes v1.0.7 navigation and theme hotfix

- Fixed sidebar Settings navigation: do not pop the main route before opening Settings. Android back returns to the still-open sidebar.
- Added a visible menu/back-to-sidebar button to Settings.
- The library root intercepts Android Back: close sidebar, clear selection, or return to Home rather than exiting unexpectedly. Nested pushed routes still pop normally.
- Changed shared header and top fade color to match the active scaffold background, honoring AMOLED black ON/OFF.
- Version: 1.0.7+11. No editor or Creative Board tools changed.

Android predictive-back system animations require AndroidManifest application attribute android:enableOnBackInvokedCallback="true" on Android 13+ and Flutter/Android toolchain support. This archive contains Flutter source, not an Android project or manifest; enable that attribute in the generated Android app project or GitHub workflow. Flutter PopScope is used to make back handling predictive-back compatible, but full platform animation has not been tested.

Build and device testing unavailable in this environment.
