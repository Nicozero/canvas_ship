# Editor Workflow Redesign

Status: active implementation specification for the Godot 4.8 editor.
Product name: DANKYANZ.
Scope: timeline-first shmup asset creation and animation workflow. The editor remains the immediate priority; the playtest sandbox is a validation tool, not a commitment to build the full game now.

## Product direction

DANKYANZ is an Aseprite-inspired pixel-art animation editor specialized for shoot-'em-up assets and assembled ships. The reference workflow is direct pixel editing with persistent layers, a frame timeline, cels, and fast animation iteration. DANKYANZ extends that foundation with reusable guns, bullets, thrusters, accessories, effects, attachment instances, and assembled-ship preview.

The redesign changes how assets are authored and assembled; it must not discard the shmup-specific capabilities already present.

## Source of truth and planning boundaries

- This document defines the detailed editor workflow, invariants, implementation order, and acceptance criteria.
- `ROADMAP.md` owns the larger product phases and future gameplay/community directions.
- `docs/CODEBASE.md` is the code-navigation guide.
- `docs/DATA_MODEL.md` documents the current state and serialization model.
- Inspect the current source and tests before changing behavior. Update these documents when implementation changes make them inaccurate.
- Maintain one production editor implementation. The production workspace in `scenes/main.tscn` is authoritative; experimental editor replacements must not become parallel long-lived implementations. Require a complete workflow migration and acceptance gate before any future cutover.

Do not create a new branch for every small task. Inspect the current branch and open work first; group related changes into coherent batches. Keep unrelated prototypes and fixes separate, and merge/review completed work before starting another overlapping implementation.

## Current implementation baseline

The repository currently has these foundations:

- [x] Godot 4.8 project with DANKYANZ main menu and Asset Studio entry flow.
- [x] Generic layers and a layer-by-frame timeline.
- [x] Stable cel-content resources in `cel_contents`, referenced by per-frame/layer cel IDs; legacy frame-link data migrates to this model.
- [x] Shared-cel linking, Make Unique, clear/remove behavior, and reference-aware cleanup.
- [x] Frame/layer operations preserve cel references through duplication, reorder, deletion, undo/redo, resize, and JSON round trips.
- [x] Layer visibility, locking, opacity, and Normal/Multiply/Screen/Add blend modes with compositing and merge safety.
- [x] Timeline frame/cel selection separation, shared-cel indicators, cel actions, selection auto-scroll, and larger touch targets.
- [x] Mounted component tracks, direct canvas selection, in-context pixel editing, shared-source editing, instance overrides, transforms, onion-skin mapping, and baking.
- [x] Per-instance Follow, Hold, and Reverse component animation mapping with frame offsets.
- [x] Loop, Once, and Ping-Pong editor playback; onion-skin ranges and opacity fading.
- [x] Batch frame sequence reverse and duplicate operations.
- [x] Reusable libraries for guns, bullets, thrusters, accessories, and effects; gun-to-bullet references.
- [x] Template cloning, custom asset duplication, live library search, and usage protection for referenced assets.
- [x] Ship assembly preview, JSON persistence/import/export, PNG/spritesheet export, undo/redo, and playtest sandbox.
- [x] Optional accelerometer-based tilt steering in the playtest sandbox, with neutral-position calibration and touch/keyboard alternatives.
- [x] Stage 01 scripted playtest encounter with formations, a multi-phase boss, projectile-driven defeat, and a Stage Clear state.

The Stage 01 encounter is currently a deterministic sandbox scenario in the playtest overlay. It is not yet a general stage-data system, full gameplay runtime, or Stage Editor.

## Remaining editor work

These are the active gaps; completed foundations above must not be re-added as duplicate tasks.

1. Validate timeline and canvas workflows on physical Android devices and desktop, including real touch input, scrolling, orientation changes, and small-screen usability.
2. Finish timeline interaction details where playtesting reveals friction: contextual cel operations, clear selection feedback, predictable empty-cel creation, and safe batch operations.
3. Improve animation authoring beyond frame-level operations: clip/state organization, exposure timing, preview controls, and a clear workflow for component animation synchronization.
4. Decide and implement independent time-based component animation only after defining how component clips relate to ship-frame exposures and playback speed. Current Follow/Hold/Reverse plus offsets are the implemented baseline, not independent clocks.
5. Improve asset browser organization, asset detail/metadata editing, template discovery, and export workflows.
6. Complete a reference ship project that exercises multiple layers, shared cels, animated attachments, mirrored/rotated instances, and save/reload/export.

