# W1 — TH07 Gameplay Research

## Identity and responsibility

Permanent identity: **W1 — TH07 gameplay research**. Research original TH07 behavior, mechanics, patterns, scoring and reference verification. Produce sourced behavioral documentation, not production gameplay code.

## Exclusive ownership boundaries

- Owns this worker document.
- Owns `runtime_prototype/th07/reference_notes/` once released by W0; this directory did not exist at initialization and must be created only when work starts.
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
- Do not start before W0 releases this assignment.

## Dependencies

- W0 start authorization and separate branch.
- Primary/secondary reference availability.
- Shared coordinate/tick conventions are not to be invented; record observed conventions and leave project contract decisions to W0.

## Current status

**Not started — assigned, awaiting W0 release.**

## Completed work

- Ownership and deliverable boundaries established.
- No TH07 behavior research has been performed as part of this initialization.

## Outstanding work

- Audit player characters/shot types, movement/focus/hitbox, shots, bombs/deathbombs, bullets, enemies/ECL, graze, Cherry/Border, scoring/items, bosses/spellcards, stage progression, dialogue, presentation and audio.
- Record formulas, timing and evidence for each subsystem.
- Maintain an ordered fidelity checklist and identify source/reference limitations.

## Decisions and findings

- The primary/secondary references are recorded in `runtime_prototype/TH07_CONVERSION_TASK.md`.
- W1 is the same research responsibility called W1 in the older TH07 plan.

## Branch and PR

- Branch: none; must be created when W0 releases the task.
- PR: none.

## Exact next action

Wait for W0's written release. Once released, verify current main/PR/CI state, create a dedicated branch, then begin the sourced reference audit in `runtime_prototype/th07/reference_notes/`.

## Handoff/update requirements

Update this document and `WORK_TRACKER.md` with exact source URLs/paths, findings, confidence, open questions, branch, commit, PR, tests (if any), CI and next action. Hand off a concise list of completed subsystems and unresolved fidelity questions before context exhaustion.
