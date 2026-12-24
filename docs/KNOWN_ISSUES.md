# DANKYANZ Known Issues and Validation Gaps

**Status:** Living list of verified outstanding work  
**Last reconciled:** 2026-12-24

This document separates known implementation gaps and uncompleted validation from future product ideas. A deferred roadmap feature is not automatically a defect. Items are based on the current repository documentation, source references, and test coverage; re-check the source before implementing a fix.

## Active editor and workflow gaps

### KI-001 — Physical Android and desktop acceptance is incomplete

**Status:** Open  
**Evidence:** Automated headless checks and exported builds do not prove real touch, scroll, orientation, or desktop interaction quality. No completed physical Android/desktop acceptance record is present in the current device QA documentation.

**Needed**
- Run the complete editor workflow on a physical Android device.
- Validate desktop/landscape behavior with mouse and keyboard.
- Record device, viewport, Godot version, commit, and reproducible issues in the test report.
- Verify the editor remains usable across orientation and compact viewport changes.

### KI-002 — End-to-end timeline workflows and independent scrolling need more validation

**Status:** Open  
**Evidence:** Existing timeline smoke coverage checks selected timeline interactions, but does not establish complete touch/mouse workflows for independent horizontal/vertical scrolling, destructive-operation reference safety, and selection auto-scroll.

**Needed**
- Verify frame scrolling and layer scrolling do not steal or move each other's input.
- Exercise selection auto-scroll, empty/populated/shared cels, Make Unique, clear, reorder, duplicate, delete, and layer locks.
- Repeat the workflows with touch and mouse input.
- Preserve existing timeline smoke coverage and add end-to-end checks where gaps remain.

### KI-009 — Data-bearing profile-switch save/reload regression

**Status:** Closed  
**Milestone:** P0 — Editor stabilization  
**Evidence:** `tests/test_runner.gd::test_profile_switch_preserves_pixel_after_save_reload` writes a pixel into the Ship profile, switches to Bullet, saves through `ProjectPersistence`, reloads into a fresh `StudioState`, and verifies both the active profile and original Ship pixel. The test passed in GitHub Actions run 1819 (Godot 4.8 lint, import, compile, regression, and smoke job).

The test is UI-independent and uses the production state and persistence services. Physical Android/desktop acceptance remains tracked separately under KI-001.

### KI-003 — Animation authoring is not yet complete

**Status:** Open  
**Evidence:** Existing frame/cel playback, onion skin, FPS, Loop/Once/Ping-Pong, and Follow/Hold/Reverse component mapping are implemented. Roadmap P1 retains clip/exposure organization, directional states, mirrored/independent left/right animation, and component synchronization improvements as remaining work.

**Needed**
- Define clip/exposure timing semantics without introducing a competing animation model.
- Implement Idle/Left/Right states and explicit per-layer/component mirroring rules.
- Test asymmetric attachments, preview/canvas playback separation, save/reload, and export.
- Define independent component clocks only if a real workflow requires them.

### KI-004 — TH07 production runtime is not implemented

**Status:** Open  
**Evidence:** scripts/play_mode.gd opens PlaytestOverlay, which is an editor validation sandbox. The approved TH07 conversion plan defines a separate local-import and Godot-native runtime program; no production TH07 runtime exists on this baseline.

**Needed**
- Keep PlaytestOverlay isolated as an editor validation tool.
- Do not retrofit the sandbox into the TH07 runtime or couple TH07 state to editor serialization.
- Begin runtime implementation only after the P2 import/runtime gate and W0-approved contracts.
- Track TH07 fidelity and implementation status in the W1 behavior inventory, not as editor milestone completion.


### KI-006 — Editor asset interchange needs representative end-to-end round-trip validation

**Status:** Open  
**Evidence:** Editor JSON project/asset import/export, PNG/spritesheet export and animation metadata export exist. Selected round-trip tests do not yet prove the complete editor Create → Save → Export → Import → Load → Compare workflow.

