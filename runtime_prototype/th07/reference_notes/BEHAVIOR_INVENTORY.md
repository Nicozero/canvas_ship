# TH07 Reference Behavior Inventory — W1

**Status:** Initial source audit; not a completed fidelity specification  
**Primary reference revision:** `AgentMystia/th07_web` main `3d92f7c2c61630958a7d8732608106b666873d32`  
**Secondary reference:** `Cirno-Labs/th07` main (clean-room 1.00b decompilation; see its README and replay documentation)  
**Target:** TH07 retail 1.00b unless a subsystem explicitly documents another version.

## 1. Evidence policy

- `th07_web` is the primary executable behavioral reference for this project, but its own README explicitly records known approximations and incomplete replay parity. Its implementation is evidence about the port, not automatic proof of original-game behavior.
- `Cirno-Labs/th07` describes itself as a clean-room matching decompilation built from the binary, and reports byte identity for the retail executable. Its source is useful as an independent implementation-level reference, but comments and inferred names still need scrutiny against the executable/replay evidence.
- Original TH07 v1.00b executable, data files, disassemblies and controlled replay traces remain the strongest confirmation sources. They must remain local; do not copy proprietary assets/data into this repository.
- This first pass records observed source facts and explicit gaps. It does not set shared coordinate or tick contracts for the Godot runtime.

## 2. Reference repository map

Primary source tree at the revision above:

| Area | Paths | Observed responsibility |
|---|---|---|
| Main loop / pacing | `src/core/loop.ts`, `pacing.ts` | Fixed 60 Hz update policy, bounded catch-up, separate draw |
| Input / RNG | `src/core/input.ts`, `rng.ts` | Held + pressed-edge input; 16-bit PRNG |
| Binary formats | `src/formats/bin.ts`, `anm.ts`, `ecl.ts`, `std.ts`, `msg.ts`, `sht.ts`, `rpy.ts` | Original data readers and script/replay formats |
| Player | `src/game/player.ts`, `player-bombs.ts`, `player-effects.ts` | SHT-driven movement/shots, character-specific bombs and player effects |
| Enemy / bullets / boss | `src/game/eclvm.ts`, `types.ts` | ECL VM, enemy and bullet behavior, boss/spell execution |
| Stage | `src/game/stage-scene.ts` | Game host, update ordering, collision/graze, items, score, stage rendering |
| Cherry / Border | `src/game/cherry.ts` | Cherry counters and Supernatural Border state machine |
| Dialogue / title / audio | `src/game/dialogue.ts`, `title-scene.ts`, `bgm.ts`, `src/audio/audio.ts` | MSG dialogue, ANM title flow, BGM and SFX |
| Embedded generated data | `src/data/th07-data.ts` | Generated embedded ECL/STD/MSG/SHT and stripped ANM data; not hand-authored |

The primary README reports Stages 1–8 playable and data-driven, but explicitly rates Extra/Phantasm evidence lower than Stages 1–6. It also lists result/music-room/options/quit, endings, replay saving and persistent score data as incomplete, and identifies remaining presentation approximations. Treat those as upstream self-reported status, not this project's validation.

Secondary repository source map inspected:
- `src/player.cpp`, `src/bomb.cpp`: player shot dispatch, per-character bomb routines and Cherry drain.
- `src/bullet.cpp`: fixed bullet pool, spawn/update and bullet visuals.
- `src/enemyscript.cpp`: enemy script loading/execution helpers and spell-card bonus table.
- `src/item.cpp`: item spawn, collection and power-level table.
- `src/gamemanager.cpp`: playfield bounds, run state and stage/game manager.
- `docs/replay.md`: replay parser/trace methodology and limitations.

## 3. Directly observed behavior facts

### Simulation pacing and input
- `src/core/loop.ts` drives updates through a separate `pace()` function at a nominal fixed 60 Hz, can run multiple updates to catch up, and draws only when at least one update ran. A synchronous `advance(n)` test hook runs exactly n updates then one draw.
- `src/core/input.ts` exposes `held` and one-frame `pressed` sets. Key-down creates an edge only on a non-repeat transition from not-held; key-up rebuilds held state from remaining physical key codes so overlapping mappings (e.g. Z/Enter both map to shoot+confirm) do not release a logical button prematurely. Blur clears held/codes/edges.
- `src/core/rng.ts` documents a 16-bit state generator and a float conversion based on unsigned 32-bit output divided by 2^32. It claims provenance from TH06/TH07-era behavior and executable disassembly; verify exact seed/state call ordering before using it as a deterministic Godot contract.

