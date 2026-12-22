# StudioState API Reference

This document maps the public-facing methods of `scripts/core/state.gd` to their responsibilities. It is based on the current Godot 4.8 source. Private helpers (names beginning with `_`) are implementation details unless called out explicitly.

## Ownership and lifecycle

`StudioState` extends `RefCounted` and is the canonical owner of editor data. UI scripts should request changes through this object instead of independently editing serialized structures.

- `_init()`: initializes defaults, then loads local state.
- `init_defaults()`: rebuilds starter profiles, component libraries, palette, selection, and editor preferences.
- `next_id(prefix)`: generates an ID for newly created records.
- `state_changed`: tells views that canonical state changed.
- `status_message(text)`: carries user-facing status feedback.

The state object is long-lived for the editor session. Avoid creating multiple instances for separate panels; they would have divergent selections, undo history, and data.

## Active asset and selection context

| Method | Purpose |
|---|---|
| `get_active_asset()` | Read-only lookup of the asset currently being edited. Resolves shared-library editing or instance override editing without normalizing data or changing the active profile/edit context. |
| `get_canvas_display_asset()` | Returns the assembled parent ship while editing a mounted component; otherwise returns the active asset. |
| `get_editing_slot_context()` | Resolves the parent ship, mounted slot, and active component for in-context editing. |
| `is_editing_slot()` | Indicates whether component-edit context is active. |
| `get_active_layer_dict(asset)` | Read-only lookup of the selected layer using a locally clamped index; does not rewrite `active_layer_idx`. |
| `get_active_frame_dict(asset)` | Read-only lookup of the selected frame using a locally clamped index; does not rewrite `active_frame_idx` or the asset's `frame_idx`. |
| `activate_profile(profile_id)` | Changes the active asset profile and records the outgoing editor context for Undo. Selecting the already-active profile outside component editing is a no-op; selecting the parent profile while editing a component exits that context and remains undoable. |
| `set_active_frame(index, persist)` | Changes the playhead frame and optionally persists immediately. |
| `set_active_color(hex_color)` | Changes the active drawing color and tracks the previous color. |

Important distinction: `get_active_asset()` and `get_canvas_display_asset()` are not interchangeable. The former is the pixel-edit target; the latter is the assembled canvas target during component editing.

## Layers, frames, and cels

### Data model

- A **layer** is a persistent track.
- A **frame** is a time position.
- A **cel exposure** is the reference at one layer/frame intersection.
- A **cel content ID** identifies reusable pixel content. Multiple exposures may point to the same content.
- `asset.cel_contents` stores content records; frame `cels` maps connect layer IDs to content IDs.

Do not reintroduce frame-to-frame pixel-copy links. Exposure identity and shared pixel-content identity are separate concepts.

### Layer properties

| Method | Purpose |
|---|---|
| `set_layer_visible(layer_id, visible)` | Changes visibility and invalidates only the affected render/inspector views. |
| `set_layer_locked(layer_id, locked)` | Changes whether pixel/cel mutations are allowed on a layer. |
| `set_layer_opacity(layer_id, opacity)` | Updates compositing opacity and dependent thumbnails/preview. |
| `set_layer_blend_mode(layer_id, blend_mode)` | Changes the layer's supported blend mode. |

### Cel operations

| Method | Purpose |
|---|---|
| `get_active_pixel_map(asset)` | Resolves the selected frame/layer's editable pixel dictionary. |
| `has_cel_pixels(asset, frame_idx, layer_id)` | Reports whether a cel contains pixel entries without exposing its dictionary. |
| `get_cel_pixels_copy(asset, frame_idx, layer_id)` | Returns a deep copy for read-only UI/clipboard operations. |
| `copy_active_cel()` | Copies the selected cel into the cel clipboard. |
| `paste_active_cel()` | Pastes clipboard pixels as independent content. |
| `is_cel_linked(asset, frame_idx, layer_id)` | Checks whether an exposure shares content with another exposure. |
| `get_shared_cel_frame_indices(asset, frame_idx, layer_id)` | Lists frames sharing the selected layer's content. |
| `link_active_cel_to_frame(source_idx)` | Links the active exposure to another frame's content. |
| `share_active_cel_with_frames(target_indices)` | Shares active cel content with multiple target frames. |
| `make_active_cel_unique()` | Copies resolved pixels into independent content for the selected exposure. |
| `clear_active_cel()` | Clears only the selected exposure; other exposures sharing the old content remain intact. |
| `unlink_active_cel()` | Compatibility entry point for detaching the active exposure. |
| `ensure_frame_layers(asset)` | Normalizes frame/layer/cel structures and migrates legacy link data. |

Low-level legacy-link resolution, stable content-ID allocation, cel-reference updates, shared-reference queries, and orphan pruning are implemented by `scripts/core/cel_store.gd`. StudioState keeps compatibility wrappers so existing callers and tests retain the same API. `ensure_frame_layers(asset)` normalizes the surrounding asset structure, then delegates cel-store normalization/migration. Do not bypass the service when changing cel ownership.

