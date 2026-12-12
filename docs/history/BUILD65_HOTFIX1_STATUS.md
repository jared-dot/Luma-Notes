# Build 65 Hotfix 1 — original mobile floating tablet header

Baseline: `3929f42669e8b2b8c0887d3b762bf8e50d3004e9`, Build 65. Version remains `1.0.9+65`; this is a scoped hotfix, not a new public version.

## Source changes

- `LunaLayoutSpec.separateEditorHeader` is desktop-only, including narrow desktop windows. Portrait, landscape and split-screen Android use the existing mobile architecture regardless of toolbar width.
- Notes viewport and Creative Board canvas extend to the top edge on touch layouts. The existing shared `LunaGlassEdge` sits at y=0 and retains the phone's 150 dp (Notes) / 155 dp (Board) height, exact opacity stops and IgnorePointer. Removed the obsolete 44 dp strip branch. Windows keeps its reserved header and no fade.
- Notes explicitly passes its actual workspace color into the gradient, including the existing soft-black AMOLED workspace. Other callers (including Library and Board) keep their existing theme tint. No extra backdrop filters, opaque header layers or blur overrides.
- Wide tablet toolbar, Page sidebar, side page navigator and board minimap placement remain governed by the existing responsive width rules. The existing mobile top-page gutter, selection viewport bounds, zoom gutter correction, native ink viewport key/exclusions and Easy Writing Pad paths are reused, not rewritten. Board's existing miniTop/shot-list padding now follow the same mobile policy. These paths were inspected, not device-tested.
- Add stable viewport keys for regression assertions and an optional isolated Board preview-cache directory for the real asynchronous widget test; ordinary board cache path unchanged.
- Update the outdated Build 60 expectation and preflight guard, add targeted Note/Board geometry, rotation/state identity, desktop policy, gradient and pointer-pass-through tests. Keep prior tests.

## Validation and remaining checks

GitHub confirms the exact Build 65 baseline Android run 48930594812 and Windows run 48930594681 succeeded, each with 326 tests passed. This is baseline evidence only. The source anchors were checked against the audited commit; the local patch plan and ZIP were checked offline. No Flutter SDK, Windows PowerShell or device runtime is available in this environment. New tests, full preflight and release compilation must run after applying the package; do not describe the hotfix as compiled or visually verified yet.

On-device checklist: compare phone, portrait/landscape tablet, narrow split-screen and Windows. Scroll the first page behind the header in text, scroll and ink modes; verify page navigation, page sidebar, zoom/pinch/fit-to-width, selection, Easy Writing Pad, native stylus exclusion and board selection/pen/minimap/shot-list geometry. Verify light, dark, AMOLED, both material modes and accessibility settings. Confirm no header seam, no pointer interception outside controls and no regression to Windows layout or scroll behavior. Existing AMOLED material corrections, README, signing, data formats, CI workflows and performance engines remain unchanged. Windows ASR remains an external release limitation.
