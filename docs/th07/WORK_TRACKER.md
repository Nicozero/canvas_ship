# TH07 Worker Tracker

**Coordinator:** W0  
**Last verified main commit:** `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`  
**Coordination branch:** `docs/th07-multi-worker-coordination`  
**Coordination PR:** [#125](https://github.com/Nicozero/canvas_ship/pull/125) — merged  
**Last reconciled:** 2026-12-24

Statuses: **Not started** = assigned but not released; **Released** = W0 authorized the assignment; **In progress** = active on a worker branch; **Blocked** = cannot proceed; **Review** = PR awaiting review/CI; **Done** = acceptance criteria verified and merged.

## 1. Live repository snapshot

- Default branch `main` includes coordination merge commit `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307`.
- PR #125 (TH07 multi-worker coordination) is merged.
- W1 and W3 were released by W0 on 2026-12-24 following the owner's confirmation that both worker chats had been started.
- W1/W3 branch names and PRs are pending worker reports; do not assume their implementation has begun until a branch/commit is reported.
- Recheck all open PR heads and exact-head CI before integration; prior snapshots in this tracker are stale after the coordination merge.

## 2. Worker assignments

| Worker | Assignment | Status | Branch / PR | Dependencies / blockers | Next action |
|---|---|---|---|---|---|
| W0 | Coordinate, reconcile roadmap direction, own shared contracts and integration | In progress | Main coordination; no active implementation PR | PR #120 overlaps architecture docs; roadmap/architecture/known-issues reconciliation remains a separate owner-approved change | Resolve #120; prepare the focused M1 reconciliation proposal without overlapping worker-owned paths. |
| W1 | TH07 gameplay behavior research and fidelity matrix | Released | Pending worker report | Must distinguish web-reference evidence from original-game confirmation; no production code/assets | Establish a dedicated branch and begin sourced research under `runtime_prototype/th07/reference_notes/`. |
| W2 | Local TH07 asset/data discovery and import research | Blocked | None | Local source installation path/access and safe import boundary not yet verified | Confirm local source access with owner; inventory formats without committing original or extracted copyrighted files. |
| W3 | Complete DonPanchi-specific removal | Released | Pending worker report | Full reference audit required; final deletion list needs W0 approval; shared CI edits need separate W0 approval | Establish a dedicated branch, audit all tracked references, and submit the deletion list before removing anything. |
| W4 | TH07 runtime architecture research and design | Blocked | None | W0 release after M1 alignment; no runtime implementation | Await M1 alignment and W0 release; document boundaries under `docs/th07/runtime_architecture/`. |

## 3. Ownership and dependency map

- W0 owns the coordination documents, project-level roadmap proposal, decision log and shared contracts.
- W1 owns `runtime_prototype/th07/reference_notes/`.
- W2 owns `runtime_prototype/th07_import/`; no original assets or extracted source data may be committed.
- W3 owns only audited DonPanchi-specific prototype and test paths. `.github/workflows/godot-ci.yml` is shared and requires W0 approval before modification.
- W4 owns `docs/th07/runtime_architecture/` design notes only. W4 does not own gameplay GDScript or shared interfaces.
- The existing `runtime_prototype/TH07_CONVERSION_TASK.md` has older W0–W8 numbering. Its W3–W8 are future implementation workstreams and are not the same assignments as this five-worker W0–W4 coordination scheme.

Dependency order:
1. PR #125 is merged; W1 research and W3 audit/removal may proceed independently under their release gates.
2. Release W2 only after local source access and safe import constraints are confirmed.
3. Resolve PR #120 before W0 edits the overlapping architecture document; then prepare the owner-approved roadmap/architecture/known-issues reconciliation PR.
4. Release W4 architecture analysis after M1 alignment; it may use W1/W2 evidence as available.
5. W0 reconciles findings and approves shared runtime/import contracts.
6. Only then may W0 define and authorize runtime implementation streams.

## 4. Open coordination blockers

- Roadmap reconciliation direction was approved by the owner on 2026-12-24. The focused implementation PR remains queued behind PR #120 because it overlaps `docs/ARCHITECTURE.md`; recheck #120's current state before planning integration.
- W2 local asset access: exact local import location and access method are not verified.
- W3 complete-removal scope: current known files are listed in `WORKER_3.md`; the complete tracked-file audit and W0-approved deletion list remain outstanding.
- Recheck all open PRs and exact-head CI before assigning overlapping files or integrating changes.

## 5. Update rules

Workers update their own status, findings, branch/PR, exact verified commit, tests/CI, blockers and next action after meaningful progress. W0 reconciles this file after each handoff. Do not mark work Done on code presence alone; acceptance evidence and merge state are required.
