# Product media and capture instructions

The README uses the original Notes icon, the existing Build 64 H1 platform illustrations, a new cross-platform composition, seven looping GIFs and a 42-second silent H.264 product tour. All are synthetic, source-informed illustrations. They are not genuine app screenshots, native animation recordings, presentation traces or claims about performance. The motions and panel positions are simplified reconstructions, not a reproduction of every control or optical effect. Do not use them as golden UI tests.

## Reproduction

The existing `assets/readme/render_illustrations.py` renders static source-informed artwork using Pillow. Run it from the repository root, then run `python assets/readme/render_showcase.py` in an environment with Pillow, NumPy, CairoSVG and FFmpeg (libx264). The second generator creates the hero, GIFs and MP4. Use available system fonts; none are distributed with the repository. No application build depends on this media tool. Actual runtime capture is preferred for future replacements: use synthetic notes and omit credentials, private filenames, account data and notifications.

## Host the MP4 on GitHub

The included MP4 is H.264/yuv420p, 1280×720 and below the documented 10 MB free-plan video attachment limit. The README links to the tracked file and includes an animated GIF fallback; it does not claim a relative MP4 embeds a player.

1. Open a new issue or an existing public showcase issue on the Notes GitHub repository.
2. Drag `assets/readme/videos/notes-product-tour.mp4` into its description/comment box. GitHub inserts a hosted attachment URL when the upload completes. Publish the issue or comment if needed to retain the attachment and test access.
3. Copy the actual generated attachment URL. Edit the README under “Meet Notes,” replacing the linked preview with the hosted URL on a separate line, and retain the GIF/MP4 fallback link.
4. Preview the rendered README on GitHub and open it in a signed-out browser. Verify the player works and the URL is accessible. Keep the attachment available. If it only renders as a link, keep the fallback and do not claim inline playback.

Official instructions: https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files . No attachment has been uploaded from this environment.
