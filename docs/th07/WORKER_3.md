# W3 — DonPachi Complete Removal

## Identity and responsibility
Permanent identity: **W3 — DonPachi removal**. Remove all DonPachi-specific prototype code, scenes, assets, tests and repository references. DonPachi is not retained as a game mode or fallback.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns only the DonPanchi-specific paths confirmed by the repository audit, subject to a full reference audit before deletion:
  - `runtime_prototype/donpachi_placeholder/README.txt`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.gd`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.tscn`
  - `runtime_prototype/donpachi_placeholder/visual_slots.gd`
  - `tests/donpachi_prototype_smoke.gd`
- `.github/workflows/godot-ci.yml` contains a dedicated DonPanchi smoke-test step but is shared CI configuration. W3 must obtain explicit W0 approval before editing it.
- Any additional reference or asset path discovered must be reported to W0 and added to this ownership list before removal.

## Allowed work
- Search all tracked files, scenes, project settings, tests, docs, CI and assets for DonPanchi-specific names, resources and dependencies.
- Trace references to the prototype to ensure deletion does not break the main menu, Play mode, PlaytestOverlay or editor.
- Perform the complete reference audit and submit the proposed deletion/reference-cleanup list to W0.
- After W0 approves the list, remove the isolated prototype and its dedicated test.
- Remove the DonPanchi CI step only after separate explicit W0 approval; retain all unrelated CI checks.
- Update this worker document and request W0 review of the complete diff.

## Prohibited work
- Do not modify `PlaytestOverlay`, the production editor, unrelated tests or generic runtime code.
- Do not replace DonPanchi with TH07 gameplay in the same PR.
- Do not delete generic art/utilities merely because the prototype references them.
- Do not change the roadmap or TH07 task plan.
- Do not cross ownership boundaries without W0 approval.

## Dependencies
- W0 release and dedicated branch; release granted on 2026-12-24 after PR #125 merged.
- Full repository-wide reference audit.
- W0 approval of the final deletion list before removal.
- Separate explicit W0 approval for shared workflow edits.
- Relevant headless smoke/regression tests and exact-head CI.

## Current status
**Released — audit may proceed.** Worker has been started by the project owner; branch/PR details are to be recorded by W3 when established.

## Completed work
Repository tree audit on main `0e12e6be69d83a3200574ad3c939a48e32f0b474` confirmed the five paths listed above and the DonPanchi smoke step in `.github/workflows/godot-ci.yml`. This is an initial inventory, not a complete reference audit; GitHub code search returned no indexed matches and must not be treated as proof of absence. W0 has now released the assignment; no deletions are authorized by this release alone.

## Outstanding work
- Perform a repository-wide tracked-file audit, including scenes/resources, project config, docs, CI and tests.
- Identify every dependency and confirm the prototype is isolated.
- Submit the complete reference/deletion list to W0 for approval before deleting.
- Obtain separate W0 approval for CI modification.
- Remove all DonPanchi-only files/references in one focused PR.
- Run relevant tests and full CI; review the diff for accidental deletion of shared functionality.

## Decisions and findings
- D-002 in `DECISIONS.md`: DonPanchi is removed, not retained.
- Current CI explicitly runs `tests/donpachi_prototype_smoke.gd`; this must be removed while preserving all unrelated test jobs.
- The original prototype was introduced by main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92`.

## Branch and PR
- Branch: pending worker report.
- PR: none.

## Exact next action
Create a dedicated branch, audit every tracked reference, and report the complete deletion list to W0. Do not delete any files or edit shared CI until the required approvals are explicit.

## Handoff/update requirements
Record search methods and exact audited paths, dependencies, removed files/references, tests, full diff review, exact PR head SHA and CI result. Do not claim complete removal until the tracked-tree search is clean and all required CI checks pass. Hand off unresolved references and exact next action before context exhaustion.
