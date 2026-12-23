# TH07 Conversion — Parallel Work Plan

**Status:** Project-owner-approved direction for planning  
**Created:** 2026-12-23  
**Target:** Godot 4.8, typed GDScript; Android first, desktop-capable  
**Primary reference:** https://github.com/AgentMystia/th07_web  
**Secondary reference:** https://github.com/Cirno-Labs/th07

This file coordinates parallel TH07 conversion work. It records scope and ownership; it does not claim implementation is complete.

## 1. Goal

Build a near-complete, faithful Godot recreation/conversion of Touhou 7: Perfect Cherry Blossom (TH07). Fidelity includes player characters and shot types, movement/focus, hitbox, bombs/deathbombs, bullets, enemies, ECL behavior, grazing, Cherry/Border, scoring, items, bosses, spellcards, stage progression, presentation, dialogue, music, and sound effects.

Use th07_web as the primary behavioral/data-format reference and the user's locally imported TH07 installation files as the source/reference for original assets and data. Implement natively in Godot; do not embed or blindly port the TypeScript engine.

## 2. Explicit decisions

- DonPachi is not a fallback or alternate mode. All DonPachi-specific files and references must be completely removed in a separate cleanup task.
- Preserve the existing DANKYANZ pixel editor. Do not entangle it with the TH07 runtime.
- Keep PlaytestOverlay unchanged unless a separately approved, demonstrated integration requirement demands a minimal targeted change.
- No generic plugin framework, networking, co-op, or mod scripting in this conversion.
- Use local TH07 imports. Keep original game files and extracted copyrighted assets out of Git and out of distributed exports. The local import workflow must not require source files to be committed.
- Reimplement behavior in typed GDScript and Godot-native structures/resources. Do not copy third-party source code unless its license and compatibility are checked and the project owner explicitly approves.
- Fidelity claims require evidence; a partial stage or visual resemblance is not full-game completion.

## 3. Repository alignment gate — before implementation

The current ROADMAP.md and docs/ARCHITECTURE.md describe an editor-authored shmup vertical slice (P2–P4), not a near-complete TH07 conversion. This is a material product-direction change.

Before gameplay implementation:
1. Reconcile ROADMAP.md product vision, milestone sequencing, and release checkpoints with the approved TH07 direction, while preserving editor stabilization priorities unless the owner changes them.
2. Update docs/ARCHITECTURE.md with the TH07 runtime boundary, local source-data/import boundary, and its relationship (or deliberate lack of coupling) to the editor.
3. Reconcile docs/KNOWN_ISSUES.md, keeping editor validation gaps distinct from TH07 conversion tasks.
4. Confirm no P0 editor work is silently displaced.
5. Keep these documentation changes focused and reviewable.

Do not force this conversion into the old P2/P4 acceptance criteria without an explicit roadmap update.

## 4. Parallel workstreams

Research streams W1 and W2 can begin concurrently. Runtime implementation streams W3–W8 must wait for W0 to approve shared interfaces. Each contributor uses a separate branch/PR and stays within the owned paths. Shared contracts must be agreed before dependent implementation begins.

### W0 — Coordination, roadmap, integration (serial owner)
**Owns:** this plan and project-level docs; interface decisions and integration.

- Complete the repository alignment gate.
- Maintain dependency map and record decisions here or in focused design notes.
- Define coordinate conventions, tick/frame semantics, deterministic RNG, resource identity, and local import contract before dependent code.
- Review integration and prevent duplicate systems.
- Preserve editor and sandbox boundaries.

**Gate:** approved architecture/contracts before gameplay implementation.

### W1 — Reference behavior and fidelity specification (parallel)
**Owns:** research notes under runtime_prototype/th07/reference_notes/ (create when needed).

- Audit th07_web structure, gameplay systems, data-generation pipeline, tests, and documented limitations.
- Map player, shots, bombs, bullets, enemies, ECL VM, stages, bosses, scoring, items, dialogue, and audio to observable TH07 behavior.
- Identify behavior requiring confirmation against the original game rather than assuming the web implementation is authoritative.
- Record formulas, timing, coordinate spaces, edge cases, and source paths/function names.
- Maintain a fidelity matrix: behavior, reference evidence, Godot status, validation status.

**Does not own:** production GDScript or generated game assets.  
**Deliverable:** sourced behavior map and ordered fidelity checklist.

### W2 — Local asset/data import research (parallel)
**Owns:** import notes and isolated importer proof under runtime_prototype/th07_import/ after W0 approves the interface.

