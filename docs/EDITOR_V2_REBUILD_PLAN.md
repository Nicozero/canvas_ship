# Editor v2 Rebuild Plan

**Status:** Architecture decision and implementation gate  
**Date:** 2026-12-22  
**Engine:** Godot 4.8  
**Repository baseline:** `c29639c98bde75afc9e3530c102450f28b541d04`  
**Product:** Dankyanz — shmup asset editor

## Decision

Rebuild the editor architecture in parallel with the current editor. Do not restart the Godot project, discard assets, or replace the current editor until the new implementation passes the acceptance gates in this document.

This is an architectural reset, not a feature reset. Preserve proven product behavior and project compatibility; do not carry forward implementation structure merely because it exists.

The current editor remains the executable reference and migration source during development. The new editor lives in a separate `editor_v2/` area until the replacement is demonstrably complete.

## Why a rebuild is being considered

The inspected code shows a high degree of responsibility concentration:

- `scripts/main.gd` is the runtime composition root, builds most of the editor UI, routes actions, connects signals, handles layout/orientation, and coordinates view synchronization.
- `scripts/core/state.gd` owns a broad mutable model and coordinates cel storage, rendering, migration, persistence, undo/redo, and editor actions.
- `scripts/ui/pixel_canvas.gd` combines canvas rendering with drawing and pointer/gesture interaction.
- The current project already has useful service extractions (`cel_store.gd`, `asset_renderer.gd`, `project_migrator.gd`, `project_persistence.gd`, `timeline_view.gd`, and other UI modules). The rebuild should reuse their *verified behavior and tests*, not automatically copy their code.

File size alone is not the reason to rebuild. The concern is unclear ownership across UI orchestration, mutable editor state, input routing, rendering invalidation, and history. The rebuild must establish explicit contracts between these areas.

## What stays in the project

Preserve:

- Godot 4.8 project settings, renderer configuration, Android export setup, icon, and main-menu identity unless a verified defect requires a change.
- Existing artwork, palettes, templates, starter assets, and test fixtures.
- The current editor as a reference implementation until cutover.
- The current JSON import/export format and migration logic as compatibility inputs.
- The documented semantics of layers, frames, exposures/cels, shared cel content, and Make Unique.
- Mounted-component source references, instance overrides, transforms, and animation mapping.
- Undo/redo, drawing tools, symmetry, grid, onion skin, preview, and image/spritesheet export.
- The lightweight playtest sandbox as a separate consumer of authored assets.

Do not make future stage editor, story/arcade/roguelite modes, online features, community sharing, mod support, or independent component clocks prerequisites for Editor v2.

## Target module boundaries

The new implementation should have a small number of explicit layers. These are ownership boundaries, not a requirement to create a script for every bullet.

```text
editor_v2/
  application/
    editor_session.gd       # owns current document, selection, tool and session lifecycle
    editor_controller.gd    # coordinates commands and publishes view state
  domain/
    project_document.gd     # document identity, assets, settings and invariants
    asset_document.gd       # ship/component artwork and metadata
    layer_track.gd          # persistent layer identity and track properties
    frame_exposure.gd       # frame position, duration and layer-to-cel references
    cel_content.gd          # pixel payload addressed by stable ID
    mounted_instance.gd     # component reference, placement and overrides
  commands/
    editor_command.gd       # command contract and undo/redo lifecycle
    command_history.gd      # bounded history, grouping and failure handling
    drawing_commands.gd     # pixel edits and stroke transactions
    timeline_commands.gd    # frame/layer/cel operations
  services/
    project_repository.gd   # load, save, import, export and migration boundary
    asset_compositor.gd     # deterministic document-to-image rendering
    thumbnail_service.gd    # cached frame/layer/asset thumbnails
  input/
    editor_input_router.gd  # pointer, touch, mouse, keyboard and gesture arbitration
    canvas_tool_controller.gd
  views/
    editor_workspace.tscn
    canvas_view/
    timeline_view/
    inspector_view/
    asset_browser/
    animation_preview/
  tests/
    domain/
    commands/
    persistence/
    rendering/
    input/
    ui/
```

### Ownership rules

