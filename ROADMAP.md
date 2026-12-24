# DANKYANZ Roadmap

**Status:** Living product roadmap  
**Planning baseline:** Independent editor + gated TH07 conversion  
**Last reconciled:** 2026-12-24

This roadmap records the current implementation baseline, the next active commitments, and longer-term product vision. A milestone's presence does not imply that it is implemented. Status and evidence are recorded separately.

## Product vision

DANKYANZ maintains two deliberately separate products:

1. **Creation studio:** an Android-first, desktop-capable pixel-art editor. Its P0/P1 workflows remain independently useful and are not coupled to TH07 runtime internals.
2. **TH07 conversion:** a native Godot 4.8 recreation of Touhou 7: Perfect Cherry Blossom, using local original-game files as reference/import inputs and independently researched gameplay behavior.

The TH07 runtime does not consume the editor's serialized ship/bullet asset format. The editor and TH07 conversion have separate data models, source boundaries, validation, and release gates. Preserve the editor while the TH07 program proceeds through explicit research, import, runtime, fidelity, and device-validation gates.

Reusable specialized editors, creator sharing, data-driven mods, Story/Roguelite modes, online services, collaboration, and co-op remain future directions requiring separate scope decisions.

## Commitment levels

| Level | Meaning |
|---|---|
| **Active** | Current product commitment. Work is expected to progress through small validated slices. |
| **Planned** | Accepted direction, but gated by earlier milestones and not part of the immediate implementation queue. |
| **Future vision** | Valid idea only. Research or implementation requires a separate scope decision. |

### Current baseline

- **Active:** P0 Editor stabilization and P1 Animation workflow.
- **Planned, gated:** P2 TH07 import/runtime foundation, P3 faithful combat proof, P4 representative stage slice, P5 full content coverage, P6 Android/full-game validation.
- **Future vision:** P7/P8 editor and creator expansion, P9 online expansion, P10 separately evaluated collaboration/co-op and additional game experiences.

Milestone implementation status is described below. Active does not mean complete.

## Development principles

1. **Keep products independent:** editor workflows and TH07 runtime/import workflows have separate data models and ownership boundaries.
2. **Stabilize editor workflows before abstractions:** extract shared editor modules only when a second real editor use case proves the boundary.
3. **Research before simulation:** TH07 behavior and local source formats must be evidenced before shared runtime contracts or gameplay implementation.
4. **Preserve user work:** editor migration, save/load, undo/redo, and editor asset import/export must be tested as complete workflows.
5. **Keep original data local:** original TH07 files and extracted copyrighted assets stay out of Git and distributed exports; importer code and reproducible tests remain in the repository.
6. **If modding is separately approved:** prefer data-driven content; executable extensions require a later security review.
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

## P2 — TH07 import and deterministic runtime foundation

**Commitment:** Planned, gated by M0 alignment and W1/W2 evidence  
**Current status:** Research underway; no production TH07 runtime or importer is implemented

Establish a local-only source-data boundary and a standalone deterministic Godot runtime. This corresponds to M1 in the TH07 conversion plan.

**Scope**
- Define how a user selects or discovers a local TH07 installation on Android and desktop without committing original files.
- Inventory and validate required source formats from reference evidence; ANM, ECL, STD, MSG, SHT and related data are candidates, not an assumed complete list.
- Parse and inspect one representative source file as a minimal import proof.
- Establish a standalone runtime lifecycle, fixed-step simulation, pause/slow-motion behavior, input-edge tracking and deterministic RNG.
- Keep simulation headless-testable and separate from presentation where practical.
- Do not embed or blindly port the TypeScript reference engine.

**Definition of Done**
- Local source discovery/configuration and validation work without adding original or extracted copyrighted files to Git or distributed exports.
- One representative local source file can be parsed and inspected/rendered through a reproducible Godot-native path.
- The runtime starts independently of editor UI and advances deterministic fixed steps.
- Headless tests cover initialization, stepping, reset and deterministic repeatability.

## P3 — TH07 faithful combat proof

**Commitment:** Planned, gated by P2 and W1 behavior evidence  
**Current status:** Not started

Prove one reference-backed player/combat path before building stage breadth. This corresponds to M2.

**Scope**
- Implement one character/shot type with movement, focus, hitbox, firing cadence and shot pattern.
- Implement required bullet state/movement, player/enemy collision, graze and bullet-clear behavior.
- Implement the selected character's bomb/deathbomb, invulnerability and damage/respawn behavior as supported by verified evidence.
- Preserve deterministic update ordering and RNG call order.
- Compare behavior against sourced reference observations and controlled original-game traces where available.

**Definition of Done**
- A representative encounter can exercise movement, focus, firing, collision, graze, bomb and damage.
- Deterministic fixtures cover key timing, boundary and state-transition cases.
- Unverified approximations are explicit in the fidelity matrix; visual similarity alone is not a fidelity claim.

## P4 — TH07 representative stage vertical slice

**Commitment:** Planned, gated by P2/P3 and W2 import evidence  
**Current status:** Not started

