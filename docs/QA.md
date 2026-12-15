# QA pass: collisions, glitches and robustness

The goal of this pass was no glitches and no getting stuck in walls, so the game feels solid.
This file lists what was tested, every bug found (repro, root cause, fix) and what is still open.

## How it is tested

| Test | What it does | Time |
|---|---|---|
| `tests/fuzz_collision.gd -- --no-save` | The collision and glitch fuzzer (below). Exits 1 on any failure. | about 1.5 min |
| `tests/exploit_test.gd -- --no-save` and `tests/net_exploit.ps1` | The exploit suites (loot dupes, sequence breaks, save tampering, network abuse). See [SECURITY.md](SECURITY.md). | about 30 s + 70 s |
| `tests/fuzz_collision.gd -- --no-save --long` | A soak run: every layout at every crew size with 3 seeds and long loops. | about 20 min |
| `tests/playtest/qa_shots.gd -- --no-save` (GPU) | Captures the HUD, tablet, pause menu and briefing at 1280x720, 1920x1080, 2560x1440, 3840x2160 and 3440x1440. Also checks the third-person camera in corners, against walls, in the crawl duct and in a doorway, and first person pressed into walls. Then it drives the real physics loop at `max_fps` 15, 500 and unlimited, resizes the window, minimises it and alt-tabs. | about 1 min |

**Fuzzer: per-tick checks** (live players and echoes, on every tick):

- Every actor's position is finite and on the map.
- No actor's box is inside a solid cell: a wall, a closed door, a lock or the wheel hub.
- Every actor can step at least 1 px in some direction.
- Every actor stands in the crew's connected floor region.
- No guard is inside a wall or a shut door, and no guard moves through a wall between ticks.
- No guard is frozen on a route or away from his patrol for more than 60 s.
- No resting or flying item, and no crate, is inside a wall or a shut door.
- After the fuzz phase, the unstuck safety net must not have fired once.

**Fuzzer: bots.** Each seat switches between these modes:

- Random analog input, sprinting, E, F, the tablet and keypad digits.
- Hugging walls.
- Sprinting into inside and outside corners at angles, with the view yaw sweeping.
- Loitering in doorways, door locks and dead-man plates while the doors close.
- Bracing and climbing the vent.
- Carrying an item into a wall, then dropping or throwing it there.
- Gripping the crate.
- Shoving the nearest body.
- Stepping on and off plates, buttons, levers, spokes and dead-man plates, so doors slam.

The fuzzer has two run types:

- **Random runs:** 3 loops, so echoes replay fuzz into a world that has changed.
- **Guided runs:** the reference plan's holders play the early loops for real, so their echoes hold the doors open. In the robbing loop, the robber follows the plan up to a random tick and then goes haywire. That means cracking, grabbing, carrying and throwing the loot all get fuzzed.

The fast run covers every seeded layout of every heist, with the crew size cycling from 1 to 4. The `--long` run covers every layout at every crew size with 3 seeds.

Coverage of the fast run (bot timeline marks, summed):

- About 145k fuzz ticks and 273k echo-ticks.
- About 220 loops.
- About 400 shoves.
- 73 vent braces and 11 climbs.
- 37 cuffs and 3 rescues.
- 27 grabs, 12 drops and 10 throws.
- 8 safe cracks.
- 12 keypad codes.
- 24 dual-key turns.
- 21 lever flips.

**Fuzzer: targeted scenarios.**

- **Spawns:** every spawn is free floor in the crew's region, one body per tile, for every heist and crew size.
- **Doors closing on a body:** for every door of every heist, an actor is parked at 9 offsets across the doorway. The door is released, and the actor walks out both ways.
- **Dead-man door:** the door is tripped while someone stands in it.
- **Corners:** sprints into inside and outside corners at random angles and back out (60 corners x 6 per heist).
- **Shoves:** up to 9 px per tick, from random spots in random directions.
- **Drops and throws:** made against walls and in doorways. The actor then steps back, so the door closes on whatever was left there.
- **Guard return:** a guard investigates two noises in a row, ending up 36 tiles from his post.
- **Unstuck safety net:** checked for determinism.
- **Edge cases:**
  - Two players grab the same item on the same tick.
  - Reaching through a wall.
  - A climber in the vent is shoved, or tries to shove or throw.
  - E is pressed on the last tick of a loop, or on the tick the police arrive.
  - A cuffed player raises the tablet.
  - A cuffed body lies in a doorway.
  - A door closes on gold or a crate.
- **Determinism:** the same seeded fuzz is run twice on H4 with a crew of 4 and must give the same world hash.

## Bugs found and fixed

