# W1 — TH07 Gameplay Research

## Identity and responsibility
Permanent identity: **W1 — TH07 gameplay research**. Research original TH07 behavior, mechanics, patterns, scoring and reference verification. Produce sourced behavioral documentation, not production gameplay code.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns `runtime_prototype/th07/reference_notes/`.
- Does not own asset extraction/import implementation, DonPachi removal, runtime GDScript, shared interfaces or project-level roadmap/architecture docs.

## Current status
**In progress — source inventory, SHT aggregate audit, collision/graze tracing, independent source cross-check, and native collision result-code audit committed to the W1 branch.**

## Completed work
- Decoded all twelve embedded character/focus SHT tables in memory; documented the nine shared power thresholds, per-tier shooter counts, shot-type/behavior-selector families, firing cadence, and the limitation that the retail files/replays still need independent validation.
- Traced primary-port player-shot, enemy-bullet and enemy-laser update/collision ordering, including fixed-slot scan order, collision clock gating, laser transition collision timing and 12-frame graze cadence.
- Documented enemy-bullet hit/graze geometry and age gates, silent bullet removal during non-alive player states, enemy-body graze cadence, and graze reward/RNG ordering.
- Cross-checked bullet graze age (16 frames), 20-pixel bullet graze padding, 48-pixel laser graze padding, slot scan order, and laser timer cadence against the independent `Cirno-Labs/th07` player/bullet decompilation.
- Traced the native bullet manager's `CheckGraze`/`CheckHit` result-code flow and 96 player hit-area precedence; documented a concrete mismatch in the primary port, which currently models ordinary graze/hit rectangles but not native hit-area item conversion or flag `0x1000` behavior.
- Traced native hit-area lifecycle: 96 AABB/circle slots, per-frame radius growth/expiry, and the bomb-created radius-32 circle that grows 16 pixels per frame for 50 frames and converts intercepted bullets into item type 8.
- Documented SHT header/shooter-record layout, strict power-tier selection, movement priority/clamping, all six character/focus bomb timing tuples, Cherry drain parameters, and persistent deathbomb-meter lifecycle.
- Mapped the primary ECL dispatcher: 158/162 opcode IDs in the 0–161 range have handlers; documented opcode families, known stubs, unresolved cases, parameter-mask/RNG requirements and VM state semantics.
- Reconstructed the primary port's frame update sequence from `stage-scene.ts::update()` and documented freeze distinctions, scheduler phases and ordering consequences in the behavior inventory.
- Confirmed coordination PR #125 is merged before starting.
- Created dedicated branch `research/th07-gameplay-fidelity-w1` from current `main`.
- Audited primary `AgentMystia/th07_web` revision `3d92f7c2c61630958a7d8732608106b666873d32` and mapped its source tree.
- Inspected primary loop, input, RNG, player, SHT, ECL parser/VM, Cherry/Border, bombs, stage, data and project-structure documentation.
- Inspected secondary `Cirno-Labs/th07` player, bomb, bullet, enemy-script, item and game-manager sources plus replay methodology.
- Added `runtime_prototype/th07/reference_notes/BEHAVIOR_INVENTORY.md` with source map, observed facts, initial fidelity matrix, limitations and ordered next passes.

## Findings
- Player movement uses priority resolution rather than cancelling opposing directions; the source documents right-over-left and up-over-down. The deathbomb meter persists across hits and is not reset on each collision; successful late deathbombs can shorten later windows.
- The primary ECL VM is broad but not uniformly complete: ambience ops 139/140 have incomplete host/render integration, op142's shield expiry is unresolved, op149 is a presentation no-op in the current port, and numeric IDs 53/60/61/147 have no handler. Op141 is documented as a confirmed dead jump-table entry; op127 still needs independent confirmation.
- Primary reference is a TypeScript browser implementation driven by original ECL/STD/ANM/MSG/SHT data; its own README reports playable Stages 1–8 but lower confidence for Extra/Phantasm and explicitly incomplete replay parity and several UI/persistence features.
- The primary code uses a 60 Hz fixed-step loop with bounded catch-up, held/pressed-edge input, an executable-derived 16-bit RNG, SHT-driven player movement/shot tables, an ECL VM, and a separate Cherry/Border state machine.
- Six character/shot combinations are represented; SHT records supply movement, hitbox/graze, item radii, deathbomb window and power-tiered shot records.
- Primary ECL parser distinguishes timeline records from subroutine instruction streams. The ECL VM contains explicit TODO/approximation markers; opcode names alone are insufficient to implement semantics.
- Secondary clean-room source provides independent cross-reference for player, bomb, bullet, enemy script, item and stage manager behavior. It reports byte-identity with retail TH07 v1.00b, but its claims and comments still require careful source/replay verification.
- Important open gap: exact simulation update order, collision timing, coordinate-space conversion and RNG call order are not yet established. No shared runtime contracts have been proposed.

## Outstanding work
- Continue original-game validation of frame/update ordering and exact collision timing; current sequence is primarily a port-source observation with medium confidence for original scheduler equivalence.
- Validate the decoded twelve SHT tables against authorized local retail files and replay traces; current aggregate table counts and behavior-selector mapping are verified against the pinned web-port embedded data only.
- Validate enemy-bullet hit/graze geometry and cadence, cancellation/Border interactions, and all enemy-laser phase transitions against retail replay traces.
- Validate native hit-area item conversion, `0x1000` bullet-flag behavior, and result-code edge cases against retail replay traces; the primary port does not currently model the native 96 hit-area array.
- Confirm whether authorized local retail SHT/replay inputs are available; the upstream generated data alone cannot establish independent retail parity.
- Independently verify ECL opcode semantics and unresolved slots against original executable/disassembly and controlled replay traces; current inventory is based on the primary port's dispatcher and comments.
- Cross-check bullets, lasers, items, Cherry/Border, bosses, stages, dialogue and audio against secondary source and original replay evidence.
- Distinguish web-reference behavior from original-game-confirmed behavior throughout.

## Branch and PR
- Branch: `research/th07-gameplay-fidelity-w1`
- PR: [#128](https://github.com/Nicozero/canvas_ship/pull/128) (draft; branch updates automatically).
- Latest W1 head at this handoff: `0f40a6b8411f357fa1fcdb0017aa1bf7021da780`.
- Current base check: W1 branch is 14 commits ahead and 1 behind `main` after W0's latest coordination-doc update; the changed W1 worker file overlaps and needs reconciliation before PR readiness.
- Exact-head CI: no workflow runs and no combined status checks were returned for the latest head. Documentation-only; do not mark PR ready or merge.
- Base at branch creation: current `main` (2026-12-24).

## Exact next action
Next obtain/confirm authorized local retail SHT files and replay traces to validate the extracted tables and native hit-area/result-code edge cases. Until those are available, continue independent source cross-checks for ECL opcode semantics, bullet cancellation and pool exhaustion; keep changes within this worker document and `runtime_prototype/th07/reference_notes/`.

## Handoff/update requirements
Record exact source URLs/revisions, findings, confidence, open questions, branch, commit, PR, CI and next action. Hand off a concise list of completed subsystems and unresolved fidelity questions before context exhaustion.
