# DANKYANZ Architecture

**Status:** Current architecture reference and forward-looking constraints  
**Last reconciled:** 2026-12-23  
**Engine:** Godot 4.8, GDScript, GL Compatibility  
**Primary targets:** Android portrait and desktop/landscape

This document describes the architecture present in the repository and the boundaries future work must respect. The pixel editor and planned TH07 runtime are separate products with separate data models. Proposed systems are explicitly labeled; they are not claims of implemented functionality.

## 1. Runtime and scene entry points

The configured startup scene is the main menu:

```text
project.godot
  -> scripts/core/android_test_reporter.gd (autoload)
  -> scenes/main_menu.tscn
       -> scripts/main_menu.gd
       -> scenes/main.tscn (Asset Studio / R&D)
       -> scenes/play_mode.tscn (standalone Play sandbox)
            -> scripts/play_mode.gd
            -> scripts/ui/playtest_overlay.gd
```

The main menu preloads the editor scene in the background. The editor is staged during startup so the canvas becomes usable before secondary views finish construction.

### Production editor

- `scenes/main.tscn` and `scripts/main.gd` are the supported editor entry point and composition root.
- `scripts/main.gd` creates the state model, canvas, timeline, inspector, preview, menus, and overlays, then routes UI actions.
- The production editor is the only supported editor implementation. Editor V2 was retired; its design record is retained in `docs/archive/EDITOR_V2_RETIREMENT.md`.
- Do not add a parallel editor implementation without an explicit migration plan and acceptance gate.

### Play mode and sandbox boundary

- `scenes/play_mode.tscn` hosts a standalone Play destination without constructing the editor UI.
- `scripts/play_mode.gd` creates `StudioState`, which loads the saved project state, then opens `PlaytestOverlay`.
- `scripts/ui/playtest_overlay.gd` implements a self-contained sandbox for ship movement, animation, guns, bullets, enemies, waves, collisions, and HUD behavior.
- Stage 01 is a deterministic schedule inside the sandbox. It is not a general stage-data format or the TH07 runtime.
- The sandbox remains an editor validation tool and is not a dependency or foundation for the TH07 conversion.

### Planned TH07 runtime boundary

- The TH07 conversion is a separate Godot-native runtime under the planned runtime_prototype/th07/ tree; it does not consume editor StudioState, editor asset dictionaries, or editor UI nodes.
- Local original-game files are selected/discovered outside Git and passed through a separately validated import boundary. Original files and extracted copyrighted assets must never enter repository history or distributed exports.
- Importer outputs are generated local data/cache, not editor project assets. Their exact format and lifetime remain design decisions until W2's source inventory and import proof are reviewed.
- Gameplay simulation, stage data, rendering and audio are implemented natively in Godot. The TypeScript web reference is behavioral/source-format evidence, not an engine to embed or blindly port.
- Runtime implementation is gated by the roadmap's P2–P6 sequence and W0-approved shared contracts.

## 2. Editor ownership and data flow

`StudioState` in `scripts/core/state.gd` is the canonical editor model. UI modules should request changes through it rather than mutating serialized project data independently.

Current responsibilities include:
- Profiles and active editing context.
- Reusable asset libraries and custom templates.
- Layer, frame, cel, and pixel-content operations.
- Mounted component references, source editing, and instance overrides.
- Selection/tool/palette and drawing preferences.
- Clipboard, undo/redo, persistence lifecycle, and JSON operations.
- Signals for state changes, scoped UI invalidation, and status messages.

`scripts/main.gd` is the composition root, not the canonical data store. UI modules own presentation and interaction:
- `scripts/ui/pixel_canvas.gd`: pixel tools, gestures, zoom/pan, selection interaction, and component coordinate mapping.
- `scripts/ui/timeline_view.gd`: layer-by-frame timeline and cel controls.
- `scripts/ui/frame_strip_view.gd`: frame strip, thumbnails, and frame navigation.
- `scripts/ui/inspector_view.gd`: layer and mounted-slot properties.
- `scripts/ui/io_modal.gd`: JSON import/export and PNG/spritesheet export.
- `scripts/ui/playtest_overlay.gd`: sandbox only.

Keep canonical mutations in the state layer, view composition in the editor orchestrator, and specific interaction logic in the relevant UI module.

## 3. Core services

The original state model has been separated into focused helpers where concrete responsibilities were clear:

| Component | Current responsibility |
|---|---|
| `scripts/core/state.gd` | Canonical editor state, public editing operations, undo/redo coordination, lifecycle |
| `scripts/core/cel_store.gd` | Stable cel-content ID storage, legacy exposure migration, reference lookup and orphan cleanup |
| `scripts/core/project_migrator.gd` | Legacy asset, radial, and bundle migration |
| `scripts/core/project_persistence.gd` | Save/load serialization and scheduled writes |
| `scripts/core/asset_renderer.gd` | Layer compositing, mounted-component rendering, muzzle extraction, spritesheets |
| `scripts/core/pixel_selection.gd` | Transient pixel-selection mask and selection bounds |
| `scripts/core/presets.gd` | Starter assets, templates, palette, slot defaults, and radial defaults |

This is gradual extraction, not a general plugin architecture. Avoid extracting or abstracting code without a concrete second use case and regression coverage.

## 4. Current asset and serialization model

### Current representation

Assets are primarily Dictionaries and Arrays, not one custom Godot Resource class per asset type. The current project data model uses schema version 3. Inspect `docs/DATA_MODEL.md` and `docs/STATE_API.md` before changing structures or public operations.

The model includes:
- Profiles and reusable libraries for ships and component categories such as guns, bullets, thrusters, accessories, and effects.
- Custom templates and user-created assets.
- Stable asset IDs and a serialized monotonic ID counter.
- Layers, frames, cel exposures, and cel-content records.
- Mounted component instances with references, placement, transforms, playback mapping, and optional instance overrides.

### Layer/frame/cel invariants

Keep these concepts distinct:

- **Layer:** persistent ordered track.
- **Frame:** animation time position.
- **Cel exposure:** reference at a layer/frame intersection.
- **Cel content:** pixel payload identified by a stable content ID.

Multiple exposures may reference the same cel-content ID. Editing shared content updates all references. Make Unique detaches one exposure without changing its visible pixels. Removing an exposure must not remove content still referenced elsewhere.

Do not reintroduce frame-to-frame pixel-copy links as the canonical sharing model. Legacy links are migrated to stable cel-content IDs.

### Reusable assets and instances

Keep three identities separate:

1. Reusable component asset.
2. Parent design, such as a ship.
3. Mounted instance of a component on the parent.

A mounted instance can reference a shared source or carry an instance override. Editing the source and editing one instance must remain explicit and undoable. Guns reference reusable bullet assets instead of embedding duplicate bullet artwork.

### Serialization and compatibility

- The current schema version is 3.
- Local editor persistence uses `user://dankyanz_studio.json`; the filename is intentionally independent of schema version.
- Legacy Starforge filenames and format identifiers remain supported through migration.
- JSON import/export and PNG/spritesheet export exist.
- Animation metadata export includes frame exposures, cel content identities, and mounted animation/transform metadata.
- Existing regression tests cover selected asset JSON round-trips, shared-cel identity, and animation metadata.

The roadmap's P3 milestone expands this into a documented, representative end-to-end interchange contract. Do not assume a PNG spritesheet alone preserves editable layers, cels, or gameplay metadata.

## 5. Undo/redo and drawing pipeline

- Structural and metadata edits use state snapshots.
- Pixel gestures use sparse cel-patch history: record original values only for changed coordinates and commit one undo record per gesture.
- Linked exposures retain shared payload identity through in-place undo/redo updates.
- Pixel canvas input interpolates between samples and refreshes dependent views through scoped invalidation.
- The drawing-pipeline reference records the Aseprite behavior being reproduced and the current Godot mapping.

A gesture should capture its editing context at pointer-down, apply incremental changes, and commit or roll back as one user-visible operation. No-op gestures should not create history entries.

Before changing this pipeline, read `docs/ASEPRITE_DRAWING_PIPELINE.md` and add regression coverage for undo/redo, linked exposures, rendering parity, and cancellation where applicable.

## 6. Animation model

The current implementation is frame/cel based:
- FPS and frame exposure timing.
- Loop, Once, and Ping-Pong playback.
- Onion-skin ranges and opacity fading.
- Batch reverse and sequence duplication.
- Mounted component Follow, Hold, and Reverse mapping with offsets.
- Independent editable-canvas and live-preview playback clocks.

Directional ship states and mirrored/independent left-right authoring remain planned. Independent component animation clocks are not implemented as a separate timing system; define their semantics before adding them.

