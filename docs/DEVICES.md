# Unlock devices

Players asked for more than pressure plates to open a heist. This file covers the
devices that replace and extend the plates: the design, the order players meet them, and
the **contract for the procedural map generator**. Code: `scripts/devices.gd` (sim),
`scripts/devices3d.gd` (3D), `tests/devices_tests.gd` (tests).

Every device:

* runs only on the existing inputs: move, E press (`INTERACT`), E held (`USE_HELD`),
  F (throw / shove), the tablet and the ping wheel. **No new input bits.** An echo replays
  its frames, so it repeats any device it used, at the same tick.
* is deterministic. It uses integer ticks and the attempt seed (`Level.h3`), and all of its
  state goes into `world_hash` (`Devices.hash_parts`).
* drives a **channel**, like a plate does. Doors, lasers and cameras react to channels
  without any change, so a device can stand in for any plate, button or lever.
* is pure data. Each device is a legend entry per cell, or a spec in the level's `"devices"`
  list (see below). `Devices.plan_for(spec, level)` tells a solver bot how to work it.
* sets nothing from a client. The sim decides every result in lockstep, so the rules in
  `docs/SECURITY.md` hold unchanged.

## The order players meet them

| # | Device | First seen | What it teaches |
|---|--------|------------|-----------------|
| 1 | Mirror relay | Heist 1 | Holding still with a purpose, and keeping out of a line. |
| 2 | Twin palm scanner | Heist 1 | Your own echo is a partner: sync with yourself. |
| 3 | Relay chain | Heist 2 | A handoff in a timed order across a map. |
| 4 | Keycard pickpocket | Heist 2 | Stalking a guard from behind; an item with a timer. |
| 5 | Tape loop | Heist 3 | A long hold buys a window for someone else. |
| 6 | Breaker | Heist 3 | One player reads, another acts, and the cut is short. |
| 7 | Radio lure | test room, dealt jobs (Mastermind+) | Moving a guard on purpose. |
| 8 | Mail belt | test room, generator (Pro+) | Passing items through walls; an echo can rob the vault for you. |
| 9 | Cryptex rings | test room, generator (Pro+ vault) | Combining partial info from one spot with hands in several places. |
| 10 | Floor scale | test room, generator (Pro+) | Your own echo has weight; loot crosses by air, not on foot. |

All ten are built.

## Generator spec

```gdscript
"devices": [
    {"kind": "mirror", "cells": [[2, 10]], "params": {"rest": "\\", "held": "/"}},
    {"kind": "relay",  "cells": [[0, 5], [27, 5]], "ch": 1, "params": {"gap": 1.5, "seconds": 2.5}},
    {"kind": "reader", "cells": [[10, 16]], "ch": 2, "params": {"guard": 0, "hold": true}, "crew": [2, 4]},
]
```

* `kind`: one of `emitter mirror receiver twin reader tape fuse fusemap relay radio belt cryptex
  cryptex_sight scale`.
* `cells`: one entry per part. Relay buttons get `order` 1, 2, 3 and so on from their
  position in this list, and fuses get their slot `k` the same way.
* `ch`: the channel it drives. `links: [ch]` means the same. If you give a list, the
  channels AND together, as on doors.
* `params`: the per-kind keys listed below. Times are in seconds.
* `crew: [min, max]`: the device exists only for these crew sizes, as with any legend entry.

`Devices.spec_to_legend(spec)` turns a spec into legend entries. The level loader calls
it for each entry in `"devices"`.

**Wall parts** (`emitter receiver twin reader tape fuse fusemap relay radio cryptex cryptex_sight`) can be set
into a straight wall line. You use them from the open side, and parts that sit next to
each other (a fuse panel) still mount. On the floor they are a solid post. Mirrors always
stand on the floor and are solid.

`Devices.plan_for(spec, level)` returns `{hands, roles, same_player, timed, note}`. A
generator that already planned where each part is worked from passes `"stands": [[x, y], ...]`
(one per cell) and `stand_cell` is skipped. `roles`
holds one bot plan per body, in the step vocabulary of `tests/run_tests.gd`: `go`, `use`,
`hold`, `until`, `wait`, `lift`, `fuses`. `same_player` means every role must be the same
player in different loops (twin scanner). `Devices.stand_cell(level, cell, off_beam)` gives
the floor cell to work a part from.

