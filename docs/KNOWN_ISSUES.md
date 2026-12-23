# DANKYANZ Known Issues and Validation Gaps

**Status:** Living list of verified outstanding work  
**Last reconciled:** 2026-12-23

This document separates known implementation gaps and uncompleted validation from future product ideas. A deferred roadmap feature is not automatically a defect. Items are based on the current repository documentation, source references, and test coverage; re-check the source before implementing a fix.

## Active editor and workflow gaps

### KI-001 — Physical Android and desktop acceptance is incomplete

**Status:** Open  
**Evidence:** `docs/WORKFLOW_REDESIGN.md` Batch A records physical Android/desktop workflows as outstanding. Headless CI and exported builds do not prove real touch, scroll, orientation, or desktop interaction quality.

**Needed**
- Run the complete editor workflow on a physical Android device.
- Validate desktop/landscape behavior with mouse and keyboard.
- Record device, viewport, Godot version, commit, and reproducible issues in the test report.
- Verify the editor remains usable across orientation and compact viewport changes.

### KI-002 — End-to-end timeline workflows and independent scrolling need more validation

**Status:** Open  
**Evidence:** `docs/WORKFLOW_REDESIGN.md` Batch B leaves independent horizontal/vertical scrolling, destructive-operation reference safety, and broader end-to-end workflow coverage unchecked.

**Needed**
- Verify frame scrolling and layer scrolling do not steal or move each other's input.
- Exercise selection auto-scroll, empty/populated/shared cels, Make Unique, clear, reorder, duplicate, delete, and layer locks.
- Repeat the workflows with touch and mouse input.
- Preserve existing timeline smoke coverage and add end-to-end checks where gaps remain.

### KI-009 — Data-bearing profile-switch save/reload regression is missing

**Status:** Open  
**Milestone:** P0 — Editor stabilization  
**Evidence:** `tests/test_runner.gd` covers profile switching with undo/redo, and separate tests cover persistence and asset/project round trips. The current regression suite does not combine a real data edit, switching to another profile, saving, and reloading into one end-to-end workflow.

**Needed**
- Make a data-bearing edit to one profile (for example, change a pixel in an existing cel).
- Switch to a different profile, then save and reload the project through the normal persistence path.
- Verify the edited pixel and its owning profile data are preserved, and that the expected active profile is restored.
- Keep the test independent of UI timing; use the production state and persistence APIs.

### KI-003 — Animation authoring is not yet complete

**Status:** Open  
**Evidence:** Existing frame/cel playback, onion skin, FPS, Loop/Once/Ping-Pong, and Follow/Hold/Reverse component mapping are implemented. The workflow specification still lists clip/exposure organization, directional states, mirrored/independent left/right animation, and component synchronization improvements as planned.

**Needed**
- Define clip/exposure timing semantics without introducing a competing animation model.
- Implement Idle/Left/Right states and explicit per-layer/component mirroring rules.
- Test asymmetric attachments, preview/canvas playback separation, save/reload, and export.
- Define independent component clocks only if a real workflow requires them.

### KI-004 — Play mode is still a sandbox, not the production game runtime

**Status:** Open  
**Evidence:** `scripts/play_mode.gd` opens `PlaytestOverlay`; `docs/CODEBASE.md` and `docs/WORKFLOW_REDESIGN.md` explicitly describe Stage 01 as a deterministic sandbox scenario rather than a general stage-data system or full runtime.

**Needed**
- Keep the sandbox as a fast editor validation tool.
- Complete the P2 saved-asset runtime proof separately.
- Do not count Stage 01 sandbox coverage as completion of P2 or P4.
- Move validated gameplay behavior into a runtime that does not depend on editor UI or sandbox-only code.

### KI-005 — Pivot and muzzle/hardpoint metadata are not yet a formal asset contract

**Status:** Open  
**Evidence:** `AssetRenderer.get_gun_muzzles()` currently derives muzzle positions from mounted gun placement with a fixed local offset. There is no documented, versioned gameplay metadata contract for ship pivots and authorable hardpoint positions.

**Needed**
- Add only the minimum pivot and muzzle/hardpoint fields required for P2.
- Define coordinate origin, local/parent coordinate space, and mirrored/rotated transform behavior.
- Formalize and version the schema in P3.
- Add tests for runtime use and serialization round-trip.

### KI-006 — Asset interchange needs representative end-to-end round-trip validation

**Status:** Open  
**Evidence:** JSON asset/project import/export, PNG/spritesheet export, animation metadata export, and selected JSON round-trip tests exist. The editor workflow still lists representative import/export compatibility and complete save/reload/export validation as outstanding.

**Needed**
- Exercise Create → Save → Export → Import → Load → Compare on representative assets and a project.
- Compare editable pixels, layers, frames, cel sharing, timing, mounted transforms, stable IDs, and P2 gameplay metadata.
- Document which information is in editable JSON/metadata versus rendered PNG/spritesheet output.
- Verify malformed and unsupported imports fail safely.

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
| Exact pivot and hardpoint field names/coordinate convention | P2, formalized in P3 | Start with only fields the runtime proof consumes |
| Editable JSON/metadata versus PNG/spritesheet package contract | P3 | Rendered images alone do not preserve editable project structure |
| Independent component animation clock semantics | Before implementing that capability in P1 | Define relation to ship frame exposures and playback speed |
| Shared editor capability boundaries | P5 | Use Ship and Bullet as real cases before extracting abstractions |
| Enemy/stage data format and runtime ownership | P4–P6 | Do not turn the sandbox schedule into a premature stage framework |
| Mod manifest, dependency, and compatibility contract | P7 | Data-driven content first; executable code deferred |
| Online service architecture | P9 | Offline editing and local gameplay must remain usable |
| Collaborative editing and co-op networking model | P10 | Treat collaboration and real-time co-op as separate feasibility problems |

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
