# Notes 1.0.9+60 — implementation and audit

Foundation: exact recovered Build 59 Hotfix 1, not a restart. The original Build 59 CI logs showed 287 passing tests and one desktop document row overflow; the hotfix is retained. This build has not been run through Flutter CI here. No device measurements are claimed.

## Implementation

- List rows now use StationeryCover with the same title, color, style and board/folder metadata as Gallery. Existing list virtualization and variable height remain; bounded excerpt caching avoids repeated extraction. No additional rendered-page thumbnail pipeline is needed for covers. The existing stationery engine, not a new custom-artwork implementation, determines cover features.
- Shared libraryRootDocument filters nested boards from Home and top-level Boards, counts and frequent/pinned groups. Valid child relationships remain unchanged, including children of trashed parents. Missing/deleted-parent orphans remain recoverable. Existing explicit child navigation remains. Root search excludes children rather than displaying parent-qualified results.
- Notes and Board reserve a dedicated header on landscape tablets and Windows; phone/portrait tablet fades remain. Desktop text controls occupy an upper toolbar. Page geometry is unchanged; viewport padding and minimap exclusion positions adapt to the reserved areas. Duplicate desktop workspace title and note-close actions are removed. Board close remains for nested workspace sessions. Existing page manager, navigation and overflow remain.
- Desktop formatting bar reuses Quill selection and document-range formatting, existing attachment operations and anchored Luna menus. It exposes paragraph styles, font/size, bold/italic/underline/strike, colors and highlighting, alignment, indentation, line spacing, lists, images, audio, tables, text boxes and PDF. Object tools are conditional on selection. The row horizontally scrolls if necessary rather than wrapping; keyboard focus on the toolbar is excluded to retain editor focus. Full keyboard traversal and end-to-end focus preservation have not been verified.
- Notes utility group orders Fit/View, Lock, Lasso, Shapes, Change Style, Add; narrower layouts use two rows. Fit/View contains fit-width, Easy Writing Pad and scroll/view actions. Board uses its supported Pan, Lasso, Connect, Change Style, Add. Existing style selection/configuration and ink modification engine retained. Pen illustrations and shared popup controller retained. Actual optical balance and hit targets require screenshots/device review.
- PNG export scope current/all, sequential rendering, numbered filenames, archive encoding in compute, progress/cancel, explicit image decoding before capture and image disposal. Uses read-only page surfaces without edit overlays; previous 1.5x logical export scale is retained, with 16,384 edge and 32 MP guards, 128 MiB aggregate encoded PNG guard, and native PDF 4096 edge limit. Unsupported sizes fail explicitly, not downsample. Existing PDF export scale cap retained. All-page delivery is ZIP, not individual folder writes. Cancellation is cooperative between operations; native decode/render and ZIP compression are not instantly interruptible. No file is selected/written until generation succeeds; platform write failure can still leave partial output. Actual image fidelity, mixed paper, PDF background output and memory behavior are unverified.
- List/Gallery fade with reduced-motion handling and outgoing controls disabled; existing pane and pen popup animations retained. Complete app-wide motion audit, all responsive breakpoint animations, EWP transitions and rapid reversal behavior are not verified.
- Timing diagnostics include batches/received/accepted samples and additional interaction labels. Previous timestamp capture is retained. No verified FPS change, GPU profiling or incremental save optimization in this build.

## Audit scope and limitations

| Area | Result |
|---|---|
| Library hierarchy, cover, list and header | Targeted source changes; new and extended regression tests |
| Notes formatting and toolbar | Targeted source changes; desktop workspace and EWP entry tests extended |
| Board minimap, native input exclusion, utility toolbar | Targeted source changes; hardware QA pending |
| PNG export | Source implementation and naming/archive/budget tests; actual export integration pending |
| Rich text, tables, collision, pagination, Long resizing, selection | Existing implementation retained; comprehensive runtime audit incomplete |
| Native ink, history, cache, LOD, persistence, sync | Existing architecture retained; not independently re-certified |
| Windows services | Existing C++ retained; native front-buffer ink and prediction remain outstanding |
| Cross-page drag and keyboard | Previous edge cases and offscreen cross-page drag remain incomplete |
| Desktop session navigation | Existing single live session; separate windows and full cursor restoration outstanding |
| Animation and accessibility | Targeted changes, not a complete app-wide/device audit |
| Performance | Diagnostic and bounded UI work; no measured improvements or complete profiling |

## Validation

Static source preflight, Easy Writing Pad audit, Windows source audit, archive verification, Python syntax and YAML parsing are run locally. Four new Flutter tests and extended existing tests are included. No tests skipped. Flutter/Dart and Windows SDK unavailable here: analyzer, test execution, Android APK, Windows executable, device/sync/export verification all require CI or physical testing. Build 60 is a final-feature candidate, not a certified release. Run both existing workflows before installing. Back up important notes before testing export and layout changes.

## Hotfix 1 — Vault lifecycle
Both original Build 60 CI jobs passed analysis and 291 of 292 tests. The nested-board test failed after synchronous persistence scheduled a microtask, then disposed the Vault before delivery. The fix guards both scheduling and delivery against disposal while preserving coalesced notifications for live Vaults. Disposal cancels the pending idle view timer; delayed view updates are ignored after disposal. Already committed data remains persisted; pending view-only updates are canceled on disposal. The original failing test is unchanged. Two additional regression tests cover notification coalescing/disposal and cancellation of the rescheduled idle view timer during handwriting. No test bypass or workflow change. Static source, Writing Pad (8/8) and Windows (12/12) checks passed on the hotfix. Flutter SDK unavailable locally; the corrected suite and native builds remain unverified until CI runs.
