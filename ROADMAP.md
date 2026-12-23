# DANKYANZ Roadmap

**Status:** Living product roadmap  
**Planning baseline:** Vertical-slice development with gradual modularization  
**Last reconciled:** 2026-12-23

This roadmap records the current implementation baseline, the next active commitments, and longer-term product vision. A milestone's presence does not imply that it is implemented. Status and evidence are recorded separately.

## Product vision

DANKYANZ combines two connected products:

1. **Creation studio:** an Android-first, desktop-capable pixel-art editor for authoring and managing animated shmup assets.
2. **Playable game:** a shmup runtime that consumes assets created by the studio.

The editor and runtime must be developed in small feedback loops. A small runtime prototype should validate asset requirements before the project commits to a generalized asset architecture. Do not wait for a complete editor before testing assets in-game, and do not let the runtime prototype become a second large product before the editor's core workflows are dependable.

Longer-term directions include reusable specialized editors, offline content exchange, data-driven mods, online community features, and multiplayer. Those ideas are retained as vision, not immediate delivery commitments.

## Commitment levels

| Level | Meaning |
|---|---|
| **Active** | Current product commitment. Work is expected to progress through small validated slices. |
| **Planned** | Accepted direction, but gated by earlier milestones and not part of the immediate implementation queue. |
| **Future vision** | Valid idea only. Research or implementation requires a separate scope decision. |

### Current baseline

- **Active:** P0 Editor stabilization, P1 Animation workflow, P2 Runtime proof, P3 Asset workflow, P4 Playable vertical slice.
- **Planned:** P5 Modular asset architecture, P6 Specialized editors, P7 Creator ecosystem, P8 Game expansion.
- **Future vision:** P9 Online expansion, P10 Multiplayer and additional game experiences.

Milestone implementation status is described below. Active does not mean complete.

## Development principles

1. **Build editor and runtime together:** validate real assets in a deliberately small runtime prototype.
2. **Stabilize workflows before abstractions:** extract shared modules when a second real use case proves the boundary.
3. **Formalize after learning:** introduce the smallest gameplay metadata needed by P2, then formalize and version it in P3.
4. **Preserve user work:** migration, save/load, undo/redo, and export/import must be tested as complete workflows.
5. **Offline first:** file-based project and asset exchange precedes accounts, servers, and cloud services.
6. **Data-driven mods first:** custom content is the initial mod scope; executable extensions require a later security review.
7. **One production editor:** the current production editor remains authoritative. Do not revive the retired Editor V2 as a parallel implementation.
8. **No speculative framework:** do not build a general plugin, networking, or mod-scripting framework before its prerequisites and real use cases exist.
9. **Evidence-based completion:** code alone does not complete a milestone. Required tests, device checks, and documentation must also be satisfied.

## P0 — Editor stabilization

**Commitment:** Active  
**Current status:** In progress

Stabilize the existing production editor rather than replacing it. The implementation already includes the layer-by-frame timeline, stable shared cel-content IDs, cel operations, mounted-component editing, sparse pixel undo, selection masks, scoped view invalidation, touch-oriented radial controls, and responsive layouts.

Remaining work is primarily workflow validation and closing the interaction gaps recorded in [WORKFLOW_REDESIGN.md](docs/WORKFLOW_REDESIGN.md) and [KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md).

**Scope**
- Validate drawing, selection, timeline, layers, shared cels, mounted components, and destructive operations as complete user workflows.
- Verify undo/redo across editing operations and profile/context changes.
- Verify independent horizontal frame scrolling and vertical layer scrolling.
- Validate Android portrait and desktop/landscape workflows with real input.
- Fix only reproducible defects; avoid unrelated refactors.

**Definition of Done**
- Core editing workflows pass regression coverage, including draw/edit, selection, share/Make Unique, clear, reorder, duplicate, delete, undo/redo, profile switching, save, and reload.
- Profile switching preserves the intended editor context and undo/redo behavior; the existing `test_profile_switch_is_undoable` remains passing, with an end-to-end data-bearing workflow check added where needed.
- Timeline frame and layer scrolling remain independent under touch and mouse input.
- All required Godot 4.8 CI checks pass: import, GDScript compile, regression/smoke tests, and configured build checks.
- Physical Android and desktop acceptance passes are recorded; headless CI alone is not considered device acceptance.

## P1 — Animation workflow

**Commitment:** Active  
**Current status:** In progress; core frame/cel playback exists

The current editor already supports frame-by-frame animation, FPS, Loop/Once/Ping-Pong playback, onion skin, batch reverse/sequence duplication, and Follow/Hold/Reverse mapping for mounted component animation. Canvas playback and live-preview playback have separate clocks.

**Scope**
- Improve clip/state organization and exposure timing using the existing frame/cel model.
- Clarify animation preview and component synchronization controls.
- Implement ship movement states: Idle, Moving Left, Moving Right.
- Support mirrored and independently authored left/right animation.
- Define per-layer and per-component mirroring rules for asymmetric artwork and attachments.
- Keep independent component animation clocks deferred until their relationship to ship exposures and playback speed is specified.

