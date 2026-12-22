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

The prototype DTO is `dankyanz.editor_v2.asset.v1`. It is deliberately separate from the production `dankyanz.asset.v2` serializer until a repository adapter is implemented and tested. The current editor remains unchanged.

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

## Next architecture gate

Before implementing the UI, add a repository adapter that converts the existing asset DTO into the typed domain graph and back, then compare stable IDs, reference relationships, and rendered pixels against all six committed reference fixtures. Only after that adapter passes should the first create/draw/undo/save/reload vertical slice begin.
