# README artwork

These are **static, source-informed illustrations**, not Flutter widget renders or device screenshots. All text, sample notes, covers, ink and board content were synthesized for the README. No personal note or account information is included. The existing `assets/logo.png` is retained as the app branding; no application icon or native resource has been redesigned.

Layout provenance (commit `6f1a840ee73fbfaa6303cc618a65bc39b4ca6183`):

- `lib/main.dart`: tablet fixed header, full-width gradient, floating Library, bottom-right creation; desktop independently sized floating panes and compact search; phone Library layout; theme and Settings categories.
- `lib/desktop_workspace.dart`, `lib/responsive_layout.dart`: collapsible desktop/tablet navigation and responsive breakpoints.
- `lib/editor.dart`: desktop formatting/page controls, wide vertical page counter, rich-text and ink layout, Easy Writing Pad and page manager.
- `lib/shared_pen_toolbar.dart`, `lib/change_ink_style.dart`: five-tool tray and style editing concepts.
- `lib/board.dart`: spatial board cards, nested boards, connections and minimap.
- `lib/stationery_cover.dart`, `lib/luna_glass.dart`: journal/portfolio appearance, rounded surfaces and glass preferences.

The geometry, icons, artwork, text/handwriting and material sampling are simplified for static presentation. In particular the appearance preview does not implement real blur, the style preview is not an exact control screenshot and the hero is a composition, not a capture. No animation or performance recording was reconstructed or fabricated.

## Reproduce the illustrations

Run `python assets/readme/render_illustrations.py` in a Python environment with Pillow. The script uses Inter, DejaVu Sans and URW Z003 if available; fallback fonts are used otherwise. Font files are not bundled. The generator is documentation-only; application builds do not run it. All illustrations are WebP, compressed and sized for GitHub. Do not use these as golden UI tests.

## Replace with genuine captures when available

Use Flutter 3.38.5 and a successful release/profile build, with a separate empty test vault and synthetic examples. Capture native-resolution PNG on Windows and Android (phone, portrait tablet, landscape tablet). Record true application actions at their original playback speed, with reduced-motion state documented. Crop private account identifiers, local paths, notifications and personal data. Export compressed WebP/GIF loops at a practical size. For frame pacing use PresentMon/ETW plus app diagnostics, not the apparent smoothness of a GIF. Keep raw footage outside Git. Update captions to distinguish genuine screenshots from these illustrations, and check all relative image paths before committing.