Do not introduce a competing animation framework without a demonstrated requirement.

## 7. TH07 runtime and local source-data integration

### Current state

- The existing PlaytestOverlay is an editor-oriented sandbox that consumes the current authored ship and linked gun/bullet visuals.
- AssetRenderer.get_gun_muzzles() derives muzzle positions from mounted gun placement for that sandbox. This is not a TH07 gameplay contract.
- No production TH07 importer, simulation runtime, stage interpreter or TH07 gameplay implementation exists on this baseline.

### Planned boundary

- The TH07 runtime is independent of the editor and its save format. Do not reuse StudioState, editor asset dictionaries, editor serialization or PlaytestOverlay as runtime foundations.
- Original TH07 installation files are local-only inputs. Import discovery, validation, parsing and generated-cache behavior belong to the TH07 import boundary, not the editor.
- Candidate source formats include ANM, ECL, STD, MSG and SHT, but the complete required set must be established from W1/W2 source audits rather than assumed.
- Imported/generated data must retain provenance and be reproducible without storing proprietary source files or extracted copyrighted assets in Git.
- Use Godot-native typed structures and resources for runtime state. Do not translate the TypeScript reference architecture literally.
- Define coordinate spaces, fixed-step timing, input edges, deterministic RNG and resource identity only after W1/W2 evidence is reviewed and W0 approves the shared contracts.

### Implementation gates

- P2 proves local import and deterministic runtime initialization/stepping.
- P3 proves one faithful player/combat path.
- P4 proves one representative stage section.
- P5 expands content coverage; P6 validates the full conversion on Android and desktop.
- These milestones do not make the editor's own asset interchange format a TH07 source format.



## 8. Future architecture evolution

### P7 — Modular editor architecture

Only begin if multiple real editor asset workflows demonstrate a shared capability boundary. Keep the TH07 runtime independent; do not create a general-purpose plugin API by default.

### P8 — Creator ecosystem and additional experiences

Offline sharing, data-driven content packages and additional modes such as Story or Roguelite remain future product decisions. Executable mods and arbitrary gameplay scripting require a separate security review.

### P9/P10 — Online and multiplayer

Online profiles, cloud saves, sharing and leaderboards remain future vision. Collaborative editing and co-op gameplay are separate systems. Any multiplayer work requires a feasibility prototype and explicit authority, synchronization, latency, reconnect and mobile constraints before choosing an implementation.



## 9. Validation strategy

Use Godot 4.8 and the repository's documented CI workflow. The current CI includes:
- Pinned GDScript lint.
- Resource import and full GDScript compile check.
- Regression tests and editor-v1 migration fixtures.
- Canvas/radial touch, playtest, animation, timeline, performance, button visual, layout, menu, and startup smoke tests.
- Android debug APK and Linux desktop archive export/smoke checks.

Useful local commands (run from repository root):

```sh
godot --headless --path . --import
godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/touch_smoke.gd
godot --headless --path . --script res://tests/radial_touch_smoke.gd
godot --headless --path . --script res://tests/playtest_smoke.gd
godot --headless --path . --script res://tests/animation_playback_smoke.gd
godot --headless --path . --script res://tests/timeline_smoke.gd
godot --headless --path . --quit-after 300
```

The three GitHub Actions check runs attached to main commit `85c4b240f84147afd5573fa32b46870fc370661f` completed successfully on 2026-12-23: import/compile/smoke/regression, Android debug APK export, and Linux desktop archive export. This is a CI baseline only. It does not replace physical Android interaction/sensor checks or desktop manual workflow acceptance.

## 10. Documentation ownership

- `ROADMAP.md`: product priorities, milestone statuses, release gates.
- `docs/ARCHITECTURE.md`: current system ownership, data boundaries, and architecture evolution constraints.
- `docs/KNOWN_ISSUES.md`: verified gaps, validation debt, and unresolved decisions.
- `docs/WORKFLOW_REDESIGN.md`: active editor workflow and detailed acceptance criteria.
- `docs/CODEBASE.md`, `docs/DATA_MODEL.md`, and `docs/STATE_API.md`: code navigation, editor serialized structures, and public state APIs.
- `runtime_prototype/TH07_CONVERSION_TASK.md` and `docs/th07/`: TH07 conversion plan, worker ownership, decisions and sourced research.

Update documentation when implementation changes make its claims inaccurate. Do not duplicate the detailed editor workflow in the roadmap.
