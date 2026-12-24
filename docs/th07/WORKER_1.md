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
**Source audit v1 expanded with independent native hit-area collision and item-conversion call flow; W0 review pending. Retail-native replay execution remains unavailable without the exact authorized v1.00b executable/data.**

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


## New completed audit — native hit-area conversion call flow

Cross-checked the native v1.00b hit-area system against the pinned Cirno-Labs source. Added §4Q to the behavior inventory with:
- Exact 96-slot scan order and rectangle-versus-circle test semantics.
- `CheckHit` / `CheckGraze` result codes and their shared area-first ordering.
- The 16-frame bullet graze delay, same-frame graze-to-hit branch, result-2 item conversion and `0x1000` exemption.
- Separate 48-pixel laser graze path and 12-frame cadence.
- Hit-area expiry/growth, the 95-slot allocator boundary asymmetry, and concrete Reimu A bomb circles.
- A precise primary-port omission statement: its ordinary bullet collision path lacks native hit-area item conversion.

This is independent source cross-check evidence, not a canvas_ship native replay run. Godot implementation remains not started.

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
- Current comparison against `main` (`29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`): 49 commits ahead, 5 behind; merge base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`. W1 restored the W0-authored Allowed/Prohibited/Dependencies sections in its worker document, but a true rebase is still required before review.
- Latest branch head before this metadata refresh: `f631412708eb6e06d2e5ba7a3a3a5dbc5208521b`.
- Exact-head CI lookup for `f631412708eb6e06d2e5ba7a3a5dbc5208521b` returned no pull-request workflow runs. This is not a passing CI result; documentation-only changes do not remove the repository CI gate. Keep PR #128 draft and do not merge.
- Base at branch creation: current `main` (2026-12-24).


## Internet research follow-up — version provenance and replay corpus

A public-source check found a material provenance caveat in the pinned primary reference. Its current `AGENTS.md` says the local `reference/Th07.exe` is **v1.00**, 607,744 bytes, build tag `0100_`, SHA-256 prefix `1251458d…`; the replay corpus bundled with that project was recorded on **v1.00b**, with build tag `0100b`, size 650,752 and checksum `0xAEC5445C`. Its replay loader rejects the bundled recordings against that v1.00 executable. Static addresses may still resolve, but this is not a v1.00b native trace source. The pinned W1 source audit therefore remains a port/source observation, and any claims based on executable annotations must be labeled with the actual inspected build.

New public references found:

- The independently maintained `Cirno-Labs/th07` clean-room reconstruction at W1's existing pin `a67fa3569ed179490c3385fe02b05deedaf83d7a` reports a byte-identical 650,752-byte retail v1.00b executable and a replay audit over 36 recordings. Its README says all 36 original/rebuild traces match, while only 26 pass full-route validation because 10 recordings also fail the original game's input/score checks. Its `replays/` directory contains a manifest and public `.rpy` recordings; `docs/replay.md` describes the format, parser, tracer and validation limits. This is a substantially stronger independent v1.00b source than the primary web port, though the reported results remain that repository's evidence and have not been independently rerun in canvas_ship.
- The Gensokyo Replay Archive describes itself as a preservation archive of the former replays.gensokyo.org corpus and exposes per-replay game version, shot type, difficulty, route and download metadata. Search results include TH07 v1.00b examples across Normal, Extra and Phantasm. It can supplement the Cirno-Labs corpus when selecting cases.
- Leon's replay page has directly listed TH07 ReimuB Normal and Extra files. The Touhou Achievement Tracker also exposes individual TH07 replay downloads.
- `N0zoM1z0/th07` is another public v1.00b source reconstruction, based on `some100/th07`. Its README reports 686/686 reviewed authored functions and 380,493/380,493 authored bytes exact, but explicitly says whole-executable identity and runtime playability remain unverified. Treat it as corroboration for source mapping, not as a complete native runtime oracle.

Useful links:
- Primary reference version caveat: https://github.com/AgentMystia/th07_web/blob/main/AGENTS.md
- Primary replay alignment handoff: https://github.com/AgentMystia/th07_web/blob/main/docs/REPLAY_ALIGNMENT_HANDOFF.md
- Independent v1.00b reconstruction and corpus: https://github.com/Cirno-Labs/th07/tree/a67fa3569ed179490c3385fe02b05deedaf83d7a
- Independent replay validation notes: https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/docs/replay.md
- Preserved public replay archive: https://maribelhearn.com/gensokyo
- Additional replay listings: https://fairysvoice.net/replays/ and https://www.touhouachievements.com/

Next W1 action: use the pinned Cirno-Labs source and its manifest as the next independent source-audit pass, prioritizing places where the current primary port has TODOs, simplifications or uncertain semantics. If local binary replay analysis is needed, retrieve replay bytes from the public corpus into temporary local storage; do not commit recordings or original game data. The original retail executable itself was not found as an authorized free download; public update patches and reconstructed source are not substitutes for it.

## Exact next action
W0 review the source-audit v1 matrix. W1 next cross-checks primary-port TODOs and uncertain semantics against the pinned independent Cirno-Labs v1.00b reconstruction and its 36-recording replay corpus. For native trace validation, obtain the exact retail v1.00b executable/data; public replay files alone do not replace it. Do not infer retail parity from agreement between two source implementations. Keep changes within this worker document and `runtime_prototype/th07/reference_notes/`.

## Handoff/update requirements
Record exact source URLs/revisions, findings, confidence, open questions, branch, commit, PR, CI and next action. Hand off a concise list of completed subsystems and unresolved fidelity questions before context exhaustion.


## New completed audit — enemy-laser phase and collision timing

Added §4R to `runtime_prototype/th07/reference_notes/BEHAVIOR_INVENTORY.md` after tracing the pinned primary reference's laser updater, collision helper and renderer:
- Recorded GROW/HOLD/SHRINK collision geometry and the separate telegraph-delay / shrink-cutoff gates.
- Captured same-pass GROW→HOLD and HOLD→SHRINK fallthrough collision calls, including the retained GROW geometry on its transition call.
- Recorded collision-before-phase-clock-advance ordering, 12-frame graze cadence, 48-pixel graze padding, and slow-motion fractional phase timing.
- Distinguished collision retirement from rendering: shrink tails remain visible after their collision cutoff.
- Marked the evidence as primary-port source audit with native function/address annotations and replay-boundary claims, not an independently rerun native validation.
- Explicitly noted that this pass did not independently fetch the Cirno-Labs laser source; no unsupported claim of secondary-source confirmation is made.

No gameplay code, runtime contract, or original game data was changed.


## New completed audit — enemy-body and position-history collision

Added §4S to the behavior inventory after tracing the primary reference's `collideEnemyBody`, `collideEnemyBodyAt` and enemy-manager slot pass:
- Documented collision eligibility and manager ordering: ECL/callback/cull/ANM, then body collision, player-shot collision, damage settlement and aim-cache publication.
- Recorded current-position-first collision and op138 history sampling at indices 1, 7, 13, ... with optional hitbox taper.
- Separated the body-hit box from the timed body-graze region and recorded the per-enemy six-tick cadence/slow-motion duplicate suppression.
- Recorded graze-before-hit ordering and the shared graze routine's bomb-active counter suppression versus score/rank/Cherry/effect behavior.
- Explicitly classified this as primary-port source audit with native function/address annotations, not independently rerun retail replay validation or secondary-source confirmation.

No gameplay code, runtime contract, or original game data was changed.


## New completed audit — independent enemy-body collision cross-check

Added §4T to the behavior inventory after resolving the Cirno-Labs source paths through its pinned repository tree and inspecting `enemy.cpp` / `player.cpp`:
- Independently confirmed body-hit and graze geometry conversions, six-slot trail-history sampling, and taper math against the primary port.
- Confirmed secondary contact eligibility uses hidden/hiddenByBomb plus shootable/contactDamage flags; primary ECL collision/interactable/invisible predicates are consistent in intent but are not assumed to be one-to-one field aliases.
- Found a likely primary-port omission: native `Enemy::CheckPlayerContact` subtracts 10 HP from shootable, non-boss, non-grazeable enemies when `Player::CheckHit` returns result 1. The inspected primary collision path does not apply this side effect, especially for invulnerable/bomb-invulnerable player contact.
- Marked this as a source-level discrepancy needing focused native replay/executable validation before implementation; Cirno-Labs' reported replay parity has not been independently rerun by W1.

No gameplay code, runtime contract, or original game data was changed.


## Live branch status — 2026-12-24

- Latest W1 branch head: `df508ab600149f061f00f7779f116d5bc56cd748`.
- PR #128 remains open and draft: https://github.com/Nicozero/canvas_ship/pull/128.
- Comparison against `main` at `29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`: 60 commits ahead, 6 behind; merge base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`. Main advanced during this research pass. A rebase is still required before review; it was not attempted because W1 is maintaining a research-only branch and the branch has accumulated multiple commits.
- Exact-head PR workflow lookup for `df508ab600149f061f00f7779f116d5bc56cd748` returned no workflow runs. This is not a passing CI result. Keep the PR draft and do not merge.
- Current research added §4R (laser phase/collision), §4S (enemy-body/history collision), and §4T (independent enemy-body cross-check and likely contact-damage omission).
- W0 review remains pending. Native retail replay validation remains open; the exact authorized retail v1.00b executable/data has not been independently run by canvas_ship.