**Definition of Done**
- A multi-layer, multi-frame ship can be authored, previewed, saved, reloaded, and exported without changing exposure or shared-cel relationships.
- Canvas playback and live preview remain independent and are covered by regression tests.
- Directional modes behave consistently across the assembled ship and mounted components, including explicit opt-outs for asymmetric artwork.
- Animation timing and exported metadata agree.

## P2 — Runtime proof

**Commitment:** Active  
**Current status:** Partially prototyped by the playtest sandbox; not yet a validated production runtime

The existing PlaytestOverlay can display an authored ship, animate it, and fire linked bullet visuals. The standalone Play destination also uses this sandbox without constructing the editor. This is useful evidence, but the overlay remains a sandbox with locally implemented movement, collisions, enemies, and a deterministic Stage 01 schedule. It is not the general game runtime.

**Scope**
- Build a deliberately small runtime test scene that loads a saved editor-created ship.
- Prove ship animation and one gun-to-bullet firing path using saved asset data.
- Introduce only the minimum gameplay metadata needed for this proof: a pivot position and weapon muzzle/hardpoint positions.
- Keep the initial metadata simple and local to the relevant asset data. Do not design a generalized gameplay component framework yet.
- Define and test coordinate-space and transform behavior for mirrored/rotated attachments.

**Metadata sequencing**
- P2 introduces the minimal pivot and hardpoint fields as a simple working schema.
- P3 formalizes, versions, validates, and round-trip tests those fields as part of the asset format.

**Definition of Done**
- A ship created and saved in the editor loads into the runtime test scene without manual data correction.
- Its pivot is used consistently by the runtime.
- A weapon fires a linked bullet from its configured muzzle/hardpoint position, including supported mirrored placements.
- Ship animation plays correctly from the saved asset.
- An automated runtime smoke test verifies load, animation, and firing behavior.

## P3 — Asset workflow and interchange

**Commitment:** Active  
**Current status:** Partially implemented

The project already has project/asset JSON import and export, PNG and spritesheet export, animation metadata export, stable IDs, schema migration, and JSON round-trip regression tests. The remaining goal is a reliable, documented interchange workflow rather than simply adding more export buttons.

**Scope**
- Formalize and version the P2 gameplay metadata.
- Define the relationship between editable asset JSON/metadata and rendered PNG/spritesheet output.
- Validate import/export of representative projects and assets.
- Preserve stable asset references, layers, frames, cel exposures, animation timing, mounted component transforms, and gameplay metadata.
- Document supported formats and compatibility behavior.

**Definition of Done**
- The full workflow succeeds: Create → Save → Export → Import → Load → Compare.
- Editable data and rendered output remain consistent after round-trip.
- Stable IDs, references, animation timing, cel sharing, pivots, and hardpoints survive the supported round-trip.
- Invalid or unsupported input is rejected with a useful error rather than silently corrupting a project.
- Offline file exchange is usable without an account or server.

## P4 — Playable vertical slice

**Commitment:** Active  
**Current status:** Not started as a production runtime; existing sandbox is not completion evidence

Build one small but complete playable shmup slice using assets authored in DANKYANZ.

**Scope**
- Player ship movement and animation.
- One weapon and projectile path.
- At least one enemy type with movement and attacks.
- Collision, health, damage, and basic defeat behavior.
- One short authored encounter/stage and a clear/fail result.
- Runtime asset loading from the supported asset format.

**Definition of Done**
- A player can start, play, and finish or fail one complete short stage.
- The stage uses editor-created assets loaded through the supported runtime pipeline.
- Core gameplay behavior is deterministic enough for repeatable regression tests.
- The runtime does not depend on editor UI nodes or the PlaytestOverlay implementation.
- Android and desktop playability are checked before calling the slice releasable.

## P5 — Modular asset architecture

**Commitment:** Planned  
**Current status:** Not started as a capability-based multi-editor architecture

Only begin after P2 has demonstrated real runtime needs and the Ship + Bullet use cases clarify which editor capabilities are genuinely shared.

**Scope**
- Identify shared editing capabilities from the production Ship editor and a real Bullet workflow.
- Separate generic editing infrastructure from asset-specific properties and tools.
- Keep stable asset IDs, references, versioned serialization, and dependency validation.
- Extract modules gradually; do not introduce a general-purpose plugin framework by default.

**Definition of Done**
- Ship and Bullet workflows share proven infrastructure without leaking ship-only controls into generic UI.
- A second asset workflow can be added without duplicating the core canvas, timeline, undo/redo, and persistence behavior.
- Architecture boundaries are documented and covered by regression tests.

## P6 — Specialized editor expansion

**Commitment:** Planned  
**Current status:** Not started

Add specialized editors only when their corresponding runtime/content requirements are understood.

Potential editors:
- Gun and weapon configuration.
- Enemy artwork, animation, and behavior data.
- Stage and encounter authoring.
- Effects and other reusable asset types.

**Definition of Done**
- Each editor authors data consumed by the runtime.
- Each asset type has validation, save/load, and export/import coverage.
- Shared editor infrastructure remains reusable without forcing every asset type into identical controls.

## P7 — Creator ecosystem and data-driven mods

