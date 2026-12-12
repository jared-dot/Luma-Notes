# Documentation

Start here for development, testing and releases. Historical reports record what was known at their respective revisions; they do not establish current runtime behavior.

## Current status

- [Build 65 Hotfix 1](history/BUILD65_HOTFIX1_STATUS.md) — restore the original mobile floating editor headers on tablets.
- [Build 65](history/BUILD65_STATUS.md) — material, tablet and release candidate status.
- [Windows ASR investigation](releases/WINDOWS_ASR.md) — release restriction and Microsoft submission.

- [Build 64 Hotfix 1](history/BUILD64_HOTFIX1_STATUS.md) — implementation and original validation record.
- [Repository cleanup and showcase](releases/SHOWCASE_STATUS.md) — latest documentation revision and confirmed baseline CI.
- [Build 64](history/BUILD64_STATUS.md) — implementation details and outstanding device checks.

## Development

- [DEVELOPMENT](development/DEVELOPMENT.md)
- [V104 LUNA SPATIAL ENGINE](development/V104_LUNA_SPATIAL_ENGINE.md)
- [Media generation and hosting](development/MEDIA.md)

## Testing

- [TEST PLAN](testing/TEST_PLAN.md)

## Releases and security

- [RELEASE NOTES](releases/RELEASE_NOTES.md)
- [SECURITY RELEASE](releases/SECURITY_RELEASE.md)
- [Installation](releases/INSTALL.md)

## Technical audits

- [ATTACHMENT REVIEW](audits/ATTACHMENT_REVIEW.md)
- [V104 AUDIT](audits/V104_AUDIT.md)

## Historical build reports

- [AMOLED UPDATE](history/AMOLED_UPDATE.md)
- [BUILD44 STATUS](history/BUILD44_STATUS.md)
- [BUILD45 STATUS](history/BUILD45_STATUS.md)
- [BUILD46 STATUS](history/BUILD46_STATUS.md)
- [BUILD47 STATUS](history/BUILD47_STATUS.md)
- [BUILD48 STATUS](history/BUILD48_STATUS.md)
- [BUILD49 STATUS](history/BUILD49_STATUS.md)
- [BUILD50 STATUS](history/BUILD50_STATUS.md)
- [BUILD57 STATUS](history/BUILD57_STATUS.md)
- [BUILD58 STATUS](history/BUILD58_STATUS.md)
- [BUILD59 STATUS](history/BUILD59_STATUS.md)
- [BUILD60 STATUS](history/BUILD60_STATUS.md)
- [BUILD61 STATUS](history/BUILD61_STATUS.md)
- [BUILD62 STATUS](history/BUILD62_STATUS.md)
- [BUILD63 STATUS](history/BUILD63_STATUS.md)
- [BUILD64 HOTFIX1 STATUS](history/BUILD64_HOTFIX1_STATUS.md)
- [BUILD64 STATUS](history/BUILD64_STATUS.md)
- [NATIVE INK STATUS](history/NATIVE_INK_STATUS.md)
- [POLISH STATUS](history/POLISH_STATUS.md)
- [UI REVISION STATUS](history/UI_REVISION_STATUS.md)
- [V103 STATUS](history/V103_STATUS.md)
- [V104 REVISION STATUS](history/V104_REVISION_STATUS.md)
- [V104 SPATIAL REFINEMENT](history/V104_SPATIAL_REFINEMENT.md)
- [V104 STATUS](history/V104_STATUS.md)
- [V105 GLASS DESKTOP STATUS](history/V105_GLASS_DESKTOP_STATUS.md)
- [V105 LAYOUT HOTFIX](history/V105_LAYOUT_HOTFIX.md)
- [V105 ROTATION BLUR STATUS](history/V105_ROTATION_BLUR_STATUS.md)
- [V105 STATUS](history/V105_STATUS.md)
- [V106 BUILD9 FIX](history/V106_BUILD9_FIX.md)
- [V106 INK POLISH](history/V106_INK_POLISH.md)
- [V106 PEN FIXES](history/V106_PEN_FIXES.md)
- [V106 STATUS](history/V106_STATUS.md)
- [V107 CHANGES](history/V107_CHANGES.md)
- [V107 INPUT PERFORMANCE FIX](history/V107_INPUT_PERFORMANCE_FIX.md)
- [V107 LARGE BOARD PERFORMANCE](history/V107_LARGE_BOARD_PERFORMANCE.md)
- [V107 STYLUS ZOOM SHAPES PAGES](history/V107_STYLUS_ZOOM_SHAPES_PAGES.md)
- [V107 UNIFIED TOOLBAR HIGHLIGHTER](history/V107_UNIFIED_TOOLBAR_HIGHLIGHTER.md)
- [V108 APPROVED CHANGES](history/V108_APPROVED_CHANGES.md)
- [V108 BUILD28 SYNC TILE FIX](history/V108_BUILD28_SYNC_TILE_FIX.md)
- [V108 BUILD30 RECOVERY LOD](history/V108_BUILD30_RECOVERY_LOD.md)
- [V108 BUILD31 ZOOM HIERARCHY](history/V108_BUILD31_ZOOM_HIERARCHY.md)
- [V108 BUILD32 EASY WRITING PAD](history/V108_BUILD32_EASY_WRITING_PAD.md)
- [V108 BUILD33 STABILITY](history/V108_BUILD33_STABILITY.md)
- [V108 BUILD34 LIST OVERVIEW](history/V108_BUILD34_LIST_OVERVIEW.md)
- [V108 CI BUILD17 FIX](history/V108_CI_BUILD17_FIX.md)
- [V108 CONSOLIDATED RENDER BUILD24](history/V108_CONSOLIDATED_RENDER_BUILD24.md)
- [V108 EASY WRITING PAD 4 PASS](history/V108_EASY_WRITING_PAD_4_PASS.md)
- [V108 FINAL BUILD21](history/V108_FINAL_BUILD21.md)
- [V108 NATIVE FRONT BUFFER BUILD23](history/V108_NATIVE_FRONT_BUFFER_BUILD23.md)
- [V108 NAVIGATION THEME FIX](history/V108_NAVIGATION_THEME_FIX.md)
- [V108 PERFORMANCE BUILD20](history/V108_PERFORMANCE_BUILD20.md)
- [V108 RENDER LOD BUILD22](history/V108_RENDER_LOD_BUILD22.md)
- [V108 SYNC TILES BUILD25](history/V108_SYNC_TILES_BUILD25.md)
- [V108 VECTOR PERFORMANCE BUILD19](history/V108_VECTOR_PERFORMANCE_BUILD19.md)
- [V109 BUILD35 STATUS](history/V109_BUILD35_STATUS.md)
- [V109 BUILD36 STATUS](history/V109_BUILD36_STATUS.md)
- [V109 BUILD37 STATUS](history/V109_BUILD37_STATUS.md)
- [V109 BUILD38 STATUS](history/V109_BUILD38_STATUS.md)
- [V109 BUILD39 STATUS](history/V109_BUILD39_STATUS.md)
- [V109 BUILD42 CANDIDATE](history/V109_BUILD42_CANDIDATE.md)
- [V109 BUILD43 STATUS](history/V109_BUILD43_STATUS.md)

## Root files

The root retains `README.md`, `LICENSE-SABER.txt`, `SIGNING_CERTIFICATE.txt`, `pubspec.yaml`, `analysis_options.yaml` and `.gitignore`. Application and build directories are unchanged. `SIGNING_CERTIFICATE.txt` is the public certificate fingerprint required by CI, not private signing material.