## Main menu and application entry flow

The main menu has three primary destinations:

- **Play:** launches the existing Playtest Sandbox through a standalone scene. It loads the saved ship/project state but does not construct the Asset Studio workspace. This is a sandbox entry, not a claim that the complete game runtime is implemented.
- **R&D (Editor):** opens the production Asset Studio scene.
- **Settings:** opens application settings. The initial settings implementation persists fullscreen mode and master audio volume.

The editor scene is preloaded through Godot's threaded ResourceLoader while the menu remains responsive. The editor displays its own loading overlay before constructing/loading the project state, then initializes the frame strip, timeline, inspector, and canvas in separate process-frame stages. This makes startup feedback immediate and prevents one large first-refresh operation from monopolizing the first visible editor frame. The loading overlay is not a substitute for measuring and optimizing any remaining synchronous project-deserialization cost.

## Core workspace workflow

Use one integrated workspace containing:

- **Canvas:** assembled asset preview and direct pixel editing.
- **Timeline:** persistent layer rows and frame columns, with a cel at each populated layer/frame intersection.
- **Inspector:** properties for the current selection (layer, cel, mounted component, slot, or asset).
- **Asset browser:** reusable assets and templates.
- **Animation preview:** playback, frame rate, playback mode, and onion-skin controls.

Portrait/mobile and landscape/desktop layouts must both remain usable. The timeline needs independent horizontal frame scrolling and vertical layer scrolling. Scrolling one axis must not unexpectedly move or steal input from the other.

## Timeline, layers, frames, and cels

Keep these concepts distinct:

- **Layer:** persistent track with identity and track-level properties.
- **Frame:** position in an animation sequence and the playhead location.
- **Cel/exposure:** the content reference at one layer/frame intersection.
- **Cel content:** pixel payload that one or more cels may reference.

Required behavior:

- Selecting a frame moves the playhead. Selecting a cel changes the editing target. Do not overload one action to mean both.
- Selecting an empty layer/frame intersection creates or activates a blank cel ready for drawing.
- Independent cels own independent pixel content. Shared cels reference the same content ID; editing shared content updates every reference.
- Make Unique detaches only the selected exposure by copying its currently resolved pixels. It must never clear or visually alter the image.
- Clearing/removing an exposure removes only that frame's reference. Shared content remains while any reference uses it.
- Frame duplication, layer duplication, copy/paste, and batch operations must make sharing behavior explicit and predictable.
- Layer visibility, locking, opacity, blend mode, and ordering belong to the layer track, not to a frame selection.
- Frame/layer deletion and reordering must preserve remaining references and prune content only after its final reference is removed.
- Legacy projects migrate to stable cel-content IDs without changing rendered pixels.
- Selection and navigation must keep the active frame/cel visible without fighting manual scrolling.

## Canvas and preview playback

Playback follows Aseprite's separation between the main sprite editor and its Preview Window:

- The main Play/Pause controls advance the actual editable canvas playhead and frame selection. The frame-strip play control is an equivalent canvas playback control.
- Canvas playback obeys the selected Loop, Once, or Ping-Pong mode. Manually selecting a frame stops canvas playback at that frame.
- The floating live preview has an independent playhead and clock. While visible, it loops continuously and does not start, stop, or rewind when canvas playback or frame selection changes.
- The preview uses the previewed asset's own FPS and per-frame exposure durations. When editing a mounted component, it previews the assembled ship using the ship's frames and timing rather than the component's timing.
- The preview's sync control is the explicit operation that aligns its playhead with the current canvas frame (or the ship frame while editing a mounted component).
- Hiding the preview pauses its background work; reopening it resumes from its own playhead. Collapsing its image does not couple it to canvas playback.

The Playtest Sandbox remains a separate gameplay test tool and is opened from the Studio menu, not from the animation Play button.

## Component and ship editing

Keep three separate entities:

1. **Component asset:** reusable artwork, layers, animation, and component metadata.
2. **Ship design:** hull, attachment-slot definitions, and mounted instances.
3. **Mounted instance:** a reference to a component asset plus placement and optional instance-specific overrides.

Current implemented behavior:

- [x] Select a mounted component and choose shared-source editing or Make Unique / edit instance.
- [x] Keep the assembled ship visible while editing a mounted component.
- [x] Store instance-specific artwork as an override without mutating the shared library asset.
- [x] Preserve the selected mounted instance when returning to ship editing.
- [x] Show mounted components as attachment tracks in the ship timeline.
- [x] Select mounted instances on the canvas, including mirrored copies, with transform-aware outlines and anchors.
- [x] Move, mirror, and rotate instances in quarter-turn increments without changing source artwork.
- [x] Keep rendering, hit testing, pixel coordinate mapping, onion skin, and baking consistent with instance transforms.
- [x] Support Follow, Hold, and Reverse component-frame mapping with offsets.
- [ ] Improve the inspector and timeline presentation so the active instance, source asset, override state, and animation mapping are always unambiguous.
- [ ] Specify and test how component clips/exposures should behave when the ship's frame count or timing changes before adding independent component playback clocks.

Slot definitions must remain separate from component artwork. Do not make flattening component pixels into hull artwork the normal attachment workflow.

## Component library and templates

Asset categories include ships, guns, bullets, thrusters, accessories, and effects.

- A **template** is a starter configuration. Use Template creates a separate editable custom asset.
- An **asset** is reusable artwork and metadata.
- A **mounted instance** is a reference to an asset placed on a ship.
- Blank creates a new empty asset. Duplicate creates a separate editable copy.
- Guns reference reusable bullet assets; they do not embed duplicate bullet artwork.
- Bullets own their visual artwork and animation. Future gameplay properties may be stored separately from combat behavior.
- Deletion must be blocked or clearly explained while an asset is referenced by placements or gun links.

Remaining library work is usability and organization, not rebuilding the existing asset-reference model.

## Animation authoring direction

The immediate animation model remains frame/cel based. Improve it incrementally rather than introducing a second competing animation system.

### Current capabilities

- [x] Frame-by-frame animation and FPS control.
- [x] Loop, Once, and Ping-Pong playback.
- [x] Onion skin with configurable previous/next ranges and distance-faded opacity.
- [x] Batch reverse and full-sequence duplication.
- [x] Follow, Hold, and Reverse mapping for mounted component animation.
- [x] Export of frame exposures, shared cel identities, and mounted component transform/playback metadata.

### Directional ship animation — planned

Support three ship movement states: Idle, Moving Left, and Moving Right.

- **Mirrored mode:** author one horizontal direction and generate the opposite direction through horizontal mirroring.
- **Independent mode:** author left and right animations separately for asymmetric designs.
- Preview generated directions and allow an explicit conversion to independently editable artwork when refinement is needed.
- Define per-layer and per-component mirror rules. Weapons, asymmetric effects, text/markings, and other directional artwork may need to opt out or define custom behavior.
- Apply direction consistently to the assembled ship and mounted components.
- Keep diagonal directions, rotation, and interpolation out of the first implementation unless playtesting demonstrates a clear need.

Do not silently mirror content that has an intentional orientation or gameplay meaning.

## Preserved shmup-specific capabilities

The redesign must retain:

- Ship, gun, bullet, thruster, accessory, and FX asset profiles/libraries.
- Attachment slots, mount points, component placement, ordering, visibility, mirroring, and rotation.
- Gun-to-bullet references and per-instance bullet overrides.
- Assembled-ship preview and the lightweight playtest sandbox.
- Palette, drawing tools, symmetry, grid, onion skin, animation playback, undo/redo.
- JSON import/export, PNG/spritesheet export, and reusable templates.
- Android-first portrait workflow and desktop/landscape usability.
- Optional accelerometer-based tilt steering in playtest, without making motion-sensor input required for normal editor navigation.

## Implementation order

Work in coherent batches. Each batch should change the real product code, add relevant regression coverage, update documentation, and run the available validation before moving on.

### Batch A — Validate and stabilize the current editor

- [x] Run Godot 4.8 headless import and the full regression runner.
- [x] Run the touch and playtest smoke suites.
- [ ] Test physical Android and desktop workflows; record device-specific issues rather than assuming code-level dimensions guarantee usability.
- [ ] Exercise draw, select, scroll, share, Make Unique, clear, reorder, duplicate, delete, undo/redo, and save/reload as complete workflows.
- [x] Fix only verified issues found in these passes.

### Batch B — Finish timeline interaction

