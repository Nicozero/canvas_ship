# Codebase Guide

This guide describes the repository as inspected in Godot 4.8. It is a code-navigation reference; `ROADMAP.md` is the sole source of truth for P0–P10 milestone commitments and status.

`tools/termux_bridge.py` is an optional, standard-library Python agent for Android Termux. It polls GitHub issues in `Nicozero/canvas_ship` as a task queue, filters by an explicitly configured GitHub author and a fixed command allowlist, runs local device/repository checks, then posts bounded results and closes the issue. It stores its fine-grained token outside the repository in `~/.config/dankyanz-bridge/config.json` with owner-only permissions. It does not use an OpenAI API, expose an inbound port, or execute arbitrary issue-provided shell commands. Setup, token permissions, supported operations, and Android/Godot limitations are documented in `docs/TERMUX_GITHUB_BRIDGE.md`.

## Runtime flow

The configured startup scene is scenes/main_menu.tscn. Its script builds the DANKYANZ menu and preloads scenes/main.tscn in the background. Selecting R&D opens the already-loaded PackedScene; the editor then initializes its canvas first and spreads frame-strip, timeline, inspector and preview construction over separate frames. The editor emits startup_completed after those views are usable, records phase durations for state loading, workspace construction and each initial view, and avoids compositing the initial canvas twice. AndroidTestReporter records both total menu-tap-to-ready duration and the phase breakdown.