### Player / shots / bombs
- Six playable character-shot combinations are represented: Reimu A/B, Marisa A/B, Sakuya A/B (`player.ts`).
- Player movement, hitbox, graze radius, auto-collect/item radius, point-of-collection line, speed and focused/diagonal speeds are parsed from per-character `.sht` files (`formats/sht.ts`). The parser documents a 52-byte header and power-tiered shooter records; firing entries contain interval, delay, offsets, hitbox, angle, speed, damage, orb, shot type, sprite/SFX IDs and behavior function indices.
- `shotsForPower()` chooses the first tier whose threshold is strictly greater than current power. Exact threshold behavior must be preserved.
- The primary implementation has six character-specific bomb parameter records with focused/unfocused duration, invulnerability and speed multiplier, plus separate Cherry drain parameters. These values are presented as executable-derived in comments; require replay/original-game confirmation before treating them as canonical.
- Bomb logic is split into `player-bombs.ts`, with separate focused/unfocused state machines rather than a single generic full-screen effect. The README reports 12 focus-latched forms and character-specific Sakuya B time-stop behavior.
- `player.ts` comments report SHT deathbomb windows of 15 frames (Reimu), 8 (Marisa), and 6 (Sakuya); values are parsed from each SHT header, not hardcoded as one global rule.

### Bullets / ECL / stages
- ECL container parser (`formats/ecl.ts`) reads a header with subroutine count, timeline count, 16 timeline slots and subroutine offsets. Sub-instructions carry time, opcode, size, rank mask, parameter mask and argument-block offset; timeline events use a distinct compact record.
- The ECL VM (`game/eclvm.ts`) documents TH07-specific opcode behavior and explicit TODO/approximation markers. It includes bullet movement modifiers, item spawn IDs, enemy lasers, boss/spell hooks and difficulty/rank handling. Do not implement an interpreter from opcode names alone; preserve operand indirection, timing, interrupt and rank-mask semantics.
- The stage scene is the primary GameHost and owns update orchestration, collisions/graze, items, score and rendering. This concentration is a current upstream architecture fact, not a recommendation to copy that monolithic structure into Godot.
- Secondary decompilation independently exposes a 1024-entry enemy bullet pool (`bullet.cpp`) and a 1100-entry item pool (`item.cpp`); the primary VM also documents 1024 bullets and a 64-entry enemy-laser pool. Verify capacities and allocation order against exact source before setting Godot pool limits.
- Secondary `gamemanager.cpp` sets the playfield rectangle to x=32..384 and y=16..448 in its 384×448 coordinate space. The primary renderer documentation describes 640×480 game-coordinate screenshots and centered sprite anchors. These are different coordinate contexts; do not infer a universal canvas size/origin without tracing the viewport transform.

### Cherry / Border / items
- `game/cherry.ts` documents three counters: Cherry, CherryMax and CherryPlus. Its comments state graze affects Cherry/CherryMax but not CherryPlus; bomb drain affects Cherry but not CherryPlus.
- The primary implementation defines CherryPlus threshold 50,000 and Border duration 540 frames. Its comments state a successful natural expiry awards CherryMax +10,000, Cherry +10,000 and a score bonus; hit/bomb breaks the Border without the survival bonus.
- Primary README reports a Border hit/bomb break cancels bullets into auto-collecting small Cherry items. Verify trigger, break, timer ordering and all item conversion cases with original traces.
- Secondary `item.cpp` lists power thresholds 8,16,32,48,64,80,96,128,999 and converts power/big-power drops to big Cherry at power >=128. This is useful cross-reference evidence, but item behavior must be traced through all branches before coding.

## 4. Fidelity matrix — initial status

