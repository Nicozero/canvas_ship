# W4 — TH07 Runtime Architecture Research

## Identity and responsibility

Permanent identity: **W4 — TH07 runtime architecture**. Research and document Godot runtime architecture, subsystem boundaries, technical constraints and architecture decisions needed for a faithful TH07 conversion.

## Exclusive ownership boundaries

- Owns this worker document.
- Owns design notes under `docs/th07/runtime_architecture/`; create the directory when the first research note is ready.
- W4 is an architecture/research role, not a gameplay implementation role.
- Does not own `docs/ARCHITECTURE.md` or shared runtime contracts directly; propose changes to W0 for integration and approval.
- Does not own W1 reference behavior notes, W2 import research, W3 DonPachi cleanup, editor code or PlaytestOverlay.

## Allowed work

- Analyze existing Godot 4.8 project boundaries and constraints relevant to a standalone TH07 runtime.
- Map the actual current scene/runtime entry points, editor/sandbox isolation and relevant Android constraints using repository evidence.
- Propose runtime lifecycle, simulation/render separation, subsystem ownership, resource identity, data-flow and testing boundaries.
- Evaluate Android/mobile constraints and editor/runtime isolation.
- Review W1/W2 evidence and propose candidate interfaces for W0 review only after those findings exist.
- Document alternatives, trade-offs, unresolved questions and validation requirements.

## Prohibited work

- No production runtime GDScript, scenes or shared interface changes; this release is documentation research only.
- Do not alter `ROADMAP.md`, `docs/ARCHITECTURE.md` or `docs/KNOWN_ISSUES.md` directly.
- Do not invent asset formats, local paths, coordinate conventions or Godot API signatures.
- Do not build a generic plugin framework, networking, co-op or mod scripting architecture.
- Do not finalize dependent boundaries, formats or shared contracts until W1/W2 evidence is available and W0 reviews the proposal.

## Dependencies

- W0 release and owner-approved roadmap/architecture alignment.
- Existing architecture and codebase references.
- W1 behavior evidence and W2 import findings before finalizing dependent boundaries.
- W0 approval for shared types, signals, coordinate spaces, tick semantics and import interfaces.

## Current status

**Active — preliminary architecture research released by W0 on 2026-12-24.**

## Completed work

- Ownership boundary and dependency gate established.
- No runtime architecture proposal or implementation has been made yet.
- Roadmap/architecture alignment is complete in PR #129. This release is limited to mapping current project boundaries and documenting Android/runtime constraints; it does not authorize implementation or shared contracts.

## Outstanding work

- Map current scene/runtime entry points and preserve editor/sandbox separation.
- After W1/W2 findings are available, propose candidate runtime lifecycle, simulation/render boundaries and import/cache ownership for W0 review.
- Do not select concrete formats, coordinate conventions, tick semantics or shared interfaces before their evidence gates.
- Document Android performance, memory, input and validation constraints.
- Submit recommendations to W0; W0 integrates approved changes into project architecture docs.

## Decisions and findings

- Existing `docs/ARCHITECTURE.md` describes `PlaytestOverlay` as an isolated sandbox, not a production runtime.
- The TH07 plan requires native Godot implementation and a separate local source-data/import boundary.
- Roadmap/architecture alignment is implemented in PR #129. `docs/ARCHITECTURE.md` remains the source of current editor, sandbox and planned runtime boundaries; W4 must propose any edits to W0 rather than changing it directly.

## Branch and PR

- Branch: none; must be created when W0 releases the task.
- PR: none.

## Exact next action

Create `research/th07-runtime-architecture-w4` from current main. Map the existing entry points and editor/sandbox separation first; record observed Android constraints and open questions in `docs/th07/runtime_architecture/`. Keep all conclusions provisional where W1/W2 evidence is missing; no production code or shared contracts.

## Handoff/update requirements

Record actual paths and code references, architecture alternatives, trade-offs, dependencies, unverified assumptions, branch/PR/CI and next action. Update `WORK_TRACKER.md` through W0 after meaningful progress. Hand off all open interface questions before context exhaustion.
