# Canvas Ship Roadmap

Status: living product roadmap. This document separates the current implementation focus from proposed future directions. Inclusion does not mean a feature is committed or scheduled.

## Product vision

Canvas Ship aims to grow from an Android-first shmup asset editor into a toolkit for creating, playing, and sharing shoot-'em-up content.

The project has four long-term areas:

1. **Creation tools** — author ships, components, bullets, enemies, animations, and stages.
2. **Game experiences** — play authored content through arcade, story, and roguelite modes.
3. **Online and community ecosystem** — profiles, online features, and sharing.
4. **Extensibility** — support custom content and mods.

The immediate priority remains the editor redesign. Future gameplay and online ideas must not derail that work.

## Current priority

### Editor redesign and reliable asset workflow

The active technical specification is [Editor Workflow Redesign](docs/WORKFLOW_REDESIGN.md). It is the source of truth for the detailed timeline, cel, component-editing, migration, and acceptance requirements.

Current focus:
- Finish and validate the layer-by-frame timeline and cel workflow.
- Keep frame navigation, cel selection, and shared pixel content as distinct concepts.
- Make shared cels safe to edit, detach, remove, reorder, save, and reload.
- Complete in-context editing and placement controls for mounted components.
- Improve animation authoring, playback, onion skin, and touch/desktop usability.
- Preserve existing assets, templates, playtest, import/export, and saved-project compatibility.
- Test real user workflows, not only isolated helper functions.

### Directional animation authoring

Proposed editor capability:
- Build a reusable active-cel pixel selection mask (rectangular marquee first, then lasso/color selection), followed by selection-aware copy, cut, move, and undoable transforms.
- Support idle, moving-left, and moving-right animation states.
- **Mirrored mode:** author one direction and generate the opposite direction through horizontal mirroring.
- **Independent mode:** author left and right animations separately for asymmetric ships.
- Allow generated directions to be previewed and optionally refined manually.
- Define per-layer/component mirroring rules so asymmetric artwork, weapon orientation, and effects can opt out or use custom behavior.
- Apply mirroring to the assembled ship and its mounted components consistently.

Automatic diagonal directions, rotation, and interpolation are exploratory extensions, not requirements for the first directional-animation implementation.

## Proposed development phases

Phases are an ordering guide, not fixed delivery dates. Work may be adjusted after implementation and playtesting.

### Phase 0 — Baseline and workflow specification

- Inspect the existing code and data model before changing behavior.
- Record current workflows, serialization, rendering, undo/redo, and test coverage.
- Keep the project opening and existing saved assets working throughout the redesign.

### Phase 1 — Editor foundation

- Complete the cel model and legacy migration described in the workflow specification.
- Finish the timeline-first editing experience.
- Complete mounted-component editing, placement, and timeline behavior.
- Improve animation clips, exposure controls, playback, and onion skin.
- Add directional animation authoring, starting with mirrored left/right playback and an independent-animation option.
- Validate portrait/mobile and landscape/desktop layouts, including timeline scrolling and touch targets.
- Establish a reference ship project demonstrating multiple animated layers, shared cels, and reusable attachments.

**Exit goal:** a dependable editor workflow for creating, animating, assembling, saving, reloading, previewing, and exporting a complete ship.

### Phase 2 — Reusable asset architecture

- Formalize reusable asset types for ships, hulls, guns, bullets, thrusters, accessories, and effects.
- Keep component artwork, ship designs, attachment-slot definitions, and mounted instances separate.
- Support mount points, orientation, placement, ordering, visibility, and instance overrides.
- Keep guns linked to reusable bullet assets.
- Improve asset libraries, templates, saved designs, and dependency handling.
- Use stable asset identifiers and a versioned serialization format where practical.

### Phase 3 — Bullet and weapon authoring

Proposed editor capabilities:
- Editable bullet appearance, dimensions, color, and sprite artwork.
- Custom bullet animation, frame timing, looping, and preview.
- Gun configuration and reusable gun-to-bullet references.
- Future-facing properties for movement, targeting, collision, damage, trails, and impact effects.

The editor may store future gameplay metadata before gameplay behavior is implemented. Do not couple asset authoring to unfinished combat systems.

### Phase 4 — Playable shmup foundation

