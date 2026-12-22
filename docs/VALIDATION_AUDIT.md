# Batch A — Stabilization Audit

**Date:** 2026-12-22  
**Branch inspected:** `main`  
**Audited commit:** `4844f314137ec66d3a96d5605191de99407097f6`

## Automated validation

The GitHub Actions run associated with the audited commit completed successfully.

The workflow installs Godot 4.8 and runs:

1. Resource import with parse/error detection.
2. Compilation of every GDScript file.
3. The main state/editor regression runner.
4. Canvas touch gesture smoke test.
5. Radial control multi-touch smoke test.
6. Playtest overlay smoke test, including Stage 01 formations, boss phases, collision bounds and stage clear.
7. Main-scene startup smoke test.

This is evidence that the checked commit passed the configured headless CI suite. It is not evidence of physical Android sensor behavior, touch ergonomics on a real device, or a packaged Android export/install test.

## Findings

### 1. Tilt control is accelerometer-based

The playtest overlay reads `Input.get_accelerometer()`, stores a neutral sample, applies a deadzone and scales the tilt vector. The UI labels the option "Gyro", but the implementation is accelerometer-based tilt steering, not gyroscope angular-rate control.

The existing automated playtest smoke test does not inject sensor readings or assert tilt response. Validate neutral calibration, both steering axes, direction, sensitivity, deadzone and behavior when the sensor is unavailable on a physical Android device. Consider renaming the UI to "Tilt" unless true gyroscope input is intentionally implemented later.

### 2. No open pull requests

The repository currently reports no open pull requests. The branch list contains roughly forty branches beyond the default branch.

### 3. Branches are not safe to bulk-delete

Comparisons against `main` show that most old branches have diverged and contain commits not reachable from `main`. This can happen when work was integrated by squash merge, so ahead/behind counts alone do not prove whether the branch's changes are already present.

One old shared-cel-content branch is strictly behind `main`; the other branches require content/diff review before deletion or merging. Do not bulk-delete or merge the remaining branches based only on their names or ahead/behind counts.

### 4. Documentation consistency

The codebase guide contained a malformed source-map row separator and omitted the current full CI command sequence. The compile-check script also described the project as Godot 4.7 while the project and CI use Godot 4.8. These documentation inconsistencies are corrected alongside this audit.

## Remaining Batch A work

- Run the full editor workflow manually on desktop: draw, select, scroll timeline and layer lists, link/share cels, Make Unique, undo/redo, save/reload, import/export and playtest.
- Repeat touch and orientation checks on a physical Android device.
- Verify accelerometer steering on hardware and decide whether the UI should say "Tilt" or whether a real gyroscope implementation is desired.
- Review divergent branch diffs individually before retiring old branches.
- Verify Android export, installation and startup on a target device.

## Audit boundary

No Godot runtime was available in this repository inspection session, so no local test command was executed here. The reported automated result comes from the GitHub Actions run for the audited commit.
