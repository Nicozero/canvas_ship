# DANKYANZ — Shmup Asset Studio (Godot 4.8)

Modular, Android-first pixel art editor for shoot-'em-up assets built directly in **Godot 4.8** (`GL Compatibility` renderer).

## Code documentation

- [Codebase Guide](docs/CODEBASE.md) — runtime flow, module ownership, project structure and test commands.
- [Data Model Reference](docs/DATA_MODEL.md) — asset, layer/frame/cel, sharing, component-instance and persistence concepts.
- [Baseline Audit](docs/development/BASELINE_AUDIT.md) — verified repository state, UI/input findings, and validation boundaries.
- [Colab Graphics Testing](docs/COLAB_GRAPHICS_TESTING.md) — Godot 4.8 Colab validation, software-rendered captures, and screenshot review workflow.
- [Editor v2 Rebuild Plan](docs/EDITOR_V2_REBUILD_PLAN.md) — architecture decision, module ownership, migration gates, and acceptance criteria.
- [Editor v2 Reference Matrix](docs/development/EDITOR_V2_REFERENCE_MATRIX.md) — current test coverage, known gaps, and required migration fixtures.

## Project planning

The product direction and proposed development phases are documented in [ROADMAP.md](ROADMAP.md). The active editor workflow and staged redesign are specified in [docs/WORKFLOW_REDESIGN.md](docs/WORKFLOW_REDESIGN.md). The roadmap records candidate future features; it does not imply that deferred gameplay, online, or community systems are currently implemented.

## Editor redesign

The workflow specification records the inspected baseline, target timeline/cel behavior, integrated component editing, preserved shmup features, and deferred gameplay ideas.

## How to Open in Godot 4.8
1. Download the repository ZIP from GitHub and extract it, or clone the repository.
2. Open **Godot 4.8** -> choose **Import** -> select this project's `project.godot`.
3. Let Godot import the project and generate its local `.godot/` cache, then press **Play (▶)** to launch.

## Google Colab Graphics Testing

Open [`tools/colab_graphics_test.ipynb`](tools/colab_graphics_test.ipynb) in Google Colab to run the automated checks and capture scene screenshots for visual review. See [Colab Graphics Testing](docs/COLAB_GRAPHICS_TESTING.md) for setup and limitations.

## Run Validation (Godot 4.8)

Run these commands from the repository root. Import first on a fresh checkout so Godot registers global script classes.

Install and run the pinned static GDScript linter:

```sh
python -m pip install gdtoolkit==4.8.0
gdlint scripts editor_v2 tests
```

```sh
godot --headless --path . --import
godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/touch_smoke.gd
godot --headless --path . --script res://tests/radial_touch_smoke.gd
godot --headless --path . --script res://tests/playtest_smoke.gd
godot --headless --path . --script res://tests/timeline_smoke.gd
godot --headless --path . --quit-after 300
```

GitHub Actions also runs the Editor v2 model, domain, repository, workspace, persistence, export, timeline, input, rendering, animation, and inspector smoke suites. The workflow is the authoritative list of automated checks. Headless validation does not replace physical Android sensor, touch, APK-install, or desktop acceptance testing.

## Android Debug Build

The **Android Debug** export preset targets ARM64 and uses the provisional package ID **com.nicozero.dankyanz**. CI installs Godot 4.8 export templates and the Android SDK, exports a debug-signed APK, verifies the package/signature/ARM64 payload, and uploads the APK as the **dankyanz-android-debug** workflow artifact. This is a debug build, not a release-signed store artifact.

With Godot 4.8, matching export templates, Java 17, and Android SDK packages installed:

~~~sh
mkdir -p build/android
godot --headless --editor --path . --quit
godot --headless --path . --export-debug "Android Debug" build/android/dankyanz-debug.apk
~~~

See [the device acceptance matrix](docs/development/ANDROID_DEVICE_QA.md) before treating an APK as release-ready. Headless export does not validate physical touch, sensors, safe areas, or frame pacing.

## Linux Desktop Build

The **Linux/X11** preset exports an x86_64 release executable with the project resources embedded. CI smoke-tests the exported executable headlessly, packages it as a ZIP, and uploads the **dankyanz-linux-x86_64** artifact. This archive targets 64-bit desktop Linux and is separate from the Android APK.

~~~sh
mkdir -p build/desktop
godot --headless --editor --path . --quit
godot --headless --path . --export-release "Linux/X11" build/desktop/dankyanz-linux-x86_64
chmod +x build/desktop/dankyanz-linux-x86_64
(cd build/desktop && zip -j dankyanz-linux-x86_64.zip dankyanz-linux-x86_64)
~~~

## Android Termux Bridge