## 1. Mirror relay: `emitter`, `mirror`, `receiver`

An emitter shoots a beam in a straight line. Walls, closed doors, crates and bodies stop
it, and that includes echoes and players walking through it. Mirrors turn it 90°. While the
beam reaches the receiver, the receiver's channel is on.

* `emitter`: `dir` is `"N"`/`"E"`/`"S"`/`"W"`. The default is the open side of its wall.
* `mirror`: `rest` and `held` are each one of `"/"`, `"\\"`, `"x"` (blocks) or `"o"` (lets
  the beam pass).
  * `spring` (default true): the mirror is turned while anyone holds E within 1.45 tiles,
    and springs back when they let go.
  * `spring: false`: E flips the mirror and it stays.
  * `fixed: true`: you can't move it.
* `receiver`: `ch`.

| | |
|---|---|
| Placement | The emitter and receiver are in line through the mirrors. The cell to hold a spring mirror from must not be on the beam: `stand_cell(..., true)` checks this. Keep the beam out of busy routes, or make crossing it part of the puzzle. |
| Hands | One per spring mirror, for as long as the door must stay open. |
| Echo | An echo that holds the mirror keeps the beam on. An echo that walks through the beam cuts it, so the crew has to plan around its own echoes. |
| Knobs | Number of spring mirrors. How far apart the mirrors are. Beam lines that cross routes. Two beams that need different mirror settings. |
| Solver | `go stand_cell(mirror, off_beam)` then `hold`. |

## 2. Twin palm scanner: `twin`

Two or more panels on one channel. The channel latches when **the same player** palms every
panel within `window` seconds, each with a different body: you, and your echo from an
earlier loop. A crewmate's hand does not count. The panel glows in the colour of the last
palm.

| | |
|---|---|
| Params | `window` (default 0.75 s). |
| Placement | The panels must be farther apart than one body can cover in `window`. The anti-cheat test in `tests/exploit_test.gd` checks dual keys the same way. |
| Hands | n panels need n bodies of one player. That takes n loops, so for a solo player the twin costs one extra loop. |
| Echo | This device needs echoes. You press at time T in loop 1, then press the other panel at the same T in a later loop. |
| Knobs | `window`. Number of panels. Distance between them. Put the scanner deep in the map so that loop 1 has to reach it early. |
| Solver | Every role is `go`, `until T`, `use` with the same `T`, played by the same player in successive loops. |

## 3. Relay chain: `relay`

Buttons numbered by pips (1, 2, 3 and so on), on one channel. They must be pressed in
order, each within `gap` s of the one before. When the last one is pressed, the channel
either latches (`seconds: 0`) or stays on for `seconds`. A wrong order or a late press
drops the chain. Pressing 1 starts a new chain.

| | |
|---|---|
| Params | `order` (automatic from the spec), `gap` (default 1.5 s), `seconds` (default 0 = latch). |
| Placement | Consecutive buttons should be farther apart than one body can run in `gap`, so a solo player needs an echo. |
| Hands | One body per button, or an echo for the earlier steps. |
| Echo | The echo presses step 1 at T, and you press step 2 just after it. |
| Knobs | `gap`. Number of steps. Distance between steps. `seconds`, if the door or gate must be timed. |
| Solver | Role i: `go`, `until T + i * 0.6 * gap`, `use`. |

## 4. Keycard pickpocket: `reader` (+ the guard's card)

A guard named by `guard` carries a keycard clipped to his back. Hold E right behind him
(within 1.25 tiles, behind his back) for `lift` s without a break, and the card is in your
hands. A guard who turns round or walks off breaks the lift. The card works for `valid` s
after you lift it, and after that it's dead.

* Swipe mode: E with a live card at the reader turns the channel on for `seconds`.
* `hold: true`: the channel is on only while a live card is held to the reader with E held.

Each loop the card starts back on the guard's belt.

