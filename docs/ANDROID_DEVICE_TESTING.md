# Android Device Testing

DANKYANZ writes an automatic device-run report from the Godot 4.8 Android Editor. It requires no Termux:API, OpenAI API key, ADB, or background bridge.

## Automatic report contents

The `AndroidTestReporter` autoload writes to `reports/android/` inside the project checkout:

- `latest_report.md`: run metadata, startup/scene-navigation checks, capture results, observed frame-time/FPS statistics, sampled static memory, and object count.
- `latest_main_menu.png`, `latest_main.png`, etc.: the first screenshot captured for each distinct scene visited during the run.

The report is refreshed after each scene capture and once more when the game exits, so the final performance samples are included. Performance measurements are observations, not quality thresholds. A screenshot marked `CAPTURED` confirms that the PNG was written; it does not prove the scene's controls or gameplay work.

## What is and is not automatic

The reporter can verify that a startup scene exists, observe scene-change signals, and confirm whether screenshots were saved. It also records frame timing and runtime memory/object-count samples. After the editor is opened, the report includes per-phase startup timings for theme setup, saved-state loading/normalization, overlay and workspace construction, layout settling, canvas refresh, frame strip, timeline, inspector, and preview. These phase values are elapsed wall time for each named stage; they identify where startup time is spent but are not pass/fail thresholds.

It does not automatically validate drawing, erasing, fill, undo/redo, playback semantics, timeline editing, touch accuracy, or save/load correctness. Those require interaction-level tests; the report deliberately marks them as not automated rather than claiming a pass. Godot does not expose a supported GDScript API for reading the complete engine Output/Debugger log, so inspect those panels when investigating script/runtime errors.

## Android setup

1. Keep the Git checkout in a folder shared with Android apps, for example `/sdcard/Projects/canvas_ship`.
2. Open that exact folder as a project in Godot Android Editor.
3. In Termux, enter the same checkout and pull the branch you want to test:

   ```sh
   cd /sdcard/Projects/canvas_ship
   git pull --ff-only
   ```

4. Return to Godot Android Editor, let the project finish importing, then run it.
5. Navigate through the scenes you want captured, such as Main Menu and Asset Studio.
6. Stop the game normally so the reporter can write its final metrics snapshot.
7. Review `reports/android/latest_report.md` and the generated PNGs.

The screenshots contain the Godot game viewport, not Android system UI or Godot editor chrome. The reporter writes under `res://reports/android` so Termux can access the same files through the checkout. The project folder must be writable by Godot Android Editor. This workflow is for running the project in the editor; an exported game's `res://` is read-only.

## Upload results with Termux

After reviewing the report and screenshots:

```sh
cd /sdcard/Projects/canvas_ship
git status --short
git add reports/android/
git commit -m "test(android): add device run report"
git push
```

No pull request is required for generated test artifacts. Push them to the branch containing the code that was tested. If you tested a different branch, switch to that same branch before committing the report.

## Limitations

- A scene is captured once per game run. Re-entering the same scene does not overwrite its screenshot during that run.
- Frame-time and memory values are sampled while the reporter is active and may not include short-lived spikes between samples.
- Minimum/maximum FPS are derived from observed frame times; they are not device certification metrics.
- Runtime debugger errors are not collected. Check Godot Output and Debugger panels directly.
- The Git commit is shown as `unavailable` if the editor cannot read the checkout's `.git` metadata (for example, if the project was copied without its Git directory).
