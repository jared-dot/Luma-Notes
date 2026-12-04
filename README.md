# Notes — 1.0.9+44

Local-first Flutter handwriting, rich text, and Creative Board app with Android native ink and PDF support. Android package: `com.luna.notes`.

## Android build

Place this source archive in the repository root as `Notes-source.zip`, and the restored workflow at `.github/workflows/build-android.yml`. Restore the original private `NOTES_SIGNING_BUNDLE` repository secret under Settings → Secrets and variables → Actions. Never commit the bundle, keystore, or password. The workflow uses Flutter 3.38.5 and Java 17, generates the Android scaffold, runs checks, and builds and verifies the signed APK. Download `Notes-Android` from the successful Actions run.

This is an unverified Build 44 candidate. See `BUILD44_STATUS.md` for actual scope, known limitations, and validation status. See `TEST_PLAN.md` for earlier regression coverage. The signing identity and package are unchanged. No private signing key is included.
