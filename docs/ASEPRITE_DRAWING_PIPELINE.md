# Drawing Pipeline Reference: Aseprite-Inspired Design

**Status:** implementation notes for the Godot 4.8 editor.
**Reference source:** [Aseprite source repository](https://github.com/aseprite/aseprite), inspected at the source revision linked below. This document records architectural behavior and the Dankyanz adaptation; it does not copy Aseprite implementation code.

## Reference implementation inspected

- [`tool_loop_manager.cpp`](https://github.com/aseprite/aseprite/blob/d961cbb156bd711f9ee186e574fd347755157572/src/app/tools/tool_loop_manager.cpp) owns the pointer gesture lifecycle. Press initializes a stroke, movement advances it, release performs any final step, and `end()` commits or rolls back the tool loop.
- [`tool_loop_impl.cpp`](https://github.com/aseprite/aseprite/blob/d961cbb156bd711f9ee186e574fd347755157572/src/app/ui/editor/tool_loop_impl.cpp) creates a per-gesture drawing context and destination canvas. Its commit path finalizes the canvas and transaction; rollback discards the uncommitted edit.
- [`transaction.cpp`](https://github.com/aseprite/aseprite/blob/d961cbb156bd711f9ee186e574fd347755157572/src/app/transaction.cpp) groups commands into one undo-history transaction and supports rollback before commit.
- [`ink_processing.h`](https://github.com/aseprite/aseprite/blob/d961cbb156bd711f9ee186e574fd347755157572/src/app/tools/ink_processing.h) processes image scanlines through cached source/destination pixel iterators, applying masks without repeatedly resolving each pixel through a high-level container.
- [`inks.h`](https://github.com/aseprite/aseprite/blob/d961cbb156bd711f9ee186e574fd347755157572/src/app/tools/inks.h) selects specialized paint, eraser, fill and effect processors before the stroke is applied.

## Behaviors to reproduce in Godot

1. **One session per gesture.** Capture the active cel, tool settings, symmetry and source context once at pointer-down. Reuse them through movement; commit one undo action on release.
2. **Incremental input.** Interpolate between pointer samples so a fast movement does not leave holes. Keep tap gestures independent and do not merge separate taps into one undo action.
3. **Dirty-region invalidation.** Track the pixels and bounds actually changed. Refresh only dependent artwork and metadata; do not rebuild unrelated UI controls.
4. **Stable source and destination semantics.** Keep the pre-edit values needed for undo and apply changes to the active cel. A cancel path must restore the exact original pixels.
5. **No-op elimination.** If the operation changes no pixels, it must not leave an undo entry or trigger downstream refresh work.

## Current Dankyanz mapping

| Concern | Dankyanz implementation |
|---|---|
| Gesture lifecycle | `PixelCanvas._pointer_down()`, `_pointer_move()`, and `_pointer_up()` |
| Cached per-gesture context | `PixelCanvas._begin_stroke_context()` |
| Input interpolation | `PixelCanvas._stamp_line()` (Bresenham) |
| Sparse undo transaction | `StudioState.push_undo_cel()`, `record_undo_pixel()`, and `commit_pixel_undo()` |
| Pixel mutation | `PixelCanvas._write_stroke_pixel()` |
| Texture refresh | `PixelCanvas._refresh_active_layer_texture()` and `_flush_active_layer_texture_refresh()` |
| Timeline pixel status | `TimelineView.refresh_pixel_state()` updates existing cel buttons without reconstructing the timeline |
| Frame thumbnails | `FrameStripView.refresh_thumbnail()` evicts only the edited frame's thumbnail cache entry |
| Save scheduling | `ProjectPersistence` marks state dirty and uses the main scene's debounce scheduler |

## Current optimization in this change

A completed brush/erase/fill/shape edit does not change frame order, layer order, cel links, component placement or timeline control structure. Previously, the pixel-modified callback invalidated the timeline structure and rebuilt all timeline controls after every completed gesture. It also cleared thumbnail caches globally.

The updated path refreshes the edited frame and any frames sharing its cel, updates existing timeline cel indicators in place, and avoids rendering the collapsed preview. This follows Aseprite's principle of invalidating only the region/views affected by the operation.

## Remaining work

- The active canvas now keeps a persistent composite `Image` and recomposes only changed pixel coordinates across visible layers for ordinary drawing edits. Full-frame rendering remains the fallback for context changes and mounted-component transforms.
- The dirty-pixel compositor is regression-tested against the full renderer for normal, multiply, screen, and add blend modes, including opacity and erasing an upper-layer pixel to reveal a lower layer.
- Frame thumbnails, onion overlays, and expanded preview refreshes are now coalesced after rapid pixel edits; timeline indicators and undo/redo availability remain immediate.
- Measure CPU recomposition and GPU upload costs separately on the target Android device. Godot's `ImageTexture.update(image)` avoids reallocating texture storage when dimensions/format are unchanged, but it still replaces the texture image; it is not a partial-rectangle upload API. CPU work is now dirty-pixel scoped, while texture upload remains full-image.
- Rapid-tap coverage verifies twelve separate sparse undo transactions, incremental composite parity with the full renderer, and linked-exposure consistency. The debug Performance Diagnostics overlay separates CPU composition time from `ImageTexture.update()` time and reports dirty-pixel and refresh counts (including symmetry copies), allowing target-device profiling to identify the remaining bottleneck. Cancellation/rollback and actual Android timing remain to be validated.

## Licensing and porting boundary

The inspected Aseprite source files carry Aseprite's End-User License Agreement notice. Dankyanz uses the source as a behavioral and architectural reference and implements the required behavior independently in GDScript; do not copy source blocks or assume the source is available under a permissive open-source license.

## Independent animation playback

Aseprite implements two distinct UI commands: `PlayAnimation` controls the active editor sprite, while `PlayPreviewAnimation` controls the preview window. The source in [`cmd_play_animation.cpp`](https://github.com/aseprite/aseprite/blob/main/src/app/commands/cmd_play_animation.cpp) toggles the active `Editor` playback state separately from the `PreviewEditor` play button, and the [command API](https://github.com/aseprite/api/blob/main/api/app_command.md) documents the two commands independently.

DANKYANZ mirrors that separation in GDScript: the toolbar Play button advances the active editable asset, while the live preview maintains an independent looping playhead and asset context. Frame selection stops canvas playback without resetting the preview.
