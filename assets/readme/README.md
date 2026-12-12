# Notes product artwork

The README uses directly embedded looping GIFs. They are reconstructed source-informed illustrations with synthetic content, not live recordings or performance measurements. Build 65 adjusts the illustrated tablet button margins and header alignment and depicts black-tinted glass independently of material opacity. Exact runtime appearance requires real captures after validation.

Run `python assets/readme/render_build65.py` with Pillow, NumPy and CairoSVG from the repository (generation is optional; finished assets are tracked). It uses `render_illustrations.py` and the original `assets/logo.svg`. Existing static artwork, MP4 and selected earlier GIFs are retained. The primary README no longer requires video playback. Respect viewer settings that stop animation. No private files or app vault are used.
