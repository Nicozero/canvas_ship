# W1 — TH07 Gameplay Research

## Identity and responsibility
Permanent identity: **W1 — TH07 gameplay research**. Research original TH07 behavior, mechanics, patterns, scoring and reference verification. Produce sourced behavioral documentation, not production gameplay code.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns `runtime_prototype/th07/reference_notes/`.
- Does not own asset extraction/import implementation, DonPachi removal, runtime GDScript, shared interfaces or project-level roadmap/architecture docs.

## Allowed work
- Audit the primary reference `https://github.com/AgentMystia/th07_web` and secondary reference `https://github.com/Cirno-Labs/th07`.
- Record source paths, function names, formulas, timing, coordinate spaces, edge cases, test evidence and known limitations.
- Build a fidelity matrix separating reference evidence, original-game confirmation needed, Godot implementation status and validation status.
- Identify contradictions or undocumented behavior and report them to W0.

## Prohibited work
- No production GDScript or generated game assets.
- No committing original TH07 assets or extracted copyrighted data.
- No editing W2 importer notes, W3 cleanup paths, W4 architecture notes or shared contracts.
- Do not assume the web reference is perfectly faithful; mark items needing original-game confirmation.
- Do not cross ownership boundaries without W0 approval.

## Dependencies
- W0 release granted on 2026-12-24 after PR #125 merged.
- Primary/secondary reference availability.
- Shared coordinate/tick conventions are not to be invented; record observed conventions and leave project contract decisions to W0.

## Current status
**Source audit v1 documented for W0 review; retail validation remains blocked on authorized local TH07 v1.00b executable/data and controlled replay inputs.**

## Completed work
- Decoded all twelve embedded character/focus SHT tables in memory; documented the nine shared power thresholds, per-tier shooter counts, shot-type/behavior-selector families, firing cadence, and the limitation that the retail files/replays still need independent validation.
- Traced primary-port player-shot, enemy-bullet and enemy-laser update/collision ordering, including fixed-slot scan order, collision clock gating, laser transition collision timing and 12-frame graze cadence.
- Documented enemy-bullet hit/graze geometry and age gates, silent bullet removal during non-alive player states, enemy-body graze cadence, and graze reward/RNG ordering.
- Cross-checked bullet graze age (16 frames), 20-pixel bullet graze padding, 48-pixel laser graze padding, slot scan order, and laser timer cadence against the independent `Cirno-Labs/th07` player/bullet decompilation.
- Traced the native bullet manager's `CheckGraze`/`CheckHit` result-code flow and 96 player hit-area precedence; documented a concrete mismatch in the primary port, which currently models ordinary graze/hit rectangles but not native hit-area item conversion or flag `0x1000` behavior.
- Audited native bullet clear variants (`ClearAll`, `ClearAllWithBonus`, `ConvertBulletsToItems`), including their different item types/states, dying-state handling, laser exemptions, 10-frame spawn suppression and clear bonus progression.
- Audited the 1,024-slot cursor-based bullet pool, 1,100-slot item pool and full-pool sentinel behavior, power-128 item conversion, item spawn-state remapping and state-2 RNG consumption.
- Compared primary-port field conversion, scored sweep, spell-timeout clear and bomb-region interception with native clear routines; recorded laser immunity differences, stage-sensitive clear-item types and 12-tick bomb removal.
- Resolved the scored-sweep dying-state question at source level: primary `clearFadeFrames` bullets remain non-dead and in the dense list, so the sweep includes them just as native `ClearAllWithBonus` includes state-5 bullets.
- Found a hit-area allocator boundary asymmetry: allocation helpers test 95 entries (`i < 0x5f`), then write to slot 95 unchecked if those entries are all occupied; collision/expiry loops scan all 96 (`i < 0x60`).
- Traced native hit-area lifecycle: 96 AABB/circle slots, per-frame radius growth/expiry, and multiple bomb-created hit-area call sites that convert intercepted bullets into items; one documented circle uses radius 32, growth 16 per frame, and a 50-frame lifetime.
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
- The primary ECL VM is broad but not uniformly complete: ambience ops 139/140 have incomplete host/render integration, op142 is implemented in the pinned reference as an N-frame shield with manager-tail slow-motion split-clock countdown, op149 is a presentation no-op in the current port, and numeric IDs 53/60/61/147 have no handler. Op141 is documented as a confirmed dead jump-table entry; op127 still needs independent confirmation. Retail v1.00b parity for op142 remains a replay gate.
- Primary reference is a TypeScript browser implementation driven by original ECL/STD/ANM/MSG/SHT data; its own README reports playable Stages 1–8 but lower confidence for Extra/Phantasm and explicitly incomplete replay parity and several UI/persistence features.
- The primary code uses a 60 Hz fixed-step loop with bounded catch-up, held/pressed-edge input, an executable-derived 16-bit RNG, SHT-driven player movement/shot tables, an ECL VM, and a separate Cherry/Border state machine.
- Six character/shot combinations are represented; SHT records supply movement, hitbox/graze, item radii, deathbomb window and power-tiered shot records.
- Primary ECL parser distinguishes timeline records from subroutine instruction streams. The ECL VM contains explicit TODO/approximation markers; opcode names alone are insufficient to implement semantics.
- Secondary clean-room source provides independent cross-reference for player, bomb, bullet, enemy script, item and stage manager behavior. It reports byte-identity with retail TH07 v1.00b, but its claims and comments still require careful source/replay verification.
- Important open gap: exact simulation update order, collision timing, coordinate-space conversion and RNG call order are not yet established. No shared runtime contracts have been proposed.

