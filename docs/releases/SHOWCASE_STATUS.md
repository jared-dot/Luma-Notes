# Repository cleanup and product showcase

Baseline: `2452758cb7ab08c92012b24f92326dec294828be`, Build 64 Hotfix 1, version 1.0.9+64. Both baseline GitHub Actions runs completed successfully: [Android](https://github.com/jared-dot/Luma-Notes/actions/runs/48923561158) and [Windows](https://github.com/jared-dot/Luma-Notes/actions/runs/48923561167). This does not certify physical-device behavior or the new documentation revision.

The updater moves 68 root Markdown documents into categorized documentation folders, creates a documentation index, checks tracked references before moving, rewrites local Markdown links, organizes prior README-only art and installs new showcase media. The signing fingerprint and licensing remain at root. The Windows workflow's portable README copy uses the standalone installation guide; compilation, signing and validation commands remain unchanged. App source and version are unchanged.

The hero, seven GIF loops and 42-second H.264 MP4 are source-informed reconstructions using synthetic sample content. No actual runtime recording or performance measurement is implied. GIF frame/duration/loop metadata and MP4 decode/codec/duration are checked offline. Hosting a GitHub attachment and signed-out player verification require the repository owner. The README retains a relative MP4 link and GIF fallback in the meantime.

Direct cloning is unavailable in the development environment. The updater verifies the exact baseline and clean worktree, checks all tracked non-document references locally, stages changes outside the checkout, validates new relative links, and restores the original changed files if a write fails. The PowerShell updater and complete post-cleanup Flutter preflight, analyzer, regression suite and release builds must still run on Windows or CI. No remote commit, push, tag or publication was performed. See [media instructions](../development/MEDIA.md) and [relocation map](RELOCATION_MAP.md).

## Offline validation of this delivery

- Remote tree: 232 tracked files; 69 root Markdown files including README. The relocation map covers 68 documentation files. The signing certificate path and the Windows portable README copy line were inspected, as were the four current source/infrastructure preflight scripts.
- New README link destinations verified against planned paths. The complete tracked-reference scan and link relocation run locally before writes; the full transformation has not run against the physical Windows checkout.
- Seven GIFs fully decoded, with infinite looping and approximately 5.96 seconds of duration each. MP4: H.264/yuv420p, 1280×720, 42 seconds, full FFmpeg decode passed. Source-informed artwork was visually checked and obvious reconstruction artifacts corrected.
- Payload SHA-256 and ZIP integrity checks passed. PowerShell execution, post-cleanup CI, genuine device captures and signed-out GitHub video player verification remain outstanding.
