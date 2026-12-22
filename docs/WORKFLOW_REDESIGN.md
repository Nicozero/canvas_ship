# Editor Workflow Redesign

Status: working specification, based on the current Godot 4.8 implementation and the agreed product direction.
Scope: editor architecture and workflow. Gameplay progression and combat systems are explicitly deferred.

## Product direction

Canvas Ship is an Aseprite-inspired pixel-art animation editor and shmup asset studio. Aseprite is the reference for direct pixel editing, layers, frame timelines, cels, and animation iteration. Canvas Ship remains specialized for building reusable shmup assets and assembled ships.

The redesign changes the editing workflow; it does not remove the project's specialized capabilities.

## Current implementation baseline

The current project contains:
- Generic pixel layers, a layer-by-frame timeline, frame exposure ticks, onion skin, playback, and frame operations.
- Stable cel content resources in `cel_contents`, referenced by per-frame/layer cel IDs; legacy frame-link projects migrate automatically.
- Reusable libraries for guns, thrusters, accessories, bullets, and effects.
- Ship `placed_slots` with position, mirroring, quarter-turn rotation, visibility, drawing order, and component animation mapping.
- Direct mounted-component selection and in-canvas editing with instance overrides, rotated coordinate mapping, onion skin, and baking.
- Gun-to-bullet references, a playtest overlay, JSON persistence/import/export, and undo/redo.

Remaining editor work:
- The timeline matrix is functional but still needs richer cel context actions, touch-target review, and real device/desktop usability validation.
- Component playback currently follows, holds, or reverses relative to ship frames with an offset; independent time-based clips and per-component playback clocks are not implemented.
- Asset browser, template creation, and export workflows still need a later usability pass.

The checklists below distinguish implemented behavior from remaining work.

## Core editor workflow

### Workspace
Use one integrated workspace with:
- Canvas: assembled asset preview and direct editing.
- Timeline: layer rows and frame columns, with a visible cel at each populated intersection.
- Inspector: properties for the current selection (layer, cel, mounted component, slot, or asset).
- Asset browser: reusable component assets and templates.
- Animation preview and playback controls.

Keep portrait/mobile and landscape/desktop layouts functional. The timeline must support horizontal scrolling for frames and vertical scrolling for layers.

### Timeline and cels
- Layers are persistent tracks; frames are time positions; cels are the content at a layer/frame intersection.
- Selecting a frame changes the playhead. Selecting a cel changes the editing target. These actions must not be overloaded.
- Clicking an empty intersection creates a blank cel. Selecting a populated intersection selects that cel.
- Cels can be independent or share pixel content with other cels.
- Sharing content is distinct from duplicating it. Edits to shared content update all cels that reference it.
- Make Unique detaches the selected cel by copying its currently resolved pixels into independent content. It must never clear the visible image.
- Removing a cel removes only that frame's exposure/reference; it must not delete shared content still used elsewhere.
- Frame duplication should have explicit, predictable behavior and must not accidentally create shared edits.
- Layer visibility, ordering, and locking belong to the layer track, not to individual frame selection.
- Legacy frame links migrate to stable `cel_contents` IDs and `cels` references without changing rendered pixels.
- Frame and layer operations preserve shared references; duplicated frames/layers receive independent content where expected.
- Deleting a frame removes only its cel references; shared content is pruned only after its final reference is removed.

### Component and ship editing
Treat these as separate concepts:
1. Component asset: reusable artwork, layers, animation clips, and component metadata.
2. Ship design: hull, attachment-slot definitions, and mounted component instances.
3. Mounted instance: reference to a component asset plus placement and optional instance-specific overrides.

The editor now supports a first version of mounted-component editing:
- [x] Select a mounted component and choose Edit Shared Component or Make Unique and Edit Instance.
- [x] Edit the component's pixels/animation in the component editor while the live preview keeps the assembled ship visible.
- [x] Store instance-specific artwork as an override on the mounted slot; rendering and baking resolve that override.
- [x] Preserve the selected mounted instance when returning to ship editing.
- [x] Show mounted components as attachment tracks in the ship timeline, with selection per ship frame.
- [x] Select mounted components directly on the canvas with the Move tool, including mirrored copies; show rotated selection outlines and anchor markers.
- [x] Move, mirror, and rotate mounted instances in 90° increments without changing source artwork; rendering, hit testing, in-canvas pixel mapping, and baking use the same transform.
- [x] Draw directly on a mounted component while the assembled ship remains on the canvas; ship-space gestures map into component-local pixels, including mirrored copies.
- [x] Rotate component onion-skin frames and mirror their ghosts alongside the selected mounted instance; rotate symmetry guides with the instance.
- [x] Add per-instance Follow, Hold, and Reverse component animation modes with frame offsets; live rendering and baking use the same frame mapping.
- Keep slot definitions separate from component artwork.

### Component library and templates
Asset categories include ships, guns, bullets, thrusters, accessories, and effects.
- Component assets are reusable finished assets.
- Premade library assets are templates: Use Template creates a separate editable custom asset; Duplicate does the same for an existing custom asset.
- Blank creates a new empty custom asset. A template is not itself a mounted instance.
- Guns reference bullet assets rather than embedding duplicate bullet artwork.
- Bullets own their visual animation and may later expose gameplay metadata.
- The asset model should allow future properties without implementing combat behavior now.

