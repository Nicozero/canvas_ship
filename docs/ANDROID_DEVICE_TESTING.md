# Android Device Testing

DANKYANZ writes an automatic device-run report from the Godot 4.8 Android Editor. It requires no Termux:API, OpenAI API key, ADB, or background bridge.

## Automatic report contents

The AndroidTestReporter autoload writes to reports/android/ inside a writable project checkout. If res://reports/android/ cannot be created (for example, in an exported APK), it falls back to user://reports/android/.

- latest_report.md: run metadata, startup/navigation checks, native Logger errors and warnings, frame pacing, memory/object/orphan deltas, UI audit findings, and editor performance snapshot.
- latest_report.json: the same structured diagnostic data for scripts and analysis.
- latest_main_menu.png, latest_main.png, etc.: the first screenshot captured for each distinct scene visited during the run. The report also lists old latest_*.png files for scenes not visited this run; it leaves those files untouched and does not count them as current evidence.

The report is refreshed after scene captures, every five seconds, on app pause/close, and when the reporter exits. PNG readback/save duration is recorded separately. Frame-time percentiles use a bounded ring buffer and exclude a short cooldown after scene transitions, captures, and app resume. The all-frame maximum remains visible as a separate spike metric.

## Diagnostics and interpretation

### Native runtime Logger

Godot 4.5+ provides the Logger API used by this Godot 4.8 project. The reporter registers its logger early and stores structured engine, GDScript, shader, and warning events in bounded, mutex-protected queues. It does not call print/push_error/push_warning from logger callbacks. Ordinary print() output is intentionally omitted.

The report includes captured error/warning counts and dropped-entry counts. Release builds may not include GDScript backtraces unless debug/settings/gdscript/always_track_call_stacks is enabled. Enabling that setting is optional and can increase diagnostic overhead.

### Performance and memory

- Wall-clock FPS and accumulated process-frame deltas are separate because startup, backgrounding, scene loads, and synchronous screenshot readback do not necessarily appear as normal frame deltas.
- Steady-state p50/p95/p99/max frame times exclude cooldown frames around transitions and captures. The all-frame maximum is retained to show the largest observed spike.
- Static memory is unavailable in release exports and is reported as unavailable rather than interpreted as zero usage.
- Object, node, and orphan-node counts are sampled once per second. Scene snapshots include deltas from the first runtime sample; they are diagnostic deltas, not proof that a particular scene caused a leak.
- The editor snapshot preserves the keys returned by main.gd, including sync counters, input/button timing, domain timing dictionaries, and canvas render diagnostics.

### Read-only UI audits

For each captured scene, the reporter inspects visible controls without changing editor state:

- Nested ScrollContainer pairs whose vertical scrollbars are active.
- Visible BaseButton and LineEdit controls smaller than the approximate 48dp target threshold.
- Interactive controls whose global rectangles extend outside the calculated display safe rectangle.

These are heuristic findings. DPI, window scaling, platform safe-area coordinates, and intentional compact controls can produce false positives. Review the paths and screenshots before changing UI layout. This is not a complete accessibility certification.

### What is and is not automatic

The reporter can verify that the configured startup scene loaded, observe scene-change signals, confirm screenshots were saved, collect supported Logger events, and sample runtime/layout diagnostics.

It does not automatically validate drawing, erasing, fill, undo/redo, playback semantics, timeline editing, touch accuracy, or save/load correctness. Those require interaction-level tests; the report deliberately marks gameplay/editor behavior as not automated. A successful screenshot or clean Logger count does not prove those workflows work.

## Button visual smoke test

GitHub Actions runs `tests/button_visual_smoke.gd` with Xvfb and Mesa software rendering (not Godot headless mode). It renders one styled button in normal, hover, mouse-pressed, touch-pressed, and disabled states, compares the same-run button crops to confirm each state changes visible pixels, and saves a five-state contact sheet.

The test also instantiates the real Main Menu and Asset Studio scenes, audits every visible Button for non-zero bounds, resolvable normal/hover/pressed/disabled styleboxes, visible text/font data, valid icon dimensions, and sizing against the combined minimum size. Scene screenshots and `button_states.png` are uploaded as the `button-visual-evidence` CI artifact for seven days.

This is a rendered-state smoke test, not a golden-image test: it avoids brittle pixel-perfect baselines across different fonts and Mesa versions. Review the uploaded PNGs for visual regressions that require human judgment. Android GPU rendering and touch appearance still need device review.

## Android setup

1. Keep the Git checkout in a folder shared with Android apps, for example /sdcard/Projects/canvas_ship.
2. Open that exact folder as a project in Godot Android Editor.
3. In Termux, enter the same checkout and pull the branch you want to test: cd /sdcard/Projects/canvas_ship && git pull --ff-only.
4. Return to Godot Android Editor, let the project finish importing, then run it.
5. Navigate through the scenes you want captured, such as Main Menu and Asset Studio.
6. Stop the game normally, or background/close it, so the reporter can flush its latest snapshot.
7. Review reports/android/latest_report.md, latest_report.json, and the generated PNGs.

The screenshots contain the Godot game viewport, not Android system UI or Godot editor chrome. The project checkout must be writable by Godot Android Editor. An exported game's res:// is read-only, so its reports are written to user:// instead.

## Upload results with Termux

After reviewing the report and screenshots, run these commands from the checkout:

    git status --short
    git add reports/android/
    git commit -m "test(android): add device run report"
    git push

No pull request is required for generated test artifacts. Push them to the branch containing the code that was tested. If you tested a different branch, switch to that same branch before committing the report.

## Limitations

- A scene is captured once per game run. Re-entering the same scene does not overwrite its screenshot during that run. Older screenshots for unvisited scenes are reported as stale but are not deleted.
- Frame-time and memory values are sampled while the reporter is active; short-lived spikes between samples may be missed.
- Percentiles are calculated from the most recent 2,000 eligible steady-state frames, not the entire session.
- The cooldown reduces capture/transition contamination but cannot identify every possible stall source.
- Static memory and orphan-node monitors are unavailable in release exports; zero/unavailable must not be interpreted as no memory or leak risk.
- UI audits are geometry heuristics and require screenshot/manual review.
- Runtime Logger captures the engine's structured error/warning stream; ordinary print output is intentionally not stored.
- The Git commit is shown as unavailable if the editor cannot read the checkout's .git metadata (for example, if the project was copied without its Git directory).

When the Asset Studio emits its startup completion signals, the report also records the menu-tap-to-usable-editor duration and staged startup phase timings (theme, state load, overlays, workspace, layout, and view initialization). These measurements are observations, not pass/fail performance targets.
