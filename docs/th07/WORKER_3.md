# W3 — DonPachi Complete Removal

## Identity and responsibility
Permanent identity: **W3 — DonPachi removal**. Remove all DonPachi-specific prototype code, scenes, assets, tests and repository references. DonPachi is not retained as a game mode or fallback.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns only the DonPachi-specific paths confirmed by the repository audit, subject to a full reference audit before deletion:
  - `runtime_prototype/donpachi_placeholder/README.txt`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.gd`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.tscn`
  - `runtime_prototype/donpachi_placeholder/visual_slots.gd`
  - `tests/donpachi_prototype_smoke.gd`
- `.github/workflows/godot-ci.yml` contains a dedicated DonPachi smoke-test step but is shared CI configuration. W3 must obtain explicit W0 approval before editing it.
- Any additional reference or asset path discovered must be reported to W0 and added to this ownership list before removal.

## Allowed work
- Search all tracked files, scenes, project settings, tests, docs, CI and assets for DonPachi-specific names, resources and dependencies.
- Trace references to the prototype to ensure deletion does not break the main menu, Play mode, PlaytestOverlay or editor.
- Perform the complete reference audit and submit the proposed deletion/reference-cleanup list to W0.
- After W0 approves the list, remove the isolated prototype and its dedicated test.
- Remove the DonPachi CI step only after separate explicit W0 approval; retain all unrelated CI checks.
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
**Released — non-destructive audit in progress.** Dedicated branch: `w3/donpachi-audit-20261224`. No prototype files or CI configuration have been changed.

## Completed work
- Audited the current `main` tree at `c2dae6a3336c356432752d6e603cedf7be5da5b8` (2026-12-24), not the older baseline SHA previously recorded here.
- Confirmed the five DonPachi-only candidate paths listed under Exclusive ownership boundaries and the dedicated test step in `.github/workflows/godot-ci.yml`.
- Checked integration surfaces `scenes/main.tscn`, `scenes/main_menu.tscn`, `scenes/play_mode.tscn`, `scripts/main_menu.gd`, `scripts/play_mode.gd`, `scripts/ui/playtest_overlay.gd`, `tests/main_menu_smoke.gd`, and `tests/playtest_smoke.gd`; no direct DonPachi prototype references were found in those files.
- Searched the broader editor/runtime scripts, test harness and general project documentation; no additional direct prototype dependencies were found in the inspected files. GitHub code search returned no indexed matches and is not treated as proof of absence.
- Identified documentation references that must be retained or updated only where appropriate: `runtime_prototype/TH07_CONVERSION_TASK.md` (4 references), `docs/th07/MASTER_PLAN.md` (3), `docs/th07/WORKER_1.md`, `docs/th07/WORKER_2.md`, `docs/th07/WORKER_4.md` (ownership-boundary mentions), plus `docs/th07/DECISIONS.md` (D-002), `docs/th07/WORK_TRACKER.md`, and this worker document. These are planning/coordination references, not prototype runtime dependencies.
- Confirmed `docs/th07/WORKER_0.md` and the inspected main-menu/PlaytestOverlay integration surfaces do not contain direct DonPachi references.

This is a scoped audit sweep, not yet a proven exhaustive scan of every tracked blob, generated/imported asset, or historical reference. No deletion is authorized by worker release alone.

## Outstanding work
- Finish the tracked-tree scan for remaining resources, project metadata, docs, test fixtures and assets; record any additional matches.
- Confirm no scene/resource UID, preload, project setting, script path or test harness dependency points to the five candidate files.
- Submit the exact deletion and documentation-cleanup list to W0 for approval before deleting.
- Obtain separate W0 approval for the shared `.github/workflows/godot-ci.yml` change.
- After approvals, remove only DonPachi-specific files/references in one focused PR, preserve all generic runtime/editor behavior, then run relevant tests and full exact-head CI.

## Decisions and findings
- D-002 in `DECISIONS.md`: DonPachi is removed, not retained.
- Current CI explicitly runs `tests/donpachi_prototype_smoke.gd`; this must be removed while preserving all unrelated test jobs.
- The original prototype was introduced by main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92`.

## Branch and PR
- Branch: `w3/donpachi-audit-20261224` (created from `main` at `c2dae6a3336c356432752d6e603cedf7be5da5b8`).
- PR: [#130](https://github.com/Nicozero/canvas_ship/pull/130) — open draft; requests W0 review of the interim audit.

## Exact next action
Finish the tracked-tree scan and submit the final deletion/reference-cleanup list to W0. Do not delete any files or edit shared CI until the required approvals are explicit.

## Handoff/update requirements
Record search methods and exact audited paths, dependencies, removed files/references, tests, full diff review, exact PR head SHA and CI result. Do not claim complete removal until the tracked-tree search is clean and all required CI checks pass. Hand off unresolved references and exact next action before context exhaustion.
