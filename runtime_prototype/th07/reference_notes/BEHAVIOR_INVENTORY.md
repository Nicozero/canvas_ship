# TH07 Reference Behavior Inventory — W1

**Status:** Expanded source audit v1; not retail-validated and not a completed implementation specification  
**Primary reference revision:** `AgentMystia/th07_web` main `3d92f7c2c61630958a7d8732608106b666873d32`  
**Secondary reference:** `Cirno-Labs/th07` revision `a67fa3569ed179490c3385fe02b05deedaf83d7a` (clean-room 1.00b decompilation; see its README and replay documentation)  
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



## 4B. ECL instruction coverage — source audit

Inspected the ECL instruction dispatcher in `src/game/eclvm.ts` at the pinned primary revision. The implementation has explicit handlers for 158 of the 162 numeric opcode slots in the 0–161 range; the only numeric IDs with no dispatcher case are **53, 60, 61 and 147**. This is a dispatcher-coverage count, not proof that every handler is complete or faithful.

### Opcode family map

| IDs | Observed family | Important semantic requirements / caveats |
|---|---|---|
| 0–3 | Control flow: NOP, delete, jump, loop | Jump offsets are relative to the subroutine; loop decrements its referenced variable before deciding whether to jump. |
| 4–11 | Integer/float assignment and random assignment | Random integer and float operations use different RNG paths/widths; random-sign uses one raw u16 draw. |
| 12–27 | Integer/float arithmetic, trig, interpolation | Divide/modulo by zero return 0 in the port. Op27 uses a fixed interpolation-slot table, with same-target replacement and silent drop when all slots are occupied. |
| 28–44 | Compare/jump, normalize, call/return, cross-enemy variable read | Compare pairs cover ==, !=, <, <=, >, >= for integer and float. CALL copies four integer + four float run-globals into callee parameter slots; return restores variable/interpolation state. |
| 45–63 | Wait, position/velocity, movement modes, random heading, movement bounds | Op47 is Cartesian velocity, not polar. Ops54/55 are timed movement/interpolation; op56 starts orbit mode 3. Op52 contains an explicitly preserved native edge-case/bug around the right movement bound. |
| 64–89 | Bullet firing, auto-fire, shot templates, bullet/laser operations | Ops64–72 select firing/aim modes; op73/74 set auto-fire cadence. Ops82/83 fire lasers; 84–89 configure/select/reposition/cancel laser handles. Op88 is documented as write-only/vestigial and treated as no-op. |
| 90–100 | Spellcard, child/helper spawns, ANM, boss registration and presentation | Ops90/91 toggle global spell state; 92/93 spawn helpers at absolute/parent-relative positions; op99 registers boss slots; op100 is implemented as a presentation effect. |
| 101–120 | Collision/damage/death/timers, effects, drops and flags | Includes hitbox and collision gates, death callbacks/interrupts, HP and boss timers, particle/effect spawning, power drops and culling/sweep flags. |
| 121–138 | Bullet effects, per-frame effects, timeline timing, items, ANM interrupts, rank and enemy state | Includes immediate/armed effects, item spawning, boss-life count, call-stack toggle, rank bullet parameters, visibility, laser-handle clearing, and position-trail configuration. |
| 139–146 | Global ambience configuration, damage shield, bullet cancellation, periodic subroutines, interrupts | Ops139/140 forward configuration through an optional host callback; renderer-side/global consumers remain incomplete. Op142 is implemented in the pinned reference as an N-frame damage shield with manager-tail split-clock countdown (see §4K). |
| 148–161 | HP threshold callbacks, spell presentation, rotations, polar conversion, laser parameters, item/Cherry rewards, bomb/Border pause gate | Op149 is currently a no-op because the web port has no world-space spell-presentation entity. Op160 awards Cherry/CherryPlus. Op161 controls whether an enemy manager pauses during bomb/Border. |

### Coverage and confidence distinctions

- **Broadly implemented families:** arithmetic/control flow, movement, bullet firing, enemy state, boss callbacks, item/effect dispatch, and most laser operations have explicit switch handlers.
- **Partial host integration:** ops139/140 depend on an optional ambience callback; the dispatcher forwards decoded values but does not prove the global effect is rendered. Op149 intentionally has no effect in the current flat-overlay presentation model.
- **Resolved at reference-source level:** op142 sets an enemy-local damage-shield duration; while active, boss damage is truncated after division by 9 and non-boss damage is zero. Its countdown advances in the enemy-manager tail using the global slow-motion split clock. See §4K. Retail v1.00b parity remains a separate replay-validation item.
- **Confirmed in the primary dispatcher / not yet retail-classified:** op141 is documented by the reference as a dead v1.00b jump-table entry. Op88 is documented as a write-only/vestigial laser status field. Op127 has an explicit `case 127: return null` in the primary dispatcher, but its original-game semantics remain unconfirmed; do not call it a confirmed native no-op. Numeric IDs 53/60/61/147 have no dispatcher case. These are ECL numeric IDs; similarly numbered ANM opcodes are a separate format and do not establish ECL semantics.
- **Unimplemented numeric slots:** 53, 60, 61 and 147 have no explicit dispatcher case. Their absence must not be treated as proof that original-game code has no behavior; inspect the executable jump table and shipped ECL use before deciding whether they are reserved, invalid or unsupported.
- **Parameter masks matter:** ECL instruction headers include rank and parameter masks. Operand readers such as `getInt`/`getFloat` may resolve special variables and consume RNG. Do not read raw arguments indiscriminately or reorder reads: the primary source documents FIRE operand evaluation order as load-bearing for deterministic RNG.
- **Subroutine state matters:** the VM uses enemy-local variable slots, run-global slots, parameter slots, call frames, interpolation slots, wait timers, interrupts, periodic subroutines and tracked boss slots. A flat instruction loop with a single program counter would not preserve these semantics.

### High-value implementation traps observed in source

1. **Instruction stream vs timeline stream:** the binary parser has separate record layouts and sentinels. Timeline records use signed 16-bit time/op fields; subroutine records use 32-bit time and include rank/parameter masks.
2. **Same-timestamp execution:** jump/call/return/wait instructions alter dispatch flow; positive waits yield through the VM's loop-top timing gate. Timeline op9 is a local dialogue wait, not a global gameplay freeze.
3. **RNG determinism:** op6/7 use u32 range generation, op8/9 float range generation, op10/11 use u16 sign selection, and special variable reads can themselves consume RNG. FIRE resolves count/angle/speed operands in a specific non-source-order sequence.
4. **Movement precision:** timed interpolation and movement use native single-precision staging in multiple paths. Replacing with unqualified double-precision calculations can alter long-running paths.
5. **Global vs per-enemy state:** spell-active state and run-global variables are shared across enemies; many other variables and flags are enemy-local. Cross-enemy reads explicitly target tracked boss slots.
6. **Spawn-time execution:** newly allocated enemies synchronously run an initial ECL core before the normal enemy-manager integration/collision pass. This affects same-frame instruction timing and must be modeled deliberately.
7. **Incomplete opcode does not mean harmless:** a stubbed renderer callback, missing host feature, no-op presentation operation and unknown opcode are distinct statuses and should be tracked separately.

**Confidence:** High for the primary implementation's handler inventory and the source-described parameter/state distinctions. Medium for original-game semantics where comments cite executable addresses but no independent disassembly/replay validation was performed in this pass. No Godot contract or implementation is proposed.

**Primary sources:**
- ECL parser: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/formats/ecl.ts
- ECL VM: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/eclvm.ts


## 4C. Player movement, SHT schema and bomb/deathbomb lifecycle

Inspected primary `src/formats/sht.ts` and `src/game/player.ts` at the pinned reference revision. This section records values and control flow from the port's source; executable/replay confirmation is still required before treating the full table as a final compatibility contract.

### SHT binary schema

The parser documents a 52-byte header:

| Offset | Type | Meaning |
|---:|---|---|
| 0 | i16 | Unknown field |
| 2 | i16 | Power-level record count |
| 4 | f32 | Bomb stock per life |
| 8 | i32 | Deathbomb window |
| 12, 16 | f32 | Hitbox and graze-box full widths |
| 20, 24 | f32 | Auto-collect speed and item radius |
| 28, 32 | f32 | Cherry loss on death and point-of-collection Y |
| 36, 40, 44, 48 | f32 | Normal, focused, diagonal and focused-diagonal movement speeds |

The header is followed by `levelCount` pairs of {u32 shooter-table offset, u32 power threshold}. Each shooter entry is 52 bytes: interval/delay u16, six f32 values (offset X/Y, hitbox W/H, angle, speed), damage i16, orb/type/sprite/SFX metadata and a behavior-function index. The parser terminates shooter records using interval/delay sentinels.

The threshold is a **strict upper bound**: the first table with `power < threshold` is selected. Exact threshold values advance to the next tier. The port reads SHT blobs from its embedded `TH07_DATA.sht`; this pass did not extract or reproduce those original binary blobs in the project.

### Movement and geometry observations

- Direction input is resolved by priority, not vector cancellation: up wins over down; right wins over left. Simultaneous left+right therefore resolves right, and up+down resolves up.
- The selected SHT speed depends on focused/unfocused and diagonal/non-diagonal movement. The bomb's character/focus speed multiplier is applied afterward.
- The primary source rounds velocity and accumulated player position through float32 and clamps the player center to x=8..376, y=16..432 in its 384×448 playfield.
- SHT hitbox and graze values are full widths; the player collision helpers divide them by two at use sites.
- The SHT deathbomb window is shared by both shot variants in a character family according to the source comment: Reimu 15 frames, Marisa 8, Sakuya 6. Exact per-file confirmation should still be made against each local retail SHT file.

### Bomb parameter table observed in primary source

Values are `[bomb duration frames, total bomb invulnerability frames, movement speed multiplier]`; focus state is latched when the bomb is cast.

| Character | Unfocused | Focused |
|---|---:|---:|
| Reimu A | [140, 200, 1.0] | [300, 360, 0.6] |
| Reimu B | [140, 200, 1.0] | [190, 250, 0.4] |
| Marisa A | [200, 250, 1.0] | [260, 310, 0.4] |
| Marisa B | [300, 300, 0.4] | [340, 390, 0.2] |
| Sakuya A | [160, 210, 1.0] | [250, 290, 0.3] |
| Sakuya B | [160, 260, 2.0] | [300, 420, 1.5] |

The source notes that Sakuya B's speed multiplier can exceed 1.0 and must not be globally clamped. These are shared bomb timing/invulnerability values, not a description of each bomb's attack pattern or clear radius; those remain character-specific VM behavior.

### Cherry drain parameters observed in primary source

Each pair below is `[percentage of cast-time Cherry, minimum total Cherry loss]`, selected by character and focus state:

| Character | Unfocused | Focused |
|---|---:|---:|
| Reimu A | [0.20, 4,000] | [0.22, 5,000] |
| Reimu B | [0.17, 3,000] | [0.17, 3,000] |
| Marisa A | [0.30, 8,000] | [0.33, 9,000] |
| Marisa B | [0.35, 8,000] | [0.41, 10,000] |
| Sakuya A | [0.28, 6,000] | [0.29, 6,500] |
| Sakuya B | [0.26, 5,500] | [0.29, 6,000] |

