# Android Device Testing

DANKYANZ includes an automatic visual report writer for manual testing in the Godot 4.8 Android Editor. It does not require Termux:API, an OpenAI API key, ADB, or a background bridge.

## How it works

The `AndroidTestReporter` autoload starts with the project and:

1. Reads the current Git commit from the checkout's `.git` metadata when available.
2. Waits for the active scene to finish rendering.
3. Captures the root game viewport as a PNG.
4. Repeats the capture when the active scene changes, such as Main Menu to Asset Studio.
5. Updates `reports/android/latest_report.md` with the run ID, timestamp, Godot version, platform, viewport size, Git commit, scene capture status, and screenshot paths.

Expected output after opening the main menu and then Asset Studio:

```text
reports/android/
├── latest_report.md
├── manual_checks.md
├── latest_main_menu.png
└── latest_main.png
```

The screenshot is the Godot game viewport, not the Android status bar or Godot editor chrome. `latest_report.md` is a visual capture record; it does not claim that gameplay assertions passed or automatically collect the complete Godot debugger log. Check the Godot Output and Debugger panels for script/runtime errors. Record actual device results in `manual_checks.md`; that separate checklist is created once and is not overwritten when a new run report is generated.

## Android setup

1. Keep the Git checkout in a folder shared with Android apps, for example `/sdcard/Projects/canvas_ship`.
2. Open that exact folder as a project in Godot Android Editor.
3. In Termux, enter the same checkout and pull the branch you want to test:

   ```sh
   cd /sdcard/Projects/canvas_ship
   git pull --ff-only
   ```

4. Return to Godot Android Editor. Let the project finish importing, then run the project.
5. Open Asset Studio from the main menu and perform the manual tests. The reporter captures the main menu and each scene it visits once per run.
6. Stop the game after testing. The report, PNGs, and persistent manual checklist are in the checkout.
7. Open `reports/android/manual_checks.md` in a text editor. Record the device/date, change each test result to `PASS` or `FAIL`, and add reproduction notes for failures. The reporter creates this file only once, so your results survive later game runs.

If the report is not created, check the Godot Output panel for an `AndroidTestReporter` error. The project folder must be writable by Godot Android Editor. The reporter deliberately writes under `res://reports/android` rather than `user://`, because Termux needs to access the same files through the Git checkout. This workflow is for running the project in the Godot editor; an exported game's `res://` is read-only.

## Upload results with Termux

After reviewing the report and recording actual results in `reports/android/manual_checks.md`:

```sh
cd /sdcard/Projects/canvas_ship
git status --short
git add reports/android/
git commit -m "test(android): add device run report"
git push
```

No pull request is required for the report upload. Push it to the branch containing the code that was tested. If you tested a different branch, switch to that same branch before committing the report.

## Limitations

- The screenshot captures the game viewport only. It does not capture Android system UI or the Godot editor interface.
- A scene is captured once per game run, when first visited. Re-entering the same scene does not overwrite its screenshot during that run.
- Godot does not expose a supported GDScript API for reading the complete engine/debugger log. Runtime errors must still be checked in Godot's Output/Debugger panels.
- A report marked `CAPTURED` means the PNG was written successfully; it is not a gameplay or editor test pass.
- `manual_checks.md` persists across runs. Reset its result fields yourself when starting a fresh test cycle; do not treat `NOT TESTED` entries as passed.
- The Git commit is shown as `unavailable` if the editor cannot read the checkout's `.git` metadata (for example, if the project was copied without its Git directory).