1. **Domain data is not a Control or Node.** It must not know about buttons, containers, viewport size, focus, or scene-tree paths.
2. **Views do not mutate document dictionaries directly.** User actions become commands or explicit session operations.
3. **Commands own reversible mutations.** A command either completes atomically or leaves the document unchanged. Multi-pixel strokes and batch timeline operations are one undo step.
4. **The session owns transient editor state.** Active tool, selection, playhead, zoom, pan, and temporary gesture state are not serialized as document content unless a setting is intentionally persistent.
5. **The input router owns gesture arbitration.** A pointer sequence has one owner; canvas drawing, canvas navigation, timeline scrolling, controls, and modal overlays must not independently consume the same gesture.
6. **Rendering is a read-only projection of document state.** Rendering must not mutate cel references, project data, selection, or undo history.
7. **Persistence is a boundary.** The domain model does not write files. Repository/serializer code translates between the in-memory model and versioned interchange data.
8. **Signals describe completed facts.** A command/session emits a typed change description; views refresh only the domains they depend on. Avoid broad full-tree rebuilds for ordinary edits.
9. **No hidden global editor state.** Dependencies are passed through constructors/setup methods or owned by the editor composition root.
10. **Keep modules measurable.** Add timings around expensive operations in debug builds; do not optimize by intuition.

## Data-model decisions to prove before committing

The current format uses Dictionaries and Arrays, with stable cel-content IDs and JSON persistence. The new implementation must retain stable IDs and explicit references; it must not regress to copying whole pixel maps into every frame.

Before selecting the final in-memory representation, build a small isolated prototype and compare:

- Typed custom Resources for document entities, with JSON DTO conversion at the repository boundary.
- Typed RefCounted domain objects with explicit serializer/deserializer code.

Evaluate both against Godot 4.8 parsing, duplication/reference behavior, testability, memory use for pixel maps, and migration complexity. Do not mix both models throughout the product. Record the choice and reasons in `docs/architecture/EDITOR_V2_DATA_MODEL.md` before the first production feature is built.

Regardless of representation, these invariants are mandatory:

- A layer has stable identity independent of its name or position.
- A frame is a position in an ordered sequence; a cel is an exposure at a layer/frame intersection.
- Multiple exposures may reference one cel-content ID.
- Make Unique copies the currently resolved pixel payload and changes only the selected exposure's reference.
- Removing an exposure does not remove content still referenced elsewhere.
- Orphan content is pruned only after all references are updated.
- Mounted instances reference reusable component assets by ID; placement/transform and instance overrides belong to the instance.
- Gun-to-bullet asset references remain IDs/links, not copied artwork.
- No Node, Control, Texture, or scene instance is stored as authoritative document data.

## Interaction and UI requirements

- Build the workspace from reusable scenes and Controls; containers own child layout, and anchors are used only where appropriate.
- Support Android portrait first, Android landscape, and desktop landscape. Test real viewport sizes and safe areas, not just the design resolution.
- Canvas, timeline horizontal scrolling, timeline vertical scrolling, and inspector scrolling must have explicit gesture ownership.
- Buttons must respond on touch-down where appropriate, with no tooltip delay or modal animation delaying the action.
- Every interactive control must have a visible pressed/selected/disabled state and a sufficiently large touch target.
- A modal must own input while open and return focus/input ownership correctly when dismissed.
- Avoid rebuilding controls on every state change. Reuse stable view nodes and update only changed content.
- Do not use a single oversized script to construct the whole workspace.

## Rendering and performance requirements

- Use stable document revision/change IDs to invalidate only affected render products.
- Cache composited images and thumbnails by document/asset/frame revision, dimensions, and relevant render options.
- Pixel drawing should batch edits and refresh the canvas at most once per rendered frame for a continuous stroke.
- Timeline scrolling must not regenerate every thumbnail.
- Avoid synchronous disk writes on each pixel or control change; use a debounced repository save with an explicit flush on pause/close.
- Keep caches bounded and release stale entries after document changes.
- Establish baseline timings before optimizing. Report input-to-callback, callback duration, command duration, canvas render, thumbnail generation, save duration, frame time, and memory separately.
- A low callback duration is not proof of low end-to-end input latency; the first visible feedback frame must be measured separately where possible.

