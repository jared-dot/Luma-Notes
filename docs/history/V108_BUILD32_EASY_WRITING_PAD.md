# Notes 1.0.8+32 — Easy Writing Pad

Based on Build 31. The Notes editor's fit command now fits to width. The Easy Writing Pad has a toolbar toggle, border-only surface, matching corner triangles and a top-center move grip. Main view is fit-width/scroll-only while active; the pad uses fixed 4x relative to fitted page scale. Both resize together, bounded by viewport and a two-million physical-pixel surface budget. The live clipped page reuses existing document and ink rendering rather than full-page screenshots. The main view receives committed ink on pen-up. Normal adaptive rendering resumes on close.

No changes to sync protocol, native Android bridge source, signing, or Creative Board source. The precision surface uses existing native input where available and Flutter fallback otherwise. Static checks only; analyzer, tests, APK compilation, physical-device latency, and visual fidelity remain to be verified.
