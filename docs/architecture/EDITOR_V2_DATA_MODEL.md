# Editor v2 Data Model Decision

**Status:** Prototype gate; final choice pending Godot 4.8 CI evidence  
**Date:** 2026-12-22  
**Baseline:** `13c6100cb00936acffd56a4c5bc4a710d1a56231`

## Existing persistence contract

The current project is a mutable document model held in Dictionaries and Arrays. The stable cel-content IDs and exposure references are serialized directly as JSON-compatible data. Persistence writes a versioned bundle, and migration code translates older project formats into the current bundle shape.

The important contract is the document graph and its stable IDs, not the current GDScript container type. Editor v2 must keep project data separate from scene-tree nodes and preserve JSON interchange compatibility.

## Prototype

Two minimal containers model the same document:

- `editor_v2/prototype/resource_document_probe.gd`: custom Resource with exported document fields and deep duplication.
- `editor_v2/prototype/refcounted_document_probe.gd`: RefCounted document with explicit deep-copy behavior.
- `tests/editor_v2_data_model_probe.gd`: compares nested pixel-copy isolation, stable shared-cel references, JSON DTO round-trip, and reports deep-copy timings for an identical 64×64 payload.

The probe intentionally does not use ResourceSaver or .tres files. The existing product contract is JSON project interchange, so both candidates must be evaluated through the same DTO boundary.

## Preliminary architectural assessment

| Concern | Resource | RefCounted |
|---|---|---|
| Mutable in-memory document ownership | Supported | Supported |
| Nested data copy | `duplicate(true)` | Explicit copy method required |
| JSON project interchange | Requires DTO conversion | Requires DTO conversion |
| Native .tres serialization | Available, but not required by current contract | Not available |
| Resource cache/path identity | Additional engine semantics to manage | No resource-path/cache semantics |
| Explicit document lifecycle | Supported | Supported |
| Risk of accidental shared nested data | Must understand Resource duplication rules | Must implement/test copy rules |

## Provisional direction

Prefer **RefCounted domain objects with explicit DTO serialization** for the mutable Editor v2 document unless the Godot 4.8 prototype reveals a concrete Resource advantage.

Reasons:
- User documents are runtime-owned mutable sessions, not static project-authored .tres assets.
- The canonical persistence/interchange boundary is versioned JSON.
- Stable IDs should express shared cel and component relationships; implicit Resource object references are not needed.
- An explicit copy/command contract makes transaction and undo behavior visible rather than relying on generic Resource duplication.
- Avoiding Resource path/cache semantics reduces accidental sharing risks for mutable user documents.

Resources remain appropriate for immutable built-in templates, theme assets, icons, and other static data where Godot's native resource workflow is useful.

## Decision gate

Do not migrate production state yet. First:
1. Run `godot --headless --path . --import`.
2. Run `godot --headless --path . --script res://tests/editor_v2_data_model_probe.gd`.
3. Inspect the probe log and script-compile check on Godot 4.8.
4. Compare copy timings as informational data only; do not use a microbenchmark as the sole architecture decision.
5. If both candidates pass, adopt RefCounted for mutable document/session entities and retain the JSON DTO as the persistence boundary.
6. Follow with a domain-invariant test suite before adding UI or converting existing production state.

No Android performance claim can be made from a GitHub-hosted headless run.