## Rebuild sequence and gates

### Phase 0 — Freeze and baseline

- Tag or record the current reference commit and keep the current editor runnable.
- Inventory existing scenes, scripts, skills, tests, fixtures, and project formats.
- Capture representative reference projects: simple ship, multi-layer animation, shared cels, mounted components, instance override, mirrored/rotated instances, gun/bullet references.
- Record current behavior and known defects without silently redefining them.
- No destructive branch cleanup or mass file moves during this phase.

**Gate:** baseline documents identify what is preserved, what is broken, and which tests genuinely verify behavior.

### Phase 1 — Domain model and repository prototype

- Define document/entity IDs and invariants.
- Prototype Resource vs RefCounted representation.
- Define versioned JSON DTOs and migration from the current schema.
- Prove save/load round trips preserve pixel output, shared-cel identity, component references, and overrides.

**Gate:** data-model decision document approved by passing tests; no UI dependency in domain code.

### Phase 2 — Vertical slice

Implement one complete workflow in the new editor:

1. Create/open a document.
2. Draw pixels on a layer.
3. Add/select frames and layers.
4. Save, close, and reload.
5. Undo and redo the drawing and timeline changes.
6. Export the rendered result.

The first slice is intentionally narrow. It proves the architecture before adding every legacy feature.

**Gate:** the same fixture renders identically before and after save/reload; undo/redo returns exact prior document state; all tests pass.

### Phase 3 — Animation workflow

- Persistent layer tracks and frame columns.
- Explicit cel/exposure selection and empty-cel creation.
- Shared cels and Make Unique.
- Batch frame/layer operations and transaction-based undo.
- Onion skin, playback, exposure timing, and preview.
- Independent horizontal/vertical timeline scroll ownership.

**Gate:** acceptance tests cover the documented timeline workflows, including sharing, deletion, reordering, undo/redo, and save/reload.

### Phase 4 — Integrated shmup asset workflow

- Reusable component library and templates.
- Mounted instances with source references, transforms, and instance overrides.
- In-context editing and assembled preview.
- Gun/bullet references and existing asset interchange.
- Preserve the existing playtest sandbox as a consumer of the new document adapter.

**Gate:** reference ship fixture retains its appearance, links, transforms, and editable component behavior after migration.

### Phase 5 — Production UI and platform validation

- Complete portrait, landscape, and desktop workspace.
- Input routing and modal behavior.
- Asset browser, inspector, preview, export, and settings.
- Physical Android touch/orientation acceptance and desktop mouse/keyboard acceptance.
- Profile memory, frame time, and responsiveness on target hardware.

**Gate:** no known blocker in core editing; all acceptance workflows pass on actual target platforms. Headless CI alone is insufficient.

### Phase 6 — Cutover

- Add a versioned importer for existing project saves and exported JSON.
- Compare old and new rendered outputs for representative fixtures.
- Make the new editor the default only after migration and platform gates pass.
- Keep the old implementation available for one compatibility cycle; remove it only after all supported data has migrated and regression tests prove parity.

## Acceptance checklist

- [ ] Existing project files open without losing visible pixels or component references.
- [ ] Create, draw, save, reload, export, undo, and redo work end-to-end.
- [ ] Frame selection and cel selection remain distinct.
- [ ] Shared cel edits update all references; Make Unique preserves the image and isolates later edits.
- [ ] Frame/layer duplication, deletion, reorder, and batch operations preserve references.
- [ ] Mounted source edits and instance overrides remain separate.
- [ ] Rendering, hit testing, canvas coordinate mapping, and export agree on component transforms.
- [ ] Android portrait and landscape layouts use available space without clipping or dead regions.
- [ ] Desktop layout remains usable at common aspect ratios.
- [ ] A tap invokes its intended action without avoidable debounce, tooltip, or animation delay.
- [ ] Timeline axis scrolling does not steal canvas gestures or the other scroll axis.
- [ ] Ordinary edits update only affected views and render products.
- [ ] Tests exercise actual scene/control signal paths where feasible, not only private method calls or synthetic property checks.
- [ ] CI verifies imports, script compilation, project paths, test runner exit codes, runtime logs, and layout sizes.
- [ ] Physical-device validation is recorded separately from automated validation.