- [x] Audit frame, layer, and cel selection states and visual feedback.
- [x] Review contextual actions and empty/populated/shared cel behavior.
- [ ] Verify independent horizontal/vertical scrolling and selection auto-scroll under touch and mouse input.
- [ ] Verify all destructive operations respect layer locks and shared-content references.
- [ ] Add end-to-end tests for common timeline workflows, not only isolated state helpers.


**Progress note — 2026-12-22**

- Headless Godot 4.8 import, GDScript compilation, regression tests, canvas/radial touch smoke, Playtest smoke, main-scene smoke, and timeline integration smoke are passing in CI.
- The timeline integration smoke exercises shared-cel frame selection, active markers, shared borders, and thumbnail refresh across linked frames. State regression tests also cover frame clipboard paste, independent cel content, exposure timing, and undo.
- Timeline presentation is extracted into `scripts/ui/timeline_view.gd`; `main.gd` routes editor actions through callbacks.
- Frame-strip and inspector controls are reused when their visible data is unchanged. Canvas composite/onion refreshes use render signatures, with explicit invalidation for in-place pixel changes.
- Brush interpolation and committed shape stamping avoid intermediate point arrays; preview geometry still uses point arrays.
- Physical Android/desktop acceptance, complete manual workflows, independent scroll ergonomics, and broader destructive-operation end-to-end coverage remain outstanding.

### Batch C — Animation authoring and directional movement

- [ ] Define clip/exposure timing semantics using the existing frame/cel model.
- [ ] Improve animation preview and component synchronization controls.
- [ ] Implement Idle/Left/Right ship states.
- [ ] Implement mirrored and independent directional modes.
- [ ] Add per-layer/component mirroring rules and tests for asymmetric attachments.
- [ ] Verify playback, onion skin, save/reload, and export for each mode.

### Batch D — Component and asset workflow polish

- [ ] Make source asset versus instance override state unmistakable in the UI.
- [ ] Improve mounted-component animation mapping controls.
- [ ] Improve library organization, asset details, template browsing, and export flow.
- [ ] Verify referenced assets cannot be accidentally removed or silently replaced.
- [ ] Complete the reference ship project.

### Batch E — Editor release readiness

- [ ] Remove obsolete UI paths only after their replacements are proven.
- [ ] Run all headless tests and CI.
- [ ] Validate import/export compatibility and migration using representative older project files.
- [ ] Perform portrait Android and landscape desktop acceptance passes.
- [ ] Update README, codebase guide, data model, and roadmap only where implementation changed their claims.

## Future work outside the active editor scope

The editor data model should leave room for these ideas without implementing their gameplay behavior now:

- Editable bullet properties and custom bullet animation.
- Player ship transformation through player-saved designs at level-up, with an attachment-cost budget for each progression stage.
- Stage editor, enemy placement, formations, wave timing, boss encounters, and stage events.
- Arcade, story, and roguelite modes.
- Online functionality, player profiles, community-shared ship designs and stages, and mod support.

The Stage 01 playtest scenario is a useful prototype and regression target, but it does not mean the general gameplay runtime or Stage Editor phase is complete.

## Acceptance criteria

- A layer can contain different cels across frames without a source-frame-picking workflow.
- Shared pixel content updates every reference; Make Unique preserves the image and isolates subsequent edits.
- Frame navigation never unexpectedly changes cel sharing or editing state.
- Existing projects retain their visible appearance after migration.
- Mounted components can be selected and edited in context without flattening them into hull pixels.
- Shared-source edits and instance-only overrides are explicit and reversible.
- Animation playback and exported metadata agree about exposures, timing, and component mapping.
- Directional mirrored mode handles asymmetric layers/components through explicit rules; independent mode permits different left/right artwork.
- Guns continue to reference reusable bullet assets.
- The complete editor workflow works on target Android and desktop layouts.
- Tests cover state, rendering, persistence, and real editing flows.

## Design constraints

- Inspect the relevant source and tests before changing behavior; do not infer implementation from labels or old documentation.
- Keep canonical data behavior in the state model, UI composition in the editor orchestrator, and interaction logic in the relevant UI module.
- Do not conflate frame exposure, cel identity, and shared pixel content.
- Do not conflate templates, reusable component assets, and mounted instances.
- Do not copy component pixels into the ship as the normal attachment workflow.
- Preserve user projects through explicit migration and regression tests.
- Do not implement future gameplay systems merely to make the editor data model extensible.
- Prefer a small number of coherent, reviewed branches over many overlapping task branches.
