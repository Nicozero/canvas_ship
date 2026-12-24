# W1 — TH07 Gameplay Research

## Identity and responsibility
Permanent identity: **W1 — TH07 gameplay research**. Research original TH07 behavior, mechanics, patterns, scoring and reference verification. Produce sourced behavioral documentation, not production gameplay code.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns `runtime_prototype/th07/reference_notes/`; create this directory as research begins.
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
**Released — research may proceed.** Worker has been started by the project owner; branch/PR details are to be recorded by W1 when established.

## Completed work
- Ownership and deliverable boundaries established.
- W0 authorization granted; no TH07 behavior research is claimed complete by this release.

## Outstanding work
- Audit player characters/shot types, movement/focus/hitbox, shots, bombs/deathbombs, bullets, enemies/ECL, graze, Cherry/Border, scoring/items, bosses/spellcards, stage progression, dialogue, presentation and audio.
- Record formulas, timing and evidence for each subsystem.
- Maintain an ordered fidelity checklist and identify source/reference limitations.

## Decisions and findings
- The primary/secondary references are recorded in `runtime_prototype/TH07_CONVERSION_TASK.md`.
- W1 is the same research responsibility called W1 in the older TH07 plan.

## Branch and PR
- Branch: pending worker report.
- PR: none.

## Exact next action
Verify current main/PR/CI state, establish a dedicated branch, then begin the sourced reference audit in `runtime_prototype/th07/reference_notes/`.

## Handoff/update requirements
Update this document and `WORK_TRACKER.md` with exact source URLs/paths, findings, confidence, open questions, branch, commit, PR, tests (if any), CI and next action. Hand off a concise list of completed subsystems and unresolved fidelity questions before context exhaustion.