**Commitment:** Planned  
**Current status:** Not started

**Scope**
- Offline file-based sharing of ships, bullets, enemies, and stages.
- Reusable templates and asset packages.
- Package manifests, stable IDs, dependency declarations, version compatibility, and validation.
- Data-driven content mods first.

Custom editor panels, arbitrary executable code, and mod scripting are not part of this milestone.

**Definition of Done**
- A content package can be exported, inspected, imported, validated, and used offline.
- Missing or incompatible dependencies are reported clearly.
- Imported content cannot silently overwrite unrelated user assets.
- Package format and compatibility rules are documented.

## P8 — Game expansion

**Commitment:** Planned  
**Current status:** Not started

**Scope**
- Ship progression and saved-design transformations with a tested attachment-cost/balance model.
- Arcade mode with a complete stage sequence, score, lives/continues, difficulty, and final encounter.
- Expand enemy, wave, boss, and stage content only as the runtime and creation tools mature.

Story and Roguelite are not commitments in this milestone; they remain future vision.

**Definition of Done**
- Progression is repeatable and does not corrupt saved ship designs.
- Arcade mode can be completed from start to finish using the production runtime and supported content pipeline.
- Balancing and save/load behavior are covered by playtests and regression checks.

## P9 — Online expansion

**Commitment:** Future vision  
**Current status:** Deferred

Possible directions include online profiles, cloud saves, community ship/stage sharing, discovery, ratings, and leaderboards. Each is a separate scope decision and must be justified by the quality of the offline creation and gameplay loops.

Do not make online accounts or cloud services prerequisites for core editing or local gameplay.

## P10 — Multiplayer and additional game experiences

**Commitment:** Future vision  
**Current status:** Deferred; feasibility research required

Potential directions:
- Story mode and narrative progression.
- Roguelite runs and randomized progression.
- Collaborative editing sessions.
- Cooperative gameplay.

Collaborative editing and co-op gameplay are different systems and must be evaluated independently. Research co-op latency, authority, synchronization, reconnect behavior, and mobile constraints before choosing local or online co-op. Do not commit to a networking protocol now.

Executable mods and custom gameplay scripting also remain deferred until a dedicated security, sandboxing, and compatibility review.

## Cross-cutting technical foundations

Build these incrementally when a milestone needs them:

- **Stable IDs and references:** preserve identity across rename, save/load, migration, and packages.
- **Versioned serialization:** explicit schema versions and tested migrations.
- **Dependency tracking:** resolve required reusable assets during import and package validation.
- **Undo/redo:** one user-visible operation per history entry; pixel gestures use sparse changes where appropriate.
- **Shared animation model:** retain the existing frame/cel model unless a demonstrated need justifies a change.
- **Gameplay metadata:** start minimally in P2 and formalize in P3.
- **Runtime/editor separation:** game runtime must not depend on editor UI or sandbox-only behavior.
- **Operation-based editing:** keep edit operations explicit where it benefits undo/redo; collaboration is not an immediate implementation requirement.
- **Content trust boundary:** data-driven content by default; executable extensions require deliberate security design.
- **Validation:** headless regression plus real workflows on target Android and desktop devices.

## Release checkpoints

| Release | Target outcome | Required milestones |
|---|---|---|
| **R1 — Creation Studio + Test Ship** | Dependable editor, animation workflow, usable asset interchange, and a small playable test arena | P0–P3 |
| **R2 — Playable DANKYANZ** | A complete short shmup experience built from editor-created assets | P4 |
| **R3 — Creator ecosystem** | Specialized editors, reusable asset architecture, offline packages, and data-driven content mods | P5–P7 |
| **R4 — Connected platform** | Online services plus only the multiplayer/collaboration scope from P10, and only if feasibility and product value are established | P9 and the separately approved multiplayer/collaboration portion of P10 |

R4 does not make every P10 experience part of the connected-platform release. Story and Roguelite remain separate Future vision decisions and are not R4 prerequisites; collaborative editing and co-op gameplay also require independent feasibility and scope approval.

A release checkpoint is not complete merely because its code exists. Required tests, representative asset round-trips, target-device validation, and documentation must pass.

## Supporting documents

- [Architecture and system boundaries](docs/ARCHITECTURE.md)
- [Known issues and outstanding validation](docs/KNOWN_ISSUES.md)
- [Active editor workflow and acceptance criteria](docs/WORKFLOW_REDESIGN.md)
- [Codebase navigation and validation commands](docs/CODEBASE.md)
- [Current serialized data model](docs/DATA_MODEL.md)
- [StudioState API reference](docs/STATE_API.md)
- [Aseprite-inspired drawing pipeline](docs/ASEPRITE_DRAWING_PIPELINE.md)

## Roadmap maintenance

- Update milestone status only when its Definition of Done is evidenced.
- Keep implementation gaps in KNOWN_ISSUES.md; do not inflate the roadmap with every individual bug.
- Update ARCHITECTURE.md when a real system boundary or serialized contract changes.
- Preserve completed implementation history in supporting documents.
- Reassess priorities after each vertical-slice validation; do not add delivery dates without evidence from project velocity.
