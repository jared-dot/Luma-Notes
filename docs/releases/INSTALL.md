# Installing Notes

Download published builds from https://github.com/jared-dot/Luma-Notes/releases .

## Android

Download the signed APK, allow installation from the selected source when Android asks, and install. Back up important notes before updating. An existing Notes installation must use the matching permanent signing certificate; do not uninstall or clear data just to bypass an update error.

## Windows x64

A reported Defender ASR reputation-policy restriction may prevent Notes from launching. Do not bypass the restriction. See https://github.com/jared-dot/Luma-Notes/blob/main/docs/releases/WINDOWS_ASR.md before installing on affected systems.

Extract the complete portable ZIP to a writable location. Open `notes.exe`; keep the adjacent DLLs, data and icon resources together. Do not run the executable directly from inside the archive. Your local vault is stored separately from the program directory. Back up notes before changing versions.

Compare SHA-256 checksums against the published release. The Windows executable is Authenticode signed only when the release job is configured with a valid signing certificate. An unknown-publisher warning is not the same as a malware detection. Do not disable security tools or run a quarantined file. For detailed security and signing guidance, see https://github.com/jared-dot/Luma-Notes/blob/main/docs/releases/SECURITY_RELEASE.md .

For synchronization, open Settings and configure your own Nextcloud account. Optional sync is not a substitute for a separate backup. Verify important notes and conflict choices before relying on a new release.

## Troubleshooting

Check the release notes and open a report at https://github.com/jared-dot/Luma-Notes/issues . Include the platform, application version and reproducible steps. Do not share private notes, credentials or signing material.