## Skill-use policy for every implementation batch

Before editing, identify and read the applicable `.agents/skills/*/SKILL.md` files. At minimum:

- GDScript changes: `godot-gdscript`.
- Scene/node structure: `godot-nodes-scenes`.
- UI layout and controls: `godot-ui-control`.
- Signal wiring: `godot-signals-groups`.
- Domain Resource representation: `godot-resources`.
- Headless regression/CI: `godot-gdscript-headless-testing`.

Follow each skill's validation steps. If a required tool/runtime is unavailable, state exactly what was and was not verified; do not describe a static inspection or synthetic smoke test as a full behavior test.

Every batch must:
1. Read the exact current source and tests before editing.
2. Make a coherent, reviewable change.
3. Add or update behavior tests and code documentation.
4. Run the available checks and inspect their logs/results.
5. Update architecture docs when ownership or invariants change.
6. Record remaining hardware/manual validation explicitly.

## Progress update — 2026-12-22

- Added the Editor v2 architecture and staged rebuild plan.
- Added the reference behavior/test matrix and committed three deterministic JSON fixtures: minimal animation, layered animation, and shared exposures. CI regenerates them from the current state API, compares exact JSON, imports each fixture, and verifies frame render parity.
- Added and ran the Resource-vs-RefCounted prototype in Godot 4.8 CI. Both candidates passed nested-copy and JSON DTO round-trip checks; the current provisional choice is RefCounted for mutable document/session entities.
- The full configured CI suite passed on commit `c8d9acdf0dcccda47276fcf95f38ebe856c5a0e8`: 432 regression assertions plus all configured smoke tests. The model probe reported zero failures. This is headless evidence only.

## Progress update — Phase 0 complete

- Existing current-format fixtures cover minimal animation, multiple layers, and shared exposures. Their verifier compares deterministic JSON, rendered pixels, and full disk save/reload results.
- Added legacy asset and bundle fixtures for forward-linked frames, cyclic-link recovery, and mounted component assembly.
- The fixture suite exposed and fixed a real import defect: legacy v3 asset import retained the destination asset's cel store. The import path now clears that stale store before rebuilding shared content from legacy links.
- Godot 4.8 CI passed after the fix: all six fixtures, 432 regression assertions, compile checks, and configured smoke tests passed.
- Updated the reference matrix with the actual compatibility coverage and its evidence limits.

## Progress update — Editor v2 workspace shell

- Added the isolated responsive workspace with stable frame/layer/tool selection, undo/redo controls, and a composited canvas preview.
- Workspace smoke coverage exercises portrait and landscape layouts, action wiring, focus, and command availability.
- The production editor remains the executable reference; no main-menu cutover has occurred.

## Progress update — Canvas drawing input batch

- Added a dedicated canvas input controller for left-mouse and single-touch drawing/erase gestures.
- Canvas coordinates account for the TextureRect aspect-fit letterboxing; pointer movement is interpolated so fast drags do not leave gaps.
- A completed gesture is one PixelStrokeCommand, preserving atomic undo/redo. The gesture snapshots its target document/frame/layer and respects locked layers and the session gesture owner.
- Exposed input callback and command execution durations for diagnostics. These are software timings, not a measurement of photons-to-screen latency; actual device presentation latency still requires physical-device capture.
- Added a headless smoke test that emits through the real canvas gui_input signal at portrait and landscape sizes, verifies mouse interpolation, touch erase, undo/redo, and timing fields.
- CI now runs the canvas input smoke test after workspace validation.

## Progress update — mounted-component inspector

- Added a stable-ID mounted-instance list and inspector for ship-local X/Y placement.
- The inspector distinguishes shared-library assets from per-instance overrides and exposes Make Unique / Use Shared.
- Placement and override changes are reversible commands. Command history now retains each command's exact AssetDocument or ProjectDocument target; redo truncation and history trimming keep the command/target arrays synchronized.
- The mounted-instance workspace renders through the project compositor, so per-instance artwork overrides appear in the ship preview.
- Added a dedicated headless acceptance test for selection, coordinates, mixed-target undo/redo, history trimming, redo-branch truncation, source isolation, and project save/reload.
- Godot 4.8 workflow run #1410 passed, including the new mounted-component inspector test and the full existing regression/smoke suite.
- Physical Android interaction and visual acceptance remain outstanding.

