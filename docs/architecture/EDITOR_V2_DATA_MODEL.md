# Editor v2 Data Model Decision

**Status:** Provisional decision — RefCounted for mutable document/session entities  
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

## Prototype result

GitHub Actions run [51049082762](https://github.com/Nicozero/canvas_ship/actions/runs/51049082762) for commit `c8d9acdf0dcccda47276fcf95f38ebe856c5a0e8` completed successfully on Godot 4.8:

- Resource: 20 deep copies of the 64×64 document payload — **16.441 ms**.
- RefCounted: 20 explicit deep copies of the same payload — **9.247 ms**.
- JSON DTO size — **72,590 bytes**.
- Probe assertions — **0 failed**.
- Existing regression runner — **432 passed, 0 failed**.

This is one headless CI run, not a statistically controlled benchmark and not a target-device measurement. Treat the timing as supporting evidence only.

## Decision

Use **RefCounted domain objects for mutable Editor v2 document/session entities**, with explicit deep-copy/command behavior and a versioned JSON DTO boundary. Use Resources for immutable built-in assets where native resource loading/authoring is useful.

Reasons:
- Both candidates passed the same nested-copy and JSON round-trip checks.
- The current product's user documents are runtime-owned and JSON-persisted; native `.tres` serialization is not required.
- Explicit copy behavior is a clearer foundation for transactional edits and undo/redo.
- The probe's RefCounted copy path was faster, although this result is not sufficient to claim production performance gains.
- Stable IDs, not object-reference identity, remain the contract for cel sharing.

Do not convert the current production state yet. First add domain-invariant tests and representative project fixtures. No Android performance claim can be made from a GitHub-hosted headless run.
