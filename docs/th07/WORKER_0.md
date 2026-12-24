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

- Roadmap/architecture alignment is merged in PR #129; manual-export documentation is merged in PR #132. No outstanding PR #120 dependency remains.
- PR #125, #127, #129, #131 and #132 are merged; their historical CI results are not current integration gates.
- Current open work includes PR #118 (selection review changes requested), #128 (W1 research; stale base/no exact-head CI), #130 (W3 final audit report; stale audit baseline/base; no deletion approval), and #133 (coordination tracker refresh; must rerun CI after this documentation update).
- W1/W2 findings and W4 architecture analysis are inputs to shared contracts.
- W3's proposed deletion set is limited to five isolated prototype/test paths; refresh its audit against current main and obtain explicit W0 path approval before deletion. CI workflow removal requires separate approval.
- Recheck open PRs #118, #128, #130 and #133 for overlap and exact-head CI before integration.

## Current status

**Active — coordinator.** Roadmap alignment and manual-export documentation are merged. W1 and W3 are released and working on separate branches; W2 is blocked on local source access; W4 remains unreleased pending an explicit W0 decision. No TH07 runtime implementation is authorized.

## Completed work

- Audited repository main HEAD, current PRs, branches, recent commits and main-head CI.
- Confirmed root `AGENTS.md` is absent.
- Read `ROADMAP.md`, `docs/KNOWN_ISSUES.md`, `docs/ARCHITECTURE.md`, and `runtime_prototype/TH07_CONVERSION_TASK.md`.
- Confirmed `docs/th07/` did not exist and established this coordination document set on a dedicated branch.
- Recorded the owner-approved roadmap reconciliation direction in D-005.
- Verified PR #125 CI run #1905 (ID `51386649423`) succeeded on previous head `96b1f5c879ee526113a8f52fceade9a9732a36fc`.

## Outstanding work

- Keep the tracker synchronized with live worker heads, base SHAs, CI and blockers; PR #133 needs exact-head CI after the current tracker correction.
- Review W1's refreshed research and require a rebase plus exact-head CI before merge.
- Review W3's five-path audit proposal only after it is refreshed against current main; keep CI workflow removal as a separate approval decision.
- Release W4 only with a bounded architecture-research scope; do not authorize production GDScript or shared interfaces.
- Keep W2 blocked until local source access and safe import constraints are confirmed.
- Reconcile old W0–W8 technical workstream numbering with the permanent W0–W4 identities.
- Approve shared runtime/import contracts before implementation.

## Decisions and findings

- See `DECISIONS.md`; D-005 records owner-approved roadmap direction, D-006 records worker numbering, and D-007 separates research from implementation.
- Main baseline at latest verification: `238bc204b69972c7ccc2e65550e10234ba2af050`.
- PR #125, #127, #129, #131 and #132 are merged.
- Latest observed worker heads: W1 PR #128 `567413fe3ffe54923d31bcce09a6b9a71417d3d2` (no PR workflow run); W3 PR #130 `fde21b0417a4ec39d455c0dd81b1df51082807ae` (CI passed, audit baseline stale).
- PR #118 head `8c3a3be64c8e2fa1e64e8e5955189d17a157c985` has a successful CI run, but W0 review comments remain unresolved.
- PR #133 current head `7b8ea0ee80a85ebb54c4fb1799d950d0c143f5ea` has no completed exact-head CI run yet; the preceding intermediate-head run was cancelled after a subsequent commit.

## Branch and PR

- Current coordination refresh: branch `docs/th07-tracker-after-manual-export-docs`, PR [#133](https://github.com/Nicozero/canvas_ship/pull/133).
- Historical coordination setup: branch `docs/th07-multi-worker-coordination`, PR [#125](https://github.com/Nicozero/canvas_ship/pull/125) — merged.

## Exact next action

Finish the live coordination-document refresh in PR #133. Recheck its exact-head CI after the update, then review and merge only if the PR is mergeable and all required checks pass. Continue to require W1 rebase/CI, W3 audit refresh and explicit approval before destructive cleanup.

## Handoff/update requirements

Update this document and `WORK_TRACKER.md` after every assignment, approval, merge, blocker or integration decision. Provide workers with their exact branch, owned paths, dependencies, acceptance criteria and next action. Leave a handoff with verified SHA, open PRs, CI state and unresolved decisions before context exhaustion.
