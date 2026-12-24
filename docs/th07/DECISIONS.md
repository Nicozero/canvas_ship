# TH07 Project Decisions

This is the durable decision log. Do not erase superseded entries; append a replacement and link the earlier decision.

## D-001 — TH07 is the approved runtime conversion target

- **Date:** 2026-12-23
- **Status:** Approved for planning
- **Decision:** Target a near-complete, faithful Godot conversion of Touhou 7: Perfect Cherry Blossom, using `th07_web` as the primary behavioral/data-format reference and locally imported TH07 installation files as original data/asset reference.
- **Evidence:** `runtime_prototype/TH07_CONVERSION_TASK.md`, merged PR #124.
- **Rationale:** Explicit project-owner direction recorded in the repository.
- **Constraints:** Native typed GDScript/Godot implementation; no embedding/blind port of the TypeScript engine; local copyrighted files and extracted assets stay out of Git and distributed exports.
- **Supersedes:** The assumption that the DonPachi-feel prototype is the future game direction. It does not itself edit or supersede the current roadmap text.

## D-002 — DonPachi is removed, not retained as a mode

- **Date:** 2026-12-23
- **Status:** Approved; removal not yet completed
- **Decision:** DonPachi is not a fallback, alternate mode or parallel game. Remove all DonPachi-specific prototype code, scenes, assets, tests and CI references in a separate focused cleanup.
- **Evidence:** `TH07_CONVERSION_TASK.md` and main commit `9541853ef6dfb3ee2ad25a77cdda599299912a92` introduced the isolated DonPachi-feel prototype.
- **Rationale:** Keep the project direction unambiguous and prevent obsolete prototype systems from becoming accidental dependencies.
- **Implementation status:** Pending W3 audit and PR.

## D-003 — Preserve the pixel editor as a separate product

- **Date:** 2026-12-23
- **Status:** Approved
- **Decision:** Keep the existing DANKYANZ pixel editor separate from the TH07 runtime. Do not couple editor state, UI or serialization to runtime internals without an explicit, demonstrated contract.
- **Evidence:** `TH07_CONVERSION_TASK.md`.
- **Rationale:** Preserve the editor's independent product value and reduce conversion risk.

## D-004 — Local copyrighted TH07 source files never enter Git

- **Date:** 2026-12-23
- **Status:** Approved
- **Decision:** Use local TH07 installation files as source/reference inputs; do not commit original files or extracted copyrighted assets and do not include them in distributed exports.
- **Evidence:** `TH07_CONVERSION_TASK.md`.
- **Rationale:** Keep proprietary source data local and separate from reproducible importer/runtime code.

## D-005 — Owner-approved roadmap reconciliation direction

- **Date:** 2026-12-24
- **Status:** Direction approved; implementation pending
- **Decision:** The project owner approved W0's recommended roadmap reconciliation direction on 2026-12-24. The current roadmap and architecture remain unchanged until a focused reconciliation PR is reviewed and merged.
- **Conflict:** The TH07 plan targets a near-complete TH07 conversion; the existing roadmap targets an editor-authored shmup proof and vertical slice. These scopes and acceptance criteria are not interchangeable.
- **Approved direction:** Preserve P0 editor stabilization and P1 animation workflow; keep the pixel editor independent; replace the old P2–P4 DonPachi-feel/vertical-slice runtime direction with a separately gated TH07 conversion program; keep TH07 local source/import boundaries explicit; do not promote Story, Roguelite, online, co-op or mod scripting into commitments without separate approval.
- **Rationale:** The owner approved this product direction, but implementation must remain a separate, reviewable documentation change and must not authorize broad gameplay implementation.
- **Resolution:** PR #129 merged at `0b504ee3dc05d2221ffd122d735a790b4b287c1b`; P0/P1 remain active and P2–P6 are now the gated TH07 conversion milestones.
- **Next step:** Complete M0 prerequisites; no gameplay implementation is authorized until W1/W2 evidence and shared contracts are reviewed.

## D-006 — Worker numbering is scoped to the five-worker coordination system

- **Date:** 2026-12-24
- **Status:** Active
- **Decision:** W0–W4 in `docs/th07/WORKER_0.md` through `WORKER_4.md` are the permanent coordination identities. The TH07 conversion's implementation streams use I1–I6 as recorded in D-008. Coordination W3 is DonPachi removal and coordination W4 is architecture research; neither is a runtime implementation stream.
- **Rationale:** Avoid assigning two different responsibilities to the same worker number across chats.
- **Next step:** The older implementation streams have been renamed I1–I6 by D-008; retain W0–W4 for coordination only.

## D-007 — Research and implementation are separately gated

- **Date:** 2026-12-24
- **Status:** Active
- **Decision:** No worker implementation task starts during coordination initialization. W1/W2 research and W3 cleanup are released individually by W0; runtime implementation begins only after roadmap alignment, evidence review and shared contracts.
- **Rationale:** Avoid parallel code being built against unresolved product and architecture assumptions.

## D-008 — TH07 technical implementation streams use I1–I6 identifiers

- **Date:** 2026-12-24
- **Status:** Active
- **Decision:** The older TH07 conversion plan's runtime implementation streams are identified as I1–I6 (runtime core, player, combat, ECL/stage, scoring, presentation/audio). W0–W4 remain reserved for the five-worker coordination system.
- **Rationale:** Avoid confusing coordination W3 (DonPachi removal) or W4 (architecture research) with runtime implementation responsibilities.
- **Next step:** Do not release I1–I6 until roadmap alignment, W1/W2 evidence and W0-approved shared contracts are complete.