## New completed audit — independent enemy-laser flag-1 cross-check

Added §4U after inspecting the pinned Cirno-Labs `bullet.cpp::BulletManager::OnUpdate`, `SpawnLaser` and `player.cpp::Player::CheckLaserHit`:
- Independently confirmed ordinary flag-0-clear GROW/HOLD/SHRINK phase geometry, transition timing and 12-frame graze cadence.
- Found a concrete primary-port fidelity gap for laser flag bit 0: native uses an alpha ramp instead of a width ramp in GROW/SHRINK, retaining full-length collision geometry and authored width; the primary uses a thin/midpoint shape and does not implement the alpha ramp.
- Clarified native direct-hit and graze ordering, player-state behavior, and the 48-pixel laser graze padding.
- Marked the discrepancy as source-confirmed but still requiring a focused retail trace before implementation; Cirno-Labs' reported replay suite was not independently rerun by W1.

No gameplay code, runtime contract, or original game data was changed.


## Live branch status refresh — 2026-12-24

- Latest W1 head: `f65eceb4ea918d3cadcba62785eff035cdc96241`.
- PR #128 remains open and draft: https://github.com/Nicozero/canvas_ship/pull/128.
- Current comparison against `main` `29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`: 63 ahead, 6 behind; merge base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`.
- Exact-head pull-request workflow lookup returned no runs. This is not a passing CI result; do not merge.
- New §4U cross-check identifies a primary-port laser flag-1 render/collision discrepancy.
- Rebase and W0 review remain outstanding. W1 has not attempted the rebase.


## New completed audit — independent item pickup/update cross-check

Added §4V to the behavior inventory after inspecting pinned Cirno-Labs `item.cpp::ItemManager::UpdateItems` and `player.cpp::Player::TouchesGrazeBox`:
- Confirmed the pickup test is an inclusive AABB overlap between the shot-type-specific item rectangle and a fixed 12×12 player item-test half-box.
- Confirmed only native player states 0, 3 and 4 collect; this is distinct from ordinary hit invulnerability and is represented by the primary port's alive-state gate.
- Confirmed ascending scan of 1100 fixed item slots and same-frame allocation visibility semantics.
- Confirmed state-2 death-drop interpolation for timer 0..59, timer-60 transition to falling state, and gravity's first 0.03 step on that boundary frame.
- Confirmed live POC/bomb homing predicate, materialize homing cancellation and movement/cull/gravity/collection order.
- No new mismatch was found in this item-manager pass. Corrected §4U's flag-1 SHRINK description: native alpha uses the same increasing timer/startFrames ramp as GROW; it is not a fade-out.

No gameplay code, runtime contract, or original game data was changed.


## Live branch status refresh — 2026-12-24

- Latest W1 head: `7fe3741c0e23df0a3ba88d2ceadb58dc1e51c02e`.
- PR #128 remains open and draft: https://github.com/Nicozero/canvas_ship/pull/128.
- Current comparison against `main`: 66 commits ahead, 7 behind; merge base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`. Main advanced during this pass; rebase is still outstanding.
- Exact-head pull-request workflow lookup returned no runs. This is not a passing CI result; do not merge.
- New §4V records independent item pickup/update-order cross-check. §4U was corrected to describe the native flag-1 shrink alpha ramp accurately.
- W0 review and native retail replay validation remain outstanding. No rebase was attempted.


