# W3 — DonPachi Complete Removal

## Identity and responsibility
Permanent identity: **W3 — DonPachi removal**. Remove all DonPachi-specific prototype code, scenes, assets, tests and repository references. DonPachi is not retained as a game mode or fallback.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns only the DonPachi-specific paths confirmed by the repository audit, approved for deletion by W0 on 2026-12-24:
  - `runtime_prototype/donpachi_placeholder/README.txt`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.gd`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.tscn`
  - `runtime_prototype/donpachi_placeholder/visual_slots.gd`
  - `tests/donpachi_prototype_smoke.gd`
- W0 explicitly approved removal of the single dedicated DonPachi smoke-test step in `.github/workflows/godot-ci.yml` on 2026-12-24.
- Any additional reference or asset path discovered must be reported to W0 and added to this ownership list before removal.

## Allowed work
- Search all tracked files, scenes, project settings, tests, docs, CI and assets for DonPachi-specific names, resources and dependencies.
- Trace references to the prototype to ensure deletion does not break the main menu, Play mode, PlaytestOverlay or editor.
- Perform the complete reference audit and submit the proposed deletion/reference-cleanup list to W0.
- Remove only the five approved isolated prototype/test files and the dedicated CI step; retain all unrelated CI checks.
- Update this worker document and request W0 review of the complete diff.

## Prohibited work
- Do not modify `PlaytestOverlay`, the production editor, unrelated tests or generic runtime code.
- Do not replace DonPachi with TH07 gameplay in the same PR.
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
**Complete.** The five approved prototype/test paths and the dedicated DonPachi CI step were removed on main commit `29b4db8`; exact-head Import, compile, smoke and regression CI passed.

## Completed work
- Completed the corrected tracked-tree audit and recorded the five isolated paths and their internal references in PR #130, comment 8019575272.
- Rechecked current main `238bc204b69972c7ccc2e65550e10234ba2af050`; the only intervening changes were README and Android device-QA documentation.
- Received explicit W0 approval on 2026-12-24 for all five deletions and the single dedicated CI smoke-step removal.
- Removed the five isolated prototype/test files and only the dedicated DonPachi CI step in this focused PR. No production/editor code or generic tests were changed.

## Outstanding work
- None for the approved removal scope. Report any newly discovered DonPachi-specific tracked reference to W0 before changing it.

## Decisions and findings
- D-002 in `DECISIONS.md`: DonPachi is removed, not retained.
- The dedicated `tests/donpachi_prototype_smoke.gd` CI step was removed; unrelated CI checks were retained.
- The original prototype was introduced by main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92`.

## Branch and PR
- Integration: landed directly on main in commit `29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`; PR #130 was closed as superseded.

## Exact next action
No further action. The approved scope is complete; only report newly discovered references.

## Handoff/update requirements
Record search methods and exact audited paths, dependencies, removed files/references, tests, full diff review, exact PR head SHA and CI result. Do not claim complete removal until the tracked-tree search is clean and all required CI checks pass. Hand off unresolved references and exact next action before context exhaustion.
