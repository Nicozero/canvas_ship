# TH07 Worker Tracker

**Coordinator:** W0  
**Last verified repository commit:** `0e12e6be69d83a3200574ad3c939a48e32f0b474`  
**Tracking branch:** `docs/th07-multi-worker-coordination`  
**Coordination PR:** [#125](https://github.com/Nicozero/canvas_ship/pull/125)  
**Last reconciled:** 2026-12-24

Statuses: **Not started** = assigned but no work authorized/performed; **In progress** = active on an approved branch; **Blocked** = cannot proceed; **Review** = PR awaiting review/CI; **Done** = acceptance criteria verified and merged.

## 1. Repository snapshot

- Default branch: `main`.
- Audited main HEAD: `0e12e6be69d83a3200574ad3c939a48e32f0b474`.
- Most recent commit: `docs: record TH07 conversion parallel work plan (#124)`.
- Open PRs at audit: #122 `docs: rebuild README around current project`; #120 `docs: align repository guidance with current editor baseline`; #118 `feat: add rectangular marquee selection to canvas`.
- Main-head Godot CI push run: completed, conclusion `success` for the audited SHA.
- Coordination branch created from that main HEAD: `docs/th07-multi-worker-coordination`.

## 2. Worker assignments

| Worker | Assignment | Status | Branch / PR | Dependencies / blockers | Last verified commit | Next action |
|---|---|---|---|---|---|---|
| W0 | Coordinate, reconcile roadmap direction, own shared contracts and integration | In progress | `docs/th07-multi-worker-coordination` / #125 | Owner approval required before roadmap/architecture product-direction edits | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Review PR #125 and verify exact-head CI; request explicit approval for roadmap reconciliation |
| W1 | TH07 gameplay behavior research and fidelity matrix | Not started | None | W0 release; use `th07_web` as evidence, distinguish behavior requiring original-game confirmation | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await W0 start authorization; then audit reference structure and record sourced findings under `runtime_prototype/th07/reference_notes/` |
| W2 | Local TH07 asset/data discovery and import research | Blocked | None | W0 release and approved import interface; local source installation path/access must be confirmed | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await W0 authorization and local source access; inventory formats and propose a non-committing parser proof |
| W3 | Complete DonPachi-specific removal | Not started | None | W0 release; audit all references before deletion; CI workflow edit requires W0 approval | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await W0 release; enumerate and remove only DonPachi-specific paths/references in a focused PR |
| W4 | TH07 runtime architecture research and design | Not started | None | W0 release and owner-approved roadmap/architecture alignment; no runtime implementation | `0e12e6be69d83a3200574ad3c939a48e32f0b474` | Await W0 release; document runtime/editor/import boundaries and proposed contracts under `docs/th07/runtime_architecture/` |

## 3. Ownership and dependency map

- W0 owns the coordination documents, project-level roadmap proposal, decision log and shared contracts.
- W1 owns `runtime_prototype/th07/reference_notes/`.
- W2 owns `runtime_prototype/th07_import/`; no original assets or extracted source data may be committed.
- W3 owns the audited DonPachi-only prototype and test paths. `.github/workflows/godot-ci.yml` is shared and requires W0 approval before modification.
- W4 owns `docs/th07/runtime_architecture/` design notes only. W4 does not own gameplay GDScript or shared interfaces.
- The existing `runtime_prototype/TH07_CONVERSION_TASK.md` has an older W0–W8 numbering. Its W3–W8 are future implementation workstreams and are not the same assignments as this five-worker W0–W4 coordination scheme.

Dependency order:
1. W0 obtains owner approval before changing the standing roadmap/architecture documents.
2. After coordination approval, W0 may release W1 research, W2 import research (once local access/interface are ready), and W3 cleanup independently; these can run alongside the M1 documentation reconciliation.
3. W4 architecture analysis follows the alignment gate and uses W1/W2 evidence as it becomes available.
4. W0 reconciles findings and approves shared runtime/import contracts.
5. Only then may W0 define and authorize runtime implementation streams.

## 4. Open coordination blockers

- Roadmap/architecture reconciliation direction was approved by the owner on 2026-12-24. Implementation is queued behind PR #120 because it overlaps `docs/ARCHITECTURE.md`; keep current P0/P1 active and replace P2–P4 runtime scope in a separate PR.
- W2 local asset access: exact local import location and access method are not verified in this repository audit.
- W3 complete-removal scope: current known files are listed in `WORKER_3.md`; a full repository-wide reference audit is required before deletion.
- Existing PRs #118, #120 and #122 may affect future shared docs or editor work. Recheck them before assigning overlapping files.

## 5. Update rules

Workers update their own status, findings, branch/PR, exact verified commit, tests/CI, blockers and next action after meaningful progress. W0 reconciles this file after each handoff. Do not mark work Done on code presence alone; acceptance evidence and merge state are required.
