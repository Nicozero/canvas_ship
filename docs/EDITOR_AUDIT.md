# Editor Architecture Audit

**Date:** 2026-12-22  
**Branch inspected:** `main` after PR #71.  
**Scope:** Runtime ownership, cel/timeline model, UI invalidation, input timing, rendering, persistence, and editor rework boundaries.

This is a source-based architecture audit, not a device-performance benchmark. Implemented behavior and remaining validation work are distinguished below.

## Executive summary

The editor does not need a wholesale data-model replacement. Its existing layer/frame/cel model already supports reusable layers, per-frame exposures, shared cel content, and mounted component instances. The main architectural improvements have been targeted: split view modules, extracted core services, cached rendering, and scoped UI invalidation.

The next priority is workflow acceptance and device profiling, not another broad rewrite. Preserve the current data model and public state APIs unless a reproducible defect demonstrates a need to change them.

## Confirmed architecture

| Area | Current implementation | Source |
|---|---|---|
| Runtime entry | Main menu opens the Asset Studio scene; editor UI is dynamically composed. | `scripts/main_menu.gd`, `scripts/main.gd` |
| State ownership | `StudioState` owns profiles, libraries, active selection, editor actions, undo/redo, and bundle application. | `scripts/core/state.gd` |
| Cel storage | Stable content IDs, legacy exposure migration, shared-reference queries, and orphan cleanup are delegated to `CelStore`. | `scripts/core/cel_store.gd` |
| Rendering | Layer composition, blend modes, mounted-component blitting, clipping, muzzle extraction, and spritesheet rendering are delegated to `AssetRenderer`. | `scripts/core/asset_renderer.gd` |
| Migration | Legacy asset, radial-shortcut, and bundle conversion is delegated to `ProjectMigrator`. | `scripts/core/project_migrator.gd` |
| Persistence | JSON disk serialization, debounced save scheduling, flush, and legacy-path loading are delegated to `ProjectPersistence`. | `scripts/core/project_persistence.gd` |
| Timeline | Layer/frame cells, cel indicators, component-frame mapping, selection styling, and scrolling are isolated in a view module. | `scripts/ui/timeline_view.gd` |
| Frame strip | Frame controls, selection/shared-cel styling, thumbnail cache, and horizontal scrolling are isolated in a view module. | `scripts/ui/frame_strip_view.gd` |
| Inspector | Layers/Slots presentation, structure signatures, and callback-driven editing actions are being extracted. | `scripts/ui/inspector_view.gd` |
| Canvas | Touch/pinch routing, drawing, fill, shape tools, texture refresh, component coordinate mapping, onion skin, and slot dragging remain in one canvas control. | `scripts/ui/pixel_canvas.gd` |

## Findings and status

### P1 — Broad refresh ownership

**Status: partially resolved.** Common layer, cel, frame, slot, symmetry, and naming mutations emit a coalesced `ui_invalidated(domains)` mask. The main orchestrator updates only the affected header, radial controls, object bar, frame strip, timeline, inspector, canvas, preview, or layout.

The legacy `state_changed` signal remains a conservative full-refresh fallback for undo/redo, project/context replacement, imports, library/template management, and operations not yet classified. Pixel-only layer shifts/flips use a separate thumbnail refresh path so the frame-strip control tree is reused.

**Remaining work:** audit the remaining full-refresh operations one by one. Do not remove the fallback until each operation's dependent views are explicitly covered and tested.

### P1 — Main orchestrator responsibility

**Status: reduced, not finished.** Timeline and frame strip have dedicated modules. The inspector has a dedicated `InspectorView` module. The main scene still owns dynamic workspace composition, menus, playback, preview orchestration, modal routing, and action callbacks.

**Recommendation:** after the inspector extraction is merged and workflow tests remain green, profile the remaining main-scene responsibilities before choosing another extraction. Avoid splitting by line count alone.

### P2 — Cel API and storage ownership

**Status: resolved.** UI code uses public cel query/copy methods rather than reaching into the private resolver. Low-level content IDs and exposure migration are in `CelStore`; higher-level actions, undo, and persistence remain coordinated by `StudioState`.

Keep separate commands and labels for duplicate artwork, link/share exposure, and Make Unique. Preserve save/reload and undo/redo coverage for each.

### P2 — Mounted-component timeline semantics

**Status: resolved for the current timing model.** Component timeline cells display the resolved component-frame number directly in the timeline.

Independent component keyframes or clocks remain deferred. Do not imply timing semantics that the data model does not store.

### P3 — Canvas interaction boundary

The canvas remains a dense interaction boundary. Cached stroke context, packed flood fill, direct line/shape stamping, batched rectangle previews, and coalesced texture refreshes reduce avoidable work. The debug diagnostics overlay can isolate canvas refresh cost from the rest of the editor, but touch ergonomics and frame-time behavior still require target-device validation.

**Recommendation:** profile the canvas on target Android hardware before extracting gesture state or rewriting its rendering path.

### P2 — Pixel-edit invalidation scope

**Status: improved.** The pixel-modified callback previously invalidated the timeline structure and rebuilt its controls after every completed drawing gesture, even though pixel edits do not change frame/layer/cel relationships. It also cleared thumbnail caches globally. The callback now updates cel-population indicators in existing timeline controls, refreshes only the edited frame and linked exposures, and skips preview invalidation while the preview is collapsed. This follows the dirty-region/view-invalidation model observed in Aseprite's `ToolLoopManager`.

