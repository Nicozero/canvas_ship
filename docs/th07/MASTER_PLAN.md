# TH07 Multi-Worker Master Plan

**Coordinator:** W0  
**Baseline:** `main` at `0e12e6be69d83a3200574ad3c939a48e32f0b474` (2026-12-23)  
**Status:** Coordination system initialized; worker execution not yet authorized.

## 1. Product direction and constraints

The approved planning direction recorded in [TH07_CONVERSION_TASK.md](../../runtime_prototype/TH07_CONVERSION_TASK.md) is a near-complete, behavior-faithful Godot 4.8 conversion of Touhou 7: Perfect Cherry Blossom (TH07), Android-first and desktop-capable.

- Preserve the DANKYANZ pixel editor as a separate product component. Do not couple TH07 runtime systems to editor state or UI.
- TH07 original installation files and extracted copyrighted assets stay local and must not enter Git or distributed exports.
- Reimplement behavior in typed GDScript and Godot-native structures. Do not embed the TypeScript web engine or copy third-party source without license review and explicit owner approval.
- DonPachi is not an alternate mode or fallback. Its prototype and all references are to be removed in a separate focused cleanup.
- Keep `PlaytestOverlay` unchanged unless W0 approves a demonstrated, minimal integration requirement.
- No general plugin framework, networking, co-op, or mod scripting in this conversion.
- Fidelity statements require traceable evidence; a partial stage or visual resemblance is not full-game completion.

## 2. Roadmap conflict and approval gate

The current `ROADMAP.md` remains editor-first: active P0–P4, including a small editor-authored runtime proof and playable vertical slice. `docs/ARCHITECTURE.md` likewise describes the sandbox and P2/P4 direction. The TH07 task instead targets a near-complete conversion. These are materially different product plans.

This coordination PR does **not** silently rewrite the roadmap or architecture. The project owner approved W0's recommended reconciliation direction on 2026-12-24; implementation of that direction remains a separate, focused documentation PR after overlapping PR #120 is resolved. Until the reconciliation PR is merged:
- Existing P0 editor stabilization and P1 animation workflow commitments remain active; neither is displaced.
- No broad TH07 gameplay implementation begins.
- Worker research/cleanup assignments remain not started until W0 releases them after coordination PR #125 is merged.
- The existing PlaytestOverlay sandbox remains a separate boundary and is not converted into the TH07 runtime.
- The roadmap reconciliation will replace the old P2–P4 runtime proof/vertical-slice direction with a separately gated TH07 conversion program, while retaining editor P0/P1 and separating editor validation issues from TH07 conversion gaps.
- Story, Roguelite, online, co-op and mod scripting remain future-vision/separate-decision topics.

## 3. Milestones and dependencies

| Milestone | Scope | Depends on | Exit criteria |
|---|---|---|---|
| M0 — Coordination | Persistent worker docs, exclusive ownership, tracker, decision log | This PR | All eight coordination docs reviewed; workers know their boundaries and handoff rules |
| M1 — Product/architecture alignment | Owner-approved reconciliation of ROADMAP, ARCHITECTURE, KNOWN_ISSUES; preserve P0 | Explicit owner approval; W0 proposal | Focused docs PR merged; TH07/editor/sandbox boundaries and sequencing unambiguous |
| M2 — Evidence gathering | W1 reference behavior matrix; W2 local asset/data inventory and minimal import proof proposal; W3 DonPachi audit/removal | W0 releases each worker; W2 requires access to local source files; W3 performs the complete repository reference audit as its first task after release, then submits the deletion list to W0 for approval before removal. Shared CI edits require explicit W0 approval. M2 may proceed in parallel with M1 | Findings are sourced; local originals remain uncommitted; all DonPachi code/assets/tests/CI references removed with tests updated |
| M3 — Runtime contracts | Tick/frame semantics, coordinate spaces, input edges, RNG, asset/resource identity, local import/cache contract | M1 and M2 findings | W0-approved, versioned contract notes; interface owners and tests agreed |
| M4 — Runtime foundation and systems | Standalone deterministic runtime and dependent gameplay systems | M3; W0 explicitly authorizes implementation streams | Focused subsystem PRs, deterministic regression coverage, no editor coupling |
| M5 — Representative encounter | One reference-backed encounter with gameplay, scoring, presentation and local imported assets | M4 subsystem readiness | Repeatable encounter test and documented fidelity gaps |
| M6 — Full content coverage | Stages 1–6, Extra/Phantasm and full gameplay/presentation coverage to agreed scope | M5 and verified source coverage | Fidelity matrix complete with all remaining differences disclosed |
| M7 — Device and release validation | Android and desktop performance, controls, memory, audio, regression | M6 | Target-device evidence and green CI on exact merge candidate |

