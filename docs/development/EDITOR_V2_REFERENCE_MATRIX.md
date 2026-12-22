# Editor v2 Reference Fixture and Test Matrix

**Date:** 2026-12-22  
**Reference branch:** `main`  
**Reference commit:** `29d8ef53107a3d589f3514f3770ec961a897d29c`  
**Purpose:** Record the existing behaviors Editor v2 must preserve and distinguish automated evidence from untested behavior.

## Reference fixture inventory

The current fixture verifiers are:

- `tests/editor_v1_fixture_smoke.gd`: deterministic current-format JSON, render, and full disk round-trip verification.
- `tests/editor_v1_legacy_fixture_smoke.gd`: legacy schema migration and malformed-link recovery verification.

Six committed fixtures cover the current document graph and legacy compatibility:

| Fixture | Source schema | Coverage |
|---|---|---|
| `minimal_animation.json` | `dankyanz.asset.v2` | Two independent frame cels and pixel parity |
| `layered_animation.json` | `dankyanz.asset.v2` | Multiple layers, per-frame cels, opacity, render parity |
| `shared_exposures.json` | `dankyanz.asset.v2` | Multiple exposures sharing one cel-content ID |
| `legacy_linked_frames.json` | `starforge.asset.v3` | Legacy frame link migration into shared cel content |
| `malformed_legacy_links.json` | `starforge.asset.v3` | Cyclic legacy reference recovery and deterministic local-pixel preservation |
| `component_assembly.json` | `starforge.bundle.v3` | Legacy attachment conversion, custom source lookup, bullet override alias, mirror, and z-order |

The first three current-format fixtures are generated and checked byte-for-byte by the existing fixture verifier. The three legacy fixtures are intentionally hand-authored because they represent historical and malformed input states that the current editor must no longer generate. Their assertions exercise the public import path and verify migrated references and pixels.

## Existing automated coverage

| Behavior | Existing test | What it proves | What it does not prove |
|---|---|---|---|
| Layer/frame/cel state operations | `tests/test_runner.gd` | State-level tests for sharing, uniqueness, duplication, deletion, reorder, locks, exposure timing, undo/redo, and malformed migration cases | Real user input through the complete UI |
| JSON interchange | `tests/test_runner.gd`, `tests/editor_v1_fixture_smoke.gd`, `tests/editor_v1_legacy_fixture_smoke.gd` | Current asset JSON round-trip, full project disk round-trip, current render parity, legacy link migration, component migration | A complete versioned corpus for every historical release |
| Mounted component editing | `tests/test_runner.gd`, `tests/editor_v1_legacy_fixture_smoke.gd` | Source editing, instance isolation, coordinate transforms, hit testing, rotation/baking, frame mapping, and legacy attachment migration | Full interaction journey through the production UI on hardware |
| Editor v2 mounted-component inspector | `tests/editor_v2_mounted_component_inspector_smoke.gd` | Stable-ID selection, anchor coordinates, quarter-turn rotation, mirror-pair placement, front/behind compositing, Follow/Hold/Reverse mapping, frame offsets, mixed-target history trim/redo-branch truncation, Make Unique/Use Shared, instance pixel isolation, and project save/reload | Physical touch accuracy, safe-area layout, and hardware rendering performance |
| Timeline presentation | `tests/timeline_smoke.gd` | Instantiated editor scene, frame strip and timeline presence, active/shared markers, thumbnail refresh, view reuse, inspector refresh, mounted-instance track selection | Physical scroll-axis ergonomics and all destructive operations through real pointer events |
| Canvas touch behavior | `tests/touch_smoke.gd` | Brush stroke context, symmetry, and cancellation when pinch begins | OS-delivered touch routing; it calls private canvas methods directly |
| Radial multi-touch | `tests/radial_touch_smoke.gd` | Primary-finger ownership, secondary-finger isolation, swipe selection, and non-overlapping fan targets | End-to-end Android event dispatch; it calls `_gui_input()` directly |
| Button latency instrumentation | `tests/button_latency_smoke.gd` | Metrics plumbing after synthetic pointer timestamp and emitted button signal | Actual tap-to-callback or tap-to-visible-feedback latency; it calls `_input()` and emits `pressed` directly |
| Responsive workspace | `tests/editor_layout_smoke.gd` | Workspace axis, canvas expansion, orientation mapping, and unused-edge checks at 720×1280 and 1280×720 | OS-driven device rotation, safe-area insets, smaller devices, ultrawide desktop, or screenshot quality |
| Performance overlay | `tests/performance_overlay_smoke.gd` | Debug overlay labels and callback timing display using supplied sample metrics | Actual performance or latency on a target device |
| Playtest sandbox | `tests/playtest_smoke.gd` | Sandbox startup, input ownership helpers, encounter state, collision bounds, and completion path | Full standalone game runtime or editor architecture correctness |
| Script/project CI | `.github/workflows/godot-ci.yml` | Resource import, GDScript compile check, data-model probe, current/legacy fixture verifiers, regression runner, smoke scripts, and main-scene startup | Android export/install, physical device behavior, or visual acceptance |