Use the [GitHub-backed Termux bridge](docs/TERMUX_GITHUB_BRIDGE.md) to request allowlisted device checks and test commands from ChatGPT through GitHub, without an OpenAI API key. The Android agent polls GitHub outbound and never exposes an inbound shell.

## Run Validation (Godot 4.8)

Run these commands from the repository root. Import first on a fresh checkout so Godot registers global script classes.

Install and run the pinned static GDScript linter:

```sh
python -m pip install gdtoolkit==4.8.0
gdlint scripts editor_v2 tests
```

```sh
godot --headless --path . --import
godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/touch_smoke.gd
godot --headless --path . --script res://tests/radial_touch_smoke.gd
godot --headless --path . --script res://tests/playtest_smoke.gd
godot --headless --path . --script res://tests/timeline_smoke.gd
godot --headless --path . --quit-after 300
```

GitHub Actions also runs the Editor v2 model, domain, repository, workspace, persistence, export, timeline, input, rendering, animation, and inspector smoke suites. The workflow is the authoritative list of automated checks. Headless validation does not replace physical Android sensor, touch, APK-install, or desktop acceptance testing.

## Android Debug Build

The **Android Debug** export preset targets ARM64 and uses the provisional package ID **com.nicozero.dankyanz**. CI installs Godot 4.8 export templates and the Android SDK, exports a debug-signed APK, verifies the package/signature/ARM64 payload, and uploads the APK as the **dankyanz-android-debug** workflow artifact. This is a debug build, not a release-signed store artifact.

With Godot 4.8, matching export templates, Java 17, and Android SDK packages installed:

~~~sh
mkdir -p build/android
godot --headless --editor --path . --quit
godot --headless --path . --export-debug "Android Debug" build/android/dankyanz-debug.apk
~~~

See [the device acceptance matrix](docs/development/ANDROID_DEVICE_QA.md) before treating an APK as release-ready. Headless export does not validate physical touch, sensors, safe areas, or frame pacing.

## Project Structure

```text
canvas_ship/
├── project.godot
├── scenes/
│   ├── main_menu.tscn       # Configured startup scene
│   └── main.tscn            # Asset Studio scene
├── scripts/
│   ├── main_menu.gd         # DANKYANZ title screen
│   ├── main.gd              # Current editor composition root and action routing
│   ├── core/                # State, persistence, migration, rendering, cels, presets, theme
│   └── ui/                  # Canvas, timeline, inspector, frame strip, dialogs and playtest
├── editor_v2/               # Parallel editor rebuild; not yet the production cutover
├── tests/                   # Regression, domain, workspace and interaction smoke suites
├── .agents/skills/          # Project-specific Godot implementation and testing guidance
├── .github/workflows/       # Godot 4.8 CI validation
└── docs/                    # Architecture, workflow, data model and audit documentation
```

The configured startup scene is `scenes/main_menu.tscn`, which opens the current Asset Studio at `scenes/main.tscn`. Editor v2 is intentionally developed in parallel until the migration plan's acceptance gates pass; do not delete or redirect the current editor before that cutover is verified.

## Key Features Included
- **Portrait & Landscape Android Layouts** (`Auto / Port / Land` override in Top Bar `⋯`)
- **Generic Reorderable Layers** (`Layer 1`, `Layer 2`, …), visibility, duplicate, merge down, flip H/V, 1px shift D-pad, delete (2-tap confirm)
- **Real Frame-by-Frame Animation** (numbered frame thumbnails), layer-by-frame timeline, shared cels, explicit Share target, and Make Unique, Play/Pause, FPS stepper (`1–24`), Onion Skin, Duplicate, Copy/Paste, Reorder
- **Unified Slots** (`Thruster`, `Gun`, `Accessory`) — single-tap buttons open the library directly
- **Bullet-to-Gun Linking** — every Gun links to a Bullet sprite (plus optional per-placed-gun override in the Slots tab)
- **Floating Radial Tools & Palette Corner Buttons** — tap to open curved arc fan, press & swipe for 4 editable directional shortcuts
- **5 Animated Premade Ship Templates** + save custom templates
- **Hold-to-Show Button Descriptions** (`450ms` long-press)
- **Playtest Mode** (`Waves` / `Dummies` / `Free Fly`, `Auto-Fire`, `∞ HP`, `Scale`, `BG Speed`, `Hitboxes`)
- **Export/Import** — project and asset JSON, PNG and horizontal Spritesheet PNG exports to `user://exports/`, plus clipboard copy/paste

## Project Structure

