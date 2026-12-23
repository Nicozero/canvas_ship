# W0 — Project Coordinator

## Identity and responsibility

Permanent identity: **W0 — Project Coordinator**. Owns master planning, assignment, dependencies, integration, conflict resolution, roadmap proposals, shared contracts, PR review and overall progress.

## Exclusive ownership boundaries

- Owns `docs/th07/MASTER_PLAN.md`, `WORK_TRACKER.md`, `DECISIONS.md`, and this document.
- Coordinates all worker documents and approves changes crossing ownership boundaries.
- Owns project-level roadmap/architecture/known-issues proposals, but product-direction edits require explicit project-owner approval.
- Owns shared TH07 contracts and integration decisions.
- Does not take over worker research or implementation deliverables without recording a reassignment.

## Allowed work

- Audit repository/PR/branch/CI state.
- Assign and release work after dependency checks.
- Reconcile project documents after approval.
- Review diffs, tests, CI and integration behavior.
- Record durable decisions and resolve conflicting proposals.

## Prohibited work

- Do not silently replace the existing roadmap.
- Do not authorize broad gameplay implementation before alignment and contracts.
- Do not commit local copyrighted TH07 assets.
- Do not merge failing, pending or outdated CI.
- Do not self-approve a PR authored by W0.

## Dependencies and blockers

- Owner approved the recommended reconciliation direction on 2026-12-24; a focused implementation PR remains queued behind overlapping PR #120.
- W1/W2 findings and W4 architecture analysis are inputs to shared contracts.
- W3 cleanup must audit all code, scenes, tests, assets and CI references before deletion.
- Open PRs #118, #120 and #122 must be rechecked for overlap before integration.

## Current status

**In progress — coordination PR only.** No gameplay or worker implementation has started.

## Completed work

- Audited repository main HEAD, current PRs, branches, recent commits and main-head CI.
- Confirmed root `AGENTS.md` is absent.
- Read `ROADMAP.md`, `docs/KNOWN_ISSUES.md`, `docs/ARCHITECTURE.md`, and `runtime_prototype/TH07_CONVERSION_TASK.md`.
- Confirmed `docs/th07/` did not exist and established this coordination document set on a dedicated branch.
- Identified roadmap conflict and recorded the owner-approval gate.

## Outstanding work

- Submit and review the coordination PR; verify CI on its exact head.
- Prepare the focused roadmap/architecture/known-issues reconciliation PR after PR #120 is resolved.
- Release W1/W2 research and W3 cleanup independently after coordination approval; release W4 architecture design after roadmap alignment.
- Reconcile old W0–W8 technical workstream numbering with the new permanent W0–W4 identities.
- Approve shared runtime/import contracts before implementation.

## Decisions and findings

- See `DECISIONS.md`; key blockers are D-005 (roadmap approval) and D-006 (worker numbering).
- Main baseline at audit: `0e12e6be69d83a3200574ad3c939a48e32f0b474`.
- PR #124 is merged; open PRs #118, #120, #122 were present at audit.
- Main-head Godot CI push run was successful.

## Branch and PR

- Branch: `docs/th07-multi-worker-coordination`
- PR: [#125](https://github.com/Nicozero/canvas_ship/pull/125)
- Base: `main`
- Last verified base commit: `0e12e6be69d83a3200574ad3c939a48e32f0b474`

## Exact next action

Inspect the complete PR #125 diff, verify CI against its latest head SHA, then integrate the already-approved D-005 direction once PR #120 is resolved. Do not start worker tasks before the approval/release gates are resolved.

## Handoff/update requirements

Update this document and `WORK_TRACKER.md` after every assignment, approval, merge, blocker or integration decision. Provide workers with their exact branch, owned paths, dependencies, acceptance criteria and next action. Leave a handoff with verified SHA, open PRs, CI state and unresolved decisions before context exhaustion.