### Future gameplay compatibility (not implementation scope)
The editor data model should leave room for:
- Player-authored ship transformation stages selected at level-up.
- Attachment budgets/costs used to balance each stage.
- Bullet gameplay properties and custom animation.
Do not implement level progression, cost balancing, projectile physics, damage, or combat behavior as part of the editor redesign.

## Preserved Canvas Ship features

The redesign must retain:
- Ship, gun, bullet, thruster, accessory, and FX asset profiles/libraries.
- Attachment slots and component placement.
- Gun-to-bullet references and per-instance bullet overrides.
- Ship assembly preview and playtest sandbox.
- Palette, drawing tools, symmetry, grid, onion skin, animation playback, undo/redo.
- JSON import/export, PNG/spritesheet export, and reusable templates.
- Android-first portrait layout and desktop/landscape usability.

## Implementation phases

### Phase 0 — Baseline and workflow specification
- Record current behavior and target workflow.
- Inventory data paths, serialization, rendering, undo/redo, and UI ownership before changing them.
- Keep current saved projects readable.

### Phase 1 — Cel model and migration
- [x] Separate cel exposure from pixel-content sharing.
- [x] Introduce stable content IDs in `cel_contents`, referenced by each frame's `cels` map.
- [x] Migrate legacy frame links while preserving rendered pixels; remove legacy `links` after conversion.
- [x] Add shared-content linking and Make Unique operations.
- [x] Preserve shared references through frame deletion/reorder, layer duplication/merge/deletion, resize, undo/redo, and JSON roundtrip.
- [x] Add UI actions to share the selected cel with any frame or all frames in one operation.
- [x] Add Make Unique and Clear Cel actions; clearing a shared cel detaches only the selected frame.
- [x] Mark every frame that references the selected cel content in the frame strip.

### Phase 2 — Timeline-first editing
- [x] Add a first layer-by-frame timeline matrix with per-frame headers, per-layer rows, empty/populated/shared cel indicators, direct frame/layer selection, layer locking, and per-layer opacity.
- [x] Add Normal, Multiply, Screen, and Add layer blend modes with opacity-aware compositing and merge safety.
- [x] Replace hidden frame-thumbnail picking with an explicit frame chooser for cel sharing.
- [x] Keep frame/playhead selection separate from cel selection.
- [x] Add cel actions for Copy, Paste as independent artwork, sharing with selected/all frames, Make Unique, and Clear Cel; blank frame/layer cels are ready for drawing.
- [x] Highlight all frames that share the selected cel content.
- [x] Keep the selected frame/cel visible by automatically scrolling the frame strip and timeline during navigation and playback.
- [x] Increase timeline frame/cel controls to 44 px wide and 40 px high, with wider layer labels and taller frame headers for more reliable touch interaction.
- [x] Auto-scroll the selected mounted-component exposure into view when navigating attachment tracks.
- [ ] Validate horizontal/vertical scrolling and touch target sizing on physical Android devices and desktop; code-level sizing is not a substitute for device testing.

### Phase 3 — Integrated component editing
- [x] Add mounted-instance tracks to the ship timeline.
- [x] Support in-context component editing and instance overrides.
- [x] Keep source asset editing explicit and reversible.
- [x] Preserve placement and component animation independently, including per-instance animation mapping modes.

### Phase 4 — Animation and authoring polish
- [x] Add batch frame operations to reverse the sequence and duplicate the full sequence with independent cel payloads.
- [x] Add configurable previous/next onion-skin frame ranges and distance-faded opacity, including rotated/mirrored component editing contexts.
- [x] Add Loop, Once, and Ping-Pong playback modes to the editor preview and canvas playback.
- [x] Export animation metadata with frame exposures, shared cel content identities, and mounted component transforms/playback settings.
- Improve animation clips, exposure controls, preview, and additional batch timeline operations.
- [x] Add live asset-library search by name or stable asset ID.
- [x] Show how many placements or gun links use each library asset and block deletion while it is referenced.
- [x] Clarify blank creation, premade template cloning, and custom asset duplication in the library UI.
- Improve asset browser organization and export workflows.

### Phase 5 — Validation and cleanup
- Remove obsolete UI paths only after their replacements work.
- Run Godot 4.8 headless import and regression tests.
- Test real editor flows: draw, share, make unique, animate, mount, edit in context, save/reload, preview, and export.

## Acceptance criteria

- A layer can contain different cels across frames without forcing users into a source-frame-picking mode.
- Shared pixel content updates every cel that references it; Make Unique preserves the image and isolates later edits.
- Frame navigation never unexpectedly changes link/share state.
- Existing projects retain their visible appearance after migration.
- A mounted component can be selected and edited in the ship workspace without flattening it into hull pixels.
- Shared component edits and instance-only overrides have visibly distinct, explicit actions.
- Guns continue to reference reusable bullet assets.
- All preserved features remain available or have a documented replacement.
- Tests validate the actual state/rendering/persistence behavior, and CI validates the Godot project.

## Design constraints

- Do not copy component pixels into the ship as the normal attachment workflow.
- Do not conflate templates, reusable component assets, and mounted instances.
- Do not conflate frame exposure, cel identity, and shared pixel content.
- Do not implement future gameplay systems just to make the editor data model extensible.
- Verify existing code before changing it; do not infer behavior from UI labels alone.
