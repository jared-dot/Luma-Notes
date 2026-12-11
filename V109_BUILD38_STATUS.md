# Notes v1.0.9+38 — toolbar and list corrections

Build 37 is the base. Drawing tile/LOD, native ink bridge, sync transport and signing files are unchanged. Floating toolbar movement is local to the overlay and clamped by available workspace. The expanded full-width toolbar may only move vertically when no horizontal room is available; the collapsed circle can move on both axes. The current pen opens its settings with one tap; a different pen selects immediately. The full color wheel remains within pen settings.

Automatic ordered list conversion requires a positive integer, period, and space at the start of a plain paragraph. The displayed number is derived from the document's ordered list sequence, not from arbitrary typed starting values. Existing `flowJoin`/`flowContinuation` metadata drives the first paragraph marker suppression in the editor, thumbnails, PDF export and Easy Writing Pad. Previously saved artificial breaks without that metadata cannot be inferred safely.

New regression tests cover auto-formatting, continued markers and gestures. Static checks only; Flutter analysis, compilation, automated test execution and hardware behavior are not verified here.
