# TH07 Worker Tracker

**Coordinator:** W0  
**Last verified main commit:** `238bc204b69972c7ccc2e65550e10234ba2af050`  
**Coordination branch:** `docs/th07-multi-worker-coordination`  
**Coordination PR:** [#125](https://github.com/Nicozero/canvas_ship/pull/125) — merged  
**Last reconciled:** 2026-12-24

Statuses: **Not started** = assigned but not released; **Released** = W0 authorized the assignment; **In progress** = active on a worker branch; **Blocked** = cannot proceed; **Review** = PR awaiting review/CI; **Done** = acceptance criteria verified and merged.

## 1. Live repository snapshot

- Default branch main includes PR #125 coordination merge, PR #127 worker-release merge, PR #129 roadmap/architecture alignment, PR #131 tracker refresh and PR #132 manual-export documentation cleanup (238bc20).
- P0/P1 remain active; P2–P6 define the gated TH07 conversion sequence. The editor and TH07 runtime have separate data models and source boundaries. GitHub Actions is validation-only; Android/Linux presets remain for manual export.
- W1 PR #128 (research/th07-gameplay-fidelity-w1) remains based on pre-alignment commit `acaedc...` and is non-mergeable. Latest observed head `567413fe3ffe54923d31bcce09a6b9a71417d3d2` has no pull-request workflow run; W1 must rebase onto current main, preserve Released status and rerun exact-head CI.
- W3 PR #130 (w3/donpachi-audit-20261224) remains a draft and is based on `c2dae6a...`. W3's final tracked-tree audit lists five isolated deletion candidates and a separate CI-step approval gate, but its audit baseline is `0b504ee...`, not current main. Exact-head CI passed on `fde21b0`; W3 must recheck the audit against current main and rebase/update before deletion review. No deletion or shared CI edit is authorized.
- PRs #120 and #122 were closed as stale/obsolete; any useful cleanup will be re-evaluated against current main.
- Recheck all open PR heads and exact-head CI before integration.

## 2. Worker assignments

| Worker | Assignment | Status | Branch / PR | Dependencies / blockers | Next action |
|---|---|---|---|---|---|
| W0 | Coordinate, reconcile roadmap direction, own shared contracts and integration | In progress | PR #129, #131 and #132 merged; tracker refresh branch | Alignment and manual-export documentation are complete; M0 still awaits W1/W2 evidence, DonPachi removal and approved shared contracts | Review worker reports, keep ownership boundaries clear and coordinate next gates. |
| W1 | TH07 gameplay behavior research and fidelity matrix | In progress | research/th07-gameplay-fidelity-w1 / PR #128 | Head `567413fe` has no PR workflow run; base `acaedc...` is stale and PR is non-mergeable | Rebase onto current main, preserve Released status, rerun exact-head CI and continue sourced research. |
| W2 | Local TH07 asset/data discovery and import research | Blocked | None | Local source installation path/access and safe import boundary not yet verified | Confirm local source access with owner; inventory formats without committing original or extracted copyrighted files. |
| W3 | Complete DonPachi-specific removal | In progress — audit only | w3/donpachi-audit-20261224 / draft PR #130 | Final audit proposes five isolated deletions; audit baseline `0b504ee...` is behind current main; base `c2dae6a...` is stale. No deletion/CI approval granted. | Recheck the final audit against current main, update/rebase the PR, then request approval for the five paths; CI workflow remains separately gated. |
| W4 | TH07 runtime architecture research and design | Blocked — not released | None | Roadmap/architecture alignment is merged; explicit W0 release is still pending. No runtime implementation. | Await a bounded W0 research release; if released, document design notes under `docs/th07/runtime_architecture/` only. |

## 3. Ownership and dependency map

- W0 owns the coordination documents, project-level roadmap proposal, decision log and shared contracts.
- W1 owns `runtime_prototype/th07/reference_notes/`.
- W2 owns `runtime_prototype/th07_import/`; no original assets or extracted source data may be committed.
- W3 owns only audited DonPachi-specific prototype and test paths. `.github/workflows/godot-ci.yml` is shared and requires W0 approval before modification.
- W4 owns `docs/th07/runtime_architecture/` design notes only. W4 does not own gameplay GDScript or shared interfaces.
- The older TH07 plan's implementation streams are now identified as I1–I6; W0–W4 remain reserved for the five-worker coordination system.

Dependency order:
1. PR #125, PR #127, PR #129, PR #131 and PR #132 are merged; the roadmap alignment gate is satisfied, but M0 is not complete until the remaining prerequisites are met.
2. W1 PR #128 must rebase onto current main before review/merge.
3. W3 PR #130 contains the final five-path audit proposal; keep it draft until the audit is refreshed against current main and W0 explicitly approves the deletion list.
4. Release W2 only after local source access and safe import constraints are confirmed.
5. W4 remains blocked pending explicit W0 release; the roadmap alignment prerequisite is satisfied, but W0 has not released architecture research.
6. W0 reconciles W1/W2/W4 findings and approves shared runtime/import contracts.
7. Only then may W0 define and authorize runtime implementation streams.

## 4. Open coordination blockers

- Roadmap reconciliation PR #129 merged at 0b504ee. P0/P1 are preserved; TH07 work is gated at P2–P6. M0 remains incomplete pending DonPachi removal, W1/W2 evidence and W0-approved shared contracts.
- W1 PR #128 head `567413f` has no exact-head PR workflow run and remains based on `acaedc...`; rebase and rerun CI.
- W2 local asset access: exact local import location and access method are not verified.
- W3 PR #130 has a final five-path audit proposal, but it was checked against `0b504ee...`; refresh against current main and rebase before W0 deletion approval. The separate CI-step removal is not approved.
- PR #118 remains open with W0-requested Escape input propagation and regression-test changes outstanding; its observed head CI pass does not resolve the review comments or stale base.
- Recheck all open PRs and exact-head CI before assigning overlapping files or integrating changes.

## 5. Update rules

Workers update their own status, findings, branch/PR, exact verified commit, tests/CI, blockers and next action after meaningful progress. W0 reconciles this file after each handoff. Do not mark work Done on code presence alone; acceptance evidence and merge state are required.
