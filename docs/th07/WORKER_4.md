# W4 — TH07 Runtime Architecture Research

## Identity and responsibility

Permanent identity: **W4 — TH07 runtime architecture**. Research and document Godot runtime architecture, subsystem boundaries, technical constraints and architecture decisions needed for a faithful TH07 conversion.

## Exclusive ownership boundaries

- Owns this worker document.
- Owns design notes under `docs/th07/runtime_architecture/` once W0 releases the assignment; this directory did not exist at initialization and must be created only when work starts.
- W4 is an architecture/research role, not a gameplay implementation role.
- Does not own `docs/ARCHITECTURE.md` or shared runtime contracts directly; propose changes to W0 for integration and approval.
- Does not own W1 reference behavior notes, W2 import research, W3 DonPachi cleanup, editor code or PlaytestOverlay.

## Allowed work

- Analyze existing Godot 4.8 project boundaries and constraints relevant to a standalone TH07 runtime.
- Propose runtime lifecycle, simulation/render separation, subsystem ownership, resource identity, data-flow and testing boundaries.
- Evaluate Android/mobile constraints and editor/runtime isolation.
- Review W1/W2 evidence and propose interfaces for W0 approval.
- Document alternatives, trade-offs, unresolved questions and validation requirements.

## Prohibited work

- No production runtime GDScript, scenes or shared interface changes without a separate W0 assignment.
- Do not alter `ROADMAP.md`, `docs/ARCHITECTURE.md` or `docs/KNOWN_ISSUES.md` directly.
- Do not invent asset formats, local paths, coordinate conventions or Godot API signatures.
- Do not build a generic plugin framework, networking, co-op or mod scripting architecture.
- Do not start before W0 releases the assignment and roadmap alignment gate is approved.

## Dependencies

- W0 release and owner-approved roadmap/architecture alignment.
- Existing architecture and codebase references.
- W1 behavior evidence and W2 import findings before finalizing dependent boundaries.
- W0 approval for shared types, signals, coordinate spaces, tick semantics and import interfaces.

## Current status

**Not started — assigned, awaiting W0 release and alignment approval.**

## Completed work

- Ownership boundary and dependency gate established.
- No runtime architecture proposal or implementation has been made in this initialization.

## Outstanding work

- Map current scene/runtime entry points and preserve editor/sandbox separation.
- Propose a minimal standalone runtime lifecycle and simulation/render boundaries.
- Specify how local import/cache outputs enter the runtime without coupling to editor serialization.
- Identify subsystem boundaries and shared contracts with W1/W2 inputs.
- Document Android performance, memory, input and validation constraints.
- Submit recommendations to W0; W0 integrates approved changes into project architecture docs.

## Decisions and findings

- Existing `docs/ARCHITECTURE.md` describes `PlaytestOverlay` as an isolated sandbox, not a production runtime.
- The TH07 plan requires native Godot implementation and a separate local source-data/import boundary.
- The current roadmap/architecture conflict is recorded in D-005; no project architecture edits are authorized yet.

## Branch and PR

- Branch: none; must be created when W0 releases the task.
- PR: none.

## Exact next action

Wait for W0 release and explicit roadmap/architecture alignment approval. Then inspect the current code and W1/W2 evidence, create design notes in `docs/th07/runtime_architecture/`, and submit recommendations without changing production runtime code.

## Handoff/update requirements

Record actual paths and code references, architecture alternatives, trade-offs, dependencies, unverified assumptions, branch/PR/CI and next action. Update `WORK_TRACKER.md` through W0 after meaningful progress. Hand off all open interface questions before context exhaustion.