Run one representative stage section end-to-end. This corresponds to M3.

**Scope**
- Execute a representative enemy sequence and ECL behavior.
- Include a boss/spellcard event, scoring, items and required stage transitions.
- Integrate dialogue, effects, HUD and audio incrementally where local source data is available.
- Keep stage content separate from interpreter/runtime mechanics.
- Use local imported art/audio without committing original files.

**Definition of Done**
- One representative stage section runs from entry through its encounter/result transition.
- Enemy/ECL, combat, scoring and presentation communicate through explicit tested interfaces.
- Encounter behavior is deterministic and replayable for regression comparison.
- Differences and unavailable source evidence are recorded in the fidelity matrix.

## P5 — TH07 full content coverage

**Commitment:** Planned, gated by P4 and a reviewed fidelity matrix  
**Current status:** Not started

Expand from the representative slice toward the agreed near-complete TH07 scope. This corresponds to M4.

**Scope**
- Cover Stage 1–6 and Extra/Phantasm according to verified source availability and agreed fidelity target.
- Cover all playable characters and shot types, bombs, bosses, spellcards, scoring, items, dialogue and transitions.
- Track subsystem parity and known upstream-reference approximations explicitly.
- Add deterministic fixtures and regression coverage as each subsystem is integrated.

**Definition of Done**
- Required stages and character/shot combinations are represented and exercised.
- Fidelity gaps are itemized by subsystem and not hidden by a generic completion claim.
- Regression coverage includes stage progression, boss phases, scoring and major gameplay state transitions.

## P6 — TH07 Android and full-game validation

**Commitment:** Planned, gated by P5  
**Current status:** Not started

Validate the integrated conversion on target devices and desktop before making a full-game release claim. This corresponds to M5.

**Scope**
- Validate Android touch behavior, performance, memory, audio and sustained play on physical hardware.
- Validate desktop controls and presentation.
- Run the complete automated regression suite on the exact release candidate.
- Record unsupported behavior, performance constraints and remaining fidelity differences.

**Definition of Done**
- Android and desktop acceptance reports identify device, viewport, engine version and exact commit.
- Performance and memory are measured on target Android hardware rather than inferred from headless CI.
- Full required CI passes on the exact release candidate.
- Remaining fidelity gaps are documented and release claims match the evidence.

## P7 — Modular editor architecture

**Commitment:** Future vision  
**Current status:** Deferred

Potentially separate shared editor capabilities from asset-specific workflows only when multiple real editor use cases justify the boundary. This is independent of the TH07 runtime architecture. Do not create a general-purpose plugin framework by default.

## P8 — Creator ecosystem and additional game experiences

**Commitment:** Future vision  
**Current status:** Deferred

Potential directions include offline content sharing, reusable templates, data-driven content packages, and additional modes such as Story or Roguelite. Each requires a separate product and compatibility decision. Executable mods and arbitrary gameplay scripting remain out of scope absent a dedicated security review.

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

- **Editor identity and serialization:** preserve stable asset IDs, schema migration, cel sharing and project persistence within the editor's own data model.
- **Editor undo/redo:** one user-visible operation per history entry; pixel gestures use sparse changes where appropriate.
- **TH07 source boundary:** local original files are inputs to a validated importer and are never committed or bundled.
- **Native runtime state:** use typed Godot-native structures; do not couple runtime state to editor dictionaries or UI nodes.
- **Determinism:** define fixed-step timing, input edges and RNG semantics from evidence before dependent gameplay systems are implemented.
- **Evidence:** distinguish web-port observations, secondary decompilation evidence and original-game-confirmed behavior.
- **Validation:** headless deterministic regression plus physical Android and desktop acceptance where required.

## Release checkpoints

| Release | Target outcome | Required milestones |
|---|---|---|
| **R1 — Creation Studio** | Dependable editor and animation workflows with editor-specific persistence/export validation | P0–P1 |
| **R2 — TH07 proof** | Local import/runtime foundation, faithful combat proof and one representative stage slice | P2–P4 |
| **R3 — TH07 conversion** | Agreed full content coverage and Android/desktop validation | P5–P6 |
| **R4 — Connected platform** | Only separately approved online or collaboration scope, if feasibility and product value are established | P9 and the separately approved collaboration portion of P10 |

R4 does not make every P10 experience part of the connected-platform release. Story and Roguelite remain separate Future vision decisions and are not R4 prerequisites; collaborative editing and co-op gameplay also require independent feasibility and scope approval. P7/P8 are future editor/creator directions and are not prerequisites for the TH07 conversion.

A release checkpoint is not complete merely because its code exists. Required tests, representative asset round-trips, target-device validation, and documentation must pass.

## Supporting documents

- [Architecture and system boundaries](docs/ARCHITECTURE.md)
- [TH07 conversion plan](runtime_prototype/TH07_CONVERSION_TASK.md)
- [TH07 worker tracker](docs/th07/WORK_TRACKER.md)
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