The primary implementation calculates the cast-time Cherry percentage, difficulty-scales it (difficulty 2 halves; 3 quarters; 4/5 thirds), divides both percentage-derived and minimum totals by bomb duration, floors each per-frame candidate to tens, then takes the larger value. Drain begins on the frame after activation (the stage callback snapshots whether a bomb was active at frame entry); it pauses with the full-dialogue gameplay freeze.

### Deathbomb lifecycle observed in primary source

1. A hit is ignored during normal invulnerability, bomb invulnerability or an already-active hit state.
2. A valid hit enters the hit/deathbomb state without reloading the persistent deathbomb meter. A late successful deathbomb can therefore shorten the next available window.
3. The meter decrements on each wall-clock call while hit-state is active, independent of the split simulation-rate counter. When it reaches zero, the miss commits and the death squish begins on the same state clock.
4. The state-2 clock advances toward 30 frames. Because the deathbomb window consumed part of that same clock, the remaining squish duration is 31 minus the character's nominal window: Reimu 16, Marisa 23, Sakuya 25 frames.
5. Bomb activation is accepted only while bombs remain, no bomb is active, cooldown is zero and the deathbomb meter is nonzero. It rescues the hit state, consumes one bomb and increases the meter by up to six frames, capped at the SHT maximum.
6. The bomb's duration, invulnerability and speed multiplier are selected using focus state at cast time. Bomb input is read as held in the stage update, not only as a pressed edge.
7. Once the deathbomb meter reaches zero, the squish/materialize states are not bomb-rescuable. Respawn materialization holds the meter at zero until the player returns to controllable state and the meter is re-seeded.

**Important distinction:** the source describes the meter as persistent across hits and modified by successful deathbombs; it is not equivalent to a freshly reset fixed timer on every hit. A simplified implementation that starts a new N-frame timer at collision time will diverge after a late deathbomb.

**Confidence:** High for the primary port's parsed SHT schema and its own implementation values/ordering. Medium for original-game equivalence because the source comments cite executable routines, but this pass did not independently parse the local retail SHT files or compare complete hit/bomb replay traces.

**Primary sources:**
- SHT parser: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/formats/sht.ts
- Player and bomb lifecycle: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/player.ts
- Stage bomb ordering: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts#L2125-L2192
## 5. Important limitations / unresolved questions

1. The primary README states replay-golden parity is still in progress; Extra/Phantasm have lower confidence than Stages 1–6. The project must not inherit its broad “playable” claim as proof of faithful conversion.
2. Primary source comments mix executable-derived facts, inherited TH06 behavior, empirical probes and known approximations. Each claim needs its own provenance classification.
3. Exact per-frame update order across player, enemies/ECL, bullets, collision, item collection, scoring, slow motion, boss timers and stage transitions is not yet reconstructed.
4. Coordinate conventions differ between playfield (384×448), screenshots/rendering (640×480) and likely internal centered/translated spaces. W0 must own the eventual shared contract.
5. The reference uses embedded generated proprietary data and runtime assets. This project must instead follow its own local-only import policy; do not copy generated blobs, assets, replay files or upstream bundled data.
6. The secondary repo's clean-room status and byte-identity claims make it valuable corroboration, but the repository contains original-game build inputs/replay corpus references. Never import or commit its binaries, extracted assets or replay corpus.
7. License compatibility for source copying has not been established. This W1 deliverable is behavioral research only; do not copy implementation code.

## 6. Ordered next research passes

1. Extract and verify all six character/shot SHT tables by power tier, including exact firing offsets, damage, shot type, behavior function and strict threshold boundaries. Keep original binary data out of the repository.
2. Trace player-shot and enemy-bullet collision, graze, item pickup and laser update order, including slow-motion clocks and collision suppression gates.
3. Independently validate ECL timing/control-flow and unresolved opcode behavior against the secondary source, local executable evidence and replay traces.
4. Compare each character's bomb attack lifecycle and deathbomb meter against complete original replay traces, including held-bomb activation, cooldown, invulnerability and Cherry drain.
5. Validate bullet/laser pool allocation, scan order, culling, cancellation and pool-exhaustion behavior.
6. Validate Cherry/Border/item formulas and transitions against secondary source and replay traces.
7. Audit stage/boss/dialogue/audio progression and identify missing menus/results/persistence.
8. Update the fidelity matrix with source links, confidence, original-game confirmation status and Godot status. Keep port-observed and executable-confirmed evidence distinct.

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
- Secondary replay methodology: https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/docs/replay.md
- Project task: https://github.com/Nicozero/canvas_ship/blob/main/runtime_prototype/TH07_CONVERSION_TASK.md


## 4D. SHT shooter-table extraction — all twelve character/focus files

Inspected the primary generated data source at the pinned revision, specifically `src/data/th07-data.ts`'s `TH07_DATA.sht` object, and decoded the twelve embedded SHT byte strings in memory with the audited `src/formats/sht.ts` layout. No binary, base64 blob, sprite, ANM, or original game file was copied into this repository.

The twelve data keys are the six shot types in unfocused/focused pairs:
- Reimu A: `ply00a` / `ply00as`
- Reimu B: `ply00b` / `ply00bs`
- Marisa A: `ply01a` / `ply01as`
- Marisa B: `ply01b` / `ply01bs`
- Sakuya A: `ply02a` / `ply02as`
- Sakuya B: `ply02b` / `ply02bs`

All twelve decoded files contain the same nine strict-upper-bound power thresholds: **8, 16, 32, 48, 64, 80, 96, 128, 999**. Each row below is the number of shooter records in that table, in threshold order. This count matrix is a compact audit index, not a substitute for the individual record fields.

| SHT | 8 | 16 | 32 | 48 | 64 | 80 | 96 | 128 | 999 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Reimu A unfocused | 3 | 4 | 4 | 5 | 7 | 7 | 9 | 9 | 12 |
| Reimu A focused | 2 | 2 | 3 | 3 | 3 | 4 | 4 | 6 | 7 |
| Reimu B unfocused | 3 | 3 | 4 | 4 | 5 | 7 | 9 | 13 | 15 |
| Reimu B focused | 2 | 2 | 3 | 3 | 3 | 3 | 3 | 4 | 4 |
| Marisa A unfocused | 3 | 3 | 5 | 3 | 5 | 6 | 6 | 7 | 9 |
| Marisa A focused | 2 | 2 | 2 | 2 | 2 | 3 | 3 | 4 | 4 |
| Marisa B unfocused | 3 | 3 | 3 | 4 | 4 | 4 | 5 | 5 | 7 |
| Marisa B focused | 2 | 2 | 2 | 3 | 3 | 3 | 4 | 4 | 4 |
| Sakuya A unfocused | 3 | 4 | 6 | 9 | 9 | 9 | 11 | 13 | 15 |
| Sakuya A focused | 3 | 4 | 4 | 5 | 7 | 7 | 7 | 7 | 7 |
| Sakuya B unfocused | 3 | 4 | 6 | 9 | 9 | 9 | 9 | 9 | 11 |
| Sakuya B focused | 3 | 4 | 6 | 7 | 7 | 9 | 9 | 9 | 9 |

### Record-field and behavior findings

- Shooter entries are 52 bytes and terminate on the `0xffff/0xffff` interval/delay pair. Each decoded record contains interval, delay, X/Y offsets, full hitbox dimensions, angle, speed, damage, orb, shot type, global ANM sprite ID, SFX ID, and four behavior-function indices.
- The embedded tables confirm the parser's field offsets and the strict threshold rule. At exact power 8, 16, 32, 48, 64, 80, 96 or 128, the following table is selected; 128 therefore selects the 999 table.
- The `shotType` values observed in the data and interpreted by the primary runtime are: 0 ordinary shot, 1/2 Reimu homing families, 3 Marisa A missile, 4 Marisa B unfocused beam, 5 Marisa B focused/history beam. These labels describe the port's dispatch mapping; the table byte itself is directly decoded data.
- `funcs[0]` observed selectors: 0 ordinary/default, 1 Marisa A focused missile initialization, 2 Marisa B unfocused beam, 3 Marisa B focused beam, 4 Sakuya A focused spawn-aim, 5 Sakuya B orbit-angle bank. The primary source explicitly calls selector 5's additional behavior unknown/unhandled; the stage firing pass does apply its orbit-angle offset, but that does not establish the full native behavior routine. Do not treat the incomplete port handling as confirmed original behavior.
- Reimu A records use shot types 0/1 unfocused and 0/2 focused. Reimu B records remain type 0 and use larger option-origin records. Marisa A uses type 3 missile records with negative initial speed in its focused table; the source dispatch gives the missile its own acceleration/explosion behavior. Marisa B uses types 4/5 and slot-oriented delay fields rather than ordinary cadence delays. Sakuya A focused records use selector 4; Sakuya B records use selector 5.
- Shot cadence is not simply a per-record interval timer. The player arms a 30-frame cycle; on each integer phase change the active SHT table is scanned, and ordinary records fire when `fireFrame % max(1, interval) == delay % max(1, interval)`. The cycle continues after shoot release and can finish its remaining phases. Focused Marisa B's beam records use `delay` as a beam-slot index, not cadence phase.
- The primary port caps its player-shot pool at 96 fixed slots, scans existing shots in ascending slot order, and fires/allocates after the existing-shot update. Full-pool behavior and immediate reuse therefore depend on scan and free timing.

### Scope and confidence

The aggregate count matrix and decoded record semantics are **high-confidence facts about the pinned web-port embedded SHT data**. The byte strings are generated from the upstream repository's local `reference/th07-original/` files; that source folder is not part of the tracked repository, and this audit did not independently access the retail files or execute a replay. Original-game equivalence therefore remains **medium confidence**, despite upstream code comments citing executable inspection. Exact row-by-row shooter values were inspected from the decoded embedded tables but are not duplicated here as a second copy of the source data. To elevate confidence, run the same parser against the project's authorized local retail SHT files and compare six-character shot traces against retail replays.

**Sources:**
- Pinned generated embedded data: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/data/th07-data.ts
- Pinned parser: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/formats/sht.ts
- Pinned player firing/shot update: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/player.ts
- Pinned stage player-shot/collision/laser managers: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts

## 4E. Player-shot, enemy-bullet and enemy-laser update/collision observations

Inspected the relevant managers in the same pinned `stage-scene.ts`. These are detailed observations of the primary port's executable-derived implementation, not an independent retail replay validation.

### Player shots and enemy damage

- The player-shot pool is 96 slots. The existing-shot update scans slots ascending; it updates behavior, integrates position using global slow rate with float32 storage, advances the shot ANM, culls ordinary shots using the live ANM sprite bounds, and advances shot age at the tail. Shot types 4/5 are beam-like and bypass ordinary sprite-rect culling.
- The firing pass runs after existing player shots have updated. It allocates new shots from the active SHT table and dispatches spawn behavior selectors 4/5. A failed pool allocation drops the shot and clears a corresponding Marisa B beam owner if necessary.
- Player-shot collision is invoked from the enemy manager, per enemy, rather than as a single bullet-outer global pass. Each enemy scan visits player-shot slots ascending. The collision test uses inclusive AABB edge comparisons after float32 staging of enemy edges. Ordinary single-hit shots change to a collided state at first contact; their impact animation continues while velocity still integrates. Type 3 missiles expand their hitbox and change velocity on impact; type 4/5 beam hits repeat on even shot ages. Secondary enemy hitboxes are scanned separately and apply an additional damage aggregation rule.
- The player-shot collision gate is separate from shot movement. Under slow motion, collision scans only on integer advances of a dedicated split clock; ordinary shot motion/ANM still follows its own rate-scaled update. During special player states, that collision clock retreats instead of incrementing. Do not collapse this into a single global “collision every simulation tick” rule.
- Enemy bullet collision is processed in the bullet manager after the bullet's motion and cull checks. The manager snapshots the live bullet count at entry, then scans fixed slots in the unusual order **slot 0, then 1023 down to 1**. Spawn-animation states skip normal behavior, culling and collision until their spawn ANM completes. Grace frames bypass culling; ordinary off-screen bullets are retired before collision; selected direction-change/bounce flags permit up to 128 off-screen frames. Bomb clear and Border clear are applied before player hit/graze collision.