- Inspect how th07_web consumes locally imported TH07 files and generated data.
- Inventory required formats (e.g. ANM, ECL, STD, MSG, SHT, stage/background/audio data), confirming actual usage from source.
- Define local source discovery/configuration for Android and desktop.
- Define validation, errors, version/provenance metadata, and generated-cache behavior.
- Prototype parsing/conversion of one representative file without committing original assets.
- Keep generated outputs reproducible and separate from source files.

**Does not own:** gameplay simulation, editor serialization, or committed original assets.  
**Deliverable:** local import contract and tested minimal import proof.

### W3 — Runtime core and deterministic simulation (after W0 gate)
**Owns:** runtime core under runtime_prototype/th07/core/.

- Establish standalone runtime lifecycle independent of editor UI.
- Define fixed-step simulation, pause/slowdown, input edge tracking, deterministic RNG, and replay/debug hooks.
- Define typed runtime state and resource ownership without a generalized plugin system.
- Add smoke tests for initialization, stepping, reset, and deterministic repeatability.
- Separate simulation from rendering where practical.

**Does not own:** detailed player mechanics, ECL semantics, or stage content beyond core fixtures.  
**Deliverable:** deterministic, headless-testable runtime foundation.

### W4 — Player, shots, defensive mechanics (after W0 gate)
**Owns:** runtime_prototype/th07/player/ and focused tests.

- Implement character selection and character/shot-specific parameters.
- Recreate movement/focus, hitbox, shot cadence/patterns, options, bombs, deathbombs, invulnerability, and respawn.
- Validate keyboard and Android touch input.
- Compare reference traces/fixtures and document unresolved gaps.

**Depends on:** W3 input/simulation contracts and W1 behavior specification.  
**Deliverable:** player subsystem with deterministic coverage.

### W5 — Bullets, collision, graze (after W0 gate)
**Owns:** runtime_prototype/th07/combat/ and focused tests.

- Implement bullet state/movement, update semantics, culling, and high-volume performance.
- Recreate player/enemy collision and graze.
- Implement bullet cancellation/clear behavior required by bombs, boss phases, and transitions.
- Add deterministic fixtures for edge cases, boundaries, and dense patterns.

**Depends on:** W3 simulation/coordinate contracts and W1 specification.  
**Deliverable:** bullet/collision subsystem with regression tests.

### W6 — Enemy, ECL, stage, boss behavior
**Owns:** runtime_prototype/th07/ecl/ and runtime_prototype/th07/stage/.

- Map and implement ECL execution semantics needed by TH07.
- Implement enemy spawn/movement/attacks, stage timelines, dialogue triggers, boss phases, and spellcards.
- Separate stage content data from interpreter behavior.
- Start with one representative encounter before expanding coverage.

**Depends on:** W1 behavior map, W2 import contract, W3 simulation, W5 bullet API.  
**Deliverable:** data-driven stage/boss execution with replayable encounter tests.

### W7 — Scoring, Cherry/Border, items, progression
**Owns:** runtime_prototype/th07/scoring/ and focused tests.

- Recreate Cherry and Supernatural Border.
- Implement item pickup/collection, power, score, extends, lives/continues, and bonuses.
- Verify thresholds, rounding, timing, and interactions with bombs, graze, and boss/spellcard outcomes.

**Depends on:** W1 specification, W3 game-state contract, W5 collision/graze events, W6 stage/boss events.  
**Deliverable:** scoring/progression subsystem with table-driven tests.

### W8 — Rendering, presentation, audio
**Owns:** runtime_prototype/th07/presentation/ and runtime_prototype/th07/audio/.

- Inventory/map sprites, animations, backgrounds, effects, UI, dialogue, and audio assets to runtime needs.
- Define atlas/animation conventions compatible with Godot 4.8 and Android memory constraints.
- Recreate HUD, transitions, dialogue, menus, and effects incrementally.
- Integrate local music/SFX without committing original files.
- Profile draw calls, texture memory, and audio on Android.

**Depends on:** W2 import contract and W3 runtime/render lifecycle.  
**Deliverable:** presentation pipeline and representative scene using local imports.

## 5. Dependency order

1. W0 roadmap/architecture alignment and interface contracts.
2. W1 behavior map and W2 import proof in parallel.
3. W3 deterministic runtime foundation.
4. W4 player and W5 bullets/combat in parallel.
5. W6 ECL/stages/bosses and W7 scoring/progression as interfaces stabilize.
6. W8 presentation/audio after import and runtime lifecycle contracts are stable; research can start earlier.
7. Integrate one representative playable encounter before expanding to all stages.
8. Expand/validate Stage 1–6, Extra, and Phantasm according to verified source coverage and agreed scope.
9. Full-game comparison, Android optimization, end-to-end regression.