- Added `runtime_prototype/th07/reference_notes/ECL_OP142_FOLLOWUP.md`: corrected the initial op142 uncertainty using the pinned primary reference's implementation, manager-tail split-clock countdown, damage settlement path and focused slow-motion regression test. Retail v1.00b replay confirmation remains open.
- Expanded `BEHAVIOR_INVENTORY.md` with §4K (op142 plus Cherry/Border economy and lifecycle), §4L (MSG instruction scheduling, resume tickets, stage-result handoff and BGM loop metadata), §4M (boss/spell endings, score sweep, stage carry and T7RP replay evidence), §4N (SFX slots and per-stage result counters), and §4O (consolidated source-audit handoff matrix and external validation dependencies). The matrix distinguishes inspected source behavior from retail-confirmed behavior and leaves Godot implementation explicitly not started.

## Outstanding work
- Continue original-game validation of frame/update ordering and exact collision timing; current sequence is primarily a port-source observation with medium confidence for original scheduler equivalence.
- Validate the decoded twelve SHT tables against authorized local retail files and replay traces; current aggregate table counts and behavior-selector mapping are verified against the pinned web-port embedded data only.
- Validate enemy-bullet hit/graze geometry and cadence, cancellation/Border interactions, and all enemy-laser phase transitions against retail replay traces.
- Validate native hit-area item conversion, `0x1000` bullet-flag behavior, and result-code edge cases against retail replay traces; the primary port does not currently model the native 96 hit-area array.
- Validate clear modes, laser flag-4 exemption, `0x1000` clear immunity, pool exhaustion and item RNG effects against retail replay traces; the source-level dying-state inclusion mapping is now documented.
- Confirm whether authorized local retail SHT/replay inputs are available; the upstream generated data alone cannot establish independent retail parity.
- Independently verify ECL opcode semantics and unresolved slots against original executable/disassembly and controlled replay traces; 53/60/61/147 remain unhandled in the primary dispatcher, op127 is an explicit primary-port no-op but not yet classified for retail, and op141 is reported as a dead jump-table entry.
- Exact RunCarry fields and the primary clear-bonus formula are now documented in §4M/§4N. Remaining: verify every Stage 6 practice/replay gate and stage-specific carry exception against retail traces.
- Complete BGM transition and replay playback/recording parity audit; §4L/M establish only the documented primary paths.
- Independently verify SFX priority arbitration and all 38 slot playback/interrupt semantics against retail traces; the current audit only establishes the documented table and one-voice-per-slot model.
- Cross-check bullets, lasers, items, Cherry/Border, bosses, stages, dialogue and audio against secondary source and original replay evidence.
- Distinguish web-reference behavior from original-game-confirmed behavior throughout.

## Branch and PR
- Branch: `research/th07-gameplay-fidelity-w1`
- PR: [#128](https://github.com/Nicozero/canvas_ship/pull/128) (draft; branch updates automatically).
- Latest research commits include the bullet-clear/pool audit and secondary-source pin; the live branch head is tracked by PR #128.
- Current comparison against `main` (`29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`): 46 commits ahead, 5 behind; merge base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`. W1 restored the W0-authored Allowed/Prohibited/Dependencies sections in its worker document, but a true rebase is still required before review.
- Latest branch head: `bc43f9e28cf7781c789c17da7f68e4c97f924d8f`.
- Exact-head CI lookup for that commit returned no pull-request workflow runs. This is not a passing CI result; documentation-only changes do not remove the repository CI gate. Keep PR #128 draft and do not merge.
- Base at branch creation: current `main` (2026-12-24).

## Exact next action
W0 review the source-audit v1 matrix and decide which evidence-backed contracts may be proposed. Before claiming original-game fidelity completion, obtain authorized local retail v1.00b executable/data and controlled replay inputs, then validate the listed SHT, collision, bomb, ECL, boss, stage, score, audio and RNG gaps. Do not infer retail parity from agreement between two source implementations. Keep changes within this worker document and `runtime_prototype/th07/reference_notes/`.

## Handoff/update requirements
Record exact source URLs/revisions, findings, confidence, open questions, branch, commit, PR, CI and next action. Hand off a concise list of completed subsystems and unresolved fidelity questions before context exhaustion.