### 1. A door that shut on a dropped item or a crate swallowed it
- **Repro:** H1, hold plate `p` so the vault door (18, 8) opens. Drop the gold bar in the doorway and walk off. The door closes with the bar inside it. The bar is drawn inside the slab, but you can still pick it up through the door.
- **Root cause:** `Level._update_world` only kept a door open for actors overlapping it (`overlaps_cell`). Items and crates were ignored.
- **Fix:**
  - `Level._settle_props()` runs every tick after the world update. An item or resting crate inside a wall or a shut door slides out to the nearest open neighbouring tile. The neighbours are checked in a fixed order, so the result is deterministic.
  - A carried crate in a doorway holds the door open, the same way a body does.
  - Dropping a crate does not jam doors, so the dead-man puzzle can't be bypassed.
- **Test:**
  - Edge test "a door shutting on a dropped gold bar…" and "…a crate left in a doorway".
  - The fuzz check "item inside solid".

### 2. Items dropped against a wall landed inside the wall
- **Repro:** walk into a wall to your south while carrying something, then drop it (or get cuffed or shoved). The item was placed 6 px below your centre, which is 0.4 px into the wall tile.
- **Root cause:** `Level._drop` used a fixed `position + (0, 6)` offset.
- **Fix:** if that spot is blocked, the item is dropped at your feet instead. `_settle_props` also covers this case.

### 3. Reaching through walls
- **Repro:** in H1, column 8 is a one-tile wall. Throw or drop the gold against its west face. From the east side, pressed against the wall, E picks the gold up through the wall: it is 43 px away and the reach is 44 px. A cuffed crewmate against the other side could be freed the same way (reach 46 px), and shoves and hand-offs also worked through the wall.
- **Root cause:** pick-ups (`_item_near`), rescues (`_cuffed_near`), snatches (`_holder_near`), hand-offs (`_give_target`), shoves and `locked_safe_near` only compared distances.
- **Fix:** a new `Level._reach(p, q)` check. The line between the two points must not cross a wall or a shut door. The safe and the interact prompt use the same rule.
- **Test:** edge tests "no picking an item up through a wall", "…but from the same side, yes" and "no freeing a cuffed crewmate through a wall".

### 4. A carried crate cut through wall corners
- **Repro:** two carriers take the H4 crate round a corner. The crate rides at their midpoint, which can be inside the corner's wall tile.
- **Fix:** when the midpoint is blocked, the crate stays where it was for that tick. It catches up on the next tick, so it never renders inside a wall.
- **Test:** the fuzz check "crate inside solid".

### 5. A smart guard walked home through walls
- **Repro:**
  1. A guard investigates a noise near the edge of his route range.
  2. While he looks around, a second noise draws him further away.
  3. His way home is now longer than 18 tiles.
  4. `_guard_route` returned `[]`, so his return route was just `[home]`, and he walked a straight line through the walls.

  Test map "U corridor": the return trip is 36 tiles.
- **Root cause:** the investigation route length cap (`MAX_ROUTE`) was also applied to the way home.
- **Fix:** `_guard_route(from, to, max_len)`. The return trip has no length cap.
- **Test:** "guard: two noises in a row … walks home the long way round", plus the per-tick checks "guard walked through wall" and "guard inside solid". With the old code, this test reports 272 wall crossings.

### 6. A climber could be knocked out of the vent, or shove and throw from it
- **Repro:** in H4, B is being hauled up into the vent. A presses F (shove) on B.
- **Root cause:**
  - `Actor.apply_move` applies the shove impulse before the climb.
  - `shove()` didn't skip climbers.
  - `throw()` didn't check `climb`.

  B was dragged off the ledge, the climb was delayed and B came out late. With the old code, 37 ticks later B was still mid-climb, shoved over to cell (11, 4).
- **Fix:** climbers can't be shoved, and can't shove or throw.
- **Test:** the "vent:" edge tests.

### 7. Two players grabbing the same item on the same tick: grab, then an instant snatch
- **Repro:** in H2, A and B stand either side of the key and press E on the same tick. A grabbed the key, and in the same frame B snatched it from A ("B snatched the key from A!").
- **Root cause:** actors act in order within a tick. The second actor saw a holder within reach and snatched.
- **Fix:** an item records the tick it changed hands (`"got"`, set on grab, catch, hand-off and snatch). It can't be snatched on that same tick, so the first player to act keeps it. A snatch one tick later still works.
- **Test:** "same-tick grab…" and "…a tick later the other one can snatch it".

### 8. `sfx.gd`: "Invalid Task ID"
- **Repro:** `build_intro(true)` is used when recording a movie (the trailer). It waited on the worker task, then called `intro_ready()`, which waited on the same task again.
- **Fix:** the task is joined exactly once (`_finish_intro`). `intro_ready()` no longer blocks: it checks `is_task_completed` first.