## Immediate next task

The canvas input batch passed the full Godot 4.8 workflow (run #815): import, all-script compilation, workspace and canvas-input smoke tests, persistence/compositor/command tests, legacy fixtures, regression tests, touch tests, responsive layout, and main-scene smoke all succeeded.

## Progress update — Gesture safety and render timing

- Added global pointer-release handling so a stroke can finish when the pointer leaves the canvas before release.
- Canceled touch gestures discard pending edits and release the session gesture owner; pointer-downs outside the rendered artwork are rejected without leaving a stuck gesture.
- Added pointer-down-to-RenderingServer.frame_post_draw timing after the refreshed canvas is submitted for a completed render frame. Headless CI captures the gesture start and verifies that the measurement is pending or completed; the headless renderer does not emit a completed draw callback, so actual frame-completion timing remains a desktop/device validation item. This metric is a renderer completion proxy, not physical display scan-out or Android presentation latency.
- Extended the canvas input smoke test for canceled/out-of-bounds gestures, global release handling, and headless-aware frame-timing state.

The gesture-safety and render-timing batch passed the full Godot 4.8 workflow (run #837), including the canvas input smoke at portrait and landscape sizes. CI confirms gesture cancellation, out-of-bounds rejection, global release routing, and timing instrumentation state. The dummy headless renderer leaves the post-draw measurement pending as expected; no physical presentation-latency claim is made.

## Immediate next task

The workspace timeline batch passed the complete Godot 4.8 workflow (run #857). The new Add Frame and Add Layer controls execute the existing reversible commands; undo/redo restore valid frame/layer selection; save/reload through ProjectRepository preserves original shared-cel references and newly created cel IDs.

## Progress update — Workspace timeline actions

- Added touch-sized Add Frame and Add Layer controls to the isolated workspace.
- New frames receive unique empty cel IDs per layer; new layers receive unique empty cels per frame.
- The workspace selects newly created IDs and refreshes only through the session change path, avoiding duplicate canvas recomposition.
- Undo/redo now reconcile selection when a timeline command removes the currently selected frame or layer.
- Added portrait workspace smoke coverage for button signal routing, add/select, undo/redo, project validation, and ProjectRepository save/reload parity for shared and independent cel identities.

## Immediate next task

The workspace export batch passed the complete Godot 4.8 workflow (run #865). The selected-frame export smoke verified the PNG can be loaded, preserves the document dimensions, and has pixel data identical to AssetCompositor output.

## Progress update — Selected-frame export

- Added a touch-sized Export control to the workspace header.
- Export uses AssetCompositor, the same renderer used for the live canvas preview, avoiding visual parity drift between preview and output.
- Supports a deterministic default path under user://editor_v2_exports and an explicit caller-supplied path; directory creation and export errors are handled.
- Added a smoke test that selects a non-default frame, presses the real Export button, reloads the PNG, and compares dimensions and pixel bytes against the compositor result.

## Immediate next task

The project persistence and export batch passed the full Godot 4.8 workflow (run #876). The Save/Open menu test verified project replacement, stable shared-cel identity, and history clearing; the export and timeline round-trip tests also passed in the same run.

## Progress update — Workspace project persistence

- Added a compact File menu with Save Project and Open Project actions.
- ProjectRepository, ProjectDtoAdapter, and the legacy asset normalizer are injected into the workspace; the view does not instantiate or own legacy normalization state.
- Open Project binds a fresh project graph, resets transient session selection, and clears command history to prevent stale commands targeting replaced documents.
- The default workspace project path is user://projects/dankyanz_project.json; explicit-path save/load methods remain available for app composition and tests.
- Added a smoke test that saves through the actual File menu, mutates the live graph, opens the saved project, verifies stable shared-cel IDs, and confirms undo history is empty.

## Immediate next task

The Fill/Pick batch passed the full Godot 4.8 workflow (run #898). Four-connected fill, linked exposure updates, Make Unique isolation, color picking, selected-color brush drawing, and the pre-existing session/tool contract all pass.

## Progress update — Fill, Pick, and active color

- Added a reversible four-connected PixelFillCommand using packed linear-index queues and visited storage to keep allocations bounded.
- Fill operates on the active layer exposure only; shared exposures update together by stable cel identity, while Make Unique isolates them.
- Pick samples the visible composited frame, updates transient EditorSession.active_color, and synchronizes the toolbar ColorPickerButton.
- Brush strokes now use the active session color instead of a hard-coded white value.
- Added command-level coverage for fill bounds, no-op fills, undo/redo, shared-cel propagation, and post-Make-Unique isolation; canvas smoke verifies Pick/Brush/Fill through gui_input.
- Preserved the extensible EditorSession.set_tool contract; tools not yet implemented by the canvas router remain selectable by the session but are not exposed in the current toolbar.

## Immediate next task

The Make Unique batch passed the full Godot 4.8 workflow (run #917), including all Editor v2, legacy regression, touch, responsive-layout, and main-scene smoke gates.

## Progress update — Make Unique

- Added AssetDocument APIs to count cel references and restore an exposure's cel ID while pruning only orphaned payloads.
- Added MakeCelUniqueCommand; it snapshots the original ID only after a successful detach, restores it on undo, and recreates the same new ID on redo.
- Added a touch-sized Unique control beside the layer controls. It is enabled only when the selected frame/layer cel is shared.
- Added an end-to-end smoke test that invokes the real button, fills the detached exposure, verifies linked artwork remains unchanged, checks orphan cleanup, and confirms undo/redo preserve stable IDs.

## Immediate next task

The layer visibility/lock batch passed the full Godot 4.8 workflow (run #924), including all Editor v2, legacy regression, touch, responsive-layout, and main-scene smoke gates.

## Progress update — Layer visibility and lock

- Added validated AssetDocument accessors and reversible SetLayerFlagCommand for visibility and lock state.
- Each layer row now has touch-sized visibility and lock controls; their pressed state is synchronized after edits and undo/redo.
- Visibility changes recompose the canvas; lock changes update controls without forcing a pixel recomposition.
- Brush and Fill reject hidden or locked layers; Pick remains available and samples the visible composite.
- Added smoke coverage for compositor visibility, stable cel references, undo/redo, edit blocking, and color picking while locked.

## Immediate next task

The frame/layer structure batch passed the complete Godot 4.8 workflow (run #957), including every Editor v2 smoke test, legacy regression, touch, responsive-layout, and main-scene gate.

## Progress update — Timeline reorder and removal

- Added stable-ID frame and layer index lookup plus move operations that preserve all cel references.
- Added reversible MoveFrameCommand and MoveLayerCommand actions exposed through per-item timeline menus.
- Added reversible RemoveFrameCommand and RemoveLayerCommand with snapshots of frame/layer DTOs and affected cel payloads.
- Restore paths reuse existing shared payload objects and recreate only payloads pruned as orphans; empty cel payloads are supported.
- Undo/redo reconciles the active frame/layer after removal and refreshes the compositor once.
- Added smoke coverage for frame/layer reordering, removal, shared-cel preservation, orphan cleanup, restoration, and preventing removal of the final frame/layer.

## Immediate next task

The frame duplication/duration batch passed the full Godot 4.8 workflow (run #985), including the entire legacy regression suite and all Editor v2 gates.

## Progress update — Frame duplication and duration

- Added `FrameExposure.set_duration_ticks` and AssetDocument duration accessors with a supported 1–24 tick range.
- Added reversible SetFrameDurationCommand and a compact timeline SpinBox that follows the selected stable frame ID.
- Added DuplicateFrameCommand and a per-frame Duplicate action; duplicates preserve duration and initially share the source cel IDs.
- The new duplicate is selected immediately and can be detached with Make Unique; undo/redo preserves duplicate and detached-cel IDs.
- Added DTO round-trip coverage for duration and linked/detached cel identity.

## Immediate next task

The animation preview batch passed the full Godot 4.8 workflow (run #1027), including all Editor v2 tests, legacy regressions, touch, responsive layout, and main-scene smoke gates.

## Progress update — Animation playback and onion skin

- Added transient session state for playback and onion-skin enablement; project replacement resets both.
- Added a Play/Pause control that advances by each frame's duration ticks at the asset FPS and loops without creating history commands.
- Cached the total animation cycle duration and per-frame preview textures to avoid repeated composition during playback.
- Added previous/next onion-skin textures with low-opacity red/blue tints; these remain separate from the current frame and are never included in PNG export.
- Playback stops on manual frame/layer selection, tool/color changes, canvas interaction, structural edits, duration edits, and undo/redo.
- Fixed a playback interruption caused by programmatic duration SpinBox updates and verified canvas pointer input stops playback.
- Added deterministic tests for duration timing, looping, cache reuse, onion opacity, export parity, and project replacement.

## Immediate next task

The transformed canvas viewport batch passed the full Godot 4.8 workflow (run #1073), including the legacy regression suite, mouse/touch drawing, responsive layout, and main-scene smoke.

## Progress update — Canvas zoom, pan, and pixel grid

- Replaced the centered TextureRect input surface with a clipped Control viewport and separately managed image/overlay textures.
- Added nearest-neighbor zoom from 25% to 1600%, zoom buttons, Fit, and pointer-anchored mouse-wheel zoom.
- Added middle-button panning and a touch-friendly Hand tool; pan gestures do not create document history.
- Updated pointer-to-pixel mapping to use the exact same aspect-fit, zoom, and pan transform as rendering.
- Added an optional pixel grid that appears only when the displayed pixel scale reaches eight screen pixels.
- Kept onion-skin overlays aligned with the current image transform and preserved compositor-only PNG export.
- Added smoke coverage for transform parity, transformed drawing/picking, mouse/touch pan, wheel-anchor stability, grid thresholds, and Fit reset.

## Immediate next task

The keyboard shortcut batch passed the full Godot 4.8 workflow (run #1094), including all Editor v2 tests, legacy regressions, touch gestures, responsive layout, and main-scene smoke.

## Progress update — Keyboard shortcuts and focus

- Added command/control undo and redo (`Ctrl/Cmd+Z`, `Ctrl/Cmd+Shift+Z`, `Ctrl/Cmd+Y`).
- Added B/E/F/I/H tool selection, left/right frame stepping, Space playback toggle, equals/keypad-plus and minus/keypad-minus zoom, 0 Fit, G grid, and O onion-skin toggles.
- Routed shortcuts through existing EditorSession, CommandHistory, and workspace actions; manual frame stepping stops playback.
- Used Godot's shortcut input stage so GUI controls get first refusal, with an explicit LineEdit/TextEdit/SpinBox focus guard.
- Made the duration SpinBox keyboard-focusable and added tests for command history, navigation, preview controls, focus protection, and key-repeat suppression.

## Progress update — Editor v2 layer inspector

- Added stable-ID AssetDocument accessors and reversible SetLayerPropertyCommand for layer name, opacity, and blend mode.
- Added inspector controls synchronized to the selected layer. Name editing captures the layer ID on focus so selection changes cannot redirect a pending rename.
- Name-only changes update metadata without recomposing the canvas; opacity and blend changes invalidate rendered frame textures.
- Validated non-empty names up to 48 characters, finite/clamped opacity, and the supported normal/multiply/screen/add blend modes.
- Smoke coverage now checks focus/selection changes, undo/redo, RGBA8 compositor output, asset DTO round-trip, and full project repository save/reload.
- Added the layer-inspector smoke to CI. Godot 4.8 workflow run #1214 passed, including all Editor v2 tests, 471 legacy regression tests, responsive layout, and main-scene smoke.

## Progress update — compact Editor v2 workspace

- Added a single vertical scroll region around the side inspector so layer rows and property controls no longer force the canvas below the viewport.
- Compact portrait layouts keep the canvas and inspector stacked; the inspector becomes vertically scrollable instead of imposing its full content height.
- Compact landscape layouts hide the separate header, move header and timeline actions into the horizontally scrollable toolbar, and retain the frame strip.
- Responsive breakpoints use the actual viewport rectangle rather than the workspace Control's potentially overflowed size.
- Preserved 44 px touch targets and verified panel bounds at 360×640, 320×568, 640×360, and 568×320, plus the existing 720×1280 and 1280×720 sizes.
- Full Godot 4.8 workflow run #1239 passed: all Editor v2 checks, 471 regression tests, touch/multitouch, performance and input-latency smoke tests, responsive production layout, and main-scene smoke.

## Immediate next task

## Progress update — mounted-component transforms and animation mapping

- Added quarter-turn rotation, mirror-pair placement, front/behind draw order, Follow/Hold/Reverse animation mapping, and signed frame offsets to the Editor v2 mounted-component inspector.
- Added typed AssetDocument accessors and reversible transform/playback commands; all edits use the command-target history introduced with the inspector.
- Reused ProjectCompositor's existing rotation, mirror-pair, z-order, and frame-mapping behavior rather than creating a parallel rendering path.
- Added headless checks for the mirrored counterpart and original instance, front/behind pixel composition, Follow/Hold/Reverse frame selection, undo/redo, and persistence of all transform/playback settings.
- Preserved 44 px touch targets and avoided new tooltip dependencies.
- Godot 4.8 workflow run #1440 passed, including the mounted-component inspector test, all Editor v2 checks, regression tests, touch smoke tests, responsive layout, and main-scene startup.
- Physical Android touch, popup interaction, and rendering performance remain unverified.

## Immediate next task

## Progress update — full reference ship and export round-trips

- Added `tests/fixtures/editor_v2/reference_ship.json` with three ship exposures, shared hull cels, three ship layers, two mounted guns, a thruster, an accessory, an instance-local gun override, and two linked animated bullet assets.
- Added `tests/editor_v2_reference_ship_smoke.gd` and a dedicated CI step. It verifies Editor v2 graph validation and repository save/reload, production StudioState import/export, Editor v2/production compositor pixel parity, per-frame PNG round-trips, spritesheet PNG round-trip, animation metadata, and production JSON re-import.
- Fixed the project bundle contract: Editor v2 now emits the production `dankyanz.bundle.v2` format marker alongside schema version 3; the adapter also accepts production exports that contain the format marker but omit the internal version.
- Extended the project graph smoke test to prove Editor v2 → production State → Editor v2 round-trip and rendered-pixel parity.
- Godot 4.8 workflow run #1458 passed, including the reference ship, project graph, Editor v2, legacy regression, touch, responsive layout, and main-scene checks.
- Physical Android export/install, sensor, safe-area, and touch acceptance remain outstanding.

## Immediate next task

## Progress update — automated Android debug export

- Added the Godot 4.8 **Android Debug** export preset, ARM64-only for the first alpha test matrix, with provisional package ID `com.nicozero.dankyanz` and version `0.1.0-alpha`.
- Enabled ETC2/ASTC texture import after the first real export attempt exposed Godot's Android export requirement.
- Added a reproducible CI toolchain: Java 17, SHA-256-pinned Android command-line tools, API 36/build-tools 36.1.0, NDK 29.0.14206865, CMake 3.22.1, and matching Godot 4.8 export templates.
- CI creates an ephemeral debug keystore, exports the APK, verifies package/version/signature/ARM64 payload, and uploads the `dankyanz-android-debug` artifact.
- Workflow run #1498 passed the full Godot/lint suite and Android export verification. The APK artifact is 28 MB and expires after seven days. It is debug-signed, not a store-release build.
- Added `docs/development/ANDROID_DEVICE_QA.md` with the narrow-phone, standard-phone, and desktop landscape acceptance matrix.
- Physical-device touch, sensor, safe-area, orientation, save/reload, and dense-playtest checks remain unverified.

## Immediate next task

Run the physical-device acceptance matrix in `docs/development/ANDROID_DEVICE_QA.md` on a narrow Android phone and a standard Android phone, plus a desktop landscape viewport. Fix every reproducible blocker, then package the first `v0.1.0-alpha` desktop archive and Android APK. Do not start directional animation or weapon-authoring expansion until this device-tested alpha gate is complete.