## 6. File ownership and parallel-work rules

- runtime_prototype/TH07_CONVERSION_TASK.md — coordination source of truth; W0 only.
- runtime_prototype/th07/reference_notes/ — W1.
- runtime_prototype/th07_import/ — W2.
- runtime_prototype/th07/core/ — W3.
- runtime_prototype/th07/player/ — W4.
- runtime_prototype/th07/combat/ — W5.
- runtime_prototype/th07/ecl/ and stage/ — W6.
- runtime_prototype/th07/scoring/ — W7.
- runtime_prototype/th07/presentation/ and audio/ — W8.
- Shared interfaces live in a small agreed contract location selected by W0. No workstream independently redefines shared types, signals, coordinate spaces, or tick semantics.
- Avoid modifying project.godot, CI, global autoloads, editor code, or shared test harnesses from parallel feature branches without W0 coordination.
- Do not create speculative directories/files before a workstream starts.
- Keep each PR limited to one workstream or one integration step.

## 7. Milestones and acceptance gates

### M0 — Plan and repository alignment
- This task is recorded in the repository.
- Roadmap/architecture/known issues are reconciled with the approved TH07 direction.
- DonPachi removal is separately scoped and complete.
- Parallel file ownership and shared contracts are agreed.

### M1 — Import and runtime proof
- Local TH07 files can be selected/discovered and validated without being committed.
- One representative source asset/data file can be parsed and inspected/rendered.
- Godot runtime starts independently of editor and advances deterministic fixed steps.
- Headless smoke tests pass.

### M2 — Faithful combat proof
- One character/shot type can move, focus, fire, collide, graze, bomb, and take damage with reference-backed behavior.
- A representative enemy/bullet encounter is deterministic and repeatable.
- Automated tests cover core mechanics and edge cases.

### M3 — Representative stage vertical slice
- One representative stage section with enemies, ECL behavior, boss/spellcard event, scoring, and presentation runs end-to-end.
- Local imported art/audio is used where available.
- Encounter replay is deterministic and comparable with reference observations.

### M4 — Full content coverage
- Stage 1–6 and Extra/Phantasm coverage is implemented to the agreed scope.
- Characters, shot types, boss phases, scoring, dialogue, and transitions are covered.
- Remaining differences are recorded in the fidelity matrix, not hidden by a broad "complete" claim.

### M5 — Android and full-game validation
- Android performance, touch behavior, memory, and audio are validated on target hardware.
- Desktop validation and regression suites pass.
- CI is green on the exact head commit before merge.
- Fidelity gaps and unsupported behavior are documented.

## 8. Validation and review

Every workstream PR must follow repository instructions and relevant .agents/skills; use typed Godot 4.8 GDScript/native structures; include deterministic and edge-case tests; avoid unrelated editor/save/config changes; self-review the complete diff; document unverified assumptions; pass relevant headless tests and full required CI before merge. Record Android device testing separately: headless success is not device acceptance.

Never merge while CI is pending, failing, or attached to an outdated commit.

## 9. Current baseline and open items

- The current roadmap baseline is editor-first P0–P4 and describes a small editor-authored shmup runtime. It must be deliberately reconciled with this TH07 direction before implementation.
- The current architecture describes PlaytestOverlay as an isolated sandbox, not a production runtime. Preserve that boundary.
- runtime_prototype/donpachi_placeholder/ and tests/donpachi_prototype_smoke.gd exist on the current main baseline, and CI contains a DonPachi-specific smoke step. They must be removed completely in a separate focused cleanup; this plan does not perform that deletion.
- Existing editor known issues remain active unless resolved with evidence.
- No TH07 Godot runtime, importer, or conversion milestone is claimed complete by this plan.

## 10. First actionable tasks

1. W0: create the focused roadmap/architecture alignment PR.
2. W1: produce the th07_web behavior/data inventory and fidelity matrix.
3. W2: produce the local asset/data import inventory and minimal parser proof proposal.
4. Cleanup owner: create a separate DonPachi complete-removal PR after auditing every repository reference, scene, asset, test, and CI entry.
5. W0: review W1/W2 findings, approve shared contracts, and authorize W3–W8 implementation branches.

Do not start broad gameplay implementation until tasks 1–3 produce enough evidence to avoid designing against assumptions.
