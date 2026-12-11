# Notes v1.0.7 (+10)

- Creative Board: Copy remains in the selected-object / lasso-selected-drawing context.
- A floating Paste + X control appears above the contextual toolbar whenever an object selection has been copied.
- Paste stays available after each insertion, until X or a new Copy replaces the clipboard.
- Pasted items are independent object copies; selected internal connections are remapped to the new object IDs.
- Nested-board cards are copied **as links**, retaining the original nested board target, not cloning the board.
- Lasso offers Freehand/Rectangle before a selection and switches to the selection context when items are selected.
- Retains v1.0.6 area-eraser stroke splitting implementation and original UI/icon design.

Note: Flutter toolchain was unavailable here; compilation and device interaction have not been verified.