## New completed audit — enemy-bullet spawn-state/pool cross-check

Added §4W after inspecting pinned Cirno-Labs `bullet.cpp::BulletManager::OnUpdate`:
- Confirmed spawn states 2/3/4 use distinct half-speed divisors (2.0/2.5/3.0), decrement graze-delay time, and skip normal behavior/collision/cull until their sprite completes.
- Confirmed the completion tick jumps into normal state 1 and performs normal movement/collision immediately while preserving age zero until the next normal-entry pass.
- Confirmed clear-fade state 5 moves at half speed, skips collision/culling, and retains its fixed slot until the removal animation ends.
- Confirmed live bullet count is an entry-time count and native scan order is slot 0 followed by 1023 down through 1.
- Primary port matches the inspected native source on these points; no new mismatch found.

No gameplay code, runtime contract, or original game data was changed.


## Live branch status refresh — 2026-12-24

- Latest W1 head: `6f77bf22da3f71f1ad9453ad140d33512566353c`.
- PR #128 remains open and draft: https://github.com/Nicozero/canvas_ship/pull/128.
- Current comparison against `main`: 69 commits ahead, 7 behind; merge base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`.
- Exact-head pull-request workflow lookup returned no runs. This is not a passing CI result; do not merge.
- New §4W independently cross-checks enemy-bullet spawn-state and pool processing semantics. §4V independently cross-checks item collection; §4U's native flag-1 alpha wording was corrected.
- W0 review, branch rebase, and native retail replay validation remain outstanding. No rebase was attempted.