### Enemy lasers

- Enemy lasers update after items and enemy bullets in the priority-12 manager. Each laser grows its far endpoint by rate-scaled speed, clamps the near endpoint to max length, updates its visible width, performs player collision while still on the current phase counter, then advances the phase counter at the common tail.
- Grow, hold and shrink are separate collision geometries. Grow collision is suppressed until the telegraph delay; only hold tests the full beam length; shrink has a cutoff after which it no longer collides. Grow-to-hold and hold-to-shrink transitions can execute collision in the same manager pass with transition-specific geometry.
- The laser collision helper transforms player-relative coordinates into beam-local coordinates and tests an AABB. Graze is checked only when `phaseFrame % 12 == 0`, using a 48-pixel padding around the beam box. Testing after incrementing the phase counter would shift the 12-frame graze cadence.
- Marisa B player beams are a distinct player-shot subsystem, not enemy lasers. Their three owner slots have their own countdown/fade rules and are coupled to focus state, shot-cycle completion, bomb/dialogue suppression and SHT table identity.

### Confidence / open validation

Confidence is **high for the pinned port's manager code and stated ordering**, but only **medium for original TH07 equivalence**. The port comments cite specific retail routines and replay boundary witnesses, but this pass did not execute the original game or independently compare a complete set of collision traces. The remaining work is to validate enemy bullet hit/graze edge geometry and cadence, bullet cancellation/border interactions, and all laser phase transitions against retail replay traces. No Godot update contract is proposed.



## 4F. Enemy-bullet hit/graze and enemy-body graze

Inspected `checkEnemyBulletCollision`, `collideEnemyBody`, `collideEnemyBodyAt`, and `onGrazeAward` in the pinned primary stage source. This section captures the port's executable-derived logic and its own documented edge cases.

### Enemy bullet collision and graze

- The player-bullet proximity checks use axis-aligned absolute deltas from bullet center to player center. The bullet's `grazeW/grazeH` are treated as full extents and halved; player hitbox/graze values are likewise used as half-widths.
- A live player first gets a graze opportunity when the bullet is not already grazed and its age is greater than 15. The graze rectangle is `grazeW/2 + player.grazeboxHalf + 20` horizontally and the corresponding H expression vertically. Contact sets the bullet's grazed latch, so that bullet cannot award another graze.
- The killbox test uses `grazeW/2 + player.hitboxHalf` and `grazeH/2 + player.hitboxHalf`. It is evaluated after the graze test, so a bullet can award a graze and then hit in the same manager pass if both regions overlap.
- If the player is in a non-alive state (deathbomb window, death squish or respawn materialize), the code does not use the ordinary graze/hit path. An ungrazed bullet older than 15 returns without contact; already-grazed or younger bullets can be silently removed if they enter the killbox. The source explicitly distinguishes this silent removal from a player contact event.
- If the player is alive but invulnerable, bombing-invulnerable or already in hit-state, a killbox contact removes the bullet without committing a hit. Otherwise the hit path is entered. Border break is checked by the hit handler only after alive/invulnerability gates pass.
- Enemy bullet collision runs after movement and culling. Therefore the collision uses the post-move position; ordinary off-screen culling can retire a bullet before it gets a final collision/graze check. Spawn-animation and grace-frame exceptions remain load-bearing.

### Graze rewards and side effects

The shared graze routine is used for enemy bullets, enemy lasers and eligible enemy bodies:
- Spawn generic effect 8 at the midpoint between player and contact. During an active Border, an unfocused player gets three red particles; other states get one white particle. The port source reports four raw RNG draws per particle, so this cosmetic branch changes the shared gameplay RNG stream.
- Adjust rank by +6 and add +200 score.
- Increment the graze counter only when a bomb is not active. The other reward effects are not suppressed by the bomb: score, rank, spell graze bonus, Cherry and particles still occur.
- During a spell card, add `2500 + floor(current Cherry / 1500) * 20` to the capture-graze bonus using the Cherry value **before** this graze's Cherry update.
- Apply Cherry/CherryMax gain and play the graze SFX after the above operations. Order matters for the spell bonus threshold and RNG alignment.

### Enemy-body graze

- Enemy bodies are only considered when their ECL graze/sweep flag is armed. The live enemy head is tested first, then configured position-history samples at indices 1, 7, 13, ... up to the configured trail start.
- Body graze uses enemy hitbox dimensions divided by 1.4, plus player graze half-width and 20 pixels. Its cadence is tied to the enemy boss-timer split clock: a graze is awarded only when the integer timer changes and reaches a multiple of six, avoiding repeat awards while slow motion holds the integer value.
- The body killbox is a separate, tighter test using enemy hitbox dimensions divided by three plus player hitbox half-width. Graze is evaluated before body hit.

### Confidence and open validation

Confidence is **high for the pinned primary implementation's current geometry, gates, reward order and stated native call references**. Original retail equivalence remains **medium** pending independent trace validation. High-value replay checks include age-15/16 graze eligibility, simultaneous graze-plus-hit, invulnerability bullet consumption, silent despawn during death/respawn states, Border/bomb graze counter suppression, body graze cadence under slow motion, and the exact reward/RNG event order.

**Primary source:** https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts



## 4G. Independent collision/graze cross-check against the clean-room decompilation

Compared the primary port's bullet/player logic with `Cirno-Labs/th07` at its current main source, especially `src/bullet.cpp` and `src/player.cpp`.

Independent points of agreement:
- The native bullet manager gates first graze testing on `grazeDelayTimer.AsFrames() >= 0x10` (16 frames), and only attempts that graze path while the bullet has not already been grazed. This corroborates the primary source's `age > 15` eligibility threshold.
- `Player::CheckGraze` expands the bullet sprite hitbox by 20 pixels on every side and rejects graze during player states 1 and 2. This corroborates the primary port's 20-pixel padding and its exclusion of respawn-materialize/death states.
- `Player::CheckHit` performs an AABB overlap using the player's hitbox and bullet sprite hitbox. The bullet manager routes a successful graze into the hit test on the same pass, consistent with the primary port's graze-before-hit ordering.
- `Player::CheckLaserHit` rotates the player hitbox into the beam's frame, then expands the laser box by 48 pixels for graze. This independently supports the primary port's 48-pixel laser graze margin.
- `Player::Graze` independently shows +6 sub-rank, effect 8, graze SFX, a spell-card graze bonus, and a score addition of 2000 in the decompilation's score units. It suppresses the graze counters while a bomb is running, while still performing the other reward operations. This matches the primary port's reward categories and bomb-counter exception.

Important precision note: the secondary source's bullet manager is stateful and branches on the integer result from `CheckGraze`/`CheckHit`; it does not simply run two unconditional geometry tests. A special hit-area result can turn the bullet into an item, and the player-state branch changes whether the hit test is reached. The primary port's flattened boolean checks should therefore be validated against those native result branches, especially for active player hit areas, death/materialize states, already-grazed bullets and item-producing clears.

**Confidence update:** the age-16 gate, 20-pixel bullet graze padding, 48-pixel laser padding and reward categories now have independent primary/secondary source agreement. The exact coordinate extents, special hit-area precedence, player-state branch outcomes and frame-order parity still require original replay comparison.

**Secondary sources:**
- Bullet manager: https://github.com/Cirno-Labs/th07/blob/main/src/bullet.cpp
- Player collision/graze/laser helpers: https://github.com/Cirno-Labs/th07/blob/main/src/player.cpp
- Replay trace methodology: https://github.com/Cirno-Labs/th07/blob/main/docs/replay.md



## 4H. Native bullet-manager result-code flow — important qualification to the port collision model

A deeper read of the clean-room native-source reconstruction exposed an important behavior distinction that the earlier geometry-only cross-check did not capture. In `Cirno-Labs/th07/src/bullet.cpp::BulletManager::OnUpdate`, the bullet manager consumes integer results from `Player::CheckGraze` and `Player::CheckHit`; these are not equivalent to two unconditional overlap tests.

### Native bullet collision decision tree

For a live bullet in state 1, after movement and bounds handling:

1. If the bullet is not already grazed and its graze-delay timer is at least 16 frames, call `Player::CheckGraze`.
2. `CheckGraze` first checks all 96 player hit areas, before checking the ordinary player graze rectangle or player state. A hit-area overlap returns **2** and sets `areaItemType`; it does not award an ordinary graze.
3. If `CheckGraze` returns **1**, mark the bullet grazed and immediately branch to `CheckHit` in the same manager pass. This is the normal path where a graze and a hit can occur on one frame.
4. If `CheckGraze` returns **2`, the manager converts the bullet to its dying state and spawns the hit-area's configured item, except when bullet flag `0x1000` is set. This branch does not fall through to `CheckHit` during that pass.
5. If the bullet was already grazed, or the graze-delay test is not eligible, call `CheckHit` directly. `CheckHit` again checks player hit areas first; result 2 becomes an item unless flag `0x1000` prevents conversion. A normal body hit returns 1.
6. A normal graze check returns 0 for player states 1 and 2 (death and respawn materialize in this reconstruction). Because the manager only enters the direct `CheckHit` path in the `else` branch (already grazed or too young), an old, ungrazed bullet during those states is not sent to the killbox. This is the source-level reason for the unusual silent-despawn gate documented earlier.

### What the primary port currently simplifies

The pinned web-port `checkEnemyBulletCollision` models ordinary bullet/player AABB hit and graze rectangles, player alive/invulnerability gates, and the silent removal behavior. It does **not** model the native 96-entry player hit-area array, its per-area item type, or the native return-code branch ordering. Therefore:
- Bullets touching an active player hit area can be converted into a configured item in the native code even where the ordinary graze rectangle is not reached.
- Native hit-area handling takes precedence over ordinary graze and body-hit checks.
- Bullet flag `0x1000` changes whether hit-area result 2 converts the bullet into an item, and the native control-flow path differs from ordinary graze/hit.
- The earlier cross-check supports the ordinary graze geometry and age threshold, but does not establish complete collision equivalence.

This is a concrete fidelity gap, not merely an unverified edge case. Before implementing any Godot collision contract, model hit areas and the native result codes explicitly or prove from the original executable/replay evidence that the target runtime scope does not exercise them.

### Other independently corroborated manager details

- Native `BulletManager::OnUpdate` updates items before bullets, scans 1024 bullet slots in order 0, then 1023 down to 1, and processes the 64 laser slots after the bullet pass. This agrees with the primary port's documented unusual bullet scan order and items-before-bullets / bullets-before-lasers ordering.
- Native bullet movement and out-of-bounds handling happen before `CheckGraze`/`CheckHit`. Ordinary off-screen bullets are freed before collision; bullets with the relevant turn/bounce flags can remain off-screen for up to 128 frames.
- The native laser manager's grow/hold/shrink switch uses collision checks before its common timer tick, and passes `timer.AsFrames() % 12 == 0` as the laser graze eligibility flag. This independently supports the primary port's pre-increment phase cadence.
- Native laser collision rotates the player's hitbox into the beam's frame, checks actual collision first, then applies 48-pixel padding only when graze is allowed. Player states 1 and 2 cannot graze the laser. Actual contact in bomb state 4 stops the bomb; other non-alive states suppress the hit outcome.

**Confidence:** high for the source-level native result-code/control-flow reconstruction; still not independently replay-validated in this work session. The primary port's simplified collision path must not be treated as a complete native implementation.

**Sources:**
- Native bullet manager: https://github.com/Cirno-Labs/th07/blob/main/src/bullet.cpp
- Native player collision and hit-area logic: https://github.com/Cirno-Labs/th07/blob/main/src/player.cpp
- Primary port collision path: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts



### Hit-area lifecycle and concrete use

The secondary source also exposes the native hit-area lifecycle:
- `Player::CheckHitAreas` scans 96 entries. Each entry can be an AABB (nonzero width) or a circle (nonzero radius); a matching entry supplies its own `itemType` and returns result 2.
- `Player::AddHitArea` and `AddHitAreaCircle` allocate the first free slot. The circle form stores radius growth and a frame lifetime; `UpdateHitAreas` decrements the lifetime and expands the radius each player update.
- One explicit native use is the bomb-state transition: it creates a circle at the player with radius 32, growth 16 per frame, lifetime 50 frames, and item type 8. This means the missing hit-area behavior is not just an unused struct or theoretical mod hook; the reconstructed native source shows it participating in ordinary gameplay.
- Hit-area collision is evaluated before normal player graze/hit state checks. Therefore, this bomb-created area can intercept enemy bullets and convert them to items according to the manager's result-code path.

Source: https://github.com/Cirno-Labs/th07/blob/main/src/player.cpp


## 4I. Native bullet cancellation, pool exhaustion and item conversion

A further pass over `Cirno-Labs/th07/src/bullet.cpp`, `src/item.cpp`, `src/player.cpp` and `src/bomb.cpp` separates several operations that can look like one generic “clear bullets” effect. These are source-level findings from the clean-room reconstruction; they have not been validated against a controlled retail replay in this project.

### Bullet clear APIs are not interchangeable

- `BulletManager::ClearAll(mode)` scans all 1,024 bullet slots and skips both free state 0 and dying state 5. For modes 1–2 it spawns the configured `clearItemType` using the same mode as the item state, then zeroes the bullet record. For modes 3–8 it spawns item type 8 in state 1, then zeroes the record. Mode 0 and modes 9+ do not immediately free the bullet: they set state 5 and let the dying animation/update path finish.
- The same `ClearAll` pass scans 64 laser slots. An active laser carrying flag 4 is exempt unless the clear mode is exactly 10. A laser before its ending state is transitioned to state 2, its timer reset and width restored. For modes 1–8, item drops are distributed along the beam from start offset toward end offset in 32-unit steps; modes 1–2 use `clearItemType`, modes 3–8 use item type 8. The beam's end-hit frame counter is reset.
- `ClearAllWithBonus(maxBonus, toItems)` is a different operation. It skips only free state 0, so it also visits bullets already in dying state 5. Each visited bullet creates a `clearItemType` item, gets a popup, contributes to the returned bonus, and is set to state 5. Per-bullet popup bonus begins at 2,000 and rises by 20 until capped at `maxBonus`. Active lasers transition toward ending; when `toItems` is true, this routine creates one item at the laser origin and additional items every 32 units along the beam. This routine sets the same 10-frame `clearAllFrames` suppression window.
- `ConvertBulletsToItems(pos, radius)` is separate again: it uses squared Euclidean distance from the supplied center, skips states 0 and 5, spawns item type 6 in state 1 at each qualifying bullet position, and zeroes the bullet record. It does not use the clear-item type or the clear-all suppression timer.
- `SpawnBullet` checks `clearAllFrames`; during that window newly spawned bullets are placed directly into dying state 5 unless their flags include `0x1000`. Laser spawning has a separate gate: during the same window it is rejected unless shooter flag 4 is set.

These distinctions matter for item type, item launch state, whether a bullet is immediately reusable or remains in its dying animation, whether lasers are exempt, and whether new bullets are suppressed after the clear.

### Bullet pool allocation and update

- The manager owns 1,024 usable bullet slots plus a sentinel slot at index `0x400`. Reset marks that sentinel with state 6 and initializes `nextBullet` to the first slot.
- Spawn allocation starts at `nextBullet`, scans forward at most 1,024 slots, wraps when it reaches the sentinel, and returns failure if no state-0 slot is found. On success the cursor advances to the following slot (or wraps to the first slot at the sentinel). Thus allocation is cursor-relative rather than a fresh scan from slot zero.
- The update pass calls item update first, resets `bulletCount`, then scans bullet slot 0 followed by slots 1023 down to 1. It increments `bulletCount` for every nonzero state, including dying bullets. Spawn-animation states use their own slower movement and sprite-update path; they do not enter ordinary movement/cull/player-collision logic until the spawn animation completes.
- Ordinary bullet movement and bounds handling precede player graze/hit tests. A normal off-field bullet is freed before collision on its first out-of-bounds observation; bullets with direction-change/bounce flags in mask `0xDC0` can remain out of bounds for up to 127 counted frames and are freed when the counter reaches 128. A configured bounds-check delay postpones this test.
- Dying state 5 is still updated and drawn through its own sprite path; it is not the same as a free slot. This is why clear modes that only set state 5 do not immediately make capacity available.

### Item pool and spawn side effects

- The item manager has `0x44c` (1,100) usable slots. Spawn starts at `nextIndex`, advances/wraps through the pool, and initializes the first inactive slot. If all slots are active it returns the sentinel item at index `0x44c`; callers should not treat that sentinel as a successfully spawned item.
- At power 128 or above, item types 0 and 2 are converted to type 7 before allocation. This is an allocation-time conversion, distinct from the later `ConvertPowerItems` pass, which changes already-active power items and resets their vertical velocity when needed.
- All newly spawned items start with velocity (0, -2.2) and retain the requested state except for special state remapping: state 3 becomes state 1, and state 4 becomes state 0. State 2 chooses a random target (x in [48,336), y in [-64,128)) using two RNG draws and stores the original position as its initial velocity for the interpolation path. Thus scatter-style item spawning changes the shared RNG stream; a full pool does not reach those initialization/RNG operations.
- `CollectAll` does not immediately deactivate items: it changes every active item's state to 1 and sets velocity to (0, -0.5). The subsequent item update owns collection/movement progression.

### Hit-area allocation correction

The native hit-area array has 96 entries. `AddHitArea` and `AddHitAreaCircle` test indices 0 through 94 (`i < 0x5f`) for a free entry, while collision checks and per-frame expiry update scan all 96 entries (`i < 0x60`). If all first 95 entries are occupied, the allocation loop exits with its pointer at index 95 and writes there without checking whether that final slot is already occupied. Slot 95 is therefore an unchecked fallback/overwrite slot, not an unreachable slot. Preserve this boundary behavior rather than replacing it with a conventional 96-entry free-slot scan.

The AABB helper marks an area active by nonzero width; the circle helper marks it by nonzero radius. Expiry clears radius and width when `framesLeft <= 0`; otherwise it decrements the lifetime and then grows the radius. The player bomb's initial radius-32, growth-8, 16-frame area and its later expanding/orb hit areas are concrete call sites, so the earlier radius-32 / 16-per-frame / 50-frame summary should not be treated as the only native hit-area use. For example, the inspected Sakuya B bomb path also creates a radius-32, growth-8, 16-frame area, and subsequent orb paths create additional circular areas.

### Confidence and unresolved validation

Confidence is **high for the inspected secondary-source control flow and constants**, not for universal original-game parity. Replay checks should distinguish: clear modes 0, 1, 2, 3–8, 9 and 10; bullet flags `0x1000` and `0xDC0`; already-dying bullets during bonus clears; laser flag-4 exemption; full bullet/item pools; state-2 item RNG consumption; power-128 item conversion; and overlapping hit-area allocation/expiry. The inspected secondary source is now pinned to `a67fa3569ed179490c3385fe02b05deedaf83d7a`; this does not replace original replay validation.

**Sources:**
- https://github.com/Cirno-Labs/th07/blob/main/src/bullet.cpp
- https://github.com/Cirno-Labs/th07/blob/main/src/item.cpp
- https://github.com/Cirno-Labs/th07/blob/main/src/player.cpp
- https://github.com/Cirno-Labs/th07/blob/main/src/bomb.cpp


## 4J. Primary-port clear-path comparison and remaining edge questions

Compared the pinned primary `stage-scene.ts` implementation with the pinned secondary native reconstruction. The primary port has already separated several clear mechanisms; these should not be flattened into one generic bullet-clear API.

### Field conversion and scored sweep

- Primary `cancelBulletsToItems()` converts each live dense-list bullet to the current `cancelItemType`, then calls `clearEnemyBullets(true)` to clear fixed-slot storage and reset slot-local off-screen counters. It then calls `cancelLaserField(false, true, false)`: laser flag 4 remains immune, eligible beams enter graceful shrink, and items are sampled along the beam without an explicit origin item. This corresponds to the native `ClearAll(1)` path and its laser immunity/item sampling behavior.
- Primary `sweepBulletsToItems()` converts each live bullet to the current clear item type and creates a per-bullet score popup starting at 2,000, increasing by 20 and capped at 8,000. It then calls `clearEnemyBullets()` without hard-resetting the fixed slot storage and calls `cancelLaserField(true, true, true)`: this includes flag-4 lasers and emits an explicit origin item plus beam samples. This corresponds to the native `ClearAllWithBonus(8000, 1)` behavior; laser drops are not included in the bullet score total.
- The primary port's spell-timeout path clears bullets without item conversion and calls unconditional laser cancellation, corresponding to native clear mode 10.
- The primary port changes `cancelItemType` for Stage 6/Extra/Phantasm pre-boss dialogue, so field conversion item type is stage/dialogue-context-sensitive rather than a universal constant.

### Bomb-region interception is a distinct path

- Primary `cancelBulletWithBombSlots` rejects already-dead, already-fading and `0x1000`-immune bullets before scanning active clear regions. Region tests use squared center distance and happen before ordinary graze/hit geometry; the 16-frame graze age gate does not protect a bullet from a clear region.
- A successful region interception calls `beginBombClearFade`, which spawns a Cherry item and holds the bullet's fixed slot for 12 following manager ticks while its removal animation runs. This is distinct from the immediate hard reset used by field conversion and from the generic state-5 clear paths.
- The source comments identify separate authored clear-region call sites for Reimu A and Sakuya B; damage hitboxes alone must not be inferred to clear bullets. The Reimu A landmine damage area has no corresponding clear-region registration, while Sakuya B's focused cast registers a one-pass region and its unfocused cast is freeze-only.
- The primary port's border-break path also creates a radius-32, 50-tick clear wave and consumes a decorative effect burst with 192 raw RNG draws. The RNG side effect is documented as necessary for replay alignment, not just presentation.

### Source-parity checks and resolved edge cases

- Native `ClearAllWithBonus` skips only state 0, so it processes state-5 dying bullets too. The primary `beginBulletClearFade()` represents native state 5 with `clearFadeFrames = 12` but does not set `dead`; `removeEnemyBullet()` is the operation that marks a bullet dead, and slot synchronization retains every `!dead` bullet. Therefore `sweepBulletsToItems()` includes still-fading bullets as well as ordinary live bullets, matching the native nonzero-state inclusion at this abstraction level. This resolves the earlier concern for the observed primary-port paths; it is still not a retail replay proof.
- Native `ClearAll` modes 1–8 zero bullet records immediately after item creation; the primary `cancelBulletsToItems()` likewise requests a hard fixed-slot reset. Its explicit off-screen-counter reset matches the native record reset comment. The scored sweep intentionally does not hard-reset slot storage, matching the native state-5 animation path.
- The 12-tick bomb-removal animation is a separate native path (`FUN_004241c0`), not a duration to apply to every clear mode.
- The source comments cite executable routine addresses and replay slot witnesses, but this pass did not independently reproduce those retail traces. Retain the source/replay confidence distinction.

**Primary source:** https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts

**Secondary sources:** pinned `Cirno-Labs/th07` `src/bullet.cpp`, `src/player.cpp`, `src/item.cpp` and `src/bomb.cpp` at revision `a67fa3569ed179490c3385fe02b05deedaf83d7a`.


## 4K. ECL op142 and Cherry / Supernatural Border follow-up

### op142 damage shield

The earlier §4B statement that op142's expiry path was unresolved is stale relative to the pinned primary source. The reference's src/game/types.ts, src/game/eclvm.ts, src/game/stage-scene.ts, and tests/th07-slowmo.test.mjs implement and test the behavior:

- Opcode 142 writes an enemy-local shield duration.
- While the shield is positive, settled damage is trunc(damage / 9) for bosses and zero for non-bosses.
- The countdown is advanced from the enemy-manager tail, not from the ECL instruction dispatcher/allocation core.
- The native split timer is represented as integer and fractional fields at enemy offsets +0x4f40 and +0x4f3c, advanced through FUN_00436a06(1); this follows global slow motion and is not equivalent to a simple one-per-render-frame decrement.
- The focused primary test is named op142 damage shield countdown retreats on the global split clock.

The primary reference maps damage settlement to FUN_0041ed50 / all.c:14226 and manager-tail countdown to all.c:14440. Its pinned provenance notes distinguish a v1.00 executable analysis from v1.00b replay data. Therefore the reference-source question is resolved, but exact retail v1.00b parity and all overlapping damage-source cases remain unverified here.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/types.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/eclvm.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/tests/th07-slowmo.test.mjs

### Cherry economy and Border lifecycle

A focused audit of the pinned primary src/game/cherry.ts corrects several easy-to-confuse counters and separates confirmed reference behavior from retail replay proof:

- The system tracks current Cherry, CherryMax (the cap), and CherryPlus (progress toward Border). The 50,000 activation threshold belongs to CherryPlus, not CherryMax. Initial CherryMax is difficulty-dependent: 200,000 Easy/Normal, 250,000 Hard, 300,000 Lunatic, and 400,000 Extra/Phantasm. Extra starts with 200,000 current Cherry and Phantasm with 300,000.
- Ordinary shot hits, selected Cherry item types and Border survival feed Cherry/CherryPlus through the shared gain path. Grazing outside an active Border does not award Cherry or CherryMax; while Border is active, focused/unfocused graze adds +30/+80 to CherryMax and current Cherry, but never CherryPlus.
- Bomb drain and death penalties reduce current Cherry only; they do not directly reduce CherryPlus. Boss timeout removes 25% of current Cherry, floored to a multiple of 10. The per-character death-loss ratio comes from SHT (0.5 Reimu/Marisa, 0.33 Sakuya), with a cap of 100,000 or 60,000 for Sakuya.
- Border lasts 540 simulation frames and gives invulnerability/full-value auto-collection. The counter uses an integer/fraction split clock under slow motion. The HUD exposes the current integer timer before the tick's decrement, so the activation value remains visible on the first active tick.
- Surviving natural expiry adds 10,000 to CherryMax and current Cherry, resets CherryPlus, and awards a score bonus equal to the post-add current Cherry (not ten times that value). A hit breaks an active Border without the survival bonus; a pending Border is not a hit shield. Bomb handling can cancel active or pending Border state.
- Border is not always allowed to begin immediately: the primary model has active and pending states, retries deferred activation during player updates, and can force survival during particular stage/message transitions. A filled CherryPlus value may carry across a stage boundary and request Border again on a later positive gain.
- Small Cherry, large Cherry, Border-break Cherry, and case-9 Cherry are distinct item cases. Large Cherry gives 1000 + 100 * spellsCaptured through the shared Cherry/CherryPlus path; the Border-break item combines +30 to both counters with +70 Cherry-only; ordinary point/power items must not be assigned generic Cherry gains.
- Point-item score depends on live item height relative to the point-of-collection line, current Cherry headroom, and the guaranteed-max flag. Large Cherry score has its own saturation gate and height formula. Do not replace these with a single flat item score.

This is a source-level model documented by the primary reference's executable annotations and tests. It is not a substitute for validating each trigger, item case, timer boundary, carry transition and slow-motion edge against authorized retail data/replays.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/cherry.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/tests/th07-cherry.test.mjs  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts

## 4L. MSG dialogue and audio scheduling follow-up

The pinned primary src/game/dialogue.ts and src/game/eclvm.ts show that MSG is a timestamped instruction stream, not just a list of subtitle strings:

- The documented instruction families include end, portrait enter/face/text/state, timed wait, ECL resume ticket, BGM change, boss-intro text, result snapshot, post-transition stop, stage transition, BGM fade, skippability and screen fade.
- The message interpreter dispatches only instructions whose authored timestamp is at or before its own split-clock. A normal tick advances that clock at the interpreter tail. A held wait keeps the instruction pointer and suppresses that tail increment.
- A confirm press can release a wait only after its age reaches 12 frames; the CTRL/skip path is gated by the current skippability flag and advances to the current instruction timestamp. These are distinct input paths and should not be collapsed into one generic “skip dialogue” action.
- MSG op 6 sets a one-frame ECL resume ticket. Timeline op 9 checks/consumes that ticket before polling whether the dialogue manager is still active, preventing an authored transition from stalling on a message that has just resumed its ECL timeline.
- The primary DialogueRunner.blocking getter is deliberately false based on its cited Stage 1/6 traces: an ordinary MSG wait holds the message interpreter but is not itself a global gameplay-freeze flag. The separate stage scheduler has other dialogue/freeze predicates. Thus “dialogue active”, “MSG waiting”, and “gameplay globally frozen” are separate states.
- Result snapshot (op 9) arms clear-bonus processing which is credited on the next scheduler pass; stage transition (op 11) commits the score shadow and requests the next game state. They are not interchangeable with dialogue end.
- BGM changes and fades are explicit MSG instructions. The primary audio module reads loop start/end sample positions from original thbgm.fmt metadata for gapless looping rather than looping the entire file.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/dialogue.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/eclvm.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/audio/audio.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/tests/th07-dialogue-scheduler.test.mjs

### Remaining audio/replay boundary

This pass confirms only the primary reference's BGM loop metadata path and MSG-triggered track/fade dispatch. It does not establish parity for every BGM/SFX event, mixer/volume behavior, sound concurrency, replay file compatibility, or recording/playback determinism. Those remain separate audit items; the primary README itself reports replay saving and some persistent UI/score features as incomplete.


## 4M. Boss spells, score settlement, stage carry and replay evidence

### Boss and spell lifecycle observations

The pinned primary ECL VM and stage host distinguish several boss/spell endings that must not be merged into a single “boss phase ended” event:

- Spell activation is global to the stage runtime, not merely a property of the boss enemy. The primary comments identify ECL op90/op91 as the global spell-active on/off path; helper enemies spawned during a spell therefore inherit the global rank-scaling context.
- Boss timer expiry can void capture unless the ECL's timeout flag explicitly permits it. The same timeout callback applies the Cherry boss-timeout penalty (25% of current Cherry) to non-spell timeouts as well as spell timeouts.
- A player hit during a spell voids the capture bonus but does not by itself suppress the phase-end field sweep. By contrast, the scored phase-end sweep runs only when the spell did not time out. These are separate predicates: capture eligibility and sweep eligibility.
- The observed spell-end sweep converts bullets into Cherry items with escalating 2,000/+20 popups, then sweeps helper enemies with 2,000/+30 increments; the total is added to score at one tenth scale, and a valid capture bonus is added on top. Ending a spell also removes its helper enemies.
- Opcode 148 is described by the primary source as an HP-threshold callback mechanism; the old timer-subroutine interpretation is explicitly superseded. The VM stores multiple threshold/subroutine pairs, and the stage host uses those thresholds to select the next callback condition. Do not model op148 as another boss timer without checking its operand layout and interrupt ordering.
- Boss registration, boss slots, HP threshold callbacks, spell timers and helper-enemy lifetimes all interact with the stage manager's fixed update order. An ECL timeline event can be consumed or held depending on boss registration and active boss slots; the scheduler notes in §4A are therefore relevant to boss behavior.

These are implementation-level observations from the pinned primary reference and its comments/tests, not a complete independent retail trace of every spellcard.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/eclvm.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/cherry.ts

### Stage transition and carry observations

The primary stage scene represents a run's cross-stage state with a RunCarry object. Its exact declared fields are score, hiScore, graze, pointItems, lives, bombs, power, cherry, cherryMax, cherryPlus, spellsCaptured, extendLevel, rank, optional rankAccumulator, and optional powerItemCountForScore. The main route tears down the cleared stage and constructs the next stage with this carry. The primary parser restores cumulative replay snapshots separately from stage-entry baselines.

- Main difficulties progress through stages 1–6; Extra and Phantasm are separate stages 7 and 8. Clearing Stage 6, Extra or Phantasm ends the credit and returns to title in the primary port.
- The stage-results tally is a separate state from the stage-clear transition. The player may advance after the tally has been visible for more than 90 frames with a shoot/confirm edge, or after a 900-frame timeout.
- Stage 1–5 arcade progression constructs the next stage with carried run state. Practice returns to title after its single stage; replay progression follows its own route.
- The primary README reports lower confidence for Extra/Phantasm than Stages 1–6. The Phantasm fixture itself is not frame-exact through the entire stage: the pinned project notes 51,989 of 57,876 frames exact and identifies its boss spell subroutine 127 as ending two frames early. That “sub 127” is an ECL subroutine index, not evidence about numeric ECL opcode 127.

The complete RunCarry field list and every stage-specific exception still need a dedicated line-by-line source audit and retail transition replay comparison. Do not assume the primary port's menu/practice modernization is vanilla behavior.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/main.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/AGENTS.md

### RPY replay container and verification value

The primary parser identifies the replay format as T7RP and records a concrete load pipeline:

- Header magic is T7RP; the parser expects a 0x54-byte header and a maximum 16 MiB input.
- The body is decrypted in place from offset 0x10 using the byte key at 0x0D (subtract key from each byte, then increment key by 7), an additive checksum is verified, and the body at 0x54 is LZSS-decompressed.
- Each stage subheader stores stage-end score, point-item count, Cherry/CherryMax/CherryPlus, graze, extend level/threshold, a u16 RNG seed, power, lives, bombs, rank byte, power-item score count, and captured-spell count.
- The decompressed replay body contains fixed four-byte per-frame records: u16 input word plus u16 auxiliary event word; there is no run-length encoding in this representation.
- The input word records shoot, bomb, focus, directions and skip. The auxiliary word records engine events such as accepted bomb, player contact, miss, Border start/break, enemy kill and item collection. The auxiliary stream can therefore act as a frame-level event oracle when its recorder alignment is correctly inferred.
- Two real recording alignments exist (offset 0 and offset 1). The header does not mark which is in use; the primary parser infers the offset by comparing event streams and rejects an ambiguous result rather than silently choosing one.
- The parser's own comments distinguish directly traced event bits from empirically inferred/unknown fields. For example, one auxiliary bit remains unidentified and is not included in the named event map.

This gives W1 a practical route to deterministic comparisons if authorized retail replay files are available locally. It does not mean the primary reference's own simulation matches every replay; its pinned status notes document substantial remaining Extra/Phantasm and other replay gaps.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/formats/rpy.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/tests/th07-rpy-format.test.mjs  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/AGENTS.md


## 4N. SFX slot model and score-result boundaries

### Sound-effect slot model

The pinned primary stage host documents a native sound-effect slot table read from the executable at 0x494a78:

- The table contains 38 entries, each 8 bytes: WAV index, signed volume in millibels, and priority.
- ECL, SHT and engine sound IDs index this slot table, not the shorter WAV filename list. Multiple slots may refer to the same WAV at different configured volumes.
- Initialization duplicates the source buffer per slot and applies the slot's volume. Playback restarts that slot's duplicated buffer, so the native model is one voice per slot rather than an unlimited voice per WAV.
- The primary source cites enemy death sounds alternating between slots 2 and 3, which reference the same WAV at -1200 and -1500 millibels.
- The primary implementation's own player-shot comment notes that the SHT per-shot SFX ID is parsed but not wired through; the current host uses a fixed fire sound instead. This is an explicit upstream fidelity gap, not a behavior to copy into Godot.

The table and playback comments provide a concrete target for a Godot-native SFX slot model, but no audio runtime should be designed from this alone: priority arbitration, interruption behavior across all slots, attenuation, device output and exact per-frame playback timing still require dedicated verification.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/player.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/eclvm.ts

### Results and per-stage counters

The stage host distinguishes cumulative run counters from the values shown in a particular stage's clear tally. Its comments state that point-item and graze totals persist across stages, while the clear-result screen captures per-stage deltas from entry baselines. Replay snapshots restore cumulative totals, so the stage scene retains separate entry baselines to compute the result deltas.

The RPY stage subheader includes point-item count, graze, score-at-end and extend progress alongside the gameplay state. The primary parser therefore provides evidence to compare both cumulative run state and stage-local result accounting; comparing only the visible final score is insufficient to validate result settlement.

The exact result-screen formula is now recorded from the primary stage host's annotated clear-bonus routine: internal base = stage * 100,000 + stageGraze * 50 + stagePointItems * 5,000 + CherryMax; route-final clears add lives * 2,000,000 and bombs * 400,000 when stage >= 7, or Stage 6 passes the Gui.cpp:1365 practice/replay gate. Difficulty multipliers are Easy ×0.5, Normal ×1, Hard ×1.2, Lunatic ×1.5, Extra ×2, Phantasm ×1.0. Player Penalty then scales the whole amount by ×0.5 when startingLives is 3 or ×0.2 when it is 4; the parser comments identify this as a starting-lives byte, not a continues count. The tally displays internal values ×10. This is the primary reference's documented executable mapping; stage-specific gate behavior and retail parity still need replay validation.

**Sources:**  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/formats/rpy.ts  
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/AGENTS.md


## 4O. Consolidated W1 source-audit handoff matrix

This matrix summarizes the source work in §§1–4N. “Audited” means the pinned source paths and relevant control flow were inspected; it does not mean retail parity is proven. The Godot implementation column remains intentionally “not started” because W1 does not own runtime implementation and the project has not approved shared contracts.

| Subsystem | W1 source-audit status | Main evidence / remaining issue | Godot status |
|---|---|---|---|
| Fixed-step pacing and input | Partial source audit | 60 Hz loop, catch-up, held/pressed edges documented; exact native scheduler and input edge parity still needs controlled traces. | Not started |
| RNG | Partial source audit | 16-bit generator and multiple load-bearing draw sites documented; full seed/call-order proof across all systems remains open. | Not started |
| SHT/player movement | Source audit of embedded data | Twelve embedded SHT tables, thresholds, movement priority/clamp and hit/graze/item fields documented; retail SHT file comparison unavailable. | Not started |
| Six shot types | Partial source audit | SHT shooter records and shot-type families identified; per-shot firing/option behavior and SFX routing are not fully replay-validated. | Not started |
| Bomb/deathbomb | Source audit | Six character/focus bomb timing tuples, Cherry drain and deathbomb meter lifecycle documented; full retail bomb traces and every hit-area/clear registration remain open. | Not started |
| Player collision/graze | Source audit across two references | Native 96 hit-area slots, result-code precedence, bullet/laser graze geometry and known primary-port simplification documented; replay edge cases remain open. | Not started |
| Enemy bullets/lasers | Source audit across two references | Pool capacities, scan order, age gates, laser phase timing, clear immunity and item conversion paths documented; retail replay confirmation remains open. | Not started |
| ECL parser/VM | Dispatcher/source audit | 158/162 IDs handled in primary; op142 reference behavior resolved; 139/140 and 149 partial; 53/60/61/147 unhandled; op127 explicit primary no-op but retail semantics unknown; op141 reported dead jump-table entry. | Not started |
| Items/pools/clear modes | Source audit | 1,100 item pool, 1,024 bullet pool, cursor allocation, state remapping, power-128 conversion, RNG side effects and distinct clear modes documented. | Not started |
| Cherry/Border/scoring | Source audit | Three counters, gain/drain cases, 50,000 trigger, 540-frame split timer, survival/break, item scoring and clear-bonus formula documented from primary annotations. | Not started |
| Boss/spellcards | Partial source audit | Global spell state, timeout/hit capture voiding, sweep distinction, helper sweep and op148 HP callbacks identified; full boss phase table and replay timing remain open. | Not started |
| Stage progression/carry | Partial source audit | Exact RunCarry declaration and route/stage-end behavior documented; Stage 6 practice/replay gate and every carry exception need replay comparison. | Not started |
| Dialogue/MSG | Source audit | Instruction families, wait/skip timing, resume ticket, result snapshot and stage transition handoff documented. | Not started |
| Presentation/ANM/STD | Partial source audit | Format paths and selected scheduler/presentation behavior mapped; full visual/script opcode and camera/coordinate audit not complete. | Not started |
| Audio | Partial source audit | MSG BGM dispatch, thbgm.fmt loop points, 38 SFX slots and one-voice-per-slot model documented; full priority arbitration and BGM transition/replay parity open. | Not started |
| Replay | Format/source audit | T7RP decrypt/checksum/LZSS, stage metadata, per-frame input/AUX records and alignment inference documented; no project-controlled retail replay validation performed. | Not started |

### W1 source-audit completion criteria

The source-audit pass is sufficiently documented for W0 to review the evidence and decide which shared contracts can be proposed, provided every contract preserves the confidence labels above. It is **not** a claim that all original-game behavior is verified.

The following are hard external validation dependencies, not tasks that can be honestly closed by further reading of the same upstream implementation:

1. Authorized local retail TH07 v1.00b executable/data access for SHT and executable cross-checks.
2. Controlled retail replay files covering all six character/shot combinations, difficulty tiers, stages 1–6, Extra and Phantasm, including misses, bombs, Border starts/breaks/survival, boss timeouts/captures, dense bullet/laser patterns and stage transitions.
3. A repeatable trace/probe method that records per-frame input, RNG state/draws, player/enemy/bullet/item state and replay AUX events without committing the replay or extracted assets to Git.

If these inputs are not available, W1 should hand off the source-audit matrix with the gaps explicit; it must not relabel the unverified rows as complete.


## 4P. External source provenance and public replay corpus

A current upstream authority note changes how the primary reference's executable evidence must be labeled:

- `AgentMystia/th07_web` states its local `reference/Th07.exe` is v1.00 (607,744 bytes, build tag `0100_`, SHA-256 prefix `1251458d…)), while its replay files were recorded on v1.00b (650,752 bytes, tag `0100b`, checksum `0xAEC5445C)). The upstream replay loader rejects those v1.00b files against the v1.00 binary. Static addresses are reported to resolve, but no v1.00b native trace can be claimed from that binary. Keep all W1 observations from the primary TypeScript implementation labeled as primary-port/source observations; executable annotations must name the build actually inspected.
- The independently developed `Cirno-Labs/th07` clean-room reconstruction at pin `a67fa3569ed179490c3385fe02b05deedaf83d7a` reports whole-file identity with the retail v1.00b target (650,752 bytes) and documents 36 replay trace comparisons. Its report distinguishes 36 byte-identical trace comparisons from 26 full-route passes; ten recordings fail original-game route/input/score validation too. The same pinned repository includes a replay manifest and public `.rpy` corpus, plus detailed parser/tracer methodology in `docs/replay.md`. This is the best newly found independent source for follow-up comparison, but canvas_ship has not independently reproduced its results.
- The Gensokyo Replay Archive preserves the former replays.gensokyo.org corpus and exposes game version, character/shot type, difficulty, route type and downloadable replay metadata. Search-indexed examples include TH07 v1.00b Normal, Extra and Phantasm.
- `N0zoM1z0/th07` reports 686/686 reviewed authored functions and 380,493/380,493 authored bytes exact against v1.00b, but explicitly leaves whole-executable identity and runtime playability unverified. It is a useful source cross-check, not a full executable oracle.

External references:
- https://github.com/AgentMystia/th07_web/blob/main/AGENTS.md
- https://github.com/AgentMystia/th07_web/blob/main/docs/REPLAY_ALIGNMENT_HANDOFF.md
- https://github.com/Cirno-Labs/th07/tree/a67fa3569ed179490c3385fe02b05deedaf83d7a
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/docs/replay.md
- https://maribelhearn.com/gensokyo
- https://github.com/N0zoM1z0/th07

This does not close the original-game validation gates by itself. The replay files are available online, but the retail executable is still required for native execution/trace validation; do not replace it with the v1.00 binary or a reconstructed executable whose runtime playability is not established.


## 4Q. Native hit-area collision and bullet conversion follow-up

Independent v1.00b source: `Cirno-Labs/th07` pin `a67fa3569ed179490c3385fe02b05deedaf83d7a`, files `src/player.cpp`, `src/player.h`, `src/bullet.cpp`, `src/bomb.cpp`.

### Native collision return-code contract

- `Player::CheckHitAreas(pos,size)` scans all 96 (`0x60`) slots in ascending index order. A slot is a rectangle when `width != 0`; otherwise it is a circle when `radius != 0`. Rectangles use AABB overlap against the incoming bullet box. Circles test the incoming box center against the circle radius (strict squared-distance < radius²; it does not compute circle-vs-AABB closest-point overlap). The first overlap copies that area's `itemType` into `areaItemType` and returns nonzero.
- Both `Player::CheckHit` and `Player::CheckGraze` reset `areaItemType=6`, check hit areas first, and return result 2 on area overlap. Ordinary hitbox overlap returns result 1; no overlap returns 0.
- `CheckGraze` expands the incoming bullet box by 20 pixels per side for the ordinary graze-box test, and does not graze in player states 1 (respawning) or 2 (dying). Hit-area interception is checked before this state gate, so the area result can still occur independently of ordinary graze eligibility.
- The bullet manager calls `CheckGraze` only for an ungrazed bullet after its graze-delay timer reaches 16 frames. Result 1 marks it grazed and immediately jumps to `CheckHit` in the same update. Result 2 converts it to state 5 and spawns an item of `areaItemType`, unless bullet flag `0x1000` is set. When the graze check is not run, the manager calls `CheckHit`; any nonzero result consumes the bullet, while result 2 additionally spawns the area item unless `0x1000` is set.
- Therefore result 2 is not a player death and not an ordinary graze. It is an area-interception / item-conversion result. The 0x1000 flag protects eligible bullets from that conversion; it does not make the bullet immune to every ordinary player collision path.
- `Player::CheckLaserHit` is a separate path: it transforms the player's hitbox into the laser's rotated frame, tests direct hit, and only attempts graze when `canGraze` is true (the laser manager supplies this on its 12-frame cadence). Its graze padding is 48 pixels, not the bullet path's 20.

### Area lifecycle and concrete bomb example

- `UpdateHitAreas` clears the 0x70 bomb damage-box widths each player update, then scans all 96 area slots. Expired slots (framesLeft <= 0) have radius and width cleared; live slots decrement framesLeft and grow radius by radiusGrowth each update.
- `AddHitArea` and `AddHitAreaCircle` search only indices 0..94 (`i < 0x5f`) for a free slot, then write without a capacity check. If those 95 are occupied, the write lands in slot 95 even if it is still occupied. Readers scan all 96. This is a concrete boundary asymmetry, not a safe full-capacity allocator.
- Reimu A's unfocused bomb in `bomb.cpp` creates a 32-radius circle at the player with +8 radius/frame, 16 frames, item type 6. Each of eight orb bursts later creates a radius-64 circle with +4.2666669/frame for 30 frames, also item type 6; the active orb damage boxes and hit-area circles are updated in the same bomb routine. This demonstrates that hit-area item conversion is a bomb-side mechanic, not merely a generic hitbox.
- Native `CalcDamage` is a different system from player collision: it checks active player shots and the 0x70 bomb damage boxes against enemy AABBs, tracks damageDealt, and marks whether a hit came from a running bomb. Do not conflate those offensive damage boxes with the 96 defensive/interception hit areas.

### Primary-port comparison and implementation implication

The pinned primary port's `stage-scene.ts::checkEnemyBulletCollision` models the ordinary player graze/hit boxes and invulnerability consumption, but it does not model the native 96 hit-area scan, area item type, result-2 conversion, or per-bullet `0x1000` conversion immunity. Its collision path is therefore an approximation for bomb-created hit-area interactions. The existing W1 audit already notes this gap; this follow-up supplies the native call-flow details and a concrete source example.

Evidence classification: **independent v1.00b source reconstruction cross-check**, not a new canvas_ship execution against retail. Cirno-Labs reports byte-identical executable parity and replay trace comparison at this pin, but W1 has not independently rerun those tests. Godot implementation remains not started.


## 4R. Enemy-laser phase and collision timing — source audit

Inspected the pinned primary reference's `src/game/stage-scene.ts` laser updater, collision helper and renderer at `AgentMystia/th07_web@3d92f7c2c61630958a7d8732608106b666873d32`. The implementation annotates these paths against native `FUN_004241c0` (laser manager/update), `FUN_0043b650` (player/laser collision) and `FUN_004253b0` (laser rendering), plus replay-boundary observations. These are primary-port source observations with native address/replay annotations, not a fresh independent retail execution by W1.

### Per-laser update and phase transition order

- Each allocated laser is updated in its pool/list order. Its far endpoint advances by `speed * slowRate`; the near endpoint trails to enforce `maxLength`, then clamps at zero.
- Phase 0 is GROW. Unless flag bit 0 is set, the visible/collision width remains a 1.2-pixel telegraph for the early part of the phase, then ramps toward the authored width over the final `min(growDuration, 30)` frames. Hit testing is gated separately by `telegraphDelay`.
- GROW collision is checked before the phase counter advances. If the phase completes, the laser switches to HOLD and resets its phase counter/fraction. The same manager pass performs a second collision call using the old GROW geometry, not the newly expanded HOLD geometry.
- Phase 1 is HOLD. It sets full display width and checks collision using the full beam length. At completion it transitions to SHRINK, resets its phase clock, and immediately falls through to a phase-0 SHRINK collision in the same pass.
- Phase 2 is SHRINK. Unless flag bit 0 is set, display width decreases linearly from full width. Its collision shape is a width-sized region around the beam midpoint, not the full beam length. The phase ends by retiring the slot.
- The shared phase counter advances at the tail using a fractional accumulator under slow motion. Collision therefore sees the current phase number; a separate collision pass after the update would test the next phase number and can miss graze cadence boundaries.
- A zero shrink duration retires immediately on HOLD completion. The laser is also freed when the near endpoint reaches 640.

### Collision geometry and eligibility

- Player-relative coordinates are transformed into the beam's local frame using the native rotation convention. The source notes that using the opposite angle mirrors angled beams around their anchor; axis-aligned cases do not reveal this defect.
- Direct-hit geometry is an AABB against the laser's oriented local box, expanded by the player's hitbox half-size. HOLD uses the full beam length; GROW/SHRINK use half the current display width as the along-axis extent, centered at the midpoint between near/far endpoints.
- GROW collision is disabled before `telegraphDelay`; SHRINK collision is disabled at/after `shrinkCutoff`. This cutoff is collision-only: rendering continues through the allocated shrink tail.
- Laser graze is checked only when `phaseFrame % 12 == 0`. The graze box is padded by a flat 48 pixels on both local axes. This is distinct from the enemy-bullet path's 20-pixel graze padding and its 16-frame bullet-age delay.
- Collision returns no hit/graze when the player is not in the ALIVE state. Spawn invulnerability is still ALIVE and is handled by the subsequent player-hit gate; deathbomb/death/respawn non-alive states do not run this laser collision.
- A laser graze awards through the ordinary graze path; a direct hit records laser contact and enters the player-hit path. Laser collision is separate from bullet hit-area interception and does not use the bullet result-2 item conversion path.

### Fidelity implications / unresolved checks

- Do not reduce laser behavior to a single static rotated rectangle. Phase-specific geometry, telegraph delay, shrink cutoff, per-phase collision call count, transition fallthrough and timer order all affect hit/graze results.
- Do not stop drawing at `shrinkCutoff`; the primary source explicitly records long shrink tails that remain visible after collision ends.
- The pinned source records a Stage-3 slot-1 native graze at processing 4504 as a rotation-sign/boundary witness and another at PRE4504 as the phase-12 cadence witness. These are source comments about replay observations; W1 has not independently rerun the native executable or replay harness.
- This pass did not independently inspect the Cirno-Labs source file because its repository path could not be resolved through the connected GitHub file fetch. The existing §4Q independent player/bullet collision cross-check remains valid; this laser phase audit is currently primary-source-only.
- No Godot implementation or shared scheduler contract is proposed.

Evidence classification: **primary-port source audit with native function/address annotations and replay-boundary claims**. Native retail parity remains unverified by W1. Source: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts


## 4S. Enemy-body contact, sweep graze and position-history collision

Inspected `src/game/stage-scene.ts` at the pinned primary revision `AgentMystia/th07_web@3d92f7c2c61630958a7d8732608106b666873d32`, including `collideEnemyBody`, `collideEnemyBodyAt` and the enemy-manager slot pass. The source annotates these paths against native `FUN_0041ebc0` (body collision/graze) and `FUN_0041ed50` (enemy manager), with ECL op138 trail-history fields and replay-derived timing notes. This is a primary-source audit; W1 did not independently execute a retail trace.

### Eligibility and ordering

- Body collision is skipped when game-over is active, the player is not ALIVE, the enemy's collision flag is disabled, the enemy is not interactable, the enemy is invisible, or the enemy is dead.
- The enemy manager processes live enemy slots in slot order. After ECL execution/callback transitions, culling and enemy ANM update, it calls body collision first, then player-shot collision, then settles pending damage and publishes aim caches. This is before the enemy-manager tail.
- The Extra/Phantasm boss bomb-collision suppression state skips the entire body/player-shot/attack collision and aim-cache block for that enemy tick; it is not merely a damage reduction.
- At each tested position, body graze is evaluated before body hit. A graze and a body contact can therefore both be observed at one position in the same manager pass.

### Current body and trail-history geometry

- The live enemy position is always tested first using the current ECL hitbox.
- When op138 position history is enabled and `trailStart > 1`, history entries are sampled at indices 1, 7, 13, ... up to but excluding `trailStart`. This is a six-entry stride, not every stored point.
- When trail flag bit 1 is set, the sampled hitbox is tapered by `1 - index / trailStart`; otherwise the full authored hitbox is used at every sampled point.
- The direct body-contact region uses `hitbox.x / 3 + player.hitboxHalf` and the equivalent Y test on each axis.
- The body-graze region uses `hitbox / 1.4 + player.grazeboxHalf + 20` on each axis, but only when the ECL sweep/graze flag is armed and the per-enemy boss timer advanced on this manager pass to a multiple of six. Comparing the current timer with the previous timer prevents repeated graze awards when slow motion leaves the integer timer unchanged.
- The history loop calls the same graze-then-hit test for each sampled point. Do not assume one graze maximum per enemy tick if several sampled positions independently satisfy the test.

### Shared graze settlement consequences

- Body graze calls the same graze-award routine as bullet and laser graze. The primary source documents a generic effect-8 spawn before the +6 rank adjustment.
- While a bomb is active, the stage/total graze counters are suppressed, but the source says the +200 score, rank, spell graze bonus, Cherry changes and particle effects still occur. This distinction matters for stage-clear tallies and RNG draw order.
- Effect-8 particle allocation consumes raw RNG draws, so changing body-graze detection count or order can alter later gameplay RNG even when the visible graze count is unchanged.

### Fidelity implications / unresolved checks

- Preserve fixed enemy-slot order, current-position-first ordering, six-entry trail sampling, taper semantics, graze-before-hit ordering and boss-timer cadence as separate rules.
- The source's trail collision mapping is tied to op138 history fields; it should not be generalized to every enemy or to a visual-only ANM trail.
- This audit did not independently cross-check the Cirno-Labs source or rerun retail v1.00b traces. The cited native function/address mapping and behavior are the primary port's documented interpretation.
- No Godot implementation or shared runtime contract is proposed.

Evidence classification: **primary-port source audit with native function/address annotations**. Retail replay confirmation remains outstanding. Source: https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts


## 4T. Independent v1.00b enemy-body collision cross-check

Cross-checked §4S against the pinned clean-room reconstruction `Cirno-Labs/th07@a67fa3569ed179490c3385fe02b05deedaf83d7a`, specifically `src/enemy.cpp::Enemy::CheckPlayerContact` and `EnemyManager::OnUpdate`, plus `src/player.cpp::Player::CheckHit`.

### Geometry and trail agreement

- Secondary `CheckPlayerContact` first expands the enemy size by dividing by 0.7, then calls `Player::CheckGraze`, which itself adds 20 pixels per side. This is algebraically equivalent to the primary's graze test `hitbox / 1.4 + player.grazeboxHalf + 20`.
- Secondary direct contact divides enemy size by 1.5, then `Player::CheckHit` uses half-extents. This is algebraically equivalent to the primary's `hitbox / 3 + player.hitboxHalf`.
- Secondary manager samples trail contact segments at indices 1, 7, 13, ... and, when trail flag bit 1 is set, scales the box by `1 - segment / trailContactSegments`. This independently matches the primary's op138 history sampling stride and taper rule.
- Secondary contact eligibility is guarded by `!hidden && !hiddenByBomb` and `shootable && contactDamage`. Primary eligibility is represented by its ECL collision/interactable/invisible/dead predicates; exact field-name equivalence should not be assumed without mapping the flags, but the observed intent is consistent.
- Secondary graze requires the enemy's `grazeable` flag and a ticked callback timer divisible by six. Primary op136 maps its low bit to the body-graze/sweep flag, and its body-graze check requires the per-enemy timer to advance to a multiple of six. The timer field mapping is consistent with the source annotations but should remain separately named in the fidelity matrix.

### Material mismatch: ordinary enemy takes contact damage

- Secondary `Enemy::CheckPlayerContact` stores the result of `Player::CheckHit` implicitly in its condition. If the result is exactly 1 and the enemy is shootable, is not a boss, and is not grazeable, it subtracts 10 from enemy life.
- Secondary `Player::CheckHit` returns 1 for ordinary player-box contact whether it kills an ALIVE player or merely registers contact while the player is in another state; hit-area interception returns 2 and does not satisfy this enemy-damage condition.
- The pinned primary port's `collideEnemyBodyAt` reports body contact and calls `onPlayerHit`, but its `onPlayerHit` returns early for player invulnerability/bomb invulnerability and does not apply this ordinary-enemy -10 HP side effect. No corresponding body-contact HP decrement was found in the inspected collision path.
- This is a concrete likely primary-port omission: contact with a shootable, non-boss, non-grazeable enemy should also damage that enemy by 10 when native `CheckHit` returns 1. The interaction with hit-area result 2, multiple trail segments, enemy death settlement and replay-visible RNG must be traced before implementation.

### Confidence and follow-up

Evidence classification: **independent v1.00b source cross-check** for body-hit/graze geometry and trail sampling; **source-level discrepancy** for the 10-HP contact-damage side effect. Cirno-Labs reports byte-identical executable and replay-trace parity at this pin, but W1 has not independently rerun those checks or a native replay. Keep the discrepancy flagged, not implementation-ready, until a focused replay or executable trace confirms the edge cases.

Sources:
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/enemy.cpp
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/player.cpp
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts


## 4U. Independent v1.00b laser flag-1 behavior — primary-port discrepancy

Cross-checked enemy-laser phase handling against `Cirno-Labs/th07@a67fa3569ed179490c3385fe02b05deedaf83d7a`, specifically `src/bullet.cpp::BulletManager::OnUpdate`, `SpawnLaser` and `src/player.cpp::Player::CheckLaserHit`. This is an independent source cross-check against the primary laser audit in §4R.

### Native flag-1 behavior

- At the top of each active-laser update, native code initializes the collision box's along-beam extent to the full current beam length and its perpendicular extent to half the authored width.
- In GROW, when flag bit 0 is clear, native code switches to the 1.2-pixel telegraph until the final `min(startFrames, 30)` ticks, then ramps width and updates the collision box's along-beam extent to half that width. When flag bit 0 is set, it instead ramps sprite alpha and leaves the full-length collision extent and authored width intact.
- In HOLD, the collision extent remains the full beam length.
- In SHRINK, when flag bit 0 is clear, native code tapers width and sets the collision extent to half the current width, producing the midpoint nub. When flag bit 0 is set, it instead ramps alpha from zero using `timer * 255 / startFrames` and leaves the collision extent at the full beam length and the width untapered.
- The native laser collision call is gated by `timer >= hitStartFrame` in GROW, is unconditional in HOLD, and is gated by `timer < endHitFrames` in SHRINK. The graze cadence argument is `timer % 12 == 0`.
- Native `Player::CheckLaserHit` rotates the player's hitbox into the laser frame, performs direct AABB collision first, and only then checks a 48-pixel padded graze box when the cadence flag is true. Direct contact records the replay contact bit; state 4 stops the bomb, other nonzero player states suppress death, and only state 0 commits death. Graze is suppressed for player states 1 and 2.

### Primary-port mismatch

- The primary port stores the raw ECL flags on the laser, but its collision helper selects full-length geometry only for HOLD. GROW and SHRINK always use a midpoint width-sized region, including when flag bit 0 is set. That disagrees with the native full-length collision box in flag-1 GROW and SHRINK.
- The primary renderer uses a fixed phase alpha and `displayWidth`; it does not reproduce the native flag-1 alpha ramp. During flag-1 GROW, the primary leaves the initial 1.2-pixel width rather than drawing the authored full width with an alpha ramp. During flag-1 SHRINK, it leaves the full width and fixed phase alpha rather than reproducing the native alpha ramp. Notably, the native shrink branch uses the same `timer * 255 / startFrames` increasing-alpha formula as GROW even though the phase is named SHRINK; it does not fade alpha down.
- Therefore flag bit 0 is not a cosmetic-only alternate ramp: it changes both render behavior and collision extent in GROW/SHRINK. This should be treated as a concrete primary-port fidelity gap, not as an unverified visual preference.
- The primary's ordinary (flag-0-clear) phase geometry and transition fallthrough in §4R are independently supported by the secondary implementation. The flag-1 path is the important exception that §4R's general phase summary did not spell out.

### Confidence / validation

Evidence classification: **independent v1.00b source cross-check** for native flag-1 alpha-vs-width behavior and full-length collision extents; **confirmed source-level mismatch** against the inspected primary port. Cirno-Labs reports executable byte identity and replay trace parity, but W1 has not independently rerun the build or replay suite. Before changing the primary port, a focused native trace should exercise flag-1 grow, hold and shrink separately, including hit and graze boundaries. No Godot implementation is proposed.

Sources:
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/bullet.cpp
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/player.cpp
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/eclvm.ts


## 4V. Independent v1.00b item pickup collision and update-order cross-check

Cross-checked the primary port's item manager against `Cirno-Labs/th07@a67fa3569ed179490c3385fe02b05deedaf83d7a`, specifically `src/item.cpp::ItemManager::UpdateItems` and `src/player.cpp::Player::TouchesGrazeBox`.

### Pickup collision geometry and player-state gate

- Native `TouchesGrazeBox` compares the item's AABB (`pos ± size/2`) against the player's item-test AABB (`position ± grazeTestHalfSize`). Player item-test half-size is fixed at 12×12 pixels, independent of the ordinary bullet graze box.
- The item half-size is shot-type-specific: `ItemManager::UpdateItems` constructs `catchSize` from `shotType->itemCatchSize`, then passes that full size to `TouchesGrazeBox`. The primary's `itemRadius / 2` plus player ±12 test is algebraically equivalent when its `itemRadius` stores the native full item size.
- Native collection is permitted only in player states 0 (ALIVE), 3 (invulnerable), and 4 (Border). States 1 (materialize) and 2 (death squish) cannot collect. The primary's `p.alive` gate is intended to represent the same 0/3/4 set; this should remain explicit in its state mapping rather than be inferred from ordinary damage invulnerability.
- Contact comparisons are inclusive at the rectangle boundaries: only strict separation rejects the pickup.

### Fixed-pool scan, item state and movement

- Native item manager scans all 0x44c (1100) physical item slots in ascending index order. It does not walk a compacted active-item list. A slot freed by collection can be reused by a later same-frame spawn; a newly spawned item in a later slot can still be visited in the same pass, while a newly spawned item in an already-passed slot waits until next frame.
- State 2 death-drop tween uses `timer / 60` interpolation from the stored origin to a random target for timer values 0..59, then at timer 60 zeros velocity, changes to falling state and falls through the shared movement/gravity tail. The timer-60 frame therefore arms the first 0.03 gravity increment. During tween frames the code jumps directly to collection testing, skipping ordinary movement and culling.
- Ordinary falling items latch into homing state when already state 1, when full power or Extra/Phantasm difficulty and player is strictly above the character's POC line, or while a bomb/Border condition applies. Player materialize state cancels homing and writes vertical velocity -0.5; collection remains state-gated separately.
- Ordinary movement integrates velocity by game speed, culls when item Y reaches arena-bottom +16 (the standard 464 boundary), applies downward acceleration 0.03 up to a 3.0 cap, then performs the item pickup test.
- The primary's fixed-slot ascending scan, same-pass live POC predicate, timer-60 gravity step and explicit player-state collection gate are consistent with the inspected native implementation. This pass found no new item-manager mismatch requiring a separate defect entry.

### Fidelity implications / confidence

Evidence classification: **independent v1.00b source cross-check** for pickup rectangle, allowed player states, fixed-slot iteration, death-drop tween boundary and movement order. This is not a fresh native executable/replay run by W1; Cirno-Labs' reported executable and replay parity remains external repository evidence. No Godot implementation is proposed.

Sources:
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/item.cpp
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/player.cpp
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts


## 4W. Independent v1.00b enemy-bullet spawn-state and pool-pass cross-check

Cross-checked the primary port's `updateBullets` against pinned `Cirno-Labs/th07@a67fa3569ed179490c3385fe02b05deedaf83d7a`, specifically `src/bullet.cpp::BulletManager::OnUpdate` and bullet spawn initialization.

### Spawn-animation states 2/3/4

- Native states 2, 3 and 4 are distinct spawn-animation states. Each frame they decrement the graze-delay timer by one, move by velocity divided by 2.0, 2.5 or 3.0 respectively, then advance the corresponding spawn sprite script.
- Until that sprite script finishes, the bullet does not execute normal bullet commands, full-speed movement, bounds culling, bomb/Border clearing, player collision or ordinary age/timer progression.
- On the exact sprite-completion tick, control jumps to the shared `spawned` label, sets state 1 and resets the bullet timer to zero, then falls through the normal state-1 update in the same manager pass. It therefore performs the normal command/movement/cull/collision work on that completion tick, but the age counter remains at its reset value until the next normal-entry pass.
- The primary port's `wasInSpawnState` capture and `updateBulletMotion` transition path preserve this completion-tick fallthrough and suppress the common age increment for that tick.

### Clear-fade state 5 and slot accounting

- Native state 5 is a removal animation: it moves at half velocity, advances the clear sprite, and frees the bullet only when that sprite completes. It does not run normal collision or culling.
- The manager increments `bulletCount` when a nonzero slot is encountered, before processing that slot. A bullet freed later in the same pass remains included in that pass's count; the next manager pass recomputes it.
- Native bullet processing visits slot 0 first, then slots 1023 down through 1. This fixed physical-slot order matters for same-frame allocations, clear waves, collision/effect RNG and later volley slot identity.
- The primary port's fixed-slot scan, entry-count latch, state-5 removal animation and spawn-completion fallthrough match the inspected native control flow.

### Confidence / validation

Evidence classification: **independent v1.00b source cross-check** for spawn-state movement multipliers, completion-tick fallthrough, state-5 removal, entry-count semantics and fixed-slot processing order. No new mismatch was found. This is not a fresh retail executable/replay run by W1; Cirno-Labs' reported byte identity and replay suite remain externally reported evidence.

Sources:
- https://github.com/Cirno-Labs/th07/blob/a67fa3569ed179490c3385fe02b05deedaf83d7a/src/bullet.cpp
- https://github.com/AgentMystia/th07_web/blob/3d92f7c2c61630958a7d8732608106b666873d32/src/game/stage-scene.ts