## Gaps that matter to Editor v2

### P0 — Complete reference corpus

The reference corpus now includes `tests/fixtures/editor_v2/reference_ship.json`: three ship exposures with shared hull cels, multiple layers, gun/thruster/accessory mounts, an instance-local gun override, linked animated bullets, and Follow/Hold/Reverse mappings. `tests/editor_v2_reference_ship_smoke.gd` exercises Editor v2 persistence, production JSON import/export, compositor parity, per-frame PNG and spritesheet round-trips, and animation metadata. Remaining before cutover: migration rollback coverage and real viewport/device acceptance.

### P0 — Tests often bypass the real input path

The current canvas, radial, and latency tests call private methods or emit signals directly. Retain these focused unit tests, but add scene-level interaction tests that inject events through the viewport and assert the resulting document change, selection change, and visible feedback. Hardware checks remain necessary for Android-specific behavior.

### P1 — Full document persistence parity

The reference-ship smoke now saves/reloads the full Editor v2 project graph, stable IDs, library references, mounted overrides, and production bundle interchange. Migration rollback and malformed-reference recovery remain explicit gaps.

### P1 — Command transaction behavior

The current suite covers many undo/redo outcomes, but Editor v2 needs a command contract test suite:
- a command is atomic on failure;
- one completed drawing stroke creates one history entry;
- batch timeline operations create one history entry;
- undo then redo reproduces the exact document state;
- history remains bounded without deleting live document data;
- selection/tool state is restored only where the command contract explicitly includes it.

### P1 — Layout and scrolling acceptance

Expand layout tests beyond two design aspect ratios. Cover safe-area offsets, short-height portrait, narrow landscape, wide desktop, and a smaller phone viewport. Add scroll tests that independently exercise horizontal frame navigation and vertical layer navigation without cross-axis movement.

### P1 — Rendering and cache correctness

Add deterministic render comparisons for:
- layer visibility, opacity, and blend mode;
- shared cel edits;
- onion skin;
- mounted transforms;
- instance overrides;
- thumbnail invalidation after pixel-only and structure changes.

A cache hit must return the same pixels as a forced uncached render.

### P2 — Performance evidence

The debug overlay is diagnostic UI, not a benchmark. Add repeatable benchmark scenarios and record measurements separately for command execution, document mutation, compositing, thumbnail generation, timeline refresh, save, frame time, and memory. Do not claim improvement without before/after data on the same device and project fixture.

## Test ownership for the rebuild

| Test layer | Responsibility | Expected execution |
|---|---|---|
| Domain unit tests | Entity invariants, IDs, references, cel graph, validation | Fast, every CI run |
| Command tests | Atomic edits, grouping, undo/redo | Fast, every CI run |
| Repository tests | Current/legacy load, save, import/export, migration | Every CI run |
| Rendering tests | Deterministic pixel output and cache parity | Every CI run |
| Scene integration tests | View refresh, signal wiring, actual viewport event dispatch | Every CI run where headless supports it |
| Layout tests | Multi-size and safe-area geometry | Every CI run, then visual capture review |
| Device acceptance | Android touch, rotation, safe areas, responsiveness, memory/thermal behavior | Recorded manual release gate |

## Baseline evidence boundary

The GitHub Actions run for reference commit `29d8ef53107a3d589f3514f3770ec961a897d29c` completed successfully. The current-format fixture verifier, full disk round-trip, regression suite, and other CI smoke checks passed on that commit. No physical Android device validation is implied by the headless CI result.


## Legacy asset import regression found by the fixture corpus

The forward-linked v3 asset fixture exposed a production import defect: the legacy asset import path replaced layers and frames but retained the destination asset's existing `cel_contents`. The cel-store normalizer therefore entered its "store already exists" branch while receiving legacy frames without cel IDs. Forward links could then resolve to a not-yet-created root content ID and lose their intended sharing/pixels.

The v3 asset import path now clears the destination cel store before normalization. The legacy fixture verifier covers a three-frame forward-link chain, a cyclic-link recovery case, and a mounted component bundle. The expected chain invariant is that every exposure resolves to the final source cel and renders identical pixels.
