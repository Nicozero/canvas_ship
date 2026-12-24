# TH07 Worker Tracker

**Coordinator:** W0  
**Current main:** `e715ab78dbf5f1b65af91fbab002a9ceb431d132` (main-head Import, compile, smoke and regression CI passed)  
**Last CI-verified main:** `29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`  
**Last reconciled:** 2026-12-24

This is the single current coordination snapshot. Worker research and technical detail belong in their own documents.

## Worker status

| Worker | Responsibility | Status | Current branch / PR | Next step |
|---|---|---|---|---|
| W0 | Dependencies, integration, shared contracts | Active | This coordination update | Keep P0/P1 moving; coordinate TH07 gates only when evidence is ready. |
| W1 | TH07 gameplay behavior research | Active | `research/th07-gameplay-fidelity-w1` / [#128](https://github.com/Nicozero/canvas_ship/pull/128) | Rebase onto current main; continue research. PR head: `57ec32815063a7dae7558cd648fbabdd261c80a5`; exact-head CI passed, but base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307` is stale and PR is non-mergeable. W0 requested update onto `e715ab7`. |
| W2 | Local TH07 source/data discovery | Blocked | None | Owner must confirm local source access and safe import boundary. |
| W3 | P0 editor asset interchange validation (KI-006) | Active — Phase A audit only | To create `w3/asset-interchange-audit` from current main after PR #138 lands | Trace bundle/asset export-import and persistence paths; map existing regression coverage and gaps. Do not edit `tests/test_runner.gd` until PR #118 is resolved. No production-code or CI edits authorized. |
| W4 | TH07 runtime architecture research | Active — preliminary research released | `research/th07-runtime-architecture-w4` (to be created by W4) | Map existing scene/runtime boundaries and Android constraints; no final contracts until W1/W2 evidence. |

## Ownership

- W0: coordination and shared decisions.
- W1: `runtime_prototype/th07/reference_notes/`.
- W2: `runtime_prototype/th07_import/`; never commit original or extracted copyrighted files.
- W3: owns `docs/th07/WORKER_3.md` and the KI-006 audit. May edit `tests/test_runner.gd` only after PR #118 is resolved and W0 confirms the runner is free. No production serialization/import/export changes or CI workflow edits without separate W0 approval.
- W4: `docs/th07/runtime_architecture/`; preliminary research only, no gameplay implementation or unilateral shared-interface decisions.

Workers may make normal changes within their ownership without separate W0 approval. Ask W0 before crossing ownership, changing shared contracts/CI, or expanding agreed scope.

## Current dependencies

- P0/P1 editor work remains active and independent.
- KI-006 is assigned to W3 as a validation task; no serialization redesign or production-code change is authorized.
- PR #118 changes the shared test runner. W3 must finish the independent audit first and wait for PR #118 to resolve before editing that file.
- TH07 runtime work remains gated by P2 and the M0 prerequisites.
- W1 research is not yet merged; PR #128 must be rebased onto current main.
- W2 is blocked on local source access and the safe import boundary.
- DonPachi removal is complete on main in `29b4db8`; exact-head Import, compile, smoke and regression CI passed. This is historical W3 work, not an active assignment.
- W4 is released for preliminary architecture research only. Final interfaces/contracts remain blocked on W1/W2 evidence and W0 review.
- Shared TH07 contracts must be based on W1/W2 evidence before runtime implementation.

## Other open work

- [PR #118](https://github.com/Nicozero/canvas_ship/pull/118): editor marquee selection; latest head `8c3a3be64c8e2fa1e64e8e5955189d17a157c985`. Existing review feedback asks for the input-routing issue to be fixed and the branch updated to current main before another exact-head CI check.
- [PR #128](https://github.com/Nicozero/canvas_ship/pull/128): W1 research; stale base, rebase required.
- PR #136 (W0 coordination simplification) is merged as `e715ab7`; PR #137 (CI trigger de-duplication) is already on main.

## Update rule

Update this file only when worker ownership, status, dependency, branch/PR, blocker, or completion materially changes. Do not require repeated status reports after every small commit. Before integration, verify the PR diff and required CI against its exact head.