### 9. The lock-picking and keypad overlays stayed open after being interrupted
- **Repro:** start cracking the safe, then get shoved away. The overlay stayed open, and the picking was wasted because the CRACK bit no longer reaches the safe. The same happened if an echo cracked the safe first. Being cuffed already closed it. The keypad overlay also stayed up after being shoved away.
- **Fix:** `Game._process` closes the overlays when the safe or keypad is no longer in reach, when you are cuffed, or when the loop is not playing. This is local UI only.

### 10. Alt-tab and minimise left the loop running
- **Repro:** offline, alt-tab mid-loop. The 60 Hz sim kept running with nobody steering, and the police clock kept ticking.
- **Fix:** `Game._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)` opens the pause menu (offline only; online lockstep never pauses).
- **Test:** `qa_shots.gd live` reports "pause menu true, ticks while paused 0".

### 11. Minimised window: zero-size viewports (hardening)
`_layout_views()` sized the player viewports from the window size. A minimised window can report 0x0. It now keeps the last size instead. Minimise and restore run cleanly in `qa_shots.gd live`.

### 12. The 2-player `net_test` scripted run ended FAILED
- **Root cause:** a stale hand-timed robber route got caught by the smart guard.
- **Fix:** it now uses the tuned reference robber (`L3_ROB`) and keeps the ping, smoke and loadout features. It ends **WON** online with the same hash as offline.

### 13. Test bug: the Soft Step test staged an actor inside the chasm
`wardrobe_test.gd` placed an actor "1 tile behind" the H2 guard at the start of his beat, which is a chasm tile. The test passed only because nothing pushed the actor out. The guard now walks 2 tiles first.

### Safety net (last resort)
`Actor._unstick()` runs at the start of every move. If a body is ever inside something solid, it steps out to the nearest free spot. The search goes in rings of 1–32 px, in 8 directions, in a fixed order, so it is deterministic in lockstep and in echo replays. Each use is logged (`UNSTUCK …`) and counted in `Actor.unstuck_count`.

The fuzzer treats any use during the fuzz phase as a failure. The net only exists for future content bugs and **never fired** in the fast or soak runs. It is tested directly ("unstuck: …", "…to the same spot every time").

## Checked, no bug found

- **Movement:**
  - Movement uses 1 px sub-steps, so sprint-speed tunnelling (1.6 px per tick) is impossible.
  - No actor got stuck in a wall in any run.
  - The 7 px corner nudge never wedged anyone.
- **Doors:** doors never close on a body (the actor check works), including tripped dead-man doors and cuffed bodies.
- **Spawns:** spawns for seats C and D are on free floor, one body per tile, for every heist and crew size.
- **Interactions at edge ticks:** E on the final tick of a loop and E on the police tick both resolve cleanly.
- **Determinism and net tests:**
  - The same fuzz run twice gives bit-identical hashes.
  - The slack and safe-crack budgets are **identical** to before (every heist is winnable for crews of 1 to 4).
  - `net4.ps1`, `-Drop` and `-Late` all pass with no desync.
- **Cameras:** the third-person camera already collides with the grid (`_cam_cast`), and no camera ended up inside a wall in the corner, wall, duct or doorway shots. First person flush against a wall or in a corner (near plane 0.03 m, eye 0.35 m from the wall face) shows no clipping.
- **Frame rate:** the sim holds 60 ticks/s at `max_fps` 15, 500 and unlimited.
- **HUD:** no overlap at 1280x720, 1920x1080, 2560x1440 or 3840x2160.
- **Logs:** run_tests, intro_test, net_test and net4 logs contain no ERROR, WARNING or "Invalid" lines.

## Still open

- **Ultrawide (3440x1440) is pillarboxed.** The project uses `stretch/aspect="keep"`, so the 16:9 game sits between black bars. Filling the screen needs the HUD anchored to both edges (`aspect="expand"`).
- **The third-person camera in the 1-tile crawl duct sits very close to the character.** It doesn't clip, but the body fills most of the screen. Fading your own body when the camera is closer than about 0.6 m would help.
- Disconnects, late joins and pausing were tested through `net4.ps1` and `qa_shots.gd`. Two clients connecting at the same moment was not tested.

## Status after merging main (27a5f6c)
- Passed on the merged branch: fuzz_collision (fast), settings_test, safe_mode_test and intro_test.
- Not yet re-run on the merged branch: the end of run_tests (it was still running), slack, net_test, net4 (plain, -Drop and -Late), qa_shots and the `--long` soak. All of these passed before the merge.
