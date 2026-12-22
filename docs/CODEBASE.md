# Codebase Guide

This guide describes the repository as inspected in Godot 4.8. It is a code-navigation reference; roadmap proposals are not claims of implemented functionality.

## Runtime flow

The configured startup scene is scenes/main_menu.tscn. Its script builds the DANKYANZ menu and opens scenes/main.tscn, whose root script constructs the Asset Studio UI at runtime.

```text
project.godot
  -> scenes/main_menu.tscn -> scripts/main_menu.gd
  -> scenes/main.tscn -> scripts/main.gd
       -> scripts/core/state.gd
       -> scripts/core/presets.gd
       -> scripts/core/theme_factory.gd
       -> scripts/ui/*.gd
```

## Project configuration

- Godot 4.8, GDScript, GL Compatibility renderer.
- 720 x 1280 design viewport with portrait handheld orientation.
- canvas_items stretch mode and nearest-neighbor texture filtering.
- Main menu is the configured main scene.

## Source map

| Path | Responsibility |
|---|---|
| project.godot | Engine, display, input and renderer configuration. |
| scenes/main_menu.tscn | Main menu scene root. |
| scripts/main_menu.gd | Builds the DANKYANZ title screen; opens the editor or quits. |
| scenes/main.tscn | Asset Studio scene root. |
| scripts/main.gd | Editor composition root: builds the workspace and canvas host, routes editor actions, connects signals, synchronizes views, handles orientation/layout and coordinates overlays. Its initial full view sync waits two process frames for nested Containers to settle. Timeline presentation is delegated to `scripts/ui/timeline_view.gd`. |
| scripts/core/state.gd | Central data model, asset access, cel/frame/layer operations, full structural snapshots plus sparse pixel-patch undo/redo, migration, persistence and JSON operations. Rendering APIs delegate to `scripts/core/asset_renderer.gd`. |
| scripts/core/asset_renderer.gd | Pixel-layer compositing, blend modes, mounted-component blitting, gun muzzle extraction, and spritesheet rendering. Uses StudioState for canonical asset and transform queries. |
| scripts/core/cel_store.gd | Stable cel-content ID storage, legacy frame-link migration, shared-cel lookup, and orphan cleanup. StudioState retains editor actions, undo, and persistence. |
| scripts/core/project_migrator.gd | Converts legacy asset, radial-shortcut, and project-bundle structures into the current DANKYANZ data model. ID allocation and default-state values are supplied by StudioState. |
| scripts/core/project_persistence.gd | Serializes canonical project state, schedules or flushes disk writes, and loads stable/legacy save paths. StudioState retains bundle application and lifecycle policy. |
| scripts/core/presets.gd | Starter palette, ASCII sprite decoder, slot metadata, premade assets/templates and radial defaults. |
| scripts/core/theme_factory.gd | Shared theme colors and reusable styling helpers. |
| scripts/ui/timeline_view.gd | Layer-by-frame timeline controls, cel/component indicators, in-place pixel-status refresh, selection styling, and timeline scrolling. |
| scripts/ui/frame_strip_view.gd | Animation frame strip controls, selection/shared-exposure styling, thumbnail caching, and horizontal scrolling. |
| scripts/ui/inspector_view.gd | Layers/Slots inspector presentation, structure signatures, layer controls, mounted-slot cards, and callback-based editing actions. |
| scripts/ui/performance_overlay.gd | Debug-only frame-time, CPU, memory, render, full/scoped sync, per-view refresh, and synchronous button-action timing diagnostics; hidden by default and toggled with F3 or the Studio menu. |\n| scripts/ui/pixel_canvas.gd | Pixel drawing surface, tools, zoom/pan, viewport interaction and mounted-component coordinate mapping. Brush, erase, fill and shape gestures record only changed cel coordinates in undo history. |
| scripts/ui/playtest_overlay.gd | In-editor shmup sandbox that previews the current ship and linked bullet assets. |
| scripts/ui/io_modal.gd | JSON import/export and PNG/spritesheet export interface. |
| scripts/ui/slot_picker_modal.gd | Reusable component library browser and slot selection workflow. |
| scripts/ui/template_modal.gd | Premade and custom template workflow. |
| scripts/ui/context_menu.gd | Reusable contextual popup controls. |
| scripts/ui/radial_button.gd | Floating radial tool/palette control. |
| scripts/ui/radial_editor_modal.gd | Radial shortcut configuration interface. |
| scripts/ui/studio_dialog.gd | Studio dialog UI. |
| tests/test_runner.gd | Main headless regression runner. |
| tests/playtest_smoke.gd | Playtest smoke checks. |
| tests/touch_smoke.gd | Touch interaction smoke checks. |
| tests/radial_touch_smoke.gd | Radial-control touch smoke checks. |
| .github/workflows/godot-ci.yml | GitHub Actions validation workflow. |
| docs/STATE_API.md | Method-level reference for StudioState ownership, cel operations, mounted components, rendering, undo/redo, serialization, and persistence. |\n| docs/ASEPRITE_DRAWING_PIPELINE.md | Aseprite source-reference map and the corresponding Dankyanz gesture, sparse-undo, dirty-view invalidation, and rendering architecture. |
| docs/WORKFLOW_REDESIGN.md | Target editor workflow and acceptance criteria. |
| ROADMAP.md | Proposed product direction and sequencing. |