```text
project.godot
  -> scripts/core/android_test_reporter.gd (AndroidTestReporter autoload)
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
| project.godot | Engine, display, input, renderer and AndroidTestReporter autoload configuration. |
| scripts/core/android_test_reporter.gd | Captures visited scene viewports, native Logger errors/warnings, steady-state frame percentiles, capture duration, per-scene memory/object/orphan deltas, read-only UI geometry audits, editor performance snapshots and staged startup timings. Writes Markdown/JSON reports and per-scene PNGs under reports/android/ (user:// fallback for read-only exports). The tracked `latest_*` files there are replaceable per-run snapshots, not canonical reference fixtures; inspect before committing replacements or deleting them. |
| scenes/main_menu.tscn | Main menu scene root. |
| scenes/play_mode.tscn | Standalone Play destination that hosts the reusable playtest overlay. |
| scripts/play_mode.gd | Loads the saved StudioState, opens the playtest overlay, and returns to the main menu on exit. |
| tests/main_menu_smoke.gd | Exercises Play-to-Menu navigation, the standalone playtest overlay, and persistent settings controls. |
| scripts/main_menu.gd | Main menu Play/R&D/Settings/Quit destinations, persistent display/audio/backdrop settings, threaded editor preload, and loading transition. |
| scripts/ui/title_menu_backdrop.gd | Draws and animates the pixel-art ship, starfield, and horizon; pointer/touch input steers the ship. |
| scenes/main.tscn | Asset Studio scene root. |
| scripts/main.gd | Editor composition root, independent live-preview and editable-canvas playback clocks, radial controls, timeline, inspector, startup phases, and action routing. |
| scripts/core/state.gd | Central data model, asset access, cel/frame/layer operations, full structural snapshots plus sparse pixel-patch undo/redo, migration, persistence and JSON operations. Rendering APIs delegate to `scripts/core/asset_renderer.gd`. |
| scripts/core/asset_renderer.gd | Pixel-layer compositing, blend modes, mounted-component blitting, gun muzzle extraction, and spritesheet rendering. Uses StudioState for canonical asset and transform queries. |
| scripts/core/cel_store.gd | Stable cel-content ID storage, legacy frame-link migration, shared-cel lookup, and orphan cleanup. StudioState retains editor actions, undo, and persistence. |
| scripts/core/pixel_selection.gd | Transient per-pixel selection mask with clipped rectangle selection, replace/add/subtract/intersect, inversion, and cached selection bounds. |
| scripts/core/project_migrator.gd | Converts legacy asset, radial-shortcut, and project-bundle structures into the current DANKYANZ data model. ID allocation and default-state values are supplied by StudioState. |
| scripts/core/project_persistence.gd | Serializes canonical project state, schedules or flushes disk writes, and loads stable/legacy save paths. StudioState retains bundle application and lifecycle policy. |
| scripts/core/presets.gd | Starter palette, ASCII sprite decoder, slot metadata, premade assets/templates and radial defaults. |
| scripts/core/theme_factory.gd | Shared theme colors and reusable styling helpers. |
| scripts/ui/timeline_view.gd | Layer-by-frame timeline controls, cel/component indicators, in-place pixel-status refresh, selection styling, and timeline scrolling. |
| scripts/ui/frame_strip_view.gd | Animation frame strip controls, selection/shared-exposure styling, thumbnail caching, and horizontal scrolling. |
| scripts/ui/inspector_view.gd | Layers/Slots inspector presentation, structure signatures, layer controls, mounted-slot cards, and callback-based editing actions. |
| scripts/ui/performance_overlay.gd | Debug-only frame-time, CPU, memory, render, full/scoped sync, per-view refresh, and synchronous button-action timing diagnostics; hidden by default and toggled with F3 or the Studio menu. |
| scripts/ui/pixel_canvas.gd | Pixel drawing surface, tools, zoom/pan, viewport interaction and mounted-component coordinate mapping. Brush, erase, fill and shape gestures record only changed cel coordinates in undo history. |
| scripts/ui/playtest_overlay.gd | Reusable fullscreen playtest sandbox for the editor and standalone Play scene, with configurable exit label and exit signal. |
| scripts/ui/io_modal.gd | JSON import/export and PNG/spritesheet export interface. |
| scripts/ui/slot_picker_modal.gd | Reusable component library browser and slot selection workflow. |
| scripts/ui/template_modal.gd | Premade and custom template workflow. |
| scripts/ui/context_menu.gd | Reusable contextual popup controls. |
| scripts/ui/radial_button.gd | Floating radial tool/palette control with tap-open fan, direct swipe selection using fan positions, multi-touch ownership, and hold-to-edit palette swatches. |
| scripts/ui/radial_editor_modal.gd | Radial shortcut configuration interface. |
| scripts/ui/studio_dialog.gd | Studio dialog UI. |
| tests/test_runner.gd | Main headless regression runner. |
| tests/playtest_smoke.gd | Playtest smoke checks. |
| tests/animation_playback_smoke.gd | Verifies independent looping preview, editable-canvas playback, toolbar Play state, and frame-selection behavior. |
| tests/button_visual_smoke.gd | Renders normal, hover, mouse-pressed, touch-pressed and disabled button states; audits visible buttons in the Main Menu and Asset Studio and saves visual evidence. |
| tests/touch_smoke.gd | Touch interaction smoke checks. |
| tests/radial_touch_smoke.gd | Radial-control touch smoke checks. |
| .github/workflows/godot-ci.yml | GitHub Actions validation workflow. |
| tools/colab_graphics_test.ipynb | Google Colab workflow for Godot 4.8 regression checks and Xvfb/Mesa scene captures. |
| docs/COLAB_GRAPHICS_TESTING.md | Colab setup, visual capture workflow, and rendering limitations. |
| docs/ANDROID_DEVICE_TESTING.md | Termux/Godot Android workflow, automatic device-run diagnostics, screenshots, and report limitations. |
| docs/STATE_API.md | Method-level reference for StudioState ownership, cel operations, mounted components, rendering, undo/redo, serialization, and persistence. |
| docs/ASEPRITE_DRAWING_PIPELINE.md | Aseprite source-reference map and the corresponding Dankyanz gesture, sparse-undo, dirty-view invalidation, and rendering architecture. |
| docs/WORKFLOW_REDESIGN.md | Target editor workflow and acceptance criteria. |
| ROADMAP.md | Sole source of truth for P0–P10 commitments, milestone status, and release sequencing. |
| docs/ARCHITECTURE.md | Current system ownership, serialization boundaries, and architecture constraints. |
| docs/KNOWN_ISSUES.md | Verified defects and outstanding validation gaps. |
| docs/DATA_MODEL.md | Canonical serialized asset, frame/cel, and persistence model. |
| docs/ASEPRITE_DRAWING_PIPELINE.md | Drawing gesture, sparse undo, invalidation, and rendering behavior reference. |

## Architectural responsibilities

### Main menu

scripts/main_menu.gd builds its UI using ThemeFactory over the independent `TitleMenuBackdrop` drawing control. Play opens the standalone `scenes/play_mode.tscn` sandbox, R&D / Asset Editor opens `scenes/main.tscn`, Settings persists display/audio/backdrop preferences, and Quit exits the application. `tests/main_menu_smoke.gd` covers the Play-to-Menu round trip and settings controls.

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

Run from the repository root. This sequence mirrors the test and lint checks in `.github/workflows/godot-ci.yml`; the rendered button test requires Xvfb/Mesa and a display-capable Linux environment.

```sh
python -m unittest discover -s tests -p 'test_termux_bridge.py'
python -m pip install --disable-pip-version-check gdtoolkit==4.8.0
gdlint scripts tests

