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
**Removal implemented; PR validation pending.** W0 approved the five-path deletion and dedicated CI-step removal on 2026-12-24.

## Completed work
- Completed the corrected tracked-tree audit and recorded the five isolated paths and their internal references in PR #130, comment 8019575272.
- Rechecked current main `238bc204b69972c7ccc2e65550e10234ba2af050`; the only intervening changes were README and Android device-QA documentation.
- Received explicit W0 approval on 2026-12-24 for all five deletions and the single dedicated CI smoke-step removal.
- Removed the five isolated prototype/test files and only the dedicated DonPachi CI step in this focused PR. No production/editor code or generic tests were changed.

## Outstanding work
- Review the focused PR diff and confirm all required Godot 4.8 CI checks pass on its exact head before merge.
- After merge, W0 should reconcile the shared TH07 planning documents and retire obsolete worker ownership exclusions as described in the audit report.

## Decisions and findings
- D-002 in `DECISIONS.md`: DonPachi is removed, not retained.
- Current CI explicitly runs `tests/donpachi_prototype_smoke.gd`; this must be removed while preserving all unrelated test jobs.
- The original prototype was introduced by main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92`.

## Branch and PR
- Branch: `w3/remove-donpachi-20261224`, based on main `238bc204b69972c7ccc2e65550e10234ba2af050`.
- Removal PR: pending creation.

## Exact next action
Run and review exact-head CI for the focused removal PR; do not merge until all required checks pass.

## Handoff/update requirements
Record search methods and exact audited paths, dependencies, removed files/references, tests, full diff review, exact PR head SHA and CI result. Do not claim complete removal until the tracked-tree search is clean and all required CI checks pass. Hand off unresolved references and exact next action before context exhaustion.