## Architectural responsibilities

### Main menu

scripts/main_menu.gd builds its UI using ThemeFactory. The Open Asset Studio action changes to scenes/main.tscn. Quit exits the application.

### Editor orchestrator

scripts/main.gd is the composition root. It creates StudioState, instantiates the canvas and modal/overlay controllers, builds the top bar, edit banner, workspace, side panel and timeline controls, and connects signals.

Keep canonical data behavior in state.gd rather than adding it to UI callbacks. For layout, panel composition and signal wiring, start in main.gd. For canvas gestures and pixel coordinate mapping, start in pixel_canvas.gd.

The editor reapplies its layout when the root Control is resized and supports automatic orientation selection plus explicit portrait/landscape overrides.

### State model

StudioState extends RefCounted. It emits `state_changed` as a full-refresh fallback, `ui_invalidated(domains)` for common edits with known affected views, and `status_message(text)` for user-facing status messages. It owns profiles, reusable libraries, active selection, drawing preferences, edit-slot context, clipboard data, undo/redo, and coordinates focused core services.

### Canvas and mounted-component editing

PixelCanvas is a custom Control using nearest-neighbor filtering. It maintains zoom and pan state. In component-edit context it converts between ship-display coordinates and component-local coordinates, accounting for slot placement, horizontal mirroring and quarter-turn rotation. Keep this mapping consistent with state-side rendering and export/baking transforms.

### Playtest boundary

PlaytestOverlay is a CanvasLayer sandbox, not the complete game runtime. It tracks its own ship movement, animation, bullets, enemies, waves and HUD state while previewing the current authored ship and gun-linked bullet visuals. Arcade, story, roguelite and online modes remain roadmap directions, not features implied by this sandbox.

The playtest overlay currently exposes four modes: Stage 01, Waves, Dummies and Free. Stage 01 is a deterministic, time-driven encounter schedule implemented in `scripts/ui/playtest_overlay.gd`, not a separate stage-data resource or the future Stage Editor. Its formations replace surviving enemies at each scheduled boundary so missed kills do not accumulate into later encounters. The final encounter is a moving boss with three health-dependent attack phases; defeating it displays the Stage Clear overlay.

The playtest overlay keeps its collision model local to the sandbox. Player and regular-enemy collisions use explicit half-extents, while the boss uses a separate bounding rectangle aligned with its drawn silhouette. The debug hitbox display uses those same bounds. Tilt steering is optional and reads `Input.get_accelerometer()`. The project enables `input_devices/sensors/enable_accelerometer`; the control provides neutral-position calibration and remains independent of touch and keyboard movement. It is accelerometer-based tilt input, not gyroscope-rate input.

`tests/playtest_smoke.gd` covers overlay startup, touch ownership, Stage 01 formation timing and replacement, boss setup and attack-phase transitions, boss hitbox boundaries, projectile-driven boss defeat and the Stage Clear state. The current automated suite does not simulate sensor readings, so accelerometer direction, sensitivity and calibration still require real-device validation.

## Change workflow

1. Inspect state.gd before changing asset, timeline, serialization, undo/redo or rendering behavior.
2. Inspect main.gd before changing editor layout, panel composition or synchronization.
3. Inspect the relevant scripts/ui module before changing a specific interaction.
4. Keep reusable component assets distinct from mounted instances and templates.
5. Preserve existing projects through explicit migration when data formats change.
6. Add regression coverage for behavior changes; test real editing flows as well as helpers.
7. Run the documented headless import and regression commands.

## Validation

Run from the repository root with Godot 4.8 installed:

```sh
godot --headless --path . --import
godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/touch_smoke.gd
godot --headless --path . --script res://tests/radial_touch_smoke.gd
godot --headless --path . --script res://tests/playtest_smoke.gd
godot --headless --path . --script res://tests/timeline_smoke.gd
godot --headless --path . --quit-after 300
```

GitHub Actions runs these checks on pushes and pull requests. A green CI run validates the headless suite, not physical-device sensor behavior or a complete Android export/install workflow. The workflow also runs the Editor v2 project graph, mounted-component inspector, reference-ship export/round-trip, compositor, persistence, and interaction smoke suites.

## Persistence naming

Local editor state is stored at `user://dankyanz_studio.json`. The filename is intentionally independent of the internal schema version (currently 3). On startup, the editor falls back to `user://dankyanz_studio_v1.json` and `user://starforge_studio_v1.json`; after successfully loading either legacy file, it writes the data to the stable filename. JSON import also recognizes historical `starforge.*` format identifiers so older development exports remain importable.


## Responsive editor layout

The main editor switches between a horizontal canvas/inspector arrangement in landscape and a vertical arrangement in portrait. Inspector rail dimensions scale with viewport size within bounded minimum/maximum sizes, the canvas minimum size is reduced on compact devices, and toolbar button widths contract below 390 px. The frame strip and layer timeline keep their content in horizontal scroll regions so their frame-count-dependent minimum widths do not force the inspector beyond compact viewports. In compact landscape, the timeline viewport also reduces its minimum height and relies on vertical scrolling so the frame strip and inspector tabs remain visible. Floating context menus size themselves to the available viewport width and clamp their placement within screen margins. Automated layout smoke tests cover standard and compact portrait/landscape viewport sizes plus context-menu edge placement.


## Editor v2 layer inspector

The Editor v2 workspace exposes layer name, opacity, and blend mode through a dedicated inspector row. Edits are issued as stable-layer-ID commands; name-only edits refresh metadata without recomposing the canvas, while opacity/blend edits invalidate rendered frame caches. The project repository serializes these properties as part of the layer DTO.


## Editor v2 mounted component inspector

The Editor v2 mounted-component inspector selects placed instances by stable instance ID and edits ship-local anchor coordinates, quarter-turn rotation, mirror-pair state, front/behind draw order, and component animation mapping. The mirror-pair flag preserves the original mounted instance and adds its horizontally mirrored counterpart across the ship's X centerline. Animation mapping supports Follow (ship-frame sync), Hold, and Reverse, with a signed frame offset.

Placement, transform, playback, and shared-versus-instance override changes are reversible commands. CommandHistory retains the exact AssetDocument or ProjectDocument target for each command so mixed-target undo/redo remains correct when the active view changes; history trimming and redo-branch truncation keep target references aligned with commands. The workspace renders through ProjectCompositor so the inspector's instance overrides and transforms are visible in the ship preview.

The dedicated mounted-component inspector smoke test covers stable-ID selection, anchor edits, transform and playback controls, mirrored counterpart placement, z-order composition, frame mapping, mixed-target history, instance pixel isolation, and project save/reload. Godot 4.8 CI run #1440 passed. Physical Android touch accuracy and visual acceptance remain release gates.

## Editor v2 project bundle interoperability

ProjectDtoAdapter bridges the Editor v2 domain graph and the production `dankyanz.bundle.v2` JSON contract. Editor v2 exports include both the production format marker and internal schema version 3; imports accept the established production format marker when the production exporter omits the internal version field. Unknown explicit schema versions and unsupported format markers are rejected. The adapter strips structural identifiers from project settings so user settings cannot override the bundle format/version.

The deterministic reference ship fixture at `tests/fixtures/editor_v2/reference_ship.json` covers three ship exposures, shared hull cels, multiple layers, mounted guns/thruster/accessory, instance-local gun artwork, and linked animated bullet assets. `tests/editor_v2_reference_ship_smoke.gd` verifies Editor v2 repository persistence, production StudioState import/export, compositor pixel parity, per-frame PNG round-trips, spritesheet PNG round-trips, animation metadata, and re-import. Godot 4.8 workflow run #1458 passed. This is headless validation; it does not replace Android device acceptance.

## Editor v2 compact workspace behavior

The Editor v2 workspace derives breakpoints from the actual viewport rectangle. Its side inspector uses one vertical scroll region so long layer lists and property controls do not force the canvas outside the screen. On compact portrait screens the inspector scrolls below the canvas; on compact landscape screens header and timeline actions move into the horizontally scrolling toolbar while the frame strip remains visible. Touch targets remain at least 44 px.