**Remaining work:** the active canvas now recomposes only changed pixel coordinates for ordinary drawing edits. Frame thumbnails, onion overlays, and expanded preview refreshes are coalesced after rapid edits. Validate CPU composition, texture upload, and dependent-view timing on target Android hardware. See [Aseprite Drawing Pipeline](ASEPRITE_DRAWING_PIPELINE.md) for the source-reference map and porting boundary.

## Startup synchronization follow-up

The first full editor-view synchronization now waits two process frames after building the workspace. Godot Containers queue child sorting, so this avoids rebuilding the frame strip, timeline, and inspector against pre-layout geometry. Previously, loading a template caused a later full sync after the workspace had settled, which may have masked the startup ordering issue. The headless button-latency smoke test verifies that exactly one initial full sync has completed after the layout settling window. This is a targeted lifecycle correction, not proof that every cold-start or canvas render delay is eliminated.

## Input timing audit

- Main toolbar buttons use direct `Button.pressed` callbacks through `_bind_btn`; there is no general click debounce or intentional wait before actions.
- The custom hold-to-show tooltip manager and all built-in `tooltip_text` assignments have been removed. This eliminates tooltip-specific touch listeners, hold timers, popup creation, and hover popups from editor controls. Keep action meaning visible in button labels and nearby UI instead.
- Toolbar buttons use `ACTION_MODE_BUTTON_PRESS`, so their callback runs on pointer-down. Regression coverage verifies the editor creates no tooltip manager or tooltip text and that the toolbar binder still invokes actions.
- The **450 ms save debounce** applies only to disk serialization after edits settle. It does not delay UI updates or button callbacks.
- Scoped invalidation removes much of the unnecessary full-workspace synchronization after common edits.
- Remaining full refreshes are intentional for broad operations such as undo/redo, project replacement, context transitions, and imports.

## Tooltip removal

The editor intentionally has no transient tooltip system. Control descriptions must be expressed through visible labels, section headings, or contextual status text. Avoid reintroducing per-control tooltip listeners or `tooltip_text` unless a concrete accessibility requirement is designed and tested.

## Keep / rework / defer

### Keep

- Persistent layer IDs and reusable layer tracks.
- Per-frame/per-layer cel references and shared cel-content IDs.
- Make Unique and reference-aware orphan cleanup.
- Reusable component assets versus mounted instances and instance overrides.
- Existing JSON migration boundaries and compatibility APIs.
- Coalesced scoped refresh and save scheduling with conservative fallbacks.
- Regression tests around touch, radial interaction, timeline, and main-scene startup.

### Rework next

1. Exercise complete editor workflows on mouse and touch: layer operations, frame operations, cel sharing, Make Unique, component placement, editing, bake, undo/redo, and save/reload.
2. Profile frame time and memory on the target Android device during drawing, fill, frame switching, timeline scrolling, and playback.
3. Use measured results to choose the next optimization or module boundary.
4. Continue classifying remaining full-refresh state operations only when their exact view dependencies are known.

### Defer

- Replacing Dictionaries with a new Resource/class hierarchy.
- Replacing the cel-content store.
- Independent component animation clocks/keyframes before timing semantics are designed.
- Stage editor, online/community, and mod systems while the editor workflow is still under acceptance.
- Further micro-optimizations without profiling evidence.

## Validation limitations

Godot 4.8 CI confirms headless import, script compilation, regression tests, and smoke checks. A debug-only Performance Diagnostics overlay now exposes FPS, process/physics time, static memory, object/node counts, render calls/primitives, full/scoped editor sync timing, and per-view refresh duration/counts for the frame strip, timeline, inspector, canvas, and preview. Canvas diagnostics separately report CPU composite time, texture-update time, dirty-pixel count, and incremental/full refresh totals, alongside synchronous callback duration/counts for main toolbar and context-menu actions. It provides measurements on the device but does not itself establish acceptable Android gyro calibration, touch ergonomics, frame-time performance, memory behavior, export/install correctness, or thermal behavior; those still require target-device testing.

## Decision

Continue targeted editor rework. Preserve the data model, finish the inspector boundary, then prioritize workflow acceptance and real-device profiling over another broad architectural rewrite.


## Responsive layout follow-up

- Portrait inspector height is derived from viewport height and clamped, instead of always consuming 290 px.
- Landscape inspector width scales with viewport width while retaining canvas room.
- Compact portrait toolbars reduce fixed button widths to avoid crowding profile/menu controls.
- Canvas minimum dimensions adapt to compact screens so canvas and inspector can both remain visible.
- Frame-strip and timeline content scroll horizontally without forcing a wide minimum inspector width.
- Floating context menus fit the visible viewport width and remain within its edges.
- Headless layout smoke covers standard and compact portrait/landscape sizes, toolbar bounds, and context-menu edge placement. Real-device touch-safe areas and system-bar insets still require device validation.


## Radial touch interaction update

The floating tool and palette controls now share one interaction model: tapping the corner button opens the radial fan, while swiping from the corner button selects the nearest item in that same fan layout. The four independently assigned directional shortcuts and their settings gear are no longer part of the active workflow.

Palette swatches select on tap. Holding a swatch for 550 ms opens a color editor; confirming replaces that palette entry and persists the palette. The radial fan scales its radius and swatch targets to the available canvas host dimensions to keep the fan usable on portrait and compact landscape screens.

Regression coverage in `tests/radial_touch_smoke.gd` checks direct swipe selection, primary-finger ownership, color-hold editing, and palette hit-target separation. A physical Android run is still required to validate hold timing and touch comfort.
