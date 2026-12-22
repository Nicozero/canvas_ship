# Godot 4.8 compatibility audit

**Audit baseline:** `main` after PR #102  
**Engine:** Godot 4.8.0, GDScript, GL Compatibility  
**Reference:** [Upgrading from Godot 4.7 to 4.8](https://docs.godotengine.org/en/stable/tutorials/migrating/upgrading_to_godot_4.8.html)

This audit checks the project's actual GDScript and Android project files against the official 4.8 migration guide. It does not treat every engine change as applicable to this game.

## Findings

| Godot 4.8 change | Repository finding | Action |
|---|---|---|
| `Image.compress()` and `Image.compress_from_channels()` replace `astc_format` with `profile` | No calls found in production scripts or Editor v2 services | No migration required; review the 4.8 signature if compression is introduced |
| Built-in `Alt+Enter` fullscreen shortcut | No custom Enter/Alt+Enter fullscreen handler or `ui_toggle_fullscreen` override found | Keep the engine shortcut; do not add a competing custom handler |
| GDScript cannot inherit from its own inner class | No inner class declarations found in the audited production scripts, Editor v2 command/domain/service modules, or regression runner | No migration required; compile check remains enabled |
| `GodotApp.java` moved under `android/build/dataLib/src/main/java/com/godot/game/` | No custom `android/build` template or `GodotApp.java` file is committed | No stale path to update; re-audit if a custom Android build template is added |
| `DisplayServer.orientation_changed` parameter becomes `SensorOrientation` | No connection or handler found | No migration required |
| `DisplayServer.get_display_cutouts()` and `get_display_safe_area()` gain an optional screen parameter | No calls found | No migration required; use the explicit screen argument if multi-display handling is added |
| `ClassDB.can_instantiate()` no longer checks global script classes | No calls found | No migration required |
| ScriptEditor inheritance changes to EditorDock | No editor plugin or ScriptEditor extension exists in this game project | Not applicable |
| Gamepad gyro automatic calibration | Playtest steering uses `Input.get_accelerometer()`, not gamepad gyro APIs | Not applicable; keep accelerometer neutral-position calibration |

## CI guardrail

GitHub Actions installs the pinned Godot-4-compatible GDScript Toolkit release `gdtoolkit==4.8.0` on Python 3.13 and runs `gdlint scripts editor_v2 tests`. The root `.gdlintrc` raises file-size limits for established orchestration/state modules and disables only the two presentation-only rules that fail on the existing baseline: `max-line-length` (205 existing lines exceeded 140 characters, including a 548-character performance overlay string) and `class-definitions-order` (31 ordering-only findings). Naming, parser, correctness, whitespace, and anti-pattern checks remain enabled. Unused locals/arguments and trailing whitespace reported by the first lint run were corrected rather than suppressed.

The pinned GDScript lint gate passed in Godot CI run #1483. The same run passed Godot 4.8 import, full compile, regression, Editor v2, touch, responsive-layout, and main-scene checks. Lint does not replace Godot compilation.

## Remaining release checks

- Android export templates, SDK/Gradle setup, APK export, and installation are not validated by this source audit.
- Accelerometer calibration, safe-area layout, PopupMenu/OptionButton touch behavior, and sustained drawing latency still require physical-device testing.
- Do not commit generated `android/build` files solely to satisfy this audit; add the custom build template only if an export plugin or native extension requires it.
