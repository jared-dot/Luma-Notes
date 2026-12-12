# Notes 1.0.9+35

Base: 1.0.8+34. Source-only candidate, not a verified APK release.

- Persisted logical widths: new notes use 400 logical units; existing valid widths are preserved. Newly added pages inherit the current page width. Legacy missing widths use the first known valid width in the note, otherwise 400. No original stroke coordinate migration is attempted. Earlier wrongly saved geometry cannot be reconstructed without its original width; device sync comparison is necessary.
- Continuous page view by default, retaining explicit existing view choices.
- Blank untitled note cleanup after editor route completion/final save. New never-synced blank notes can be removed locally; existing blank notes go to Recently deleted. Named blank notes and content (including empty list markers) are protected; sync errors/conflicts skip cleanup.
- Rename menu for notes and boards in both grid and compact list. Creative Board title opens the same anchored glass popup API as Notes, showing name, folder, created/modified dates.
- HTTP 423 note upload: bounded retry of the exact conditional PUT (1s, then 2s), existing backoff on persistent failure, lock-specific message; no server-side lock bypass. Permanent server lock cannot be fixed by client retries alone.
- Shared 3D pen toolbar with five original pen graphics left and horizontally scrollable tools right on narrow layouts; per-pen settings opened by double tap, wheel remains within pen settings only. Context selection controls retained. Tablet/phone ergonomics need runtime testing.
- History focus: restore same-page scroll anchor/offset before revealing changed content; only recenter axes that need it. Board camera stays put for visible edits.
- Cross-page native selection is NOT implemented; each spatial page still has its own Quill document and selection handles. No unsafe partial cross-page cut/edit implementation.
- Build 34 list logic, cache and native ink source unchanged. Flutter analyzer, tests, compilation, and real device behavior have NOT been executed in this environment.
