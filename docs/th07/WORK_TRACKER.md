# TH07 Worker Tracker

**Coordinator:** W0  
**Last verified main commit:** `0b504ee3dc05d2221ffd122d735a790b4b287c1b`  
**Coordination branch:** `docs/th07-multi-worker-coordination`  
**Coordination PR:** [#125](https://github.com/Nicozero/canvas_ship/pull/125) — merged  
**Last reconciled:** 2026-12-24

Statuses: **Not started** = assigned but not released; **Released** = W0 authorized the assignment; **In progress** = active on a worker branch; **Blocked** = cannot proceed; **Review** = PR awaiting review/CI; **Done** = acceptance criteria verified and merged.

## 1. Live repository snapshot

- Default branch main includes PR #125 coordination merge, PR #127 worker-release merge and PR #129 TH07 roadmap/architecture alignment merge (0b504ee).
- PR #127 and PR #129 are merged. P0/P1 remain active; P2–P6 now define the gated TH07 conversion sequence. The editor and TH07 runtime have separate data models and source boundaries.
- W1 opened PR #128 (research/th07-gameplay-fidelity-w1). Current head bdac3cab82cc70b9881fec2e28f4c883d76cf723 has passing exact-head CI, but the PR still targets pre-#127 base acaedc... and is non-mergeable. W1 must rebase onto current main and preserve the Released worker status.
- W3 opened draft PR #130 (w3/donpachi-audit-20261224). It records an interim scoped audit only; the full tracked-tree scan and final deletion list are still outstanding. Exact-head CI passed. No deletion or shared CI edit is authorized.
- PRs #120 and #122 were closed as stale/obsolete; any useful cleanup will be re-evaluated against current main.
- Recheck all open PR heads and exact-head CI before integration.

## 2. Worker assignments

| Worker | Assignment | Status | Branch / PR | Dependencies / blockers | Next action |
|---|---|---|---|---|---|
| W0 | Coordinate, reconcile roadmap direction, own shared contracts and integration | In progress | PR #129 merged; tracker refresh branch | Roadmap/architecture alignment is complete; M0 still awaits W1/W2 evidence, DonPachi removal and approved shared contracts | Review worker reports, keep ownership boundaries clear and coordinate next gates. |
| W1 | TH07 gameplay behavior research and fidelity matrix | In progress | research/th07-gameplay-fidelity-w1 / PR #128 | Current head bdac3cab has passing CI; PR base acaedc... is stale and mergeability is false | Rebase onto current main, preserve Released status, refresh handoff SHA/CI details and continue sourced research. |
| W2 | Local TH07 asset/data discovery and import research | Blocked | None | Local source installation path/access and safe import boundary not yet verified | Confirm local source access with owner; inventory formats without committing original or extracted copyrighted files. |
| W3 | Complete DonPachi-specific removal | In progress — audit only | w3/donpachi-audit-20261224 / draft PR #130 | Interim sweep only; complete tracked-tree scan and final deletion list are outstanding. No deletion/CI approval granted. | Finish the full tracked scan and submit exact deletion/reference-cleanup list for W0 approval. |
| W4 | TH07 runtime architecture research and design | Blocked | None | Await W0 alignment merge and explicit release; no runtime implementation | Wait for alignment merge and W0 release; document boundaries under `docs/th07/runtime_architecture/`. |

## 3. Ownership and dependency map

- W0 owns the coordination documents, project-level roadmap proposal, decision log and shared contracts.
- W1 owns `runtime_prototype/th07/reference_notes/`.
- W2 owns `runtime_prototype/th07_import/`; no original assets or extracted source data may be committed.
- W3 owns only audited DonPachi-specific prototype and test paths. `.github/workflows/godot-ci.yml` is shared and requires W0 approval before modification.
- W4 owns `docs/th07/runtime_architecture/` design notes only. W4 does not own gameplay GDScript or shared interfaces.
- The older TH07 plan's implementation streams are now identified as I1–I6; W0–W4 remain reserved for the five-worker coordination system.

Dependency order:
1. PR #125, PR #127 and PR #129 are merged; the roadmap alignment gate is satisfied, but M0 is not complete until the remaining prerequisites are met.
2. W1 PR #128 must rebase onto current main before review/merge.
3. W3 PR #130 is an interim report only; keep it draft until the complete audit and W0-approved deletion list are ready.
4. Release W2 only after local source access and safe import constraints are confirmed.
5. W4 remains blocked pending explicit W0 release; the roadmap alignment prerequisite is now satisfied.
5. W0 reconciles findings and approves shared runtime/import contracts.
6. Only then may W0 define and authorize runtime implementation streams.

## 4. Open coordination blockers

- Roadmap reconciliation PR #129 merged at 0b504ee. P0/P1 are preserved; TH07 work is gated at P2–P6. M0 remains incomplete pending DonPachi removal, W1/W2 evidence and W0-approved shared contracts.
- W1 PR #128 remains based on acaedc... and needs a rebase; current head CI passes.
- W2 local asset access: exact local import location and access method are not verified.
- W3 PR #130 records an interim audit; full tracked-tree scan and W0-approved deletion list remain outstanding.
- Recheck all open PRs and exact-head CI before assigning overlapping files or integrating changes.

## 5. Update rules

Workers update their own status, findings, branch/PR, exact verified commit, tests/CI, blockers and next action after meaningful progress. W0 reconciles this file after each handoff. Do not mark work Done on code presence alone; acceptance evidence and merge state are required.