- Integrate authored player ships and their directional animations into gameplay.
- Implement player movement and movement-to-animation state transitions.
- Integrate gun and bullet assets into a consistent weapon system.
- Build enemy, projectile, collision, health, and damage foundations.
- Create a small playable stage prototype with enemy waves and a boss encounter.
- Keep the playtest sandbox useful as a fast iteration environment.

### Phase 5 — Ship progression and roguelite foundations

Proposed progression direction:
- Let players choose a saved ship design as their starting configuration.
- Allow level-ups or progression events to transform the ship into another saved design.
- Give each progression stage an attachment-cost budget to constrain loadouts and support balancing.
- Treat each saved design as a complete, intentional configuration rather than accumulating arbitrary attachments.
- Playtest the cost system and progression pacing before expanding it.

This phase can support roguelite systems later, but does not require a full roguelite mode immediately.

### Phase 6 — Stage, enemy, and encounter creation

Proposed content-creation tools:
- Scrolling stage layout, background layers, and scroll-speed controls.
- Enemy placement, spawn timing, formations, and wave patterns.
- Reusable enemy, wave, and stage-section templates.
- Enemy animation, movement patterns, and attack configuration.
- Boss encounters, phases, hazards, and stage events.
- Stage preview and playtesting using the actual gameplay runtime.

The stage editor should build on the same reusable asset and serialization foundations as the ship editor.

### Phase 7 — Game modes and presentation

Potential game modes:

- **Arcade mode:** authored stage sequence, score, lives/continues, difficulty, and a final encounter.
- **Story mode:** narrative progression, dialogue, characters, and story-specific events or stages.
- **Roguelite mode:** run-based progression, randomized or branching content, upgrades, and unlockable options.

These modes are candidates. Their order and scope should be decided after the core gameplay loop and content pipeline are proven.

### Phase 8 — Online, community, and extensibility

Potential features:

- **Online functionality:** investigate which online capabilities are valuable, such as leaderboards, online play, cloud synchronization, or account-backed services. Each is a separate scope decision.
- **Player profiles:** identity, settings, statistics, achievements, unlocks, and saved progress.
- **Community ship designs:** publish, browse, download, rate, and use shared ship designs.
- **Community stages:** publish, browse, download, and play community-created stages.
- **Mod support:** documented extension points for custom assets, enemies, bullets, stages, rules, and optional gameplay extensions.

These features depend on stable asset IDs, versioned formats, dependency tracking, validation, compatibility rules, and a clear trust boundary between data and executable code. Establish those foundations early where they naturally fit, but defer online services and community infrastructure until the offline creation and gameplay loops are solid.

## Cross-cutting technical foundations

Build these incrementally as needed:

- **Versioned asset format:** explicit schema versions and safe migration paths.
- **Stable IDs and references:** reusable assets should be referenced rather than duplicated.
- **Dependency tracking:** identify required components when importing or sharing an asset.
- **Validation:** reject or report malformed, incompatible, or missing asset data.
- **Shared animation model:** consistent clips, timing, exposures, and playback for ships, components, enemies, bullets, and effects.
- **Undo/redo and persistence:** editing operations must remain reversible and save reliably.
- **Testing:** headless regression tests plus real editor/playtest workflows on target layouts and devices.
- **Data/script separation:** community content should not require arbitrary executable code by default; mod scripting requires a deliberate security and sandboxing design.

## Explicitly deferred

Until the editor foundation and basic playable loop are reliable, avoid expanding into:
- Full story campaign implementation.
- Full roguelite run generation and balancing.
- Online multiplayer or account services.
- Public upload/download infrastructure and moderation systems.
- General-purpose mod scripting.
- Complex enemy behavior and large-scale stage-authoring systems.

These remain valid ideas; deferral is about sequencing, not rejection.

## Guiding principles

1. **Editor first:** creation workflows are the current product priority.
2. **Inspect before changing:** decisions must be based on the actual Godot project and tests.
3. **Reusable assets:** components and content should be reusable without copying artwork unnecessarily.
4. **Preserve user work:** migrations and format changes must protect existing projects.
5. **Build in playable slices:** validate new gameplay systems with small prototypes.
6. **Keep options open without overengineering:** prepare sensible data foundations, but do not implement speculative systems prematurely.
7. **Roadmap items are proposals:** prioritize them based on demonstrated value, complexity, and playtest results.
