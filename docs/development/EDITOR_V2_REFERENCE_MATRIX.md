# Editor v2 Reference Fixture and Test Matrix

**Date:** 2026-12-22  
**Reference branch:** `main`  
**Reference commit:** `0e4c7793b0e801580fbb00055f95215595c239ed`  
**Purpose:** Record the existing behaviors Editor v2 must preserve and distinguish automated evidence from untested behavior.

## Reference fixture inventory

The current fixture verifier is `tests/editor_v1_fixture_smoke.gd`; CI requires all three committed fixtures to match deterministic state exports and preserve rendered pixels after JSON import.

The repository now includes three deterministic v2 JSON reference fixtures generated through the current state API and verified against JSON import/render round-trips:

- `tests/fixtures/editor_v1/minimal_animation.json`
- `tests/fixtures/editor_v1/layered_animation.json`
- `tests/fixtures/editor_v1/shared_exposures.json`

The fixtures cover a minimal two-frame asset, multiple persistent layers with per-frame cels, and two exposures sharing one cel-content ID. They are deliberately small and contain no mounted instances. The smoke test regenerates the expected JSON from the current state API and requires exact parity with the committed files.

### Additional fixtures to add before the new model is selected

Create small, deterministic test documents through the current state API, then store their exported JSON under `tests/fixtures/editor_v1/`. Do not hand-author fixture internals unless the test explicitly targets malformed input.

| Fixture | Required content | Purpose |
|---|---|---|
| `layer_operations.json` | Multiple layers with visibility, opacity, lock, and ordering variations | Track identity and layer operations |
| `legacy_linked_frames.json` | Representative pre-v3 frame-link format | Migration and pixel parity |
| `malformed_legacy_links.json` | Broken/cyclic legacy references with recoverable local pixels | Deterministic recovery behavior |

Each fixture must have a short manifest recording the source schema, expected asset count, frame/layer counts, shared-reference relationships, and a stable rendered-image checksum for each exported asset. Keep fixtures small enough for fast CI.

## Existing automated coverage

| Behavior | Existing test | What it proves | What it does not prove |
|---|---|---|---|
| Layer/frame/cel state operations | `tests/test_runner.gd` | State-level tests for sharing, uniqueness, duplication, deletion, reorder, locks, exposure timing, undo/redo, and malformed migration cases | Real user input through the complete UI |
| JSON interchange | `tests/test_runner.gd` | Asset metadata JSON round-trip and selected migration/normalization cases | A versioned corpus of full project files and visual parity across versions |
| Mounted component editing | `tests/test_runner.gd` | Source editing, instance isolation, coordinate transforms, hit testing, rotation/baking, and frame mapping | Full interaction journey through the production UI on hardware |
| Timeline presentation | `tests/timeline_smoke.gd` | Instantiated editor scene, frame strip and timeline presence, active/shared markers, thumbnail refresh, view reuse, inspector refresh, mounted-instance track selection | Physical scroll-axis ergonomics and all destructive operations through real pointer events |
| Canvas touch behavior | `tests/touch_smoke.gd` | Brush stroke context, symmetry, and cancellation when pinch begins | OS-delivered touch routing; it calls private canvas methods directly |
| Radial multi-touch | `tests/radial_touch_smoke.gd` | Primary-finger ownership, secondary-finger isolation, swipe selection, and non-overlapping fan targets | End-to-end Android event dispatch; it calls `_gui_input()` directly |
| Button latency instrumentation | `tests/button_latency_smoke.gd` | Metrics plumbing after synthetic pointer timestamp and emitted button signal | Actual tap-to-callback or tap-to-visible-feedback latency; it calls `_input()` and emits `pressed` directly |
| Responsive workspace | `tests/editor_layout_smoke.gd` | Workspace axis, canvas expansion, orientation mapping, and unused-edge checks at 720×1280 and 1280×720 | OS-driven device rotation, safe-area insets, smaller devices, ultrawide desktop, or screenshot quality |
| Performance overlay | `tests/performance_overlay_smoke.gd` | Debug overlay labels and callback timing display using supplied sample metrics | Actual performance or latency on a target device |
| Playtest sandbox | `tests/playtest_smoke.gd` | Sandbox startup, input ownership helpers, encounter state, collision bounds, and completion path | Full standalone game runtime or editor architecture correctness |
| Script/project CI | `.github/workflows/godot-ci.yml` | Resource import, GDScript compile check, regression runner, smoke scripts, and main-scene startup | Android export/install, physical device behavior, or visual acceptance |

## Gaps that matter to Editor v2

### P0 — Missing reference data corpus

The initial three fixtures now cover minimal animation, layered animation, and shared exposures. Add the remaining legacy and malformed-input fixtures before production migration work. The committed JSON files are the visual-parity contract for the basic document graph.

### P0 — Tests often bypass the real input path

The current canvas, radial, and latency tests call private methods or emit signals directly. Retain these focused unit tests, but add scene-level interaction tests that inject events through the viewport and assert the resulting document change, selection change, and visible feedback. Hardware checks remain necessary for Android-specific behavior.

### P1 — Full document persistence parity

Add tests that save a complete project, instantiate a fresh state/repository, reload it, and compare:
- asset and entity IDs;
- layer ordering and properties;
- frame ordering and exposure durations;
- cel-content reference graph and pixel payloads;
- mounted component references, transforms, and overrides;
- rendered output checksums.

Test both current schema and legacy fixture migration.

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

The GitHub Actions run for the rebuild-plan commit was still in progress when this matrix was prepared. Do not treat it as passed until the run reports a successful conclusion. No local Godot runtime or physical Android device was available through this repository inspection, so this work is based on source and test inspection only.
