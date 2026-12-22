# Data Model Reference

This document records the structures and invariants visible in the current state implementation. For desired user interaction and acceptance criteria, see WORKFLOW_REDESIGN.md.

## Ownership

scripts/core/state.gd is the authoritative editor model. UI modules coordinate through this object and its signals. Its `scripts/core/cel_store.gd` helper owns low-level cel-content ID storage and legacy exposure migration, while `scripts/core/project_migrator.gd` converts legacy project formats, and `scripts/core/project_persistence.gd` owns disk serialization/loading. StudioState remains responsible for editor actions, applying loaded bundles, and lifecycle. The model uses Dictionaries and Arrays rather than defining a custom Resource class for each asset.

Top-level state includes:
- profiles, profile_order and active_profile_id.
- reusable libraries for thrusters, guns, accessories and bullets.
- custom_templates.
- palette, active_color and active_tool.
- symmetry, grid, onion-skin and layout preferences.
- active layer/frame indices and selected mounted-instance ID.
- frame and cel clipboard dictionaries.
- editing_slot context for shared-component or instance-override editing.
- undo_stack and redo_stack.
- the monotonic `_id_counter`, serialized in the project bundle to avoid reusing IDs after reload.

## Asset concepts

Assets are dictionaries. Fields vary by asset type and may be optional; inspect the relevant operation before relying on a field.

| Field | Meaning |
|---|---|
| id | Asset/component identifier where provided. |
| name | User-visible name. |
| type | Category such as ship, bullet, gun or FX. |
| width, height | Pixel-canvas dimensions. |
| fps | Animation playback rate. |
| layers | Ordered layer descriptors. |
| frames | Ordered animation frames/exposures. |
| cel_contents | Map of cel-content IDs to pixel maps. |
| placed_slots | Mounted component instances on assets supporting attachments. |

## Layer, frame, cel and pixel content

These are distinct entities:

- Layer: persistent track with an ID, name and visibility state.
- Frame: position in the animation sequence; may include duration_ticks.
- Cel: the exposure/reference at one layer/frame intersection, stored by layer ID in a frame's cels map.
- Cel content: pixel payload addressed by an ID in the asset-level cel_contents dictionary.

Simplified representation:

```json
{
  "layers": [{"id": "layer_1", "name": "Hull", "visible": true}],
  "frames": [{
    "id": "frame_id",
    "duration_ticks": 1,
    "cels": {"layer_1": "cel_content_id"}
  }],
  "cel_contents": {
    "cel_content_id": {"4,7": "#22d3ee", "5,7": "#22d3ee"}
  }
}
```

Pixel maps use string coordinate keys in x,y form and color values. A pixel not present in the dictionary is transparent/empty.

### Sharing and uniqueness

Multiple frame/layer cel references can point to the same cel-content ID. This is intentional sharing: edits to the shared pixel payload are visible through every reference.

Make Unique detaches only the selected exposure by assigning a new content ID containing a copy of its currently resolved pixels. It must not clear the image. Removing an exposure must not delete content still referenced elsewhere. Orphaned content is pruned after references are updated.

UI code should use the public `has_cel_pixels()` and `get_cel_pixels_copy()` queries. The latter returns a deep copy for clipboard/read operations so the view layer cannot mutate the authoritative pixel payload through a read path. Frame clipboard copy/paste is also owned by the state model through `copy_frame_to_clipboard()` and `paste_frame_from_clipboard()`; UI code must not call private cel mutation or pruning helpers.

The state implementation also maintains runtime frame.layers maps as aliases to shared payload dictionaries for compatibility with older read paths. The serialized source of truth is frame cels plus asset cel_contents. Do not treat those runtime aliases as independently owned pixel maps.

The timeline's mounted-component rows are synchronized selectors, not independent keyframe tracks. Each ship-frame cell displays the resolved component frame number using the instance's Follow/Sync, Hold or Reverse mapping and frame offset. Selecting a cell selects that ship frame and mounted instance.

### Legacy migration

state.gd includes migration from legacy per-frame layer maps and frame links. It resolves legacy links, creates stable cel-content IDs, fills each frame's cel references, and removes legacy links after conversion. It also contains deterministic recovery for malformed cyclic legacy links.

When changing this model:
- Preserve rendered pixels during migration.
- Preserve shared references during frame/layer operations.
- Prune content only after checking all remaining references.
- Test persistence and JSON round trips, not just in-memory behavior.

## Mounted components

A ship's placed_slots entries represent mounted instances. The editing context resolves the ship/profile, selected placed instance and component. A mounted instance can refer to a reusable library component or hold an asset_override for instance-specific artwork.

Two edit intents must remain distinct:
- Edit shared component: modify the reusable library asset.
- Make Unique / edit instance: edit an instance-local override without changing the shared source asset.

Placement and instance transform data belong to the mounted slot. Component artwork and animation belong to the component asset or its override. The canvas maps drawing coordinates into component-local space, including mirrored copies and 90-degree rotations. Keep display mapping, hit-testing, rendering and export transforms aligned.

## Gun and bullet references

Gun assets refer to reusable bullet assets. The playtest overlay uses these references when selecting bullet visuals fired by each gun. A placed gun can also have an optional per-instance bullet override, as described in the workflow specification.

## Templates, assets and instances

- Template: starter configuration used to create an asset.
- Asset: reusable artwork and metadata, such as a gun or thruster.
- Mounted instance: a reference to an asset placed on a ship, with transform and possible instance override.

Do not conflate these objects or flatten component artwork into ship hull pixels as the normal attachment workflow.

## Persistence and interchange

state.gd declares schema version 3 and stores local editor state at `user://dankyanz_studio.json`. The filename does not encode the schema version. On startup, it falls back to the previous DANKYANZ and Starforge v1 save filenames and migrates a successfully loaded file to the stable path. State initialization creates defaults/presets and then loads saved data. JSON import/export is exposed through the I/O modal and state helpers. PNG and horizontal spritesheet exports target user://exports/.

Treat schema version and migrations as compatibility boundaries. Format changes should include migration and regression tests. The on-disk filename uses the DANKYANZ identity. Import recognizes historical `starforge.*` format identifiers for development-file compatibility.


## ID allocation

New record IDs use a project-wide monotonic counter in addition to the tick suffix. The counter is serialized as `id_counter`; loading older bundles without that field scans nested asset/library/template `id` values and advances the counter to the highest recognized trailing numeric suffix. Undo does not rewind the allocator, so removing an item never makes its ID available for reuse.