godot --headless --path . --import
godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd
godot --headless --path . --script res://tests/editor_v1_fixture_smoke.gd
godot --headless --path . --script res://tests/editor_v1_legacy_fixture_smoke.gd
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/touch_smoke.gd
godot --headless --path . --script res://tests/radial_touch_smoke.gd
godot --headless --path . --script res://tests/playtest_smoke.gd
godot --headless --path . --script res://tests/animation_playback_smoke.gd
godot --headless --path . --script res://tests/timeline_smoke.gd
godot --headless --path . --script res://tests/performance_overlay_smoke.gd
godot --headless --path . --script res://tests/button_latency_smoke.gd
xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 godot --path . --display-driver x11 --audio-driver Dummy --script res://tests/button_visual_smoke.gd
godot --headless --path . --script res://tests/editor_layout_smoke.gd
godot --headless --path . --script res://tests/title_menu_smoke.gd
godot --headless --path . --script res://tests/main_menu_smoke.gd
godot --headless --path . --quit-after 300
```

GitHub Actions also runs Android debug APK export/verification and Linux desktop export/runtime smoke checks. A green CI run does not replace physical Android sensor/touch acceptance or manual desktop workflow acceptance. The workflow remains authoritative if its steps change.

## Colab graphics testing

`tools/colab_graphics_test.ipynb` clones the repository into Colab, installs Godot 4.8, runs the documented headless validation suite, then separately launches a selected scene under Xvfb/Mesa to capture rendered frames. The visual workflow is documented in `docs/COLAB_GRAPHICS_TESTING.md`. Attach its exported review bundle to the project conversation for pixel-level review; Colab does not connect to a specific ChatGPT conversation. Software rendering is a visual smoke test, not Android device certification.

## Persistence naming

Local editor state is stored at `user://dankyanz_studio.json`. The filename is intentionally independent of the internal schema version (currently 3). On startup, the editor falls back to `user://dankyanz_studio_v1.json` and `user://starforge_studio_v1.json`; after successfully loading either legacy file, it writes the data to the stable filename. JSON import also recognizes historical `starforge.*` format identifiers so older development exports remain importable.


## Responsive editor layout

The main editor switches between a horizontal canvas/inspector arrangement in landscape and a vertical arrangement in portrait. Inspector rail dimensions scale with viewport size within bounded minimum/maximum sizes, the canvas minimum size is reduced on compact devices, and toolbar button widths contract below 390 px. The frame strip and layer timeline keep their content in horizontal scroll regions so their frame-count-dependent minimum widths do not force the inspector beyond compact viewports. In compact landscape, the timeline viewport also reduces its minimum height and relies on vertical scrolling so the frame strip and inspector tabs remain visible. Floating context menus size themselves to the available viewport width and clamp their placement within screen margins. Automated layout smoke tests cover standard and compact portrait/landscape viewport sizes plus context-menu edge placement.

## Editor implementation policy

The production editor under `scripts/` and `scenes/main.tscn` is the sole supported editor implementation. The parallel Editor v2 prototype was retired because it was not integrated into the application entry flow and duplicated document, command, rendering, persistence, and test infrastructure. Its design record is preserved in `docs/archive/EDITOR_V2_RETIREMENT.md`; do not reintroduce a second editor architecture without an explicit migration plan and acceptance gate.
