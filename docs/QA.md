# QA pass: collisions, glitches and robustness

The goal of this pass was no glitches and no getting stuck in walls, so the game feels solid.
This file lists what was tested, every bug found (repro, root cause, fix) and what is still open.

## Reading a player's bug report

Players copy one from Settings > Gameplay > Help > Copy bug report (scripts/bug_report.gd;
what it holds and leaves out: docs/PRIVACY.md). Line by line:

| Line | What to look for |
|---|---|
| `Version` | `0.1.3 · build 1a2b3c4 · web demo`: the commit the export was made from (res://build_commit.txt, written by addons/echo_web_export/export_plugin.gd). `build unknown` / `from source`: not an export. |
| `Platform` | Desktop: OS, version, CPU, threads. Web: `Chrome 131 on Android`. `touch: yes` means the phone layout (Ui.compact, the touch controls). |
| `Renderer` | `Vulkan Forward+` / `OpenGL Compatibility` (every browser) and the GPU. A built-in GPU on the web gets the lite UI and the integrated defaults. |
| `Screen` | Screen, scale, window, the UI canvas (1152×648 or larger; a phone: the screen in CSS px), the browser's pixel ratio, refresh rate. |
| `Graphics` | Every Settings > Graphics row as set. |
| `Frame rate` | Average and 1 % low over the last ≤10 s (BugLog, every frame, menus included), and right now. A low 1 % with a good average: hitches (shader compiles, a level build). |
| `Where` | The state (`PLAYING`, `BRIEFING`, `TITLE`...), the heist and its job id, the seed, loop, tick, crew; open overlays (settings, pause, tablet, keypad, walkable hideout). The seed + job reproduce a dealt layout. |
| `Online` | `no`, or role, seats taken, the link (direct IP / room code / browser room code) and `OUT OF SYNC` after a desync; the protocol (Net.PROTOCOL) tells an old client apart. |
| `Heist feed` | The last 8 sim feed lines (oldest first). |
| `Log` | The last 40 engine log lines: prints, `WARNING:` / `ERROR:` / `SCRIPT ERROR:` with the script file and line, `ERR` for printerr. `[stats]` lines appear only with ?stats on the page. |

`<name>`, `<room>`, `<ip>`, `<email>` and `<user>` are the parts taken out on purpose.
Tests: `tests/bug_report_test.gd` (content, privacy, the ring, real input on desktop and phone).

## How it is tested

| Test | What it does | Time |
|---|---|---|
| `tests/fuzz_collision.gd -- --no-save` | The collision and glitch fuzzer (below). Exits 1 on any failure. | about 1.5 min |
| `tests/exploit_test.gd -- --no-save` and `tests/net_exploit.ps1` | The exploit suites (loot dupes, sequence breaks, save tampering, network abuse). See [SECURITY.md](SECURITY.md). | about 30 s + 70 s |
| `tests/extract_test.gd -- --no-save` (`--long`) | Extraction: every heist can be escaped with the loot, and a soft-lock fuzz (see "Extraction" below). | about 10 min (1 h) |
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

## Playtest pass 2: first-time player, menus, gamepad, text, fairness

A pre-release pass played as a first-time player would, mostly with a gamepad. The menu flow is
driven by `tests/playtest/p2_shots.gd` (GPU): it presses simulated **gamepad buttons only**, from
the title through the join screen, solo, the briefing, the pause menu, loop 1, a bust, a win,
the payout receipt, every hideout tab and Settings, and back into the next contract. Each step
prints `FLOW ok` or `FLOW FAIL`, and every screen is saved to `shots/p2_*.png` (add `4k` for
3840x2160 copies). It ends with `FLOW problems: 0`.

Fixed, most serious first:

| # | Issue | Fix |
|---|---|---|
| 1 | **Join screen stuck state.** Pressing gamepad B on the IP box went back to the title but left `typing_ip` on, so the keyboard kept typing into a hidden IP box on the title and Enter tried to connect. A gamepad couldn't type an IP at all. | B (and Esc) now run `_cancel_join()`. The gamepad types the IP: D-pad ↑↓ spins the last character through 0-9 and ".", → adds one, X deletes, A connects. The key row shows these when a pad is in use. |
| 2 | **Failed join dead end.** "Couldn't reach the host…" was shown under a JOINING heading with animated dots, as if still trying. | A failed or refused join goes back to the IP box with the reason in red. |
| 3 | **No way to quit** from the title (fullscreen players had to Alt-F4). | A QUIT row on the title; Esc / B on the title asks "QUIT TAKE IT BACK?" first. |
| 4 | **Gamepad-only dead ends outside a loop.** The hideout from the briefing or results (H), restart the heist (R), change heist (`[` `]`), echo-tech editing (T) and closing the payout receipt (Esc) had no gamepad button. | Start opens the pause menu, which now has **Hideout** outside a loop. Y restarts the heist, X undoes a loop (as in Settings, where X clears), LB / RB change heist in the briefing, L-stick click opens Trim / Delay editing (D-pad, A, B inside it), B closes the receipt, X on the title opens the hideout, Start in the hideout opens Settings. |
| 5 | **Keyboard-only key hints** everywhere outside the loop ("ENTER", "ESC", "W / S", "BACKSPACE", "Q" / "E" tab chips, "hold TAB", "(Backspace)", "Esc give up", "Press R", "A / D picks…"). | `GameSettings.menu_glyph()` turns menu keys into the gamepad button that does the same thing while a pad is the last device (Xbox or PlayStation names). `Gfx.key_hint` applies it, so every menu row follows. In-text mentions use the bound action. |
| 6 | **Heist 2's safe-crack budget was 5.4 s** (target 6-9 s). The binding limit was the 48 s loop, not the police: the robber with the bag has to wait for the x=16 guard's beat, so a 6 s crack ran out of loop at the far end of the corridor. | H2 `loop_seconds` 48 → 50: budget **9.6 s** for crews 1-4, police time left at the escape unchanged (5.0 s). |
| 7 | **Heist 1, the first heist anyone plays, was the tightest.** Solo and crew-4 escapes had 2.8 s of police time left and a 7.6 s crack budget, less than the 8.1 s an average player (60 ms timing error) needs. | H1 `loop_seconds` 37 → 40, `police_seconds` 17 → 19: police time left 4.8-6.3 s, crack budget 9.8-10.5 s. |
| 8 | **No feedback when a co-op device is short-handed.** Holding the vault wheel alone, gripping the crate alone, or turning one dual key did nothing. | A pulsing "1 / 2" crew pill under the prompt (`Level.coop_need`, read-only, never touches the sim) and a dull rattle when you start trying it short-handed. |
| 9 | **No UI sounds** on the title, lobby, briefing, result cards, pause menu or confirm dialogs (the hideout and Settings had them). A greyed-out pause row ("host only") did nothing silently. | Move, confirm and back clicks on all of them; a dull thud on a disabled row. |
| 10 | **Sound stacking.** Echoes pressing the same plates / doors on the same tick played the same sample up to a dozen times at once. | One voice per sound per tick, at the nearest one's volume. |
| 11 | The WON card showed "$1,000 + haul", the receipt the real net ($1,400 in the shot). | The card shows the receipt's net. |
| 12 | "Undo previous loop" was offered on loop 1, where there is nothing to undo. | Shown from loop 2 on (briefing and the retry cards). |
| 13 | Busted card and hideout rounded police time down (H3 21.5 s shown as 21 s) and the card ignored Heat and gear. | Rounded, and the card uses `Level.police_seconds()`. |
| 14 | Naming: "ghost" and "echo" mixed in the HUD ("1 live - 1 ghosts", "PARADOX! Ghost A1" vs "Echo A1 was spotted"). | The UI says **echo** everywhere (plurals fixed); "Ghost Job" stays (it means unseen). |
| 15 | The title chip drew "HEAT" under its own panel (dimmed), and the footer read "L-STICK + r-stick · … · gamepad supported" with a pad in hand. | Label drawn on top; footer reads "move · look · …", "gamepad supported" only on keyboard. |
| 16 | README said sprint is also left-stick click (it isn't bound) and loops are 45–55 s. | README fixed (LT; 40–60 s) and the new gamepad buttons listed. |
| 17 | Test tooling: `net_test.gd` read `--no-save` as the crew size (crew 0: a script error, then OUT_OF_TURNS); `shots.gd` staged its safe shots on a random vault layout with a hand-timed robber the vault camera now catches, so the lock-pick overlay closed and the script hung on an error. | `net_test.gd` ignores `--no-save`; `shots.gd` pins layout 0 and uses the reference robber's route. `shots_coop.gd` and `ux_shots.gd` still looked for Heist 4's removed spring lever and hung: skipped / re-posed at the talk hatch. |

Checked, no change needed:

- **Hidden secrets.** No text names a secret: the use prompt is hidden on unfound latches, the
  Guided-labels "LEG-UP" sign only shows once the vent is found, intel lines only hint ("listen
  for the gate motor"). The paid Insider Tip marks one secret on purpose.
- **Debug strings.** No TODO / placeholder / debug text in any user-facing string, no debug hotkeys.
- **Text at 1280x720 and 3840x2160.** The HUD is drawn on a 1280x720 canvas and scaled, so both
  sizes lay out identically; no row in the title, briefing, cards, receipt, hideout tabs or
  Settings overflows its box.

Test results on the branch after merging main (29401bc): `run_tests` ALL TESTS PASSED, `intro_test`
and `settings_test` passed, `fuzz_collision` PASSED (149k fuzz ticks), `net_test` host + join WON
in sync (no desync), `net4.ps1` 4/4 copies match, `slack.gd`: every heist WON at crew sizes 1-4.
No ERROR / WARNING / SCRIPT ERROR lines in these logs or in the shot scripts' logs (`shots`,
`shots_coop`, `qa_shots`, `ux_shots`, `p2_shots`).

Fixed since (open-items pass):

- **Echo editing on a gamepad**: the briefing panel has its own highlighted row, "LS click to edit
  echoes (Echo Trim)", above the start / undo keys; the loadout chip says "click: trim echo"; the
  editor's close key shows B (Esc) instead of the L-stick.
- **Walking away from a first-loop bust is free**: no Heat, no lost loadout (only the
  gadgets that loop threw are used up, and only then is there a confirm). From loop 2 on it is still Heat +2 and the whole kit.
  The busted card says which applies. A retried bust no longer sticks either: before, a bust in
  loop 2 that the crew retried and then walked away from later was still settled as a bust.
- **Heist 2 crack budget 6.2 s → 9.2 s** (crews 1-4). The bag carrier must slip past the x=16 dock
  guard; at 1.2 tiles/s his 8.3 s beat left only a ~6 s window after the crack (both guard
  variants). Guard speed 1.0 (10 s beat), police 22 → 24 s: police time left at the escape 9.8 s
  (layout 0) / 3.9 s (offset guard variant).
- **Bust / walk-away receipt** is sized to its rows (about 440 px instead of 588) and centred.
- **`net_exploit.ps1` flake (4/5, host saw the evil seat kicked too early)**. Two causes:
  1. Test: the evil client's junk (100 kB name + 70 kB raw packets every 0.5 s) overflowed the
     host's UDP receive buffer on a busy PC; ENet held the later reliable messages until the
     resend, so 2+ s of junk landed at once and its 5 commands per batch went over `CMD_LIMIT`
     (20 / s). The evil seat was kicked for "too many messages" in loop 1-2, before the flood.
     The huge payloads now go out once, the command junk every 4th batch (2.5 / s).
  2. Real bug in `Net.poll()`: the stall kick timed the host's own hitches (a 3 s freeze at a loop
     start under load) as client silence, and the catch-up physics steps run before the network is
     read, so the honest client was kicked for "no input". Host hitches over `Net.HITCH_MS` no
     longer count.
  3. Harness: every copy used port 24690 and one log folder, so two runs at once (parallel
     checkouts) read each other's logs ("Couldn't host on port 24690"). `net_exploit.ps1` now
     picks a free port per run (`--port=N`) and logs to `echoloop_net_exploit_<port>`.
  Reproduced under 12 CPU burners (2 of 3 runs failed), then 3 of 3 passed under the same load.

## Extraction: every heist can be escaped with the loot

`tests/extract_test.gd -- --no-save` (about 10 min, or the same work split over
processes with `part=static,hand`, `part=t0,t1,daily` and `part=t2,t3`; `--long` about an hour, `--no-dyn` skips the
solver and the reference plans for a 3 min run). It proves the crew can always carry the loot out
through an exit, at every crew size, difficulty and modifier, and hunts for soft-locks.

**Static checks** (`scripts/extract_check.gd`, also run by the generator and by `LevelGen.deal()`):

- From every spawn of the crew, the vault and an exit are reachable with the devices solved
  (doors, locks and lasers count as open; vents take a body from their front to the far side).
- Every valuable (the bag, gold, diamonds) and an exit lie in one region a carrier can cross:
  bulky loot never goes through a vent, but it can be thrown over up to 5 chasm cells.
- Every exit is plain floor with no prop, device, crate or mounted part on it. Decor sits on wall
  cells only (it is render-only).
- Co-op devices have enough hands: wheel spokes and bodies (crew x loop budget, echoes count),
  two bodies for dual keys and twin scanners, and for dealt jobs the solver's body plan fits the
  loop budget (One Take: the budget is par).
- The loop and the police clock leave a positive margin over the shortest possible run (sprint
  to the bag, carry it out at the bag's weight, Greedy included).

Coverage: the 4 hand-made heists x every layout variant x crews 1-4 x {no modifier + each of the
8 modifiers} (1,296 cases); 6 generated jobs per tier x crew x the same 9 modifier sets (864;
`--long` 40 per tier); 4 Daily and Weekly days and 2 Spree runs x 4 stages x Heat 0-3 x crews
1-4 (384).

**Dynamic checks**: `deal()` proves a job for each tier x crew (and, at crew 2, with each modifier
the sim reads: One Take, Glass Cannon, Double Patrols, Greedy, Ghost; `--long`: every crew). The
dealt job with its tuned clocks is solved again under the same modifiers and must be WON. The
modifiers the sim never reads (Lights Out, No Talking, Speedrun) must give the identical run. The
hand-made heists' `ref_plans` run through the real game (slack.gd's `_measure`).

| Default run | Won | Loop time left at the escape | Police time left |
|---|---|---|---|
| Casing | 12/12 | 9.0 s (6.0-10.2) | 11.2 s |
| Pro | 12/12 | 6.2 s (4.5-8.8) | 7.7 s |
| Mastermind | 9/9 | 5.1 s (3.1-7.0) | 5.8 s |
| Legend | 9/9 | 5.2 s (2.9-5.9) | 4.2 s |
| Daily / Weekly | 2/2 | | |
| Heists 1-4, ref plans, crews 1-4, plain / One Take / Lights Out | 48/48 | 6.8-10.2 s | 3.6-9.8 s |

**Soft-lock fuzz**: seeded chaos sessions on the real Level sim for every hand-made heist and
generated jobs of every tier, crews 1-4. Bots wander, mash E, grab, drop, hand over and throw,
press devices in random orders, type random codes, try to crack, get cuffed; on half the
sessions the bag starts loose somewhere in the building, and on odd sessions loop 1 is replayed
as echoes in loop 2. Every 5 s and at the end: every resting valuable is outside walls and props
and can still be carried to an exit, no body is inside something solid or trapped away from
every exit, a bag carrier can still move, and a loop reset restores the exact fresh world
(doors, latches, keycards, relays, items).

Found and fixed:

1. **A bonus bar or diamond sealed in a room with no doorway** (Legend 9115 crew 4, Mastermind
   440374 crew 1, about 1 in 100 layouts). Later wall work could close a side room's last
   doorway after a room guard's valuable was placed in it. The generator's static checks
   (`LevelGen._static_ok`) now run `ExtractCheck` too and reject such an attempt (the next attempt
   builds a clean layout). The sim and the dealt seeds of every other layout are unchanged
   (sim_hash_test: 0 failures, golden not regenerated).
2. **One Take could be unwinnable**: the loop budget is par, but on about 1 in 15 generated
   layouts the crew needs more loops than par. `deal()` now takes the job's modifiers: the static
   checks and the solver bot run under them, and a layout that fails is skipped.
3. **`deal()` could answer an unproven seed** when 8 seeds in a row failed. It now keeps looking
   up to 64 seeds and sets `LevelGen.last_deal_proven` (the test checks it on every deal).

Checked, no soft-lock: echoes never block a doorway (bodies don't collide); dropped or thrown
items never rest inside walls or props (`_settle_props`); a bag over the chasm comes back to its
start; a loop reset restores every device; the bag can't go through a vent, but no layout needs
it to.

`--long` (3,551 s): 8,576 static cases, 62 One Take layouts over par (all skipped by `deal()`), 512 fuzz sessions (7,006 grabs, 918 throws, 6,124 drops, 796 cuffs, 0 soft-locks), 204/204 dealt jobs won (Legend loop margin 2.1-7.0 s, police slack 4.0-4.5 s), 8/8 Daily/Weekly, 133/144 hand-made ref-plan runs.

The 11 hand-made runs that are not won are the fixed reference plans under Double Patrols (heists 2 and 3) and Glass Cannon (heist 4, crews 2-4). A scripted plan can't dodge a second guard, so this doesn't show a soft-lock, but it doesn't prove those combinations winnable either. 

Still open: a keycard that runs out can't be lifted again in the same loop (the next loop
resets it), and a dead-man plate tripped stays tripped until the loop ends. Both cost only the
rest of that loop. Spree Heat's own sim effects (faster cameras, police 2 s sooner, an extra
guard) are not part of what `deal()` proves, only the modifiers are. The fuzz checks
reachability from each state. It doesn't resume the solver bot mid-loop.