| Subsystem | Primary evidence | Secondary evidence | Godot status | Validation / confidence |
|---|---|---|---|---|
| Fixed-step loop / pause / slow motion | `core/loop.ts`, `core/pacing.ts`, `game/stage-scene.ts` | `gamemanager.cpp`, `timer.h` | Not started | Source inventory only; exact update ordering open |
| Input held/pressed edges | `core/input.ts` | `input_globals.cpp`, `gamemanager.cpp` | Not started | Web input behavior observed; original key edge timing open |
| RNG | `core/rng.ts` | `common.h`, `unsorted*.cpp` | Not started | Algorithm comment found; call ordering/seed initialization open |
| Player movement / focus / hitbox / graze | `game/player.ts`, `formats/sht.ts` | `player.cpp` | Not started | SHT layout documented by primary; original-game replay checks required |
| Six shot types / option formations | `game/player.ts`, `formats/sht.ts`, ANM runner | `player.cpp` | Not started | Shot table data path identified; per-shot behavior parity incomplete upstream |
| Bombs / deathbomb / invulnerability | `game/player.ts`, `player-bombs.ts` | `bomb.cpp`, `player.cpp` | Not started | Many executable-derived constants; compare complete hit/bomb traces |
| Enemy bullets / lasers / collision / graze | `game/eclvm.ts`, `stage-scene.ts`, `types.ts` | `bullet.cpp`, `enemy.cpp` | Not started | Pool/VM structure observed; collision ordering and edge cases open |
| ECL VM / enemy movement / attacks | `formats/ecl.ts`, `game/eclvm.ts` | `enemyscript.cpp` | Not started | Broad mapping identified; opcode-by-opcode matrix not yet done |
| Stage timelines / transitions | `stage-scene.ts`, ECL/STD/MSG parsers | `stage.cpp`, `gamemanager.cpp` | Not started | Need stage boundary and carry-over traces |
| Cherry / Border / item scoring | `game/cherry.ts`, `stage-scene.ts` | `item.cpp`, `gamemanager.cpp` | Not started | Initial formulas/thresholds found; table-driven independent validation needed |
| Boss / spellcards / rank | `game/eclvm.ts`, `stage-scene.ts` | `enemyscript.cpp`, `enemy.cpp` | Not started | Primary supports data-driven phases; original timing/parity open |
| Dialogue / title / presentation | `dialogue.ts`, `title-scene.ts`, `anm.ts`, `std.ts` | `ascii.cpp`, `effect.cpp`, `stage.cpp` | Not started | Parser/runtime paths identified; visual fidelity not audited |
| Audio / replay | `audio/audio.ts`, `bgm.ts`, `rpy.ts` | `sound.cpp`, `midi.cpp`, `replay.cpp`, `docs/replay.md` | Not started | Replay workflow exists; full parity is explicitly not complete upstream |



## 4A. Frame update order — primary implementation observation

Inspected `src/game/stage-scene.ts::update(input)` at primary revision `3d92f7c2c61630958a7d8732608106b666873d32` (source lines 2064–2356). This is the web port's explicit ordering, with many comments cross-referencing scheduler priorities and original executable routines. It is not yet an independently validated full original-engine schedule.

1. Increment stage frame and synchronize fixed pools.
2. Continue screen and pause are early-return full gameplay freezes; pause input is handled before normal gameplay.
3. Process pending stage results / game-over timer / stage-clear presentation and progression.
4. Snapshot dialogue freeze and message-active predicates. They are deliberately distinct: full dialogue freezes selected managers; timestamp-only MSG may leave gameplay active.
5. Begin bomb frame; apply bomb Cherry drain for bombs active at frame entry or pending cleanup.
6. Process held bomb input, Border break, cooldown, bomb activation, and bomb effects. Bomb input is modeled as a held bit, not a pressed edge.
7. Snapshot shot-allocation permission from bomb state at frame entry.
8. Advance player-shot collision clock, then player update (movement, focus, shot move/fire state, timers) unless full-dialogue frozen.
9. Update existing popups; then player death/respawn and stage frame when not frozen.
10. Advance stage intro/transition and spell presentation runners.
11. Tick Cherry/Border and Border presentation when not frozen.
12. Update existing player bullets, fire/allocate new player bullets, then clear aim caches.
13. Update enemies/ECL; then focus effect and particles. These continue during the primary port's full-dialogue freeze, despite player and priority-12 managers being frozen.
14. Update items, enemy bullets and lasers when not frozen.
15. Advance dialogue/MSG at the tail, after priority-12 item/bullet processing. The freeze predicate is captured at frame entry, so dialogue ending mid-frame does not retroactively unfreeze earlier managers.
16. Finish bomb presentation, update player effects and screen effects, evaluate stage timeline completion/results, then update high score.