### Frame clipboard operations

| Method | Purpose |
|---|---|
| `copy_frame_to_clipboard(frame_idx)` | Copies all layer cels and exposure timing into the frame clipboard. |
| `paste_frame_from_clipboard(frame_idx)` | Pastes independent cel content into unlocked layers, restores exposure timing, prunes orphaned content, saves, and emits `state_changed`. |

### Timeline structure operations

| Method | Purpose |
|---|---|
| `add_layer()`, `duplicate_layer(idx)`, `move_layer(idx, delta)`, `merge_layer_down(idx)`, `delete_layer(idx)` | Manage layer tracks and their exposures. |
| `rename_layer(idx, new_name)` | Renames a layer. |
| `add_frame(duplicate_current)`, `move_frame(idx, delta)`, `delete_frame(idx)` | Manage frame positions and exposures. |
| `reverse_frames()` | Reverses the frame sequence. |
| `duplicate_frame_sequence()` | Duplicates the full sequence with independent cel payloads. |
| `set_active_frame_exposure_ticks(value)` | Changes the active frame's duration in ticks. |
| `shift_active_layer(dx, dy)`, `flip_active_layer(horizontal)` | Transform active layer pixels. |
| `resize_active_asset(new_w, new_h, anchor)` | Resizes the active asset and adjusts its content/placement. |

Layer/frame operations must preserve valid cel references. When adding or changing timeline behavior, test shared cels, deletion, reorder, duplication, undo/redo, and save/reload.

## Undo and redo

- `push_undo()`: captures a full asset snapshot before a structural or metadata edit.
- `push_undo_cel()`: starts a sparse pixel-edit history record containing the active cel identity and an initially empty change map.
- `record_undo_pixel(pixel_key, pixel_map)`: records a pixel's pre-edit value only on its first mutation in the current gesture; absent pixels are represented explicitly.
- `commit_pixel_undo()`: closes the pixel transaction and drops it when no pixels changed.
- `can_undo()`, `can_redo()`: query history availability.
- `undo()`, `redo()`: restore full snapshots or apply sparse cel patches, then notify dependent views.

Push one history record per user-visible operation or gesture, not once per pixel. Pixel gestures should use the sparse cel-patch API so a one-pixel tap does not deep-copy every frame, layer, slot, and cel in the asset. Structural and metadata edits retain full snapshots. The patch stores only the original values of changed coordinates, mutates the stable cel-content dictionary in place, and therefore preserves linked-exposure aliases during undo/redo. Commit persistence when the gesture completes.

## Reusable libraries and mounted components

| Method | Purpose |
|---|---|
| `find_library_item(slot_type, item_id)` | Finds a reusable library asset. |
| `clone_item_to_custom(slot_type, item_id)` | Copies a library item into the user's custom library. |
| `create_new_library_item(slot_type, label_name)` | Creates a new reusable component asset. |
| `get_library_item_usage_count(slot_type, item_id)` | Counts placements/references before destructive library operations. |
| `delete_library_item(slot_type, item_id)` | Deletes only when reference rules permit it. |
| `begin_edit_library_item(slot_type, item_id)` | Enters shared source-asset editing. |
| `begin_edit_placed_slot(placed_id, make_unique)` | Enters mounted-instance editing, optionally creating an instance override. |
| `finish_edit_slot()` | Leaves component-edit context and restores the parent profile. |
| `place_slot_on_active_asset(slot_type, item_id)` | Mounts a library component on the active asset. |
| `get_placed_slot(asset, pid)` | Finds a mounted instance by placement ID. |
| `get_placed_slot_asset(asset, placed_slot)` | Resolves the source or overridden component asset for a placement. |
| `swap_placed_slot(s_idx, new_item_id)` | Changes the library asset referenced by a mounted slot. |
| `bake_placed_slot(placed_id)` | Applies a mounted component into the parent artwork. This is a destructive/flattening workflow; do not use it as normal attachment editing. |

Keep three identities distinct: reusable component asset, ship design, and mounted instance. Instance overrides belong to the mounted slot and must not silently mutate the shared library source.

## Animation and transforms

| Method | Purpose |
|---|---|
| `advance_animation_frame(current_frame, frame_count, direction, mode)` | Calculates the next frame for Loop, Once, or Ping-Pong playback. |
| `get_placed_component_frame_index(placed_slot, ship_frame_idx, component_frame_count)` | Maps a ship frame to a mounted component frame using its playback settings. |
| `get_rotated_component_size(source_w, source_h, rotation)` | Returns output dimensions after quarter-turn rotation. |
| `transform_component_pixel(pixel, source_w, source_h, rotation, mirror_x)` | Maps one source pixel into transformed component coordinates. |
| `transform_component_image(source, rotation, mirror_x)` | Applies the corresponding image transform. |
| `get_asset_symmetry(asset, axis)`, `toggle_active_symmetry(axis)` | Read and change drawing symmetry. |

