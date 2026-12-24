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
- Remove the isolated prototype and its dedicated test only after the full audit.
- Remove the DonPachi CI step after W0 approval; retain all unrelated CI checks.
- Update this worker document and request W0 review of the complete diff.

## Prohibited work

- Do not modify `PlaytestOverlay`, the production editor, unrelated tests or generic runtime code.
- Do not replace DonPachi with TH07 gameplay in the same PR.
- Do not delete generic art/utilities merely because the prototype references them.
- Do not change the roadmap or TH07 task plan.
- Do not start before W0 release.

## Dependencies

- W0 release and dedicated branch.
- Full repository-wide reference audit.
- W0 approval for the shared workflow file.
- Relevant headless smoke/regression tests and exact-head CI.

## Current status

**Not started — assigned, awaiting W0 release.**

## Completed work

Repository tree audit on main `0e12e6be69d83a3200574ad3c939a48e32f0b474` confirmed the five paths listed above and the DonPachi smoke step in `.github/workflows/godot-ci.yml`. The TH07 plan also records the placeholder and test. This is an initial inventory, not a complete reference audit; GitHub code search returned no indexed matches and must not be treated as proof of absence.

## Outstanding work

- Perform a repository-wide tracked-file audit, including scenes/resources, project config, docs, CI and tests.
- Identify every dependency and confirm the prototype is isolated.
- Obtain W0 approval for CI modification.
- Remove all DonPachi-only files/references in one focused PR.
- Run relevant tests and full CI; review the diff for accidental deletion of shared functionality.

## Decisions and findings

- D-002 in `DECISIONS.md`: DonPachi is removed, not retained.
- Current CI explicitly runs `tests/donpachi_prototype_smoke.gd`; this must be removed while preserving all unrelated test jobs.
- The original prototype was introduced by main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92`.

## Branch and PR

- Branch: none; must be created when W0 releases the task.
- PR: none.

## Exact next action

Wait for W0 release. Then audit every tracked reference, report the final deletion list for approval (especially shared CI), create a focused branch and remove only confirmed DonPachi-specific content.

## Handoff/update requirements

Record search methods and exact audited paths, dependencies, removed files/references, tests, full diff review, exact PR head SHA and CI result. Do not claim complete removal until the tracked-tree search is clean and all required CI checks pass. Hand off unresolved references and exact next action before context exhaustion.
