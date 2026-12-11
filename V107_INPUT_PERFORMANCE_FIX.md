# Notes v1.0.7+12 — S Pen/UI and performance changes

- Android native ink capture now excludes the actual laid-out bounds of the note header, pen tray (including expanded popup), bottom tools and navigation controls, so stylus taps reach Flutter UI controls rather than drawing behind them. No toolbar appearance changes.
- Tablet library hides duplicate Home sidebar toggle when the expanded sidebar already contains its own button. Folder/back navigation remains available in nested board views.
- Draw with finger toggle, default OFF, appears in the three-dot menu of both Notes and Creative Board; setting persists across notes and boards. Finger scrolling/panning and two-finger pinch still work, including one-finger panning on Creative Board in Pen mode with finger drawing disabled.
- S Pen eraser code remains unchanged from v1.0.7.
- All completed brush families retain existing bounded raster tiles. Live pen/pencil/calligraphy/fountain now use smaller retained picture chunks; Android pencil grain is grouped into at most 12 draw calls per segment with reusable buffers instead of up to 1600 circles; live highlighter appends stable path geometry without rebuilding it per pointer move, keeping one-pass color compositing.
- About screen reports v1.0.7 build 12 and its test matches; pubspec version 1.0.7+12.

Testing: archived source integrity, structural regression checks and Python preflight. Flutter/Dart compiler and physical S Pen device were unavailable; compilation and device behavior require a GitHub Actions build and on-device trial.
