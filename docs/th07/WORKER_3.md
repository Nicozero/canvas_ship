# W3 — Editor Asset Interchange Validation

## Identity and responsibility

Current assignment: **W3 — P0 editor asset interchange validation (KI-006)**.

The previous W3 assignment, complete DonPachi prototype removal, is historical work and remains closed. The five approved prototype/test paths and dedicated CI step were removed on main commit `29b4db8`; exact-head Import, compile, smoke and regression CI passed. Do not reopen that work unless a new tracked reference is found.

## Exclusive ownership boundaries

- Owns this worker document.
- Owns the KI-006 audit and the focused regression coverage added to `tests/test_runner.gd`, subject to the sequencing gate below.
- Do not modify production serialization, migration, import/export, rendering, or UI code under this assignment unless W0 approves a separately scoped fix after the audit.
- Do not modify `.github/workflows/*`; the existing Godot regression job already runs `tests/test_runner.gd`.
- Do not modify `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md`, `ROADMAP.md`, or `docs/KNOWN_ISSUES.md`; submit evidence and proposed doc corrections to W0.

## Assignment: KI-006

Validate the editor's own editable asset interchange path. This is separate from TH07 local-source import and must not introduce a new serialization format.

### Phase A — audit and test design

- Trace the actual public JSON bundle and asset export/import entry points in `scripts/core/state.gd`, `scripts/core/project_persistence.gd`, `scripts/core/project_migrator.gd`, and `scripts/ui/io_modal.gd`.
- Review existing tests in `tests/test_runner.gd`; identify what round-trip behavior is already covered and what is not.
- Build a field-level coverage matrix for a representative editable project: profiles, stable IDs/id counter, layers, frames/exposure timing, cel-content identity and sharing, pixel payloads, mounted-component transforms/references/overrides, libraries and templates.
- Distinguish editable JSON bundle/asset interchange from rendered PNG/spritesheet output and animation metadata. Do not claim PNG preserves editable structure.
- Specify malformed/unsupported input cases and the expected safe behavior, based on observed implementation rather than assumptions.
- Report any apparent implementation defects with exact function/path evidence; do not fix them in this phase.

### Phase B — focused regression coverage

- Do not edit `tests/test_runner.gd` while PR #118 is open because that PR also changes the shared runner. Complete Phase A first.
- After PR #118 is merged or closed and W0 confirms the runner is free, rebase onto current main and add the smallest focused test(s) to the existing runner.
- Exercise the real export → import → save → fresh-state load → compare flow, using temporary test save paths or another isolated mechanism verified from the existing test harness. Never overwrite user save data.
- Compare editable data, not only rendered output: pixel values, layer/frame structure, shared cel IDs/relationships, timing, stable asset/component IDs, mounted transforms and relevant references.
- Include malformed JSON, wrong top-level type, unsupported schema/format, missing required data and malformed optional fields where the actual import contract supports those distinctions.
- Preserve the existing test runner's failure accounting and cleanup conventions. Do not add a new CI workflow step; the existing runner is already part of Godot CI.
- If a test requires production code changes, stop and submit the smallest proposed fix to W0 for approval before editing production code.

## Acceptance criteria

1. Phase A produces a concise coverage/gap matrix with source function names and existing test names.
2. The proposed fixture is representative but small, deterministic, generated entirely in the test, and contains no user or copyrighted assets.
3. Phase B covers export/import/save/reload/compare and malformed-input behavior without touching user save data.
4. Tests pass under the repository's Godot 4.8 headless runner.
5. The complete diff is reviewed; exact-head CI passes before merge.
6. Documentation claims are proposed to W0 only after tests prove the actual behavior.

## Prohibited work

- Do not redesign the serialized format or increment schema version as part of validation.
- Do not conflate editor JSON interchange with TH07 source import.
- Do not treat PNG/spritesheet output as a lossless editable project format.
- Do not implement unrelated editor workflow features or refactor generic state code.
- Do not edit the shared CI workflow or W0-owned planning documents.
- Do not claim KI-006 closed until the representative end-to-end tests and required review/CI pass.

## Dependencies and sequencing

- P0 editor stabilization remains active.
- PR #118 currently changes `tests/test_runner.gd`; Phase B must wait until that PR is resolved and W0 confirms the runner is available.
- Godot 4.8 GDScript and headless-testing skills apply.
- `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md`, and `docs/KNOWN_ISSUES.md` are reference material, not W3-owned edit targets.

## Current status

**Active — Phase A audit and test design.** Released by W0 on 2026-12-24. No implementation changes are authorized in Phase A.

## Historical completion: DonPachi removal

- Completed the corrected tracked-tree audit and recorded the five isolated paths and their internal references in PR #130, comment 8019575272.
- Received W0 approval on 2026-12-24 for all five deletions and the single dedicated DonPachi CI smoke-step removal.
- Removed the five isolated prototype/test files and only the dedicated DonPachi CI step. No production/editor code or generic tests were changed.
- Integrated on main commit `29b4db8bf4d937aa38f6c78d3645f6ce2e2a4ee0`; PRs #130 and #134 were closed as superseded, with their history preserved.

## Exact next action

Complete Phase A: trace the actual interchange functions and current regression tests, then submit the coverage/gap matrix and a minimal test proposal to W0. Do not edit the shared test runner until PR #118 is resolved.

## Handoff/update requirements

Record exact files/functions/tests inspected, observed field coverage, missing cases, proposed fixture shape, test command/result, unresolved implementation risks, branch/commit/PR and exact-head CI status. Distinguish verified behavior from assumptions.
