# Editor Architecture Audit

**Date:** 2026-12-22  
**Branch inspected:** `main` after PR #70  
**Scope:** Runtime ownership, timeline/cel model, editor refresh paths, component tracks, persistence boundaries, and current rework specification.

This is a source inspection, not a device-performance benchmark. Findings below distinguish implemented behavior from proposed work.

## Executive summary

The editor does **not** need a wholesale data-model replacement. Its central concepts already support the intended Aseprite-inspired workflow: persistent layer IDs, per-frame cel references, reusable cel-content IDs, and separate mounted component instances. Replacing those foundations now would create migration risk without solving the largest visible architectural problems.

The next phase should be a **targeted editor rework**: reduce UI/state coupling, make timeline semantics clearer, and split broad refreshes into smaller invalidation domains. Preserve the existing cel-content model and component/library separation unless a reproducible test demonstrates a defect.

## Confirmed architecture

| Area | Current implementation | Source |
|---|---|---|
| Runtime entry | Main menu opens the Asset Studio scene; the editor UI is built dynamically by the main orchestrator. | `scripts/main_menu.gd`, `scripts/main.gd` |
| State ownership | One `StudioState` RefCounted object owns profiles, libraries, active selection, cel data, undo/redo, migration, compositing and persistence. | `scripts/core/state.gd:1-60` |
| UI orchestration | `main.gd` builds the workspace and coordinates timeline, inspector, canvas, preview, menus and overlays. | `scripts/main.gd:118-224`, `700-730` |
| Canvas | Pixel input, touch/pinch handling, rendering, component coordinate mapping and stroke operations are in one canvas control. | `scripts/ui/pixel_canvas.gd:1-65`, `523-967` |
| Cel ownership | Frame/layer intersections reference IDs in an asset-level `cel_contents` store. Runtime `frame.layers` dictionaries alias the shared payload for compatibility. | `scripts/core/state.gd:437-563` |
| Component ownership | Mounted slots refer to reusable component assets or instance overrides; transforms and animation mapping are stored on the mounted instance. | `scripts/core/state.gd:984-1075`, `1135-1165` |
| Persistence | JSON schema version 3, legacy migration, debounced save scheduling and explicit flush behavior. | `scripts/core/state.gd:1989-2342`; `docs/STATE_API.md` |

## Findings

### P1 — Broad synchronization still rebuilds unrelated UI

`_sync_all()` updates undo/redo and profile controls, then synchronizes radials, object bar, frame strip, timeline, inspector, canvas textures, preview texture and layout in one pass. Requests are coalesced to one deferred call, which prevents duplicate work within a frame, but it does not prevent unrelated subsystems from being rebuilt for a narrow change.

The frame strip has since been extracted into `scripts/ui/frame_strip_view.gd`. It reuses controls when its structural signature is unchanged, updates selection/shared-cel styling in place, and has a pixel-only thumbnail refresh path.

**Status:** common layer, cel, frame, slot, symmetry, and naming mutations now emit coalesced invalidation masks. The main orchestrator dispatches only affected views, while `state_changed` remains the full-refresh fallback for undo/redo, project/context replacement, imports, and unclassified operations. Pixel-only layer shifts/flips refresh cached thumbnails without rebuilding frame controls.

### P1 — The main orchestrator and state model have too many responsibilities

`main.gd` is approximately 1,972 lines and `state.gd` approximately 2,404 lines. The state model coordinates canonical data operations, undo snapshots, and bundle application while delegating compositing, cel storage, legacy migration, and disk persistence to focused services. The orchestrator combines dynamic UI construction, menus, timeline rendering, playback, preview and event routing.

This is not proof that either file must be split immediately. It does increase the cost of safe changes and makes ownership boundaries harder to enforce.

**Recommendation:** extract cohesive modules incrementally behind the existing public API. Candidate state services are editor actions and bundle application. Low-level cel storage is extracted into `scripts/core/cel_store.gd`; asset compositing/export is extracted into `scripts/core/asset_renderer.gd`; legacy project-format conversion is extracted into `scripts/core/project_migrator.gd`; disk serialization/loading is extracted into `scripts/core/project_persistence.gd` behind existing StudioState APIs. Candidate UI modules are timeline view/controller and frame-strip view. Avoid a large one-shot rewrite.

### P2 — UI reaches into a private cel resolver

The timeline builds populated/empty cel indicators by calling `state._resolve_cel_map(...)` directly from `main.gd`. This couples the view to an internal state implementation detail.

**Status:** resolved. `main.gd` and `timeline_view.gd` use `has_cel_pixels` and `get_cel_pixels_copy`; low-level cel storage is isolated behind `CelStore`.

### P2 — Mounted-component timeline cells are selection affordances, not exposure visualization

The timeline creates one component row per mounted slot and one cell per ship frame. Each cell currently receives the same `●` marker; the tooltip reports the slot's animation mode and frame offset. Clicking a cell selects that component and ship frame. The component's actual frame mapping is resolved separately by `get_placed_component_frame_index()`.

Therefore, these rows should not be mistaken for editable component keyframe/exposure tracks. The current display does not communicate which component frame is being shown at each ship frame.

**Status:** resolved for the current timing model. Component timeline cells display the resolved component-frame number and tooltips distinguish ship frame, component frame, animation mode, and offset. Independent component keyframes remain deferred.

