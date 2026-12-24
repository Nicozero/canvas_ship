# W3 — DonPachi Complete Removal

## Identity and responsibility
Permanent identity: **W3 — DonPachi removal**. Remove all DonPachi-specific prototype code, scenes, assets, tests and repository references. DonPachi is not retained as a game mode or fallback.

## Exclusive ownership boundaries
- Owns this worker document.
- Owns only the DonPachi-specific paths confirmed by the repository audit, subject to W0 approval before deletion:
  - `runtime_prototype/donpachi_placeholder/README.txt`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.gd`
  - `runtime_prototype/donpachi_placeholder/shmup_prototype.tscn`
  - `runtime_prototype/donpachi_placeholder/visual_slots.gd`
  - `tests/donpachi_prototype_smoke.gd`
- `.github/workflows/godot-ci.yml` contains a dedicated DonPachi smoke-test step but is shared CI configuration. W3 must obtain separate explicit W0 approval before editing it.
- Any additional reference or asset path discovered must be reported to W0 and added to this ownership list before removal.

## Allowed work
- Search all tracked files, scenes, project settings, tests, docs, CI and assets for DonPachi-specific names, resources and dependencies.
- Trace references to the prototype to ensure deletion does not break the main menu, Play mode, PlaytestOverlay or editor.
- Submit the complete reference/deletion list to W0 for approval.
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
- Complete tracked-tree reference audit.
- W0 approval of the final deletion list before removal.
- Separate explicit W0 approval for shared workflow edits.
- Relevant headless smoke/regression tests and exact-head CI.

## Current status
**Audit complete; awaiting W0 approval.** No prototype files or CI configuration have been changed. The full deletion/reference-cleanup proposal is recorded in [PR #130](https://github.com/Nicozero/canvas_ship/pull/130), comment [8019575272](https://github.com/Nicozero/canvas_ship/pull/130#issuecomment-8019575272). W0's review comment [8019473209](https://github.com/Nicozero/canvas_ship/pull/130#issuecomment-8019473209) required a complete tracked-tree scan and explicitly withheld deletion approval; the final audit was subsequently posted, but no approval has been recorded.

## Completed work
- Completed the corrected tracked-text audit on main `0b504ee3dc05d2221ffd122d735a790b4b287c1b`. The search pattern was corrected to include both `don[\s_-]?pachi` and the earlier misspelling variant, plus `shmup_prototype`, `visual_slots`, and the prototype-introducing commit hash. The earlier incomplete search result was explicitly superseded in PR #130.
- Traced the five isolated candidate paths:
  1. `runtime_prototype/donpachi_placeholder/README.txt`
  2. `runtime_prototype/donpachi_placeholder/shmup_prototype.gd`
  3. `runtime_prototype/donpachi_placeholder/shmup_prototype.tscn`
  4. `runtime_prototype/donpachi_placeholder/visual_slots.gd`
  5. `tests/donpachi_prototype_smoke.gd`
- Confirmed their direct dependencies are self-contained: scene → prototype script; script → local visual-slots helper; smoke test → prototype scene; README → prototype description. No production menu, Play mode, PlaytestOverlay, editor, autoload, project setting, generic test harness, other test/fixture, or other scene reference was found.
- Identified exactly one shared CI reference: the dedicated “Smoke test isolated DonPachi-feel prototype” step in `.github/workflows/godot-ci.yml`. Its removal remains separately gated.
- Classified documentation references in PR #130: retain D-002 and permanent worker identity history; retain this worker record; update MASTER_PLAN, WORK_TRACKER, KNOWN_ISSUES and TH07_CONVERSION_TASK after removal is approved and merged; remove obsolete active ownership exclusions in WORKER_1, WORKER_2 and WORKER_4 only after W3 completion.
- No separate DonPachi art/audio asset files were found in the audited repository tree; the prototype creates placeholder visuals procedurally.
- Rechecked the intervening main update: current main is `238bc204b69972c7ccc2e65550e10234ba2af050`; the change since the audited `0b504ee` baseline modified only `README.md` and `docs/development/ANDROID_DEVICE_QA.md`, neither introducing DonPachi references.
- PR #130 remains a draft audit report based on an older branch. Its old-head CI result is not evidence for a future removal PR.

## Outstanding work
- Obtain W0's explicit approval (or amendments) for the five-path deletion list and documentation dispositions.
- Obtain separate W0 approval before editing `.github/workflows/godot-ci.yml`.
- Once approvals are explicit, create a focused removal PR from current main, remove only the approved paths/references, and update this document with the exact diff.
- Run relevant Godot 4.8 checks and full CI; verify required checks pass on the exact removal-PR head before requesting merge.
- After merge, reconcile the W0-owned/shared planning documents through W0 rather than editing them independently.

## Decisions and findings
- D-002 in `docs/th07/DECISIONS.md`: DonPachi is removed, not retained; removal implementation is still pending.
- The original prototype was introduced by main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92`.
- Five candidate paths are isolated; the dedicated CI step is a separate shared-file approval gate.
- Durable decision/worker-history records should remain; active coordination references should be updated or retired only after cleanup completion.

## Branch and PR
- Audit-report PR: [#130](https://github.com/Nicozero/canvas_ship/pull/130) (draft; stale base; full audit in comment 8019575272).
- Current handoff branch: `w3/audit-handoff-20261224`, based on main `238bc204b69972c7ccc2e65550e10234ba2af050`.
- This branch changes only this W3 worker record; it does not perform removal.

## Exact next action
Wait for W0 to approve or amend the five-path deletion/reference-cleanup proposal. Do not delete files or edit shared CI until the corresponding explicit approvals are recorded.

## Handoff/update requirements
Record search methods and exact audited paths, dependencies, removed files/references, tests, full diff review, exact PR head SHA and CI result. Do not claim complete removal until the tracked-tree search is clean and all required CI checks pass. Hand off unresolved references and exact next action before context exhaustion.
