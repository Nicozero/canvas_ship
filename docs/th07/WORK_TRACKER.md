# TH07 Worker Tracker

**Coordinator:** W0  
**Last verified main commit:** `0e12e6be69d83a3200574ad3c939a48e32f0b474`  
**Coordination branch:** `docs/th07-multi-worker-coordination`  
**Coordination PR:** [#125](https://github.com/Nicozero/canvas_ship/pull/125)  
**Coordination PR head:** `26bc69a89df613e34d15e798002db8c16f223561`  
**Last reconciled:** 2026-12-24

Statuses: **Not started** = assigned but no work authorized/performed; **In progress** = active on an approved branch; **Blocked** = cannot proceed; **Review** = PR awaiting review/CI; **Done** = acceptance criteria verified and merged.

## 1. Live repository snapshot

- Default branch `main` remains at `0e12e6be69d83a3200574ad3c939a48e32f0b474` (`docs: record TH07 conversion parallel work plan (#124)`).
- Open PRs: #125 coordination; #122 README rebuild; #120 repository guidance alignment; #118 rectangular marquee selection.
- PR #125: open, mergeable, no independent review recorded. Latest exact head `26bc69a89df613e34d15e798002db8c16f223561`; its GitHub Actions run #1898 (ID `51380084240`) completed successfully.
- PR #120: open, currently reported not mergeable; head `6351f9ab5be57fef78542bf02529f4e019d53f95`; its GitHub Actions run #1839 (ID `51338840994`) completed successfully. It changes `docs/ARCHITECTURE.md`, overlapping the planned roadmap reconciliation.
- PR #118 and #122 are open and currently reported mergeable. Recheck their heads/CI before integration; neither is a dependency for starting TH07 research after #125 merges.
- Main-head Godot CI baseline for the audited main SHA completed successfully. This is not a substitute for PR-specific checks.
- Coordination branch was created from the audited main SHA above.

## 2. Worker assignments

| Worker | Assignment | Status | Branch / PR | Dependencies / blockers | Last verified commit | Next action |
|---|---|---|---|---|---|---|
| W0 | Coordinate, reconcile roadmap direction, own shared contracts and integration | Review | `docs/th07-multi-worker-coordination` / #125 | Independent review required; PR #120 is not mergeable and overlaps `docs/ARCHITECTURE.md` | `26bc69a89df613e34d15e798002db8c16f223561` | Obtain independent review for #125; then merge only after exact-head CI remains green. Resolve #120 before architecture/roadmap edits. |
| W1 | TH07 gameplay behavior research and fidelity matrix | Not started | None | W0 release after #125 merges; use `th07_web` as evidence and distinguish original-game confirmation gaps | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await release; then audit reference structure and record sourced findings under `runtime_prototype/th07/reference_notes/`. |
| W2 | Local TH07 asset/data discovery and import research | Blocked | None | W0 release; local source installation path/access and a safe import boundary are not yet verified | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Confirm local source access with owner; then inventory formats without committing original or extracted copyrighted files. |
| W3 | Complete DonPachi-specific removal | Not started | None | W0 release after #125 merges; full reference audit; explicit W0 approval for shared CI edits | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await release; audit all tracked references, report deletion list, then create a focused cleanup PR. |
| W4 | TH07 runtime architecture research and design | Blocked | None | W0 release after coordination approval and roadmap alignment; no runtime implementation | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await M1 alignment and W0 release; then document runtime/editor/import boundaries under `docs/th07/runtime_architecture/`. |

## 3. Ownership and dependency map

- W0 owns the coordination documents, project-level roadmap proposal, decision log and shared contracts.
- W1 owns `runtime_prototype/th07/reference_notes/`.
- W2 owns `runtime_prototype/th07_import/`; no original assets or extracted source data may be committed.
- W3 owns the audited DonPachi-only prototype and test paths. `.github/workflows/godot-ci.yml` is shared and requires W0 approval before modification.
- W4 owns `docs/th07/runtime_architecture/` design notes only. W4 does not own gameplay GDScript or shared interfaces.
- The existing `runtime_prototype/TH07_CONVERSION_TASK.md` has older W0–W8 numbering. Its W3–W8 are future implementation workstreams and are not the same assignments as this five-worker W0–W4 coordination scheme.

Dependency order:
1. Merge coordination PR #125 after independent review and exact-head CI verification.
2. Release W1 research and W3 cleanup independently. Release W2 only after local source access and safe import constraints are confirmed.
3. Resolve PR #120 before W0 edits the overlapping architecture document; then prepare the owner-approved roadmap/architecture/known-issues reconciliation PR.
4. Release W4 architecture analysis after M1 alignment; it may use W1/W2 evidence as available.
5. W0 reconciles findings and approves shared runtime/import contracts.
6. Only then may W0 define and authorize runtime implementation streams.

## 4. Open coordination blockers

- Roadmap reconciliation direction was approved by the owner on 2026-12-24. The focused implementation PR is queued behind PR #120 because it overlaps `docs/ARCHITECTURE.md`; PR #120 is currently reported not mergeable. Preserve P0/P1 and replace P2–P4 runtime scope only in the separate approved reconciliation PR.
- PR #125 has green exact-head CI but no independent review; it remains unmerged and workers remain unreleased.
- W2 local asset access: exact local import location and access method are not verified.
- W3 complete-removal scope: current known files are listed in `WORKER_3.md`; a full repository-wide reference audit is required before deletion.
- Recheck PRs #118, #120 and #122 before assigning overlapping files or integrating changes.

## 5. Update rules

Workers update their own status, findings, branch/PR, exact verified commit, tests/CI, blockers and next action after meaningful progress. W0 reconciles this file after each handoff. Do not mark work Done on code presence alone; acceptance evidence and merge state are required.
