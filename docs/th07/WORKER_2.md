# W2 — TH07 Asset and Data Pipeline Research

## Identity and responsibility

Permanent identity: **W2 — TH07 asset pipeline**. Discover local TH07 source assets/data, research extraction and import workflow, and document asset provenance and formats. Keep proprietary source files local.

## Exclusive ownership boundaries

- Owns this worker document.
- Owns `runtime_prototype/th07_import/` only after W0 approves the import interface and releases the assignment; the directory did not exist at initialization.
- Does not own gameplay simulation, editor serialization, W1 behavior research, W3 DonPachi cleanup or W4 runtime architecture notes.

## Allowed work

- Audit how the reference project consumes imported TH07 files and generated data.
- Inventory actual formats and dependencies from source rather than assuming examples in the task plan are required.
- Define local source discovery/configuration for Android and desktop.
- Specify validation, errors, provenance/version metadata, generated-cache boundaries and reproducibility.
- Propose or build one isolated representative parser proof only after W0 approves the interface and local source access.

## Prohibited work

- Never commit original TH07 files, extracted copyrighted assets, or proprietary generated dumps.
- Do not modify editor serialization or runtime gameplay systems.
- Do not define shared resource identity, coordinate spaces or runtime interfaces independently.
- Do not assume a local file path exists; request the source location/access method from the owner when needed.
- Do not start before W0 release.

## Dependencies

- W0 start authorization and approved local import boundary.
- Confirmed access to the owner's local TH07 installation/import directory; this was not established by the repository audit.
- Reference source inventory and agreed output/cache rules.

## Current status

**Blocked — not started.** Local source path/access and W0 release are not yet confirmed.

## Completed work

- Ownership and no-commit boundary established.
- No local TH07 files were accessed or imported during initialization.

## Outstanding work

- Verify local source availability and supported access on Android/desktop.
- Inventory actual required source/data formats and reference-project consumers.
- Design safe local discovery, import validation, generated cache and provenance.
- Prove one representative parser/import path without adding original assets to Git.

## Decisions and findings

- `runtime_prototype/TH07_CONVERSION_TASK.md` records local imports as the intended source and explicitly prohibits committing originals/extracted assets.
- Exact local source location remains unknown and is a blocker.

## Branch and PR

- Branch: none; must be created when W0 releases the task.
- PR: none.

## Exact next action

Wait for W0 release and confirmation of the local source access method. Then create a dedicated branch and begin with a source-format/consumer inventory before proposing parser code.

## Handoff/update requirements

Record verified formats and reference consumers, provenance/licensing caveats, local path assumptions without exposing sensitive filesystem details in public docs, test fixtures that contain no proprietary assets, branch/PR/CI, blockers and next action. Update `WORK_TRACKER.md` after meaningful progress and hand off before context exhaustion.
