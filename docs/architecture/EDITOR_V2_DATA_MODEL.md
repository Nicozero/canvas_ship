# Editor v2 Data Model Decision

**Status:** RefCounted selected for mutable domain entities; document graph prototype under validation  
**Date:** 2026-12-22  
**Engine:** Godot 4.8

## Existing persistence contract

The current editor stores mutable project data in Dictionaries and Arrays. Asset interchange is `dankyanz.asset.v2`, full-project interchange is `dankyanz.bundle.v2`, and disk persistence writes a versioned project bundle. Legacy `starforge` formats are migrated before they enter the current document model.

Stable cel-content IDs and exposure references are the important compatibility contract. A frame exposure references content by ID; the pixel payload belongs to the cel content, not to the frame.

## Runtime ownership decision

Use **RefCounted domain objects for mutable Editor v2 document/session entities**. Use Resources for immutable built-in templates, themes, icons, and other static Godot-authored data.

Reasons:
- User documents are runtime-owned mutable sessions, not static `.tres` assets.
- The canonical interchange boundary is explicit versioned JSON.
- Stable IDs express shared cel and component relationships without implicit object-identity semantics.
- Explicit copying and command transactions are easier to test than relying on generic Resource duplication.
- Avoiding Resource path/cache semantics reduces accidental sharing risks for mutable user documents.

The Godot 4.8 Resource-vs-RefCounted probe passed on CI. In its single 64×64 dictionary-pixel sample, RefCounted explicit deep copy was faster than Resource deep duplication. This is supporting evidence only, not a production benchmark or an Android performance claim.

## Document graph prototype

The first typed graph prototype lives under `editor_v2/domain/`:

- `cel_content.gd`: one mutable pixel payload with a stable content ID.
- `layer_track.gd`: persistent layer identity and rendering properties.
- `frame_exposure.gd`: frame identity, exposure duration, and layer-to-cel ID references.
- `asset_document.gd`: validates and owns the graph, performs pixel edits, Make Unique, DTO conversion, and explicit deep duplication.

Ownership and invariants:
- Domain scripts extend RefCounted and have no scene-tree, Control, viewport, Texture, or file-system dependency.
- Each layer and frame has a non-empty unique ID.
- Every frame references exactly one existing cel payload per layer.
- Cel references are stable IDs; multiple exposures can share one payload.
- Orphan cel payloads and references to unknown layers/content are rejected.
- `make_cel_unique` clones the payload and changes only the selected exposure's reference.
- A failed `load_dto` does not replace the currently loaded document.
- Frame DTOs contain cel IDs only; they do not duplicate pixel dictionaries.

The prototype DTO is `dankyanz.editor_v2.asset.v1`. It is deliberately separate from the production `dankyanz.asset.v2` serializer until a repository adapter is implemented and tested. The production normalizer now materializes `blend_mode: normal` when older layer records omit the field, keeping legacy defaults explicit and making normalized DTO parity deterministic. The current editor remains otherwise unchanged.

## Validation

`tests/editor_v2_domain_smoke.gd` verifies:
- valid graph loading and invariant checks;
- shared exposure identity;
- Make Unique pixel preservation and isolation;
- in-bounds pixel edits;
- JSON DTO round-trip;
- deep-copy isolation;
- rejection of missing references and orphan content;
- atomic failure behavior.

The CI test is headless Godot 4.8 evidence. It does not prove production UI behavior, Android input, or target-device performance.

## Production DTO adapter

`editor_v2/services/asset_dto_adapter.gd` translates the production `dankyanz.asset.v2` asset DTO into the typed graph and back. The owning profile/library supplies the asset ID because the production asset interchange DTO does not contain it.

The adapter deliberately does not own legacy migrations. Legacy `starforge.asset.v3` and `starforge.bundle.v3` input first passes through the existing production migration path; the adapter then receives the normalized current asset DTO.

The Editor v2 DTO stores frame-to-cel IDs and one cel payload dictionary. It omits the production runtime compatibility `frames[].layers` aliases. The production loader rebuilds those aliases from `cel_contents` when the asset is imported, so conversion does not duplicate pixel maps per exposure.

`tests/editor_v2_dto_adapter_smoke.gd` runs all six reference fixtures through:
1. current import or legacy migration;
2. production asset export;
3. conversion into the typed domain graph;
4. graph invariant validation;
5. conversion back to the current asset DTO;
6. production import and rendered-image comparison.

The component fixture carries its migrated custom library into the restored state so mounted-instance rendering is compared with the same source asset.

## Project persistence and session ownership

The repository now supports both standalone asset documents and complete version-3 project bundles. Project saves use the same temporary-file/backup replacement path as asset saves; project loads convert the bundle into a validated ProjectDocument and can recover from a valid backup.

`editor_v2/application/editor_session.gd` owns transient interaction state: active profile/frame/layer, selected mounted instance, tool, zoom, pan, playback, and pointer-gesture ownership. It does not mutate the persistent project's active-profile field when the user switches profiles in the session, and none of its fields are written by ProjectDtoAdapter.

`tests/editor_v2_session_smoke.gd` verifies session selection and gesture arbitration, confirms session state does not change the serialized project, and saves/reloads a project containing both shared library references and an independent instance override.

## Next architecture gate

The domain, command, project, compositor, and persistence foundations are now CI-tested. The next phase is to build the first editor workspace view against EditorSession and commands, then validate actual touch/desktop event delivery and responsiveness at multiple viewport sizes. Do not replace the production editor until the new workspace passes workflow and platform acceptance tests.


## Command and history prototype

The first command layer lives under `editor_v2/commands/`:

