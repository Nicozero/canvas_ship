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

## Completed architecture gates

The DTO adapter passed all six reference fixtures with JSON-normalized document-field/reference parity and identical rendered frame bytes. The reversible command/history layer and repository persistence service are implemented and covered by headless tests. The create/draw/undo/redo/save/reload/export vertical slice also passes in Godot 4.8 CI (PR #80, workflow run 754). The production UI and state model remain unchanged; this evidence does not approve UI cutover or replace physical-device validation.

## Next architecture gate

Begin Phase 3 with timeline operations expressed as reversible commands. Preserve stable frame/layer/cel IDs and shared-cel references; add behavior tests for frame and layer creation, deletion, reordering, exposure duration, Make Unique, and transaction-safe undo/redo. Do not implement UI wiring until the domain command semantics and persistence round-trips pass.


## Command and history prototype

The first command layer lives under `editor_v2/commands/`:

- `editor_command.gd`: reversible command contract; a failed operation must leave the document unchanged.
- `pixel_stroke_command.gd`: coalesces repeated writes to one pixel and captures original values once, so a completed multi-pixel stroke is one transaction.
- `command_history.gd`: executes commands, truncates redo after a new edit, and bounds retained history.

`tests/editor_v2_command_smoke.gd` verifies grouped stroke undo/redo, shared-exposure behavior, failed-command atomicity, redo-branch truncation, and history trimming. The stroke command stores only per-pixel before/after deltas rather than a deep copy of the full asset document.


## Repository persistence prototype

`editor_v2/services/project_repository.gd` saves and loads the Editor v2 DTO without depending on `StudioState` or scene-tree nodes. Saves write and flush a temporary JSON file, preserve the previous file as a backup during replacement, and restore the backup if replacement fails. Loads fall back to a valid backup if the primary file is missing or invalid.

`tests/editor_v2_repository_smoke.gd` verifies first save/load, overwrite, shared-cel and pixel preservation, backup recovery, malformed-primary fallback, and invalid-document rejection. The repository accepts only the Editor v2 DTO; production asset DTO conversion remains the responsibility of `asset_dto_adapter.gd`.


## Frame timeline command layer

The first reversible frame-operation batch lives under `editor_v2/commands/`:

- `insert_blank_frame_command.gd`: creates an empty cel payload per layer using command-owned stable IDs, making redo deterministic.
- `delete_frame_command.gd`: removes one frame and captures only payloads that become orphaned; shared content stays in the document.
- `reorder_frame_command.gd`: moves the existing frame object by stable ID and preserves the selected frame identity.
- `set_frame_duration_command.gd`: changes one exposure duration and restores its exact prior value on undo.
- `make_cel_unique_command.gd`: detaches one exposure, reconnects its original cel ID on undo, and lets the document prune the detached payload.

The document exposes validated timeline operations. Frame deletion is rejected when it would leave the asset with no frames. Frame duration is restricted to 1–24 ticks. Frame creation requires exactly one fresh content ID per layer. Save/reload remains DTO-based and does not copy pixel dictionaries into frame records.

`tests/editor_v2_timeline_command_smoke.gd` covers the operations, undo/redo, stable identity, shared-cel preservation, orphan pruning/restoration, and repository round-trip. CI integration is added in the same batch; its result is pending until GitHub Actions completes. Layer operations and production UI integration remain separate gates.