```text
canvas_ship/
├── project.godot
├── scenes/
│   ├── main_menu.tscn       # Configured startup scene
│   └── main.tscn            # Asset Studio scene
├── scripts/
│   ├── main_menu.gd         # DANKYANZ title screen
│   ├── main.gd              # Current editor composition root and action routing
│   ├── core/                # State, persistence, migration, rendering, cels, presets, theme
│   └── ui/                  # Canvas, timeline, inspector, frame strip, dialogs and playtest
├── editor_v2/               # Parallel editor rebuild; not yet the production cutover
├── tests/                   # Regression, domain, workspace and interaction smoke suites
├── .agents/skills/          # Project-specific Godot implementation and testing guidance
├── .github/workflows/       # Godot 4.8 CI validation
└── docs/                    # Architecture, workflow, data model and audit documentation
```

The configured startup scene is `scenes/main_menu.tscn`, which opens the current Asset Studio at `scenes/main.tscn`. Editor v2 is intentionally developed in parallel until the migration plan's acceptance gates pass; do not delete or redirect the current editor before that cutover is verified.

## Key Features Included
- **Portrait & Landscape Android Layouts** (`Auto / Port / Land` override in Top Bar `⋯`)
- **Generic Reorderable Layers** (`Layer 1`, `Layer 2`, …), visibility, duplicate, merge down, flip H/V, 1px shift D-pad, delete (2-tap confirm)
- **Real Frame-by-Frame Animation** (numbered frame thumbnails), layer-by-frame timeline, shared cels, explicit Share target, and Make Unique, Play/Pause, FPS stepper (`1–24`), Onion Skin, Duplicate, Copy/Paste, Reorder
- **Unified Slots** (`Thruster`, `Gun`, `Accessory`) — single-tap buttons open the library directly
- **Bullet-to-Gun Linking** — every Gun links to a Bullet sprite (plus optional per-placed-gun override in the Slots tab)
- **Floating Radial Tools & Palette Corner Buttons** — tap to open curved arc fan, press & swipe for 4 editable directional shortcuts
- **5 Animated Premade Ship Templates** + save custom templates
- **Hold-to-Show Button Descriptions** (`450ms` long-press)
- **Playtest Mode** (`Waves` / `Dummies` / `Free Fly`, `Auto-Fire`, `∞ HP`, `Scale`, `BG Speed`, `Hitboxes`)
- **Export/Import** — project and asset JSON, PNG and horizontal Spritesheet PNG exports to `user://exports/`, plus clipboard copy/paste

## Project Structure

```text
canvas_ship/
├── project.godot
├── scenes/
│   ├── main_menu.tscn       # Configured startup scene
│   └── main.tscn            # Asset Studio scene
├── scripts/
│   ├── main_menu.gd         # DANKYANZ title screen
│   ├── main.gd              # Current editor composition root and action routing
│   ├── core/                # State, persistence, migration, rendering, cels, presets, theme
│   └── ui/                  # Canvas, timeline, inspector, frame strip, dialogs and playtest
├── editor_v2/               # Parallel editor rebuild; not yet the production cutover
├── tests/                   # Regression, domain, workspace and interaction smoke suites
├── .agents/skills/          # Project-specific Godot implementation and testing guidance
├── .github/workflows/       # Godot 4.8 CI validation
└── docs/                    # Architecture, workflow, data model and audit documentation
```

The configured startup scene is `scenes/main_menu.tscn`, which opens the current Asset Studio at `scenes/main.tscn`. Editor v2 is intentionally developed in parallel until the migration plan's acceptance gates pass; do not delete or redirect the current editor before that cutover is verified.

## Key Features Included
- **Portrait & Landscape Android Layouts** (`Auto / Port / Land` override in Top Bar `⋯`)
- **Generic Reorderable Layers** (`Layer 1`, `Layer 2`, …), visibility, duplicate, merge down, flip H/V, 1px shift D-pad, delete (2-tap confirm)
- **Real Frame-by-Frame Animation** (numbered frame thumbnails), layer-by-frame timeline, shared cels, explicit Share target, and Make Unique, Play/Pause, FPS stepper (`1–24`), Onion Skin, Duplicate, Copy/Paste, Reorder
- **Unified Slots** (`Thruster`, `Gun`, `Accessory`) — single-tap buttons open the library directly
- **Bullet-to-Gun Linking** — every Gun links to a Bullet sprite (plus optional per-placed-gun override in the Slots tab)
- **Floating Radial Tools & Palette Corner Buttons** — tap to open curved arc fan, press & swipe for 4 editable directional shortcuts
- **5 Animated Premade Ship Templates** + save custom templates
- **Hold-to-Show Button Descriptions** (`450ms` long-press)
- **Playtest Mode** (`Waves` / `Dummies` / `Free Fly`, `Auto-Fire`, `∞ HP`, `Scale`, `BG Speed`, `Hitboxes`)
- **Export/Import** — project and asset JSON, PNG and horizontal Spritesheet PNG exports to `user://exports/`, plus clipboard copy/paste