- `editor_command.gd`: reversible command contract; a failed operation must leave the document unchanged.
- `pixel_stroke_command.gd`: coalesces repeated writes to one pixel and captures original values once, so a completed multi-pixel stroke is one transaction.
- `command_history.gd`: executes commands, truncates redo after a new edit, and bounds retained history.

`tests/editor_v2_command_smoke.gd` verifies grouped stroke undo/redo, shared-exposure behavior, failed-command atomicity, redo-branch truncation, and history trimming. The stroke command stores only per-pixel before/after deltas rather than a deep copy of the full asset document.


## Repository persistence prototype

`editor_v2/services/project_repository.gd` saves and loads the Editor v2 DTO without depending on `StudioState` or scene-tree nodes. Saves write and flush a temporary JSON file, preserve the previous file as a backup during replacement, and restore the backup if replacement fails. Loads fall back to a valid backup if the primary file is missing or invalid.

`tests/editor_v2_repository_smoke.gd` verifies first save/load, overwrite, shared-cel and pixel preservation, backup recovery, malformed-primary fallback, and invalid-document rejection. The repository accepts only the Editor v2 DTO; production asset DTO conversion remains the responsibility of `asset_dto_adapter.gd`.


## Timeline command prototype

The asset domain now supports adding/removing frames and layers while preserving the cel graph:

- A new frame receives one fresh empty cel per existing layer.
- A new layer receives one fresh empty cel per existing frame.
- Removing an exposure or layer prunes only content that has no remaining references.
- Stable frame, layer, and cel IDs survive undo/redo.

`add_frame_command.gd` and `add_layer_command.gd` route these operations through the same bounded command history as drawing strokes. Their tests verify undo/redo, reference preservation, orphan pruning, and rejection of duplicate content IDs.


## Compositor and first vertical slice

`editor_v2/services/asset_compositor.gd` renders a domain asset's pixel layers to a Godot Image. Its layer order, opacity handling, and normal/multiply/screen/add blend equations mirror the production `AssetRenderer`. It does not yet resolve mounted component sources; that remains a project-level composition task.

Two headless tests gate this stage:

- `tests/editor_v2_compositor_smoke.gd` compares all six reference fixtures and four blend modes against the production renderer pixel-for-pixel.
- `tests/editor_v2_vertical_slice_smoke.gd` runs create -> draw -> add frame/layer -> undo/redo -> save -> reload -> render -> PNG export through only the new domain, command, repository, and compositor services.

The vertical slice is a headless foundation test, not a replacement editor UI or an Android device acceptance test.


## Project graph and mounted-source references

`editor_v2/domain/project_document.gd` owns profile assets, reusable library assets, profile/library ordering, project settings, and mounted-instance override documents. A mounted instance resolves its inline override first; otherwise it resolves the shared library asset by `slot_type + item_id`.

`editor_v2/services/project_dto_adapter.gd` bridges the production version-3 project bundle and the domain graph. It receives a normalizer callback (currently `StudioState.ensure_frame_layers`) so unnormalized built-in/runtime library dictionaries are normalized at the compatibility boundary before conversion. The adapter preserves profile order, library order, custom templates, project settings, stable IDs, and instance overrides.

`tests/editor_v2_project_graph_smoke.gd` creates two instances from one custom gun source, edits one instance independently, verifies that the other still resolves the shared source, and round-trips the complete project graph through the production bundle structure. Unresolved shared-library references are rejected.


## Project-level component compositor

`editor_v2/services/project_compositor.gd` renders mounted instances in two passes: back components, the profile's pixel layers, then front components. It resolves instance overrides before shared library assets, maps component frames using sync/hold/reverse modes, and applies the production rotation, horizontal mirror, anchor, clipping, and alpha-blend behavior.

Nested component attachments are not recursive in this first pass. The compositor's parity test uses the production renderer as an oracle for mounted components, including an edited instance override and multiple transforms/z-orders.


## First workspace view

\`editor_v2/views/editor_workspace.tscn\` is an isolated Control-based Editor v2 workspace; it does not yet replace \`scenes/main.tscn\`.

The workspace now supports:

- Mouse/touch brush and erase strokes, four-connected fill, composite color picking, and a session-level active color.
- Reversible Make Unique, layer visibility/lock, frame/layer reorder and removal, shared-cel frame duplication, and 1–24 tick frame durations.
- Duration-aware looping playback and adjacent-frame onion-skin references. Playback is transient and does not create history commands; onion overlays are separate from the current image and export path.
- Project Save/Open through the repository/DTO adapter and selected-frame PNG export through \`AssetCompositor\`.
- Bounded frame-texture caching. Pixel edits and compositing changes invalidate the cache; playback and onion-skin navigation reuse cached textures.
- Touch-sized controls, scrollable layer/timeline regions, and responsive portrait/landscape layouts.

\`EditorSession\` owns transient tool/color, playback, onion-skin, zoom/pan, and selection state; these UI states are not serialized as asset content. Stable frame/layer/cel IDs remain in the domain documents.

The workspace now has a clipped pixel-accurate viewport with nearest-neighbor zoom, pointer-anchored wheel zoom, middle-button pan, a touch Hand tool, and an optional pixel grid (visible at eight screen pixels per document pixel). Rendering and pointer-to-pixel mapping share the same aspect-fit/zoom/pan transform. Keyboard shortcuts and final integration into the production main scene remain outstanding. Headless coverage includes \`editor_v2_canvas_input_smoke.gd\`, \`editor_v2_fill_command_smoke.gd\`, \`editor_v2_make_unique_smoke.gd\`, \`editor_v2_layer_flags_smoke.gd\`, \`editor_v2_timeline_structure_smoke.gd\`, \`editor_v2_frame_timing_smoke.gd\`, and \`editor_v2_animation_preview_smoke.gd\`. Physical Android touch/display latency remains a separate acceptance check.
