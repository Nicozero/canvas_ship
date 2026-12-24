# Pixel Selection Architecture

## Scope of the first increment

The first increment introduces a transient, per-pixel selection mask independent of cel storage and canvas input. It supports normalized/clipped rectangular regions, replace/add/subtract/intersect modes, inversion, bounds, and isolated mask copies. The production canvas now exposes a rectangular marquee tool with drag preview, persistent selection bounds, tap-outside deselection, Escape/Ctrl+D clearing, and pinch-gesture cancellation.

Selection is an editor interaction state, not asset artwork. It must not be serialized into project JSON or change cel contents until an explicit pixel operation is committed.

## Design constraints

- Selection targets the active cel/layer, matching Aseprite's default pixel-selection behavior.
- The mask is canvas-sized and stored as a PackedByteArray; it can represent discontiguous regions and is suitable for future lasso and color-based selection. The array is row-major (`y * width + x`) with `1` for selected pixels and `0` for unselected pixels.
- Rectangle coordinates are half-open (left/top included, right/bottom excluded), matching Godot Rect2i and Image region APIs.
- Input rectangles are normalized and clipped to canvas bounds.
- Replace, add, subtract, and intersect are set operations over the mask.
- Bounds are recalculated only after a changed selection operation.
- The selection model never mutates the cel or its shared exposure references.

## Implementation sequence

1. **Mask core:** scripts/core/pixel_selection.gd and headless tests for geometry, clipping, boolean modes, inversion, bounds, and copy isolation.
2. **Rectangular marquee UI:** drag preview, persistent selection outline, clear/deselect, and safe interaction with pinch navigation.
3. **Selection clipboard:** copy/cut/paste selected pixels with canvas clipping and explicit destination position.
4. **Move selected pixels:** floating preview while dragging; commit as one sparse cel undo transaction; cancel restores source exactly.
5. **Transforms:** horizontal/vertical flip and 90-degree rotation first; scale and arbitrary rotation only after interpolation rules are defined.
6. **Additional selection tools:** ellipse, lasso, magic wand, color-range and selection modifiers.

## Aseprite behavioral references

- https://github.com/aseprite/docs/blob/main/selecting.md
- https://github.com/aseprite/api/blob/main/api/selection.md
- https://github.com/brickviking/aseprite-docs/blob/main/keyboard-shortcuts.md

Dankyanz implements the behavior independently in GDScript. Aseprite source and documentation are behavioral references, not source-code templates.

## Godot API references

- https://docs.godotengine.org/en/stable/classes/class_image.html: get_region, blit_rect, and blit_rect_mask support later pixel-region operations.
- https://docs.godotengine.org/en/stable/classes/class_control.html: canvas input should remain filtered through the existing custom Control _gui_input path.

## Validation

The mask core is validated headlessly through tests/test_runner.gd. Canvas integration must additionally test mouse/touch drags, pinch cancellation, selection boundaries at all canvas edges, active-layer locking, linked cels, undo/redo, and portrait/landscape layouts.

The mask core and first rectangular marquee increment are implemented. Headless tests cover clipped mask geometry, set operations, inversion, bounds, copy isolation, inclusive marquee drag endpoints, deselection, and pinch cancellation. Selection remains transient editor state; clipboard, cut/copy/paste, moving pixels, transforms, lasso, and color-based selection are not implemented.
