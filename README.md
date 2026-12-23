# DANKYANZ

**Android-first pixel-art and animation studio for shoot-'em-up (shmup) assets**, built with **Godot 4.8**, GDScript, and the GL Compatibility renderer.

DANKYANZ combines a touch-oriented pixel editor with reusable shmup components and an assembled-ship preview. The project also includes a playtest sandbox for checking authored assets. The production editor is the existing Asset Studio; the retired Editor V2 is not an active implementation.

> **Development status:** P0 editor stabilization and P1 animation workflow are active. P2 runtime proof, P3 asset interchange, and P4 playable vertical slice are also active roadmap commitments, but are not complete. See [ROADMAP.md](ROADMAP.md) and [KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) for current status and outstanding validation.

## Contents

- [Product overview](#product-overview)
- [Current capabilities](#current-capabilities)
- [Getting started](#getting-started)
- [Validation](#validation)
- [Builds](#builds)
- [Project structure](#project-structure)
- [Project documentation](#project-documentation)
- [Development direction](#development-direction)

## Product overview

The editor is designed around a familiar pixel-animation workflow:

- A pixel canvas for drawing and editing.
- Persistent layers and a layer-by-frame timeline.
- Frames, cel exposures, and reusable cel content with explicit sharing.
- An inspector and reusable asset libraries.
- Mounted shmup components and an assembled-ship preview.
- Animation playback and onion-skin tools.

The project targets Android portrait first while retaining desktop and landscape support. The configured startup scene is the main menu. Its destinations are **Play**, **R&D** (the Asset Studio), and **Settings**.

The standalone Play destination opens the playtest sandbox using saved project data. It is a development and asset-validation tool—not yet the production game runtime or a general stage-data system.

## Current capabilities

The following are present in the current codebase; their presence does not mean every workflow has completed physical-device acceptance.

### Editor and animation

- Pixel drawing tools, selection masks, zoom and pan.
- Generic layers with visibility, locking, opacity, and blend modes.
- Layer-by-frame timeline with stable cel-content IDs.
- Shared cels, Make Unique, and reference-aware cel cleanup.
- Frame and layer operations with undo/redo.
- Loop, Once, and Ping-Pong playback; onion skin and frame sequence operations.
- Mounted-component editing, instance transforms, overrides, and Follow/Hold/Reverse animation mapping.

### Shmup asset workflow

- Reusable ship, gun, bullet, thruster, accessory, and effect assets.
- Gun-to-bullet references.
- Ship assembly preview and reusable templates.
- Project/asset JSON import and export.
- PNG and horizontal spritesheet export.

### Mobile interaction and testing

- Portrait and landscape responsive layouts.
- Touch-oriented radial tools and palette controls.
- Optional accelerometer steering in the playtest sandbox, with neutral calibration and touch/keyboard alternatives.
- Main-menu and standalone Play flows.
- AndroidTestReporter diagnostics for startup, scene captures, logs, frame-time metrics, and UI/performance snapshots.

See the [Codebase Guide](docs/CODEBASE.md) for the inspected implementation map and [Editor Workflow Redesign](docs/WORKFLOW_REDESIGN.md) for detailed interaction requirements and remaining workflow work.

## Getting started

### Requirements

- Godot **4.8** (standard build; .NET is not required).
- Git, if cloning the repository.
- Python 3.13 and `gdtoolkit==4.8.0` only when running the repository's GDScript linter.

### Open the project

1. Clone the repository or download and extract its ZIP.
2. Open Godot 4.8 and import the folder containing `project.godot`.
3. Wait for the initial resource import to finish.
4. Run the project. The main menu is the configured startup scene.

For a Git checkout:

```sh
git clone https://github.com/Nicozero/canvas_ship.git
cd canvas_ship
```

## Validation

Run commands from the repository root. On a fresh checkout, import resources before running scripts.

### GDScript lint

```sh
python -m pip install gdtoolkit==4.8.0
gdlint scripts tests
```

### Core Godot checks

```sh
godot --headless --path . --import
godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd
godot --headless --path . --script res://tests/test_runner.gd
```

The CI workflow also runs focused smoke tests for editor fixtures and legacy migration, touch and radial gestures, Playtest, animation playback, timeline workflows, performance and button diagnostics, rendered button visuals, responsive layout, title/main-menu navigation, and main-scene startup. It additionally exports and verifies the Android debug APK and Linux desktop build. The exact CI commands are maintained in [godot-ci.yml](.github/workflows/godot-ci.yml).

Headless CI is not a substitute for physical Android and desktop acceptance. In particular, real touch behavior, scrolling, orientation changes, accelerometer behavior, safe areas, APK installation, and sustained device performance require hardware testing.

### Google Colab visual testing

The repository includes [tools/colab_graphics_test.ipynb](tools/colab_graphics_test.ipynb) for Godot 4.8 validation and software-rendered scene captures. Follow [the Colab Graphics Testing guide](docs/COLAB_GRAPHICS_TESTING.md) for setup, output, and limitations. Colab/Mesa captures are visual aids, not proof of Android GPU or touch behavior.

## Builds

### Android debug APK

The **Android Debug** export preset targets ARM64 and uses the provisional package ID `com.nicozero.dankyanz`. CI creates a debug-signed APK, verifies its package/signature/ARM64 payload, and uploads it as the `dankyanz-android-debug` artifact.

With Godot 4.8, matching export templates, Java 17, and the Android SDK configured:

```sh
mkdir -p build/android
godot --headless --editor --path . --quit
godot --headless --path . --export-debug "Android Debug" build/android/dankyanz-debug.apk
```

This is a debug build, not a store-release-signed APK. Use the [Android and Desktop Device QA Matrix](docs/development/ANDROID_DEVICE_QA.md) before treating a build as release-ready.

### Linux desktop

The **Linux/X11** preset exports an x86_64 release executable. CI smoke-tests it and uploads a ZIP artifact named `dankyanz-linux-x86_64`.

```sh
mkdir -p build/desktop
godot --headless --editor --path . --quit
godot --headless --path . --export-release "Linux/X11" build/desktop/dankyanz-linux-x86_64
chmod +x build/desktop/dankyanz-linux-x86_64
(cd build/desktop && zip -j dankyanz-linux-x86_64.zip dankyanz-linux-x86_64)
```

## Project structure

```text
canvas_ship/
├── project.godot
├── export_presets.cfg
├── scenes/
│   ├── main_menu.tscn
│   ├── main.tscn
│   └── play_mode.tscn
├── scripts/
│   ├── core/                 # State, persistence, migration, rendering and diagnostics
│   ├── ui/                   # Canvas, timeline, inspector, menus and playtest UI
│   ├── main.gd               # Asset Studio composition root
│   ├── main_menu.gd          # Main menu and destination flow
│   └── play_mode.gd          # Standalone Play sandbox entry
├── tests/                    # Regression, smoke and rendered-UI tests
├── tools/                    # Colab graphics testing notebook
├── .agents/skills/           # Project-specific Godot implementation guidance
├── .github/workflows/        # Godot 4.8 CI and export checks
├── docs/                     # Architecture, workflow, data model and QA guides
└── ROADMAP.md
```

The primary editor entry point is `scenes/main.tscn`, composed by `scripts/main.gd`. The canonical editor state is owned by `scripts/core/state.gd`. The main menu is `scenes/main_menu.tscn`; standalone Play uses `scenes/play_mode.tscn` and the playtest overlay.

## Project documentation

| Document | Purpose |
|---|---|
| [ROADMAP.md](ROADMAP.md) | Product phases P0–P10, commitment levels, status, and completion criteria. |
| [Known Issues](docs/KNOWN_ISSUES.md) | Verified outstanding defects and validation gaps. |
| [Architecture](docs/ARCHITECTURE.md) | Runtime/editor boundaries, ownership, data and serialization constraints. |
| [Codebase Guide](docs/CODEBASE.md) | Runtime flow, source map, and test navigation. |
| [Editor Workflow Redesign](docs/WORKFLOW_REDESIGN.md) | Editor interaction model, invariants, and remaining workflow work. |
| [Data Model Reference](docs/DATA_MODEL.md) | Layers, frames, cels, assets, IDs, and persistence concepts. |
| [State API](docs/STATE_API.md) | Public state operations and usage guidance. |
| [Android Device Testing](docs/ANDROID_DEVICE_TESTING.md) | Android test reporting and manual device workflow. |
| [Device QA Matrix](docs/development/ANDROID_DEVICE_QA.md) | Physical Android and desktop acceptance checklist. |
| [Colab Graphics Testing](docs/COLAB_GRAPHICS_TESTING.md) | Automated validation and software-rendered capture workflow. |
| [Aseprite Drawing Pipeline](docs/ASEPRITE_DRAWING_PIPELINE.md) | Drawing, undo, and rendering pipeline notes. |
| [Pixel Selection](docs/PIXEL_SELECTION.md) | Pixel-selection behavior and implementation notes. |
| [Editor V2 Retirement Record](docs/archive/EDITOR_V2_RETIREMENT.md) | Historical rationale; Editor V2 is retired, not a parallel production editor. |

## Development direction

The current roadmap keeps editor stabilization and animation workflow work at the front of development, while validating a small saved-asset runtime alongside them. Asset interchange and a playable vertical slice follow. Modular editors, creator/community features, online systems, and multiplayer remain gated future work.

The guiding constraints are:

- Maintain one production editor.
- Build the editor and runtime in small, evidence-based slices.
- Preserve user work across undo/redo, save/load, migration, and import/export.
- Prefer offline file-based workflows before online services.
- Do not treat sandbox features or headless test success as completion of production runtime or device acceptance.

For milestone status and acceptance criteria, use [ROADMAP.md](ROADMAP.md) as the source of truth.
