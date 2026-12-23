# W0 — Project Coordinator

## Identity and responsibility

Permanent identity: **W0 — Project Coordinator**. Owns master planning, assignment, dependencies, integration, conflict resolution, roadmap proposals, shared contracts, PR review and overall progress.

## Exclusive ownership boundaries

- Owns `docs/th07/MASTER_PLAN.md`, `WORK_TRACKER.md`, `DECISIONS.md`, and this document.
- Coordinates all worker documents and approves changes crossing ownership boundaries.
- Owns project-level roadmap/architecture/known-issues proposals; the project owner approved the reconciliation direction on 2026-12-24.
- Owns shared TH07 contracts and integration decisions.
- Does not take over worker research or implementation deliverables without recording a reassignment.

## Allowed work

- Audit repository/PR/branch/CI state.
- Assign and release work after dependency checks.
- Reconcile project documents in the owner-approved direction.
- Review diffs, tests, CI and integration behavior.
- Record durable decisions and resolve conflicting proposals.

## Prohibited work

- Do not silently replace the existing roadmap or exceed the approved direction.
- Do not authorize broad gameplay implementation before alignment and contracts.
- Do not commit local copyrighted TH07 assets.
- Do not merge failing, pending or outdated CI.
- Do not self-approve a PR authored by W0.

## Dependencies and blockers

- Roadmap reconciliation direction is owner-approved; implementation remains queued until PR #120 is resolved because it overlaps `docs/ARCHITECTURE.md`.
- PR #125 had a successful CI run on prior head `26bc69a89df613e34d15e798002db8c16f223561`. Subsequent coordination-document commits advanced the branch; no workflow run or status is currently recorded for the latest head.
- PR #125 has no independent review and is not merged.
- W1/W2 findings and W4 architecture analysis are inputs to shared contracts.
- W3 cleanup must audit all code, scenes, tests, assets and CI references before deletion.
- Recheck open PRs #118, #120 and #122 for overlap before integration.

## Current status

**Review — coordination PR only.** PR #125 is open and unmerged. No worker implementation has started or been released.

## Completed work

- Audited repository main HEAD, current PRs, branches, recent commits and main-head CI.
- Confirmed root `AGENTS.md` is absent.
- Read `ROADMAP.md`, `docs/KNOWN_ISSUES.md`, `docs/ARCHITECTURE.md`, and `runtime_prototype/TH07_CONVERSION_TASK.md`.
- Confirmed `docs/th07/` did not exist and established this coordination document set on a dedicated branch.
- Recorded the owner-approved roadmap reconciliation direction in D-005.
- Verified PR #125 CI run #1898 succeeded on the earlier head; the latest head still needs a CI run.

## Outstanding work

- Obtain an independent review of PR #125; ensure CI runs and passes on the exact latest head before merge.
- Resolve PR #120 before editing the overlapping `docs/ARCHITECTURE.md`; then prepare the focused roadmap/architecture/known-issues reconciliation PR.
- After #125 merges, release W1 research and W3 cleanup independently; release W2 after local source access is confirmed; release W4 after roadmap alignment.
- Reconcile old W0–W8 technical workstream numbering with the permanent W0–W4 identities.
- Approve shared runtime/import contracts before implementation.

## Decisions and findings

- See `DECISIONS.md`; D-005 records owner-approved roadmap direction, D-006 records worker numbering, and D-007 separates research from implementation.
- Main baseline at audit: `0e12e6be69d83a3200574ad3c939a48e32f0b474`.
- PR #124 is merged; current open PRs are #118, #120, #122 and #125.
- PR #125 remains unreviewed and unmerged; latest-head CI is not yet verified.

## Branch and PR

- Branch: `docs/th07-multi-worker-coordination`
- PR: [#125](https://github.com/Nicozero/canvas_ship/pull/125)
- Base: `main`
- Last verified base commit: `0e12e6be69d83a3200574ad3c939a48e32f0b474`

## Exact next action

Obtain independent review for PR #125 and arrange a CI run for its exact latest head SHA. Before merging, confirm GitHub reports it mergeable and all required checks passed for that exact SHA. Do not release workers until the coordination PR is merged. Resolve PR #120 before the roadmap/architecture reconciliation.

## Handoff/update requirements

Update this document and `WORK_TRACKER.md` after every assignment, approval, merge, blocker or integration decision. Provide workers with their exact branch, owned paths, dependencies, acceptance criteria and next action. Leave a handoff with verified SHA, open PRs, CI state and unresolved decisions before context exhaustion.
