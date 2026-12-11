# v1.0.5+6 — Attachment layout correction

- Removed the permanently reserved control margins (56 top, 16 bottom and 16 on each side) from attachment layout. The selection UI is now stacked over the content, including the table menu. Controls still hide when deselected. Saved width fractions retain their previous scale.
- The page-flow estimator and read-only page renderer use the reduced frame geometry. Image and audio frames include their 1-unit border; table height remains content-driven.
- Text layout skips narrow exclusion slots and backs up to a whitespace boundary rather than splitting an ordinary word alongside an object. Very long words still use ordinary wrapping on unobstructed lines. This is not a full Unicode line-break implementation.
- The Windows workflow is an initial build-only workflow. The shared Flutter editor and Flutter ink fallback can be built for desktop; native Android PDF import/rendering, audio playback, rich clipboard and Wi-Fi-only sync checking are not ported. Test locally before enabling cloud sync. The desktop workflow does not modify Android signing or the Android workflow.
- Existing version 1.0.5+6 retained for a hotfix. Source-level changes and archive integrity checked; Flutter and Windows compilation and runtime tests not executed here.