### P2 — Cel sharing and frame duplication semantics must stay explicit

The cel model distinguishes frame, layer, cel reference and pixel-content payload. Shared references intentionally propagate edits; Make Unique detaches one exposure. Frame duplication currently creates new cel-content payloads rather than sharing the source payload. That may be the correct meaning for a duplicate operation, but it must remain a deliberate product decision rather than being conflated with exposure linking.

**Recommendation:** keep separate commands and labels for duplicate artwork, link/share exposure, and Make Unique. Add end-to-end tests for each, including save/reload and undo/redo.

### P3 — Canvas control is a dense interaction boundary

`pixel_canvas.gd` handles pointer/touch routing, pinch gestures, drawing, fill, shape generation, texture refresh, component coordinate transforms, onion skin and slot dragging. The cached stroke context and deferred texture refresh are useful optimizations, but the class remains a high-risk change surface.

**Recommendation:** do not split it merely by line count. First define boundaries around input gesture state, pixel-edit operations and render composition, then extract only where tests can protect the behavior.

## Keep / rework / defer

### Keep

- Stable layer IDs and persistent layer tracks.
- Per-frame/per-layer cel references and shared cel-content IDs.
- Make Unique and reference-aware orphan cleanup.
- Reusable component assets versus mounted instances and instance overrides.
- Current JSON migration boundary and undo/redo behavior.
- Coalesced refresh and save scheduling as foundations.

### Rework next

1. Replace all-or-nothing UI refreshes with scoped invalidation while retaining a full-sync fallback.
2. Stop rebuilding the frame strip for selection-only or unrelated UI changes.
3. Add a public cel-query API and remove UI calls to private state methods.
4. Clarify mounted-component timeline visualization.
5. Add workflow-level timeline tests covering selection, sharing, Make Unique, duplicate, delete, reorder, undo/redo and save/reload.
6. Extract timeline and frame-strip UI into focused modules after behavior is covered.

### Defer

- Replacing Dictionaries with a new Resource/class hierarchy.
- Replacing the cel-content store.
- Independent component animation clocks or a new clip system before timing semantics are designed.
- General gameplay, stage editor, online/community and mod systems.
- Further micro-optimizations without profiling evidence.

## Recommended implementation batches

### Batch 1 — Refresh ownership and frame-strip stability

Selection and playback no longer recreate frame-strip controls. Frame-strip structure signatures skip unrelated rebuilds; active-layer and inspector-tab changes update selection/shared-exposure styling in place rather than invalidating frame controls. Common model edits now emit scoped UI invalidation masks, coalesced by the main orchestrator; uncommon/unknown edits retain the full-sync fallback. Committed pixel edits refresh the active frame and every frame sharing the edited cel. The inspector skips rebuilds when its visible data is unchanged. Canvas composite/onion textures use render signatures to skip unrelated refreshes, with explicit invalidation for in-place pixel mutations and undo/redo. Brush interpolation and committed shape stamping stream directly into the cel. Scoped invalidation is in place for common layer, cel, frame, slot, symmetry, and naming operations. The full-sync fallback remains intentionally for undo/redo, project-context transitions, library/template management, imports, and any operation whose affected views have not been explicitly classified.

### Batch 2 — Timeline API and visual semantics

Completed: public cel query/copy APIs replace UI access to private cel helpers; component cells display resolved component-frame numbers and clarify ship-frame versus component-frame mapping. Timeline smoke coverage verifies selection, shared-cel presentation, pixel-only frame-strip refresh, and control reuse.

### Batch 3 — Workflow acceptance pass

Exercise the complete editor workflows in the specification on both mouse and touch. Record physical-device-only checks separately from headless CI results.

### Batch 4 — Incremental module extraction

Completed: timeline rendering is extracted into `scripts/ui/timeline_view.gd`; frame-strip controls and thumbnail management into `scripts/ui/frame_strip_view.gd`; Layers/Slots presentation into `scripts/ui/inspector_view.gd`. State services are split into `asset_renderer.gd`, `cel_store.gd`, `project_migrator.gd`, and `project_persistence.gd`, preserving StudioState compatibility APIs.


## Input timing audit

- Main toolbar buttons use direct Button.pressed callbacks through `_bind_btn`; there is no general click debounce or intentional wait before actions.
- `TooltipManager` uses a 450 ms hold threshold to show help on Android and suppresses the release click after a tooltip was shown. This is long-press help behavior, not a tap delay.
- The 450 ms save debounce applies only to disk serialization after edits settle; it does not delay UI updates or button callbacks.
- Scoped invalidation removes much of the unnecessary full-workspace synchronization after common edits. Remaining full refreshes are intentional for undo/redo, project replacement, context changes, imports, and other broad operations.

## Validation limitations

The Godot 4.8 CI suite passing confirms headless import, script compilation, regression and smoke checks. It does not establish Android gyro calibration, touch ergonomics, frame-time performance, memory behavior on constrained devices, or export/install correctness. Those require target-device validation and profiling.

## Decision

Proceed with targeted editor rework, not a wholesale rewrite and not another sequence of isolated micro-optimizations. Preserve the current data model while fixing refresh ownership and timeline clarity first.