M2 streams may run concurrently after W0 authorization. Runtime implementation must wait for M3. Do not create speculative subsystem code or directories before the corresponding assignment is released.

## 4. Permanent worker map

| Worker | Responsibility | Exclusive work area |
|---|---|---|
| W0 | Coordination, roadmap proposal, shared contracts, integration and review | `docs/th07/MASTER_PLAN.md`, `WORK_TRACKER.md`, `DECISIONS.md`, `WORKER_0.md`; project-level docs and shared interfaces only with explicit owner/W0 approval |
| W1 | TH07 reference behavior research and fidelity evidence | `docs/th07/WORKER_1.md`; `runtime_prototype/th07/reference_notes/` (created by W1 when released) |
| W2 | Local TH07 asset/data discovery and import research | `docs/th07/WORKER_2.md`; `runtime_prototype/th07_import/` (created after W0 approves local import interface) |
| W3 | Complete DonPachi removal | `docs/th07/WORKER_3.md`; audited DonPachi-specific paths listed in WORKER_3.md; CI workflow is shared and requires W0 approval |
| W4 | TH07 runtime architecture research and design notes | `docs/th07/WORKER_4.md`; `docs/th07/runtime_architecture/` (created by W4 when released) |

Worker numbers W3 and W4 in this coordination system do **not** rename or replace the W3–W8 implementation workstreams in the older TH07 task plan. Those future runtime workstreams remain unassigned here until W0 reconciles and updates the plan. No worker may take over another worker's area without W0 approval.

## 5. Shared-file and conflict rules

- A worker may edit only its worker document and its exclusive work area.
- W0 owns the tracker, master plan and decision log. W0 may update worker documents to reconcile assignments, but must preserve worker-authored findings and record the reason.
- Any change to `ROADMAP.md`, `docs/ARCHITECTURE.md`, `docs/KNOWN_ISSUES.md`, `runtime_prototype/TH07_CONVERSION_TASK.md`, `.github/workflows/godot-ci.yml`, `project.godot`, global autoloads, editor code, or shared test infrastructure requires prior W0 approval; owner approval is additionally required for product-direction changes.
- A shared interface (types, signals, coordinate convention, tick semantics, import contract) must have one W0-approved definition. Workers must not independently define or modify it.
- Separate branch and PR per worker/task. No direct pushes to `main`.
- Do not commit original TH07 files, extracted copyrighted assets, generated proprietary asset dumps, or local save data.
- If actual repository state conflicts with these documents, stop, report evidence and wait for W0 rather than guessing.

## 6. Persistent context and handoff protocol

At the start of every worker chat:
1. Read `docs/th07/WORKER_N.md`, `MASTER_PLAN.md`, and `WORK_TRACKER.md`.
2. Read the relevant existing project instructions and only the skills applicable to the task.
3. Verify current GitHub branches, PRs, target commit and CI; do not trust old chat summaries.
4. Resume the recorded next action; do not redo completed work without a reason.
5. Confirm the assigned branch and ownership before editing.

After meaningful progress:
- Update the worker document with findings, exact changed paths, commit/PR, tests, CI and unresolved risks.
- Ask W0 before crossing an ownership boundary or changing scope.
- Record durable decisions in `DECISIONS.md` through W0.
- Before context exhaustion, leave a handoff containing current state, evidence, blockers, exact next action and uncommitted work status.
- W0 reconciles worker updates into the tracker and resolves conflicts.

## 7. PR, review and verification gate

Every PR must be focused, use a separate branch, include relevant tests, and receive a complete-diff self-review by its author. W0 reviews integration and ownership. The author must not self-approve. Before merge, W0 checks the latest CI run against the exact current PR head SHA and confirms all required jobs passed. Pending, failed, skipped-required, or outdated checks block merge. Android device acceptance is recorded separately from headless CI.

## 8. Current verified baseline

- Default branch: `main`.
- Last verified main commit: `0e12e6be69d83a3200574ad3c939a48e32f0b474`, message: `docs: record TH07 conversion parallel work plan (#124)`.
- PR #124 is merged and introduced `runtime_prototype/TH07_CONVERSION_TASK.md`.
- Open PRs at audit: #122 README rebuild, #120 repository guidance alignment, #118 rectangular marquee selection.
- The main-head Godot CI push run for the audited SHA completed successfully. This is a baseline, not a result for this coordination PR.
- `AGENTS.md` is absent at repository root. Relevant work must still follow the TH07 task's skill rule and the repository's existing skill files.
- Existing relevant skill directories include `.agents/skills/godot-gdscript/` and `.agents/skills/godot-gdscript-headless-testing/`. This documentation-only initialization does not change GDScript or run Godot tests.
- The `docs/th07/` directory did not exist before this PR.

See [WORK_TRACKER.md](WORK_TRACKER.md) for live assignments and [DECISIONS.md](DECISIONS.md) for durable decisions.
