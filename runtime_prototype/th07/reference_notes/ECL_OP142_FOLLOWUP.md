# W1 ECL Follow-up — op142 damage shield

**Reference:** `AgentMystia/th07_web` commit `3d92f7c2c61630958a7d8732608106b666873d32` (same pinned primary revision as `BEHAVIOR_INVENTORY.md`).  
**Purpose:** Correct the initial inventory's statement that op142 countdown/expiry semantics are unresolved. This is a source-level follow-up, not a claim of independent retail replay validation.

## Finding

The pinned primary reference contains an implemented op142 damage-shield path and a focused regression test:

- ECL opcode 142 sets an enemy-local damage-shield frame count.
- While the count is positive, settled damage is divided by 9 for bosses and reduced to 0 for non-boss enemies.
- The countdown is advanced at the enemy-manager tail, not in the ECL allocation/dispatch core.
- The reference models the native countdown as a current/fraction pair at enemy offsets `+0x4f40` / `+0x4f3c`, advanced through `FUN_00436a06(1)` so it follows the global slow-motion split clock rather than a simple wall-clock decrement.
- The enemy damage settlement path applies the shield after the normal damage calculation and before subtracting from enemy HP.

This resolves the *reference-source implementation question* that the initial inventory left open. It does not establish that the reference is correct for every retail build or replay.

## Evidence in the pinned primary revision

- `src/game/types.ts`: enemy ECL state includes `damageShield` and its fractional timer.
- `src/game/eclvm.ts`: manager-tail countdown and slow-motion split-clock handling.
- `src/game/stage-scene.ts`: damage settlement applies boss `trunc(damage / 9)` or zero for non-boss while shield is active.
- `tests/th07-slowmo.test.mjs`: focused test named `op142 damage shield countdown retreats on the global split clock`.

The pinned `AGENTS.md` also records op142 as an N-frame shield with boss /9 and non-boss 0 behavior, citing `FUN_0041ed50` at `all.c:14226` and countdown advancement at `all.c:14440`.

## Confidence and remaining validation

| Claim | Status |
|---|---|
| Pinned web reference implements the shield and split-clock countdown | Confirmed by source and focused test |
| Native source mapping cited by the reference | Documented with executable routine/line references |
| Exact retail v1.00b parity | Not independently validated in this W1 pass |
| Behavior under all difficulty ranks and overlapping damage sources | Requires replay/trace confirmation |

The primary reference's own provenance notes distinguish its available v1.00 executable analysis from v1.00b replay data. Preserve that distinction. Do not label this behavior retail-v1.00b-confirmed without a matching executable or controlled replay.

## Required inventory correction

The initial inventory's §4B statement that op142's countdown/retirement path is unresolved is stale relative to the pinned primary revision. Replace it with the behavior above and retain the retail replay caveat. This finding does not resolve the separate uncertainty around opcode 127 or unhandled numeric slots 53, 60, 61 and 147.