Rendering, hit-testing, in-canvas coordinate mapping, onion skin, and baking must agree on transform conventions. Prefer the shared transform helpers over separate UI-side implementations.

## Rendering and export

| Method | Purpose |
|---|---|
| `make_layer_image(asset, frame_idx, layer_id)` | Renders one layer for a frame. |
| `render_asset_frame_image(asset, frame_idx, include_slots, slot_z_filter, exclude_placed_id)` | Composites a frame, optionally including mounted slots and z-order filtering. |
| `render_spritesheet_image(asset, scale_mult)` | Produces a horizontal animation spritesheet. |
| `get_gun_muzzles(asset)` | Resolves muzzle positions used by linked bullet previews/playtest. |
| `get_effective_bullet_id(placed_gun)` | Resolves the bullet asset selected by a mounted gun and its overrides. |
| `export_asset_json(asset)` | Serializes one asset using the current DANKYANZ asset format. |
| `export_animation_metadata(asset)` | Exports frame exposures, cel content identities, and mounted animation/transform metadata. |
| `export_bundle_json()` | Serializes the full project bundle. |
| `import_json_text(raw)` | Validates and imports supported asset/bundle formats, including legacy Starforge identifiers. |

StudioState preserves these public rendering APIs and delegates pixel composition to `scripts/core/asset_renderer.gd`. The renderer handles layer image construction, blend-mode compositing, mounted-component placement, clipping, muzzle extraction, and spritesheet generation. StudioState remains the source of truth for cel lookup, component references, transforms, and asset normalization.

## Profiles, templates, and persistence

- `add_custom_profile(prof_name, w, h, fps)`: creates a custom asset profile.
- `rename_profile(pid, new_name)`: renames a profile.
- `save_current_as_template(tpl_name)`, `delete_custom_template(tpl_id)`, `load_template_into_active(tpl)`: manage user templates.
- `save_to_disk()`: compatibility API that delegates to `scripts/core/project_persistence.gd`, marks the project dirty, and requests persistence. The main scene restarts a short one-shot debounce timer so rapid edits (including text input) are serialized once after input settles. Standalone `StudioState` instances without a scheduler retain synchronous writes.
- `set_save_scheduler(callable)`: injects the scene-tree-owned save scheduler through the persistence service; `StudioState` remains `RefCounted` and does not own timers.
- `flush_save_to_disk()`: synchronously writes the latest canonical state if a save is pending. The main scene calls this on application pause and window close, and the timer calls it after the debounce interval.
- `load_from_disk()`: loads the stable save path, falls back to previous DANKYANZ/Starforge filenames, and migrates a successfully loaded legacy filename by saving to the stable path.

The legacy format conversion helpers are isolated in `scripts/core/project_migrator.gd`; StudioState retains the compatibility import methods and applies the migrated result. The local filename is independent of `SCHEMA_VERSION`. Bump the schema only when the serialized data structure changes incompatibly or requires an explicit migration. Export format identifiers have their own versions.


## UI invalidation

Common state mutations emit `ui_invalidated(domains)` with a bitmask of affected view domains. The main editor coalesces masks within a frame and updates only the requested header, radial controls, object bar, frame strip, timeline, inspector, canvas, preview, or layout. Unknown and less common operations retain `state_changed` as a conservative full-refresh fallback. When adding a new state mutation, classify every dependent view; do not under-invalidate merely to avoid work.

## Safe change checklist

Before changing state behavior:

1. Find the owning method in this reference and inspect its implementation in `state.gd`.
2. Trace its callers in `scripts/main.gd` and the relevant `scripts/ui/*.gd` module.
3. Identify whether it mutates canonical data, emits `state_changed`, pushes undo, or persists immediately.
4. Preserve cel content references and mounted-instance identity.
5. Add a regression test for the behavior, including a save/reload round trip when serialization is involved.
6. Run the Godot 4.8 CI workflow; do not treat a queued run as a passing run.


## Read and mutation boundaries

UI-facing `get_*` methods are read-only. They may return a safe fallback or a locally clamped selection, but they must not normalize the source asset, rewrite selection indices, clear an unresolved edit context, or change the active profile. Normalize project/profile/library/component data at `init_defaults()`, `_apply_bundle()`, and explicit asset-creation/import boundaries. The project-wide ID high-water mark is scanned at both default initialization and bundle load so preset IDs cannot be reused. Use mutation methods such as `set_active_frame()` to commit selection changes.

Undo snapshot creation copies the current asset without writing the playhead into the live asset. Snapshot restoration validates the data dictionary and its profile/component reference before applying it; malformed or stale history entries are ignored.
