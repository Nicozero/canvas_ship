# Interactive Title Menu Prototype

The configured startup scene remains `scenes/main_menu.tscn`. Its script builds a lightweight title screen around the reusable `scripts/ui/title_menu_backdrop.gd` drawing control.

## Prototype behavior

- The DANKYANZ wordmark is drawn from a compact animated 5×7 pixel-glyph set.
- An animated pixel-art ship idles near the center of the title screen and eases toward mouse or touch input.
- A small starfield scrolls behind the ship, with a restrained neon horizon/grid.
- The title screen exposes Play, R&D / Asset Editor, Settings, and Quit.
- Play is intentionally marked Coming Soon; the project does not yet have a separate player-facing game entry scene.
- Settings currently toggles the starfield and ship pointer-follow behavior. These are prototype-only runtime preferences and are not persisted.
- R&D / Asset Editor preloads `scenes/main.tscn` in background threads while the title screen is open. If loading is still active when selected, a progress overlay remains responsive until the PackedScene is ready.
- The editor initializes its canvas first, then builds frame-strip, timeline, inspector and preview views across separate process frames. This avoids combining all first-open work into one large synchronous refresh.
- The editor emits a startup completion signal; AndroidTestReporter records the elapsed time from the R&D tap until the editor views are ready.

## Design boundary

The backdrop is a standalone Control that draws its pixels in `_draw()` and requests redraws while its animation is active. It does not own navigation, editor state, save data, or the editor's playtest overlay. This keeps the visual prototype replaceable without coupling it to editor initialization work.

The menu uses the project's existing ThemeFactory palette and touch-sized buttons. The 720 x 1280 portrait viewport remains the primary layout target; verify landscape and compact device layouts before treating this prototype as final.

## Next iteration

Replace the procedural ship silhouette with an authored sprite/spritesheet, refine the pixel-glyph logo, add a real game entry scene before enabling Play, and persist settings only after the final settings model is agreed.
