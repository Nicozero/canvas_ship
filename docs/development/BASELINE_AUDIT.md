# DANKYANZ Baseline Audit

**Audit date:** 2026-12-22  
**Repository:** `Nicozero/canvas_ship`  
**Default branch inspected:** `main`  
**Baseline commit:** `aedf8bd825d39ab092052ab85b14fb17a3fd57d9`  
**Engine target:** Godot 4.8, GDScript, GL Compatibility

## Scope and method

This audit read the current repository tree, project settings, startup scenes, editor composition code, timeline and tooltip controls, existing validation scripts, CI workflow, architecture/workflow documents, and the relevant repository skills. It also reviewed the two Android screenshots stored in the repository's earlier screenshot commit (`7c0b15b`); those image files are no longer present on the current branch.

The audit is source-based plus historical screenshot review. It is not a physical-device benchmark. The repository connector does not provide a local Godot runtime, so no local engine command was executed during this inspection.

## Skill usage

The repository contains 16 Godot skill directories. The following six skill files were read and used for this audit:

- `.agents/skills/godot-ui-control/SKILL.md`
- `.agents/skills/godot-gdscript/SKILL.md`
- `.agents/skills/godot-gdscript-headless-testing/SKILL.md`
- `.agents/skills/godot-nodes-scenes/SKILL.md`
- `.agents/skills/godot-signals-groups/SKILL.md`
- `.agents/skills/godot-resources/SKILL.md`

The remaining skills were inventoried but not treated as applicable to this UI/layout and input audit. For subsequent changes, read the specific skill before editing and follow its validation steps.

## Repository and runtime baseline

- The current `main` head is `aedf8bd825d39ab092052ab85b14fb17a3fd57d9`, with commit message `fix: activate Android editor buttons on touch-down (#78)`.
- `project.godot` targets Godot 4.8, uses a 720×1280 base viewport, portrait handheld orientation, `canvas_items` stretch mode, `expand` aspect, and GL Compatibility.
- Startup routing is correct: `project.godot` opens `scenes/main_menu.tscn`; the menu opens `scenes/main.tscn`; the latter attaches `scripts/main.gd`. No scene-routing change is warranted.
- The repository currently has 83 branches. This audit did not delete, merge, or rewrite branches. Branch divergence must be reviewed by content rather than branch names or ahead/behind counts.
- Existing architecture documents already describe the state/cel model and staged editor workflow. Do not replace those systems without a reproducible defect.

## Confirmed UI layout defect

The historical Android screenshots show two distinct problems:

1. In portrait layout, the editor controls occupy only the upper portion of the available app area, leaving a large unused black region below.
2. Selecting the landscape layout while the device viewport remains portrait creates a side-by-side workspace squeezed into a portrait-shaped viewport. The current setting changes the workspace layout axis; it does not request a physical Android orientation change.

The first issue has a confirmed source-level cause. In `scripts/main.gd::_apply_layout_orientation()`, portrait mode sets the canvas host's `size_flags_stretch_ratio` to `0.0`. The canvas host is the only vertically expanding child in the portrait `BoxContainer`; a zero stretch ratio prevents it from receiving the spare height. The side panel keeps its 290 px minimum height, so the remaining workspace space is left unused.

**Repair included with this audit:** portrait canvas stretch ratio is set to `1.0`, allowing the canvas to consume the available vertical workspace. A new `tests/editor_layout_smoke.gd` checks portrait and landscape workspace fill, and CI runs it. The follow-up orientation change maps Auto / Port / Land to Godot's Android screen-orientation API. Android receives sensor, portrait, or landscape orientation requests; desktop retains the layout-preview behavior. The API mapping is covered by the layout smoke test, while actual device rotation still requires hardware validation.

## Input delay: what is and is not proven

- The latest toolbar/button fix sets `BaseButton.ACTION_MODE_BUTTON_PRESS` in `ThemeFactory.style_button()`, `style_danger_button()`, and `main.gd::_bind_btn()`.
- The regression test `test_android_buttons_activate_on_press()` checks only the configured `action_mode` property on two newly created buttons. It does not dispatch an Android touch event through a mounted toolbar button and assert when its callback runs.
- `tests/touch_smoke.gd` calls the canvas's private `_pointer_down()` method directly. `tests/radial_touch_smoke.gd` calls the radial control's `_gui_input()` directly. These are useful component tests, but not full Android input-pipeline tests.
- `TooltipManager` has a 450 ms hold-to-show threshold. A normal short tap should not wait for that threshold; if the tooltip is actually shown, the release click is intentionally suppressed to avoid accidental activation.
- The 450 ms save timer delays disk serialization after edits settle; it does not intentionally delay button callbacks or immediate view updates.
- Current callback diagnostics measure synchronous work after the callback begins. The input diagnostics now timestamp the app-level pointer event in `_input` and record elapsed time to editor button/context-menu callback start. This isolates event-routing delay from callback execution cost, but does not include time before Godot receives the OS event or time until the next rendered frame.

**Conclusion:** the press-on-down setting is present, and the editor now reports app-input-to-callback latency separately from callback execution time. The new smoke test validates metric plumbing with synthetic input; the reported device delay still requires real Android measurements, including OS delivery and first visible feedback.

## Performance baseline

The debug overlay exposes FPS, process/physics time, memory, object/node counts, draw calls/primitives, full/scoped sync counts and durations, per-view refresh durations, and synchronous callback durations.

The overlay smoke test supplies a synthetic metrics dictionary. It verifies labels and callback timing plumbing, not actual device performance. No Android frame-time, memory, input-latency, or thermal benchmark is available from this audit. Do not claim performance improved without measured before/after data.

## Timeline and touch workflow observations

- `TimelineView` is one `ScrollContainer` with both horizontal and vertical scrolling enabled. Its rows combine persistent layer labels with frame/cel columns. This is compact, but horizontal frame movement and vertical layer movement share one scroll surface; verify touch-axis arbitration on hardware before redesigning it.
- Existing tests cover data-level cel sharing, Make Unique, undo/redo, frame operations, component transforms, and several touch helpers. They do not replace full editor acceptance on device.
- Portrait and landscape layout must be checked at actual viewport sizes, including safe areas and orientation changes.

## Automated validation at the baseline

The GitHub Actions run for the baseline commit completed successfully. Its single job passed resource import, GDScript compilation, the regression runner, canvas touch smoke, radial multi-touch smoke, playtest smoke, timeline workflow smoke, performance-overlay smoke, and main-scene startup.

This is evidence of a successful headless CI run only. It does not establish correct Android layout, physical touch latency, sensor behavior, Android export/install, or visual quality on the target device.

## Next work, in order

1. Verify the new portrait/landscape layout smoke test in CI and review the actual rendered Android layout after the stretch-ratio repair.
2. Decide and implement the intended behavior of the Android `Auto / Port / Land` setting: layout-only preview or actual device orientation control.
3. Add an input-pipeline diagnostic that timestamps touch event receipt, button `pressed`, callback start/end, and visible UI feedback; then profile on the target phone.
4. Validate independent horizontal/vertical timeline scrolling and the full layer/frame/cel workflow on desktop and Android.
5. Capture real performance baselines before selecting further optimizations.

## Audit boundary

No physical Android device was connected during this audit. No Android export/install test was run. No repository branches were changed. The portrait stretch-ratio repair and its automated layout regression test are committed separately from any future device-only orientation or input-latency work.
