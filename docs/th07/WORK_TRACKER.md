# TH07 Worker Tracker

**Coordinator:** W0  
**Last verified main:** `29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`  
**Last reconciled:** 2026-12-24

This is the single current coordination snapshot. Worker research and technical detail belong in their own documents.

## Worker status

| Worker | Responsibility | Status | Current branch / PR | Next step |
|---|---|---|---|---|
| W0 | Dependencies, integration, shared contracts | Active | This coordination update | Keep P0/P1 moving; coordinate TH07 gates only when evidence is ready. |
| W1 | TH07 gameplay behavior research | Active | `research/th07-gameplay-fidelity-w1` / [#128](https://github.com/Nicozero/canvas_ship/pull/128) | Rebase onto current main; continue research. PR head: `6c67c8ecb1dc5b1df5f22e2bef1009c6cd4872d3`; base `acaedcdbc515bc2d0cc619707ba16c5e1f2ab307` is stale and PR is not mergeable. |
| W2 | Local TH07 source/data discovery | Blocked | None | Owner must confirm local source access and safe import boundary. |
| W3 | Remove DonPachi placeholder | Done | Removal landed on main in `29b4db8` | No follow-up unless a remaining reference is found. |
| W4 | TH07 runtime architecture research | Not released | None | Wait until W0 releases the research task; architecture notes only, no runtime implementation. |

## Ownership

- W0: coordination and shared decisions.
- W1: `runtime_prototype/th07/reference_notes/`.
- W2: `runtime_prototype/th07_import/`; never commit original or extracted copyrighted files.
- W3: no active assignment after the DonPachi removal.
- W4: `docs/th07/runtime_architecture/` when released; no gameplay implementation or unilateral shared-interface decisions.

Workers may make normal changes within their ownership without separate W0 approval. Ask W0 before crossing ownership, changing shared contracts/CI, or expanding agreed scope.

## Current dependencies

- P0/P1 editor work remains active and independent.
- TH07 runtime work remains gated by P2 and the M0 prerequisites.
- W1 research is not yet merged; PR #128 must be rebased onto current main.
- W2 is blocked on local source access and the safe import boundary.
- W3 removal is present on main. Exact-head CI on `29b4db8` passed: Import, compile, smoke, and regression tests.
- W4 has no release yet. The roadmap alignment prerequisite is satisfied, but research release is still a W0 scheduling decision.
- Shared TH07 contracts must be based on W1/W2 evidence before runtime implementation.

## Other open work

- [PR #118](https://github.com/Nicozero/canvas_ship/pull/118): editor marquee selection; latest head `8c3a3be64c8e2fa1e64e8e5955189d17a157c985`. Existing review feedback asks for the input-routing issue to be fixed and the branch updated to current main before another exact-head CI check.
- [PR #128](https://github.com/Nicozero/canvas_ship/pull/128): W1 research; stale base, rebase required.
- [PR #133](https://github.com/Nicozero/canvas_ship/pull/133): superseded by this simplified tracker update.

## Update rule

Update this file only when worker ownership, status, dependency, branch/PR, blocker, or completion materially changes. Do not require repeated status reports after every small commit. Before integration, verify the PR diff and required CI against its exact head.
