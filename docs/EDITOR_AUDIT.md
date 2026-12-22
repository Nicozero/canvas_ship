# Editor Architecture Audit

**Date:** 2026-12-22  
**Branch inspected:** `main` after PR #48  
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

The frame strip is especially notable: `_rebuild_frame_strip()` queues every child for deletion and recreates all frame controls on every full sync. Thumbnail textures are cached, but the control tree is not reused. This is a clear next optimization/rework target.

**Recommendation:** introduce explicit invalidation domains (for example selection, frame structure, cel pixels, layer properties, component structure, preview, and layout). Keep a safe full-refresh path for startup, profile changes and recovery. Do not replace the current coalescing mechanism; refine what the flush updates.

### P1 — The main orchestrator and state model have too many responsibilities

`main.gd` is approximately 1,972 lines and `state.gd` approximately 2,404 lines. The state model combines canonical data operations with compositing, import/export, schema migration, undo snapshots and persistence. The orchestrator combines dynamic UI construction, menus, timeline rendering, playback, preview and event routing.

This is not proof that either file must be split immediately. It does increase the cost of safe changes and makes ownership boundaries harder to enforce.

**Recommendation:** extract cohesive modules incrementally behind the existing public API. Candidate state services are editor actions and bundle application. Low-level cel storage is extracted into `scripts/core/cel_store.gd`; asset compositing/export is extracted into `scripts/core/asset_renderer.gd`; legacy project-format conversion is extracted into `scripts/core/project_migrator.gd`; disk serialization/loading is extracted into `scripts/core/project_persistence.gd` behind existing StudioState APIs. Candidate UI modules are timeline view/controller and frame-strip view. Avoid a large one-shot rewrite.

### P2 — UI reaches into a private cel resolver

The timeline builds populated/empty cel indicators by calling `state._resolve_cel_map(...)` directly from `main.gd`. This couples the view to an internal state implementation detail.

**Recommendation:** expose a narrow public query such as `has_cel_content(asset, frame_idx, layer_id)` or a cel summary API. Keep the actual dictionary and content-store ownership inside the state model.

### P2 — Mounted-component timeline cells are selection affordances, not exposure visualization

The timeline creates one component row per mounted slot and one cell per ship frame. Each cell currently receives the same `●` marker; the tooltip reports the slot's animation mode and frame offset. Clicking a cell selects that component and ship frame. The component's actual frame mapping is resolved separately by `get_placed_component_frame_index()`.

Therefore, these rows should not be mistaken for editable component keyframe/exposure tracks. The current display does not communicate which component frame is being shown at each ship frame.

**Recommendation:** make the distinction explicit in the UI. Either show the resolved component frame index in each cell, or label the row as a synchronized component track and defer independent component keyframes until their timing model is specified. Do not imply independent clocks or keyframes that the data model does not store.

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

Selection and playback no longer recreate frame-strip controls. Frame-strip structure signatures skip unrelated rebuilds; active-layer and inspector-tab changes update selection/shared-exposure styling in place rather than invalidating frame controls. Common model edits now emit scoped UI invalidation masks, coalesced by the main orchestrator; uncommon/unknown edits retain the full-sync fallback. Committed pixel edits refresh the active frame and every frame sharing the edited cel. The inspector skips rebuilds when its visible data is unchanged. Canvas composite/onion textures use render signatures to skip unrelated refreshes, with explicit invalidation for in-place pixel mutations and undo/redo. Brush interpolation and committed shape stamping stream directly into the cel. A broader dirty-domain refresh system is now in place for common layer, cel, frame, slot, and naming operations. Continue migrating remaining state mutations only after their exact view dependencies are audited; preserve the full-sync fallback.

### Batch 2 — Timeline API and visual semantics

Completed: public cel query/copy APIs replace UI access to private cel helpers; component cells display resolved component-frame numbers and clarify ship-frame versus component-frame mapping. The timeline smoke test covers selection and shared-cel presentation; broader mapping and touch acceptance remain.

### Batch 3 — Workflow acceptance pass

Exercise the complete editor workflows in the specification on both mouse and touch. Record physical-device-only checks separately from headless CI results.

### Batch 4 — Incremental module extraction

Completed: timeline rendering, structure signatures, selection styling and auto-scroll are extracted into `scripts/ui/timeline_view.gd` with explicit callbacks. Frame-strip controls, thumbnail caching, selection styling and scrolling are extracted into `scripts/ui/frame_strip_view.gd`; the main orchestrator retains playback actions and supplies state callbacks/cache-key generation. State-service extraction remains future incremental work.

## Validation limitations

The Godot 4.8 CI suite passing confirms headless import, script compilation, regression and smoke checks. It does not establish Android gyro calibration, touch ergonomics, frame-time performance, memory behavior on constrained devices, or export/install correctness. Those require target-device validation and profiling.

## Decision

Proceed with targeted editor rework, not a wholesale rewrite and not another sequence of isolated micro-optimizations. Preserve the current data model while fixing refresh ownership and timeline clarity first.
