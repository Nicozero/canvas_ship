# Editor v2 Retirement Record

**Decision date:** 2026-12-23  
**Status:** Retired from the active codebase  
**Production editor:** `scenes/main.tscn` + `scripts/main.gd`

## Decision

Remove the parallel `editor_v2/` implementation, its dedicated smoke tests and fixture, and its CI gates. Keep the existing production editor as the only supported editor.

The v2 workspace was not connected to the configured application flow. The main menu opens `res://scenes/main.tscn`, whose production implementation is built by `scripts/main.gd`. The v2 work therefore added a second document graph, command history, repository, compositor, input controller, workspace, and extensive test surface without replacing the editor users actually open.

Keeping both implementations would continue to duplicate maintenance, validation, and architectural decisions. The production editor already has its own tested state, cel store, renderer, persistence, timeline, inspector, canvas, and regression suite.

## What was retired

- The `editor_v2/` domain, command, session, input, repository, compositor, and workspace implementation.
- The `tests/editor_v2_*.gd` smoke suite and `tests/fixtures/editor_v2/reference_ship.json`.
- The three v2-specific architecture, rebuild, and reference-matrix documents.
- The v2-specific CI and lint steps.

This is a source-tree cleanup, not a rewrite of production project data. Existing asset formats, project persistence, legacy migration, main menu, production editor scenes/scripts, and playtest workflows remain authoritative and are not intentionally changed by this retirement.

## Concepts retained in the production editor

The retirement does not reject useful ideas developed during the prototype. Keep and evolve the production equivalents already present:

- Stable cel-content IDs and shared exposure references.
- Make Unique and reference-aware cleanup.
- Sparse per-gesture pixel undo patches.
- Scoped dirty-view invalidation and bounded render/thumbnail refresh.
- Deterministic renderer and persistence regression fixtures.
- Explicit workflow and device-acceptance gates.

Do not copy the v2 implementation back into production wholesale. Port a concept only when it solves a demonstrated production-editor gap, preserves current project compatibility, and has tests against the production APIs.

## Future architecture rule

There must be one supported editor workflow. A future replacement is allowed only as a time-boxed experiment with:
1. A written migration and compatibility plan.
2. A defined feature-parity checklist against the production editor.
3. End-to-end UI and target-device acceptance criteria.
4. A cutover plan that removes the old path in the same delivery.
5. No indefinite dual maintenance.

## Recovery

The removed source remains available in Git history before this retirement commit. If a specific v2 algorithm is needed later, retrieve only that concept from history and adapt it to the production architecture rather than restoring the parallel workspace.