**Needed**
- Exercise the complete workflow on representative editor projects and assets.
- Compare editable pixels, layers, frames, cel sharing, timing, mounted transforms and stable IDs.
- Document which information belongs to editable editor data versus rendered PNG/spritesheet output.
- Verify malformed and unsupported editor input fails safely.
- Keep this editor interchange task separate from the TH07 local-source importer.



## Device and performance validation gaps

### KI-007 — Accelerometer behavior is not simulated by automated tests

**Status:** Open  
**Evidence:** The playtest sandbox reads `Input.get_accelerometer()` and supports neutral calibration. `tests/playtest_smoke.gd` checks the control and project setting but does not simulate sensor readings. The codebase guide records real-device validation as required.

**Needed**
- Verify direction, sensitivity, deadzone, and calibration on physical Android hardware.
- Confirm touch/keyboard steering remains usable when tilt is unavailable or disabled.
- Record device-specific findings in Android test reports.

### KI-008 — Drawing cancellation and target-device performance still need validation

**Status:** Open  
**Evidence:** `docs/ASEPRITE_DRAWING_PIPELINE.md` records sparse undo, incremental compositing, and rapid-tap regression coverage, while noting cancellation/rollback and actual Android timing remain to be validated. Texture upload remains full-image even though CPU recomposition is dirty-pixel scoped.

**Needed**
- Verify a canceled/incomplete gesture restores the exact original pixels and creates no incorrect undo entry.
- Profile CPU recomposition and texture upload separately on target Android hardware.
- Use the performance diagnostics and automatic Android run report; do not infer device performance from headless timings.
- Optimize only when measurements identify a bottleneck.

## Deferred design decisions

These are not current defects. Resolve them when the dependent milestone becomes active.

| Decision | Resolve by | Constraint |
|---|---|---|
| Editor JSON/metadata versus PNG/spritesheet interchange contract | Editor asset workflow | Rendered images alone do not preserve editable editor project structure |
| Independent component animation clock semantics | Before implementing that capability in P1 | Define relation to ship frame exposures and playback speed |
| Shared editor capability boundaries | P7 | Require multiple real editor use cases before extraction |
| TH07 source-format and local import contract | P2 | Establish from W1/W2 source audits; never commit original files |
| TH07 simulation tick, coordinate and RNG contracts | Before P2/P3 implementation | Derive from reference evidence and original-game validation; W0 approves shared interfaces |
| ECL/stage data ownership and runtime semantics | P4 | Keep stage content separate from interpreter/runtime mechanics |
| Mod manifest, dependency, and compatibility contract | P8 | Data-driven content only if separately approved; executable code deferred |
| Online service architecture | P9 | Offline editor and local TH07 use must remain usable |
| Collaborative editing and co-op networking model | P10 | Treat collaboration and real-time co-op as separate feasibility problems |

## TH07 conversion prerequisites (separate from editor defects)

- W1 gameplay research is in progress; reference-port observations must remain distinct from original-game-confirmed behavior.
- W2 local source/data discovery is blocked until the owner confirms the local TH07 installation path and safe import boundary.
- W3 DonPachi removal is complete and present on main in commit `29b4db8`. The exact-head Import, compile, smoke, and regression CI check passed. No active W3 removal task remains.
- TH07 runtime implementation remains gated by P2–P6 and W0-approved contracts.

## Explicitly not current issues

The following are deferred product directions, not missing fixes that should interrupt active work:
- Story and Roguelite modes.
- Cloud saves, online profiles, community services, and leaderboards.
- Collaborative editing and co-op gameplay.
- Executable mods, custom editor panels, and arbitrary mod scripting.
- A general-purpose plugin framework or a second editor implementation.

See [ROADMAP.md](../ROADMAP.md) for commitment levels and sequencing.

## Validation baseline

On 2026-12-23, all three GitHub Actions check runs attached to main commit `85c4b240f84147afd5573fa32b46870fc370661f` completed successfully:
- Import, compile, smoke, and regression tests.
- Android debug APK export and smoke verification.
- Linux desktop archive export and smoke verification.

This is a passing automated baseline, not closure of the physical-device, end-to-end interaction, or asset round-trip gaps listed above.
