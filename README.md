# DANKYANZ — Shmup Asset Studio (Godot 4.8)

Modular, Android-first pixel art editor for shoot-'em-up assets built directly in **Godot 4.8** (`GL Compatibility` renderer).

## Code documentation

- [Codebase Guide](docs/CODEBASE.md) — runtime flow, module ownership, project structure and test commands.
- [Data Model Reference](docs/DATA_MODEL.md) — asset, layer/frame/cel, sharing, component-instance and persistence concepts.
- [Baseline Audit](docs/development/BASELINE_AUDIT.md) — verified repository state, UI/input findings, and validation boundaries.\n- [Editor v2 Rebuild Plan](docs/EDITOR_V2_REBUILD_PLAN.md) — architecture decision, module ownership, migration gates, and acceptance criteria.\n- [Editor v2 Reference Matrix](docs/development/EDITOR_V2_REFERENCE_MATRIX.md) — current test coverage, known gaps, and required migration fixtures.

## Project planning

The product direction and proposed development phases are documented in [ROADMAP.md](ROADMAP.md). The active editor workflow and staged redesign are specified in [docs/WORKFLOW_REDESIGN.md](docs/WORKFLOW_REDESIGN.md). The roadmap records candidate future features; it does not imply that deferred gameplay, online, or community systems are currently implemented.

## Editor redesign

The workflow specification records the inspected baseline, target timeline/cel behavior, integrated component editing, preserved shmup features, and deferred gameplay ideas.

## How to Open in Godot 4.8
1. Download the repository ZIP from GitHub and extract it, or clone the repository.
2. Open **Godot 4.8** -> choose **Import** -> select this project's `project.godot`.
3. Let Godot import the project and generate its local `.godot/` cache, then press **Play (▶)** to launch.

## Run Regression Tests (Godot 4.8)
From the repository root, run the headless migration and project-state checks:

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/test_runner.gd
```

The runner reports passed/failed checks and exits with a non-zero status when a check fails.

## Project Structure (Modular — Edit 1 File at a Time)
```text
canvas_ship/
├── project.godot              # Godot 4.8 settings (GL Compatibility, Nearest filter, Sensor orientation)
├── icon.svg                   # App icon
├── scenes/
│   └── main.tscn              # Entry scene loading scripts/main.gd
└── scripts/
    ├── main.gd                # Top bar, Portrait/Landscape reflow, Inspector, Frame Strip, wiring
    ├── core/
    │   ├── theme_factory.gd   # Colors, StyleBoxFlat builders, touch-sized button helpers
    │   ├── presets.gd         # 5 Ships, 3 Thrusters, 3 Guns, 4 Accessories, 4 Bullets (2 frames each)
    │   └── state.gd           # Data model, Undo/Redo, user:// save/load, compositing, JSON I/O
    └── ui/
        ├── tooltip_manager.gd     # 450ms Android Hold-to-Show button descriptions
        ├── pixel_canvas.gd        # Nearest-neighbor canvas, Bresenham brush, shapes, pinch-zoom
        ├── radial_button.gd       # Floating corner radial Tools & Palette buttons + swipe shortcuts
        ├── context_menu.gd        # Reusable ⋯ popup menu (toggles, steppers, D-pad, 2-tap confirm)
        ├── slot_picker_modal.gd   # Thruster/Gun/Accessory/Bullet browser + Gun->Bullet linking
        ├── template_modal.gd      # 5 premade + custom ship templates
        ├── radial_editor_modal.gd # Customize swipe directions, sensitivity, and labels
        ├── io_modal.gd            # JSON import/export, PNG & Spritesheet export
        └── playtest_overlay.gd    # Fullscreen mini-shmup sandbox firing each gun's linked bullet
```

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