| | |
|---|---|
| Params | `guard` (index), `valid` (default 20 s), `lift` (default 0.6 s), `seconds` (default 6 s), `hold`. |
| Placement | The guard's route must have stretches where you can follow him from behind. A posted guard who is busy chatting (`talk`) is the easy version. The reader should be about `valid` s or less of travel from where you lift the card. |
| Hands | One. In hold mode the holder stays at the reader. Pair it with a talker to make it easier. |
| Echo | An echo repeats the lift and the swipe at the same ticks. If you change the guard's path in a later loop, the echo misses the lift. |
| Knobs | `lift` (how long you must stay behind him). `valid`. Guard speed and fov. Hold mode against swipe mode. |
| Solver | `lift g` (the bot stalks him from behind and holds E), `go` the reader, then `use` or `hold`. |

## 5. Tape loop: `tape`

A terminal. Hold E for `hack` s and every camera on its channel replays old footage for
`loop` s, so it sees nothing. If you let go, progress resets. You can't hack with your
hands full or while cuffed.

| | |
|---|---|
| Params | `hack` (default 2 s), `loop` (default 12 s). The cameras have `"ch": same`. |
| Placement | Far from the cameras it covers, and somewhere you can be shoved off it. |
| Hands | One, for `hack` s. After that your hands are free. |
| Echo | The echo hacks at the same moment. A crewmate who shoves your echo off the terminal mid-hack cancels the loop, and the echo is then seen by the camera. This is a test in run_tests. |
| Knobs | `hack`, `loop`. |
| Solver | `go`, `hold`, `wait hack+0.1`, `hold false`. |

## 6. Breaker: `fuse` ×n + `fusemap`

A row of fuse switches in one `group`. The fuse map is somewhere else, often across the
map, and shows which fuses must be **up**. That pattern comes from the attempt seed: every
attempt is different, and at least one fuse is always up. You can read the map only up
close, and each player reads it for themselves, the same way as the keypad note. When the
fuses match the map, the breaker trips. The channel is on for `cut` s (power cut: lasers
off, doors open), then every fuse drops down again. A wrong fuse does nothing: flip it
back.

| | |
|---|---|
| Params | `group`, `ch` (on the first fuse), `cut` (default 8 s). The `fusemap` takes `group`. |
| Placement | The map should be out of sight of the fuses, so one player reads and calls it out. In a solo game the player reads it in loop 1. |
| Hands | One to flip. A second reads the map, or you remember it. |
| Echo | The echo flips the same fuses at the same ticks. The pattern stays the same for the whole attempt, so the echo still gets it right. |
| Knobs | Number of fuses. `cut`. How far the map is from the fuses. |
| Solver | `fuses group` (the bot reads `want` the way a player reads the map), then `until T` on the last flip. |

## 7. Radio lure: `radio`

E switches a radio on, and it plays for `play` s. Smart guards within `range` tiles hear it,
walk over, look, and switch it off. Use it to pull a posted guard off his spot. Pressing E
again switches it off.

| | |
|---|---|
| Params | `range` (default 7), `play` (default 15 s). |
| Placement | Far enough from the guard's post that his walk opens a real window. Its front cell must be one he can reach. |
| Hands | One press. |
| Echo | The echo switches it on at the same tick. |
| Knobs | `range`, `play`, how far the guard has to walk. |
| Solver | `go`, `use`, then wait for the guard's `G_LOOK`. |

## 8. Mail belt: `belt`

A conveyor of floor cells. Any loose item lying on a running belt cell (dropped with E, or
thrown so it lands there) rides it at `speed` tiles/s to the last cell, the drop tray, and
stops. Bodies don't ride. A belt cell on a wall tile is a **slot**: people and sight stop
there, the belt goes through. Items on belts pass under lasers (a spec cell may share a cell
with a laser). Thrown items still stop at walls: only the belt goes through.

| | |
|---|---|
| Params | `speed` (default 3 tiles/s), `dir` (per cell; a spec derives it from the cell order), `end` (the tray; automatic in a spec), `slot` (force a legend cell into a wall), `ch` (optional: runs only while the channel is on). |
| Placement | A path of orthogonal neighbours. Slots where it crosses walls. The tray somewhere the loader can't walk to quickly. |
| Hands | One drop. Optional catcher at the tray. |
| Echo | The echo drops the same item at the same tick, so it rides again. In a dealt job your echo can crack the safe and load the bag while you wait at the tray by the exit. |
| Knobs | `speed`, length, where the tray is, a channel to start it. |
| Solver | Loader `go` first cell, `use`. Catcher `go` tray, `wait` travel, `use`. |

