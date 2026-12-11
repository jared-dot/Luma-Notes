# v1.0.5 rotation and blur refinement
- Image and ink-lasso rotation grip: 19 logical px icon, 20 px connector, 44 px touch surface, accent color, no background. Image grip uses a composited overlay so it does not reserve text space.
- Audio rotation disabled in editor, read view and page-flow measurement. Tables/text boxes remain upright. PDF backgrounds unchanged.
- Image rotation uses existing projected rectangular bounds for text flow and collision. Lasso rotation snaps near right angles and refreshes completed ink. Existing page-bound clipping remains.
- Header/footer use a single reduced-strength backdrop blur with a continuous gradient mask instead of eight discrete strips.
- Version remains 1.0.5+6. Existing workflows unchanged.
- Runtime verification required: Flutter SDK not available in generation environment. Test overlay hit testing, zoom, scrolling, blur compositing on Android/Windows, lasso rotation near page edges and undo/redo. Existing lasso resize/move/delete controls retained.