**Important ordering consequences explicitly documented by the source:**
- Existing player shots move before the current frame's firing pass allocates new shots.
- Enemy manager repopulates player aim snapshots for the *next* player tick; current frame firing consumes previous snapshots.
- Newly spawned items during the item/bullet callback do not receive their first item update until the next frame.
- Dialogue started by an enemy timeline during this frame is advanced at the MSG tail on this same frame; a dialogue already active at frame entry controls this frame's freeze.
- Collision timing is not one universal clock: player-shot collision has a separate slow-motion-aware clock, while enemy/player and bullet systems have their own gates/timing. Exact ordering of each collision subroutine still needs deeper tracing.
- Bomb handling precedes player movement; moving bomb activation after movement changes the spawn position of player-attached bomb actors.

**Confidence:** High that this is the primary port's current ordering; medium for claims about original scheduler ordering because comments cite executable addresses/priorities but this pass did not independently inspect each cited decompilation function or replay trace. Do not freeze a Godot scheduler contract from this list yet.

**Primary source:** https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts#L2064-L2356

## 5. Important limitations / unresolved questions

1. The primary README states replay-golden parity is still in progress; Extra/Phantasm have lower confidence than Stages 1–6. The project must not inherit its broad “playable” claim as proof of faithful conversion.
2. Primary source comments mix executable-derived facts, inherited TH06 behavior, empirical probes and known approximations. Each claim needs its own provenance classification.
3. Exact per-frame update order across player, enemies/ECL, bullets, collision, item collection, scoring, slow motion, boss timers and stage transitions is not yet reconstructed.
4. Coordinate conventions differ between playfield (384×448), screenshots/rendering (640×480) and likely internal centered/translated spaces. W0 must own the eventual shared contract.
5. The reference uses embedded generated proprietary data and runtime assets. This project must instead follow its own local-only import policy; do not copy generated blobs, assets, replay files or upstream bundled data.
6. The secondary repo's clean-room status and byte-identity claims make it valuable corroboration, but the repository contains original-game build inputs/replay corpus references. Never import or commit its binaries, extracted assets or replay corpus.
7. License compatibility for source copying has not been established. This W1 deliverable is behavioral research only; do not copy implementation code.

## 6. Ordered next research passes

1. Extract the exact update call order from `stage-scene.ts` and the original scheduler/decompilation; produce a tick-order diagram with before/after collision timing.
2. Build a player parameter table for all six shot types and power tiers from SHT parser outputs/source comments, separating parsed original data from handwritten approximations.
3. Trace bomb/deathbomb lifecycle, including input edge, hit frame, grace window, invulnerability end and Cherry drain.
4. Build ECL opcode coverage table: opcode, argument schema, rank/param masks, timing/wait/interrupt semantics, side effects, primary implementation, explicit TODO.
5. Trace bullet/laser allocation, update, culling, cancellation, graze and collision ordering, including pool exhaustion.
6. Validate Cherry/Border/item formulas against secondary source and replay traces.
7. Audit stage/boss/dialogue/audio progression and identify missing menus/results/persistence.
8. Mark every row with source links, confidence and an original-game confirmation requirement.

## 7. Source links

- Primary repository: https://github.com/AgentMystia/th07_web
- Primary revision audited: https://github.com/AgentMystia/th07_web/tree/3d92f7c2c61630958a7d8732608106b666873d32
- Primary source structure: https://github.com/AgentMystia/th07_web/blob/main/docs/PROJECT_STRUCTURE.md
- Primary player: https://github.com/AgentMystia/th07_web/blob/main/src/game/player.ts
- Primary bombs: https://github.com/AgentMystia/th07_web/blob/main/src/game/player-bombs.ts
- Primary Cherry/Border: https://github.com/AgentMystia/th07_web/blob/main/src/game/cherry.ts
- Primary ECL VM: https://github.com/AgentMystia/th07_web/blob/main/src/game/eclvm.ts
- Primary SHT parser: https://github.com/AgentMystia/th07_web/blob/main/src/formats/sht.ts
- Secondary decompilation: https://github.com/Cirno-Labs/th07
- Secondary replay methodology: https://github.com/Cirno-Labs/th07/blob/main/docs/replay.md
- Project task: https://github.com/Nicozero/canvas_ship/blob/main/runtime_prototype/TH07_CONVERSION_TASK.md