## 9. Cryptex rings: `cryptex` ×n + `cryptex_sight`

Rings in one `group`, each in its own wall panel. E turns a ring one notch (of `notches`, 6).
A ring springs back to rest (notch 0) `back` s after its last turn. The channel latches when
every ring of the group shows its notch **at the same moment**. The notches come from the
attempt seed (`Devices.ring_want`, never the rest notch). They show only at the sight glass,
read up close and per player, like the fuse map. The ring and the glass use the same glyphs:
a bar for rest, then 1 to 5 pips; pips under each panel say which ring it is.

| | |
|---|---|
| Params | `group`, `ch`, `notches` (6), `back` (default 5 s). The sight takes `group`. |
| Placement | Rings farther apart than one body walks in `back`. The glass out of sight of the rings, so someone reads and calls out. |
| Hands | One per ring at one moment. Solo: rings in successive loops at the same loop time, with the notches remembered from the glass. |
| Echo | The echo turns its ring at the same tick in every later loop, so you only have to match its time. Going one past means all the way round again. |
| Knobs | Number of rings, `back`, distance, `notches`. |
| Solver | Role per ring: `go`, `until T`, then `use` as many times as its notch. The generator's bots turn until the ring shows its notch. |

## 10. Floor scale: `scale`

A group of floor plates that weighs what is on it: a body is 2 (live or echo), a money bag
or gold bar 2, a gem 1, a crate 4; loose items count too. Over `max` for longer than `grace`
and it tips: the alarm (police on the way), red for the rest of the loop. With `ch` it is
also a weight plate: the channel is on while `min` <= weight and it hasn't tipped.

| | |
|---|---|
| Params | `group` (automatic in a spec), `max` (3: one body), `min` (0), `grace` (0.25 s), `alarm` (true), `ch`. |
| Placement | Across a route loot must take. Narrower than a throw (6 tiles) to throw loot over; wider needs a catcher on a non-scale island. |
| Hands | None, but only one body at a time. |
| Echo | Echoes weigh. An echo crossing (or standing) when you step on tips it, so plan crossings around your own echoes. An echo can stand off the plates as the catcher. |
| Knobs | `max`, width, `grace`, `min` / `ch` for a weight-plate door. |
| Solver | `plan_for` with `from` and `dir`: `go from`, `throw dir`, `go` the landing cell, `use`. |

## Where they are in the heists

| Heist | Devices | Replaces |
|-------|---------|----------|
| 1 Hold the Doors | Mirror relay → airlock door d. Twin scanner, AND-ed with plate q, → vault door e. | plate p |
| 2 Over the Gap | 2-step relay chain → gate (2.5 s). Keycard in hold mode, from the dock guard → strongroom laser. | button b, plate q |
| 3 Eyes Everywhere | Tape loop → gallery camera. Breaker with 3 fuses and a fuse map in the hall wall → vault laser (14 s cut). | lever s, plate q |
| 4 Harbour Exchange | Tape loop → key-room camera, now present at every crew size. Cage keycard reader from the chatting wheel-room guard, AND-ed with the wheel, → vault door. | (new) |

Devices 8 to 10 are dealt in generated jobs (docs/LEVELGEN.md) and have test rooms in
`tests/devices_tests.gd`; the hand-made heists don't use them.

Every heist is won by its reference plan at crew sizes 1 to 4 (`tests/run_tests.gd`), and
`tests/playtest/slack.gd` measures the timing margins.

## 11. Shuttle switches: `button` ×2 with `"shuttle": ch` (design pass 2)

Two timer switches on the same channel, 4-9 tiles apart in a room before the gate. Each
press holds the door for `seconds` (half the walk between them + 1.5 s), but a switch does
nothing if it was also the last one pressed: someone has to keep pacing from one to the
other. A moving echo task: one echo walks the shuttle while the crew goes through.
Generator kind `shuttle_door` (all tiers; the duo fallback instead of a keypad).
