# Dealt jobs: difficulty, level generation and the fairness gate

Players don't pick maps. They pick a **difficulty**, and the fence deals a fresh, proven heist.
The four hand-made heists are the first-run **training** path. Now and then one of them comes
back as a rare **landmark** deal.

Code: `scripts/levelgen.gd` (generator, tiers, device registry),
`scripts/levelgen_solver.gd` (fairness solver). Game hooks: `game.gd` (`level_arg`, `deal_arg`,
`with_level_arg`, `host_level`, `def_for`, `job_choices`), `net.gd` (`_request`),
`progression.gd` (`contract_mult`, `tier_unlocked`, `next_training`).
Tests: `tests/levelgen_test.gd`, `tests/fuzz_collision.gd`, `tests/net_test.gd gen`,
`tests/net4.ps1 -Gen`. Shots: `tests/playtest/levelgen_shots.gd`. Bench: `bench.gd gen=0,1,2,3`.

## Difficulty tiers

| | Casing | Pro | Mastermind | Legend |
|---|---|---|---|---|
| Unlock | start | start | start | Crew Rank 6 |
| Map (tiles, mean) | ~45x18 | ~60x24 | ~70x27 | ~85x32 |
| Rooms | ~8 | ~13 | ~19 | ~28 |
| Co-op locks on the critical path | 2 | 3 | 4 | 5 |
| Guards (smart) | 0-1 (none) | 1-2 (some) | 2-4 (most) | 2-6 (all) |
| Cameras / laser rooms | 1 / 0-1 | 1-2 / 1 | 1-3 / 1-2 | 1-4 / 2 |
| Loops (par: crew / solo) | 2 / 3 | 2 / 3 | 3 / 4 | 3 / 5 |
| Safe-crack budget (tuned) | >= 15 s | >= 11 s | >= 9 s | >= 7.5 s |
| Police slack (tuned) | 11 s | 7.5 s | 5.5 s | 4 s |
| Payout multiplier | x1.0 | x1.6 | x2.5 | x4.0 (+1 Heat on a win) |

The clocks are not guessed. The solver plays the job, and `LevelGen.tune()` sets the loop length
to its escape time plus a pad, and the police timer to its alarm-to-exit time plus the tier's
slack. The loop that is played is that proven loop x `LevelGen.LOOP_SCALE` (1.4, rounded up to
5 s), applied when the seed is decoded, so every PC and every saved seed agrees: room to explore
and plan, while the proof stays the stricter clock (2026-12: loops felt too rushed; the police
clock is not scaled). Heat still applies on top of that (police 2 s sooner, faster cameras, one
more patrol).

## Who picks what

- **Title / lobby / hideout CONTRACTS** show difficulty cards: tag, payout range at the current
  Heat, threats, recommended crew and "Sealed dossier: the job is revealed at the briefing".
  The next unplayed training heist is shown first until all four are cleared.
- The host deals. `game.with_level_arg(job, then)` picks a seed, runs `LevelGen.deal()` on a
  worker thread (`scripts/predeal.gd`; the load curtain shows "Casing the building for a Pro
  job", Esc stops waiting and the proof finishes in the background for next time), then sends
  `"level"` with `arg = job | (seed << 8)`. `seed` = 20 bits of layout seed + 12 bits of tuned
  clocks. Every PC rebuilds the identical level from `(tier, seed, crew)`.
- **Security (docs/SECURITY.md):** a client's `"level"` request never chooses the seed.
  `net._request` passes it to `game.host_level()`. A restart of the loaded job (same seed, same
  crew) passes. Anything else is re-dealt by the host, and Legend is refused below the host's
  Crew Rank 6. The level's content hash (`def["hash"]`) is part of every world hash.
- Job ids: `0-3` hand-made, `LevelGen.JOB0 + tier` (4-7) dealt. Clears, stars and intel are
  kept per job id, so per difficulty for dealt jobs.

## Generator (`LevelGen.generate(tier, seed, crew)`)

The generator is pure and cached. It uses its own LCG seeded with `Level.h3(seed, tier, attempt)`
and retries attempts until the static checks pass.

1. **Layout:** a grid of bands (back rooms, front rooms, a 3-row spine corridor, front, back),
   with columns of random widths (now and then a narrow closet column or a wide hall column).
   The lobby and exits sit on the left. The spine runs east through the gates to the vault
   wing: an ante hall, the strongroom, a security office above it, a store below it, an archive
   and a dock. On top of that grid, so no two jobs read as the same maze:
   - **split rooms**: a column's front room becomes a big room and a small one;
   - **service passages**: a 1-wide corridor beside a front room runs from the spine to the
     back band (a side route; that back room then has two ways in);
   - **shifted walls**: the wall between a back room and its front room moves a row up or down
     per column;
   - **atriums** (Pro 1, Mastermind 1, Legend 2): a front room and its back room become one
     tall hall with a centrepiece and a ring of columns;
   - **ragged outline**: rooms on the building's edge lose a row or two on the outside;
   - **L-rooms**: a corner block of some rooms goes solid (away from every doorway).
   Same-zone rooms sometimes merge into halls. Shortcuts link neighbours. Every step keeps the
   rooms connected and is deterministic from the seed.
2. **Critical path:** the entrance, then corridor gates in zone order, then the vault device,
   then the escape. Every gate's helper post (plates, dead-man plates, laser plates, a sealed
   control room behind a leg-up vent, keypad clues) is placed in rooms **before** that gate,
   so the posts are a sequence that echoes can fill.
3. **Threats:** patrols that cross a column, room minders, the posted strongroom guard for
   Small Talk, and spine cameras that sweep the near half (hug the far wall, or time it).
   Every post, spawn and talk spot is kept out of all sight.
4. **Side loot and shortcuts:** gold, gems and coins, a laser alcove, a crate to carry, a key
   room, and a secret exit (a scratched seam plus a hidden button) out to the dock.
5. **Dressing:** room templates per purpose, three takes each (counters, cubicle desks,
   racks along or across, islands of crates or slot machines, a ring of plinths, corner
   planters, columns, a pit). Each one is reverted if it breaks connectivity. The blocks
   are walls to the sim; `LevelGen.PROPS` names the furniture per building style and the
   level carries it as `def["decor"]` (`[x, y, kind, face_x, face_y]`, render-only, not
   hashed). Heist3D draws each kind from its data table `Heist3D.PROP_PARTS` as one MultiMesh
   per part (restyle there). Every prop is near full height: it blocks sight, so it reads as
   cover. A runner carpet with chevrons runs down the spine toward the vault and each gate
   carries a wing letter (`gen["spine"]`, `gen["gate_x"]`), so the flow reads
   entry, wings, vault, and back out to the green EXIT.
6. **Themes:** bank, museum, casino and harbour depot. They have their own names
   ("The Gilded Ace Lounge"), signs and 3D theme. Intel hints are vague ("Something nearby
   keeps them quiet"). Hidden things are never spelled out.
7. **Crew-aware:** variable hands (wheel spokes, plates per gate) scale with the crew. The
   design rule is sustained hands = crew x (loops - 1) for a crew, or loops - 1 solo, so no job
   can be done in one loop.
8. **Static checks** (cheap, on every PC): everything is reachable, every gate really seals
   what lies behind it, and nothing that must be held is ever watched.

## Twists (`scripts/twists.gd`)

One optional rule on top of a dealt job, shown in the briefing (a strip under the goal: glyph,
name, when, one-line rule) and counted down in play (`twists_hud.gd`):

| Twist | Rule | Sim data (`def["twist"]`) |
|---|---|---|
| Power cut | lights out for a stretch: guards see 55 % as far, cameras and lasers off | `from`, `to` (ticks) |
| Guard pup | a quick "pup" guard (guard_types.gd) on a hall beat; hears noise, follows fresh scent of the live crew only (never echoes': their trails and sprints are ignored, `Level.scent_live`) | an extra guard entry |
| Moving safe | from `at` on, the first tick nobody stands within 2 tiles of it, the still-locked, untouched safe is wheeled to `to` in the strongroom (never from under a cracker; a cracked safe stays) | `at`, `to` |
| Bonus room | a clean dead-end side room gets a door on channel 77, open `from`..`to`, extra gold / gem inside; whoever is inside can always get out | map + legend door, `from`, `to`, `door`, `room` |
| Night Cat | a "cat" guard (guard_types.gd) strolls a stretch of the spine (an outer row first): it only sees what moves and chases laser dots (docs/GADGETS.md "Night Cat and Laser Pointer") | an extra guard entry |

- **The night cat** (twist 5, 2026-12, Net.PROTOCOL 15): `Twists.pick` computes the old pick
  first (the same formula over the four older twists) and only then rolls the cat (25 %) on a
  seed that got a twist, so a seed that doesn't get the cat keeps exactly what it had. A softened
  cat: a 9-cell beat, 0.9 tiles/s, 3.5 tiles of sight, 110 deg.
- **Who gets one:** the Daily Job always (`Modes.daily_twist(day)`, from the date's seed, so the
  Job Board shows it ahead); Mastermind contracts ~45 %, Legend ~65 % (`Twists.pick`, from the
  layout seed); Casing and Pro never. `game.twisted()` adds it when the host deals.
- **Lockstep:** the twist id is 3 bits of the full job seed at bit 34 (above the 20 layout bits
  and the 14 tuned-clock bits), so the existing `"level"` command carries it (Net.PROTOCOL 7; 8 since the pup-aware solver).
  `LevelGen.generate` builds the plain job, then `Twists.apply` edits a copy; `def_hash` only
  adds the twist when there is one. A layout with no room for its twist falls back to the power
  cut. `Level.level_seed` gets the seed without the twist bits (keypad codes stay the same).
- **Determinism:** every per-tick rule is an integer tick comparison or the float multiply the
  sim already does; levels without a `twist` key never call into twists.gd (sim_hash golden
  unchanged).
- **Fairness** (`LevelGen.fair_twist`, `twist_proof`): `deal_ex(..., twist)` proves the
  twisted job too. The rule is `TW_PICK` for a contract (the twist picked from each layout
  seed) or a fixed id for a mode's job (`game.twist_rule`: the Daily's twist is on the board,
  so it is kept). After the plain proof tunes the clocks, the solver plays the TWISTED job on
  the proof's strict clock (the tuned loop before `LOOP_SCALE`; the twist's ticks where the
  played level has them). The moving safe is proved already moved (`at` = 0): the plain proof
  covers a crew that reaches it first, and it never rolls from under someone standing at it.
  The bot re-routes when the safe rolls (`LevelSolver._rehome`). A **guard pup** job skips this
  strict-clock try and starts at step 1 (it always gets the clock bonus; one solve fewer, so the
  deal is much quicker). If the twist fails:
  1. the twist at **full strength with a clock bonus** (loop +20 %, police +3 s, in the
     tuned-clock bits; result "clock"): bots that plan round the guard pup lose time waiting
     for it, so a full pup often needs a little more clock than the plain job's;
  2. a **softened** twist (soft bit 37 of the seed, `def.twist.soft`) with the same clock bonus:
     a sleepy pup (1.4 tiles/s, beat +-4
     cells on the other run, not smart, hears 2.5 tiles, only trails under 1.5 s old), a safe
     that rolls only to the nearest free spot;
  3. a contract swaps it for the power cut, if that proves;
  4. else the plain job, marked `Twists.DROPPED` (twist bits 7) so `game.twisted()` never
     adds it back. A mode's job instead moves on to the next layout seed (the twist stays).
  A seed with twist bits set is settled (`Twists.decided`). Cost: one extra solve per twisted
  job (two or three when the twist has to be softened or swapped).
  `tests/playtest/twist_fair_sample.gd` samples jobs and reports the proof / played win
  rates before and after. 2026-12-25 (twist forced, cycling the four; crew 1-4):

  | Sample | Before: proof / played | After: proven | Twist kept (soft) / swapped to power |
  |---|---|---|---|
  | Casing, 40 | 32 / 32 (80 %) | 40 (100 %) | 37 (5) / 3 |
  | Pro, 40 | 30 / 30 (75 %) | 40 (100 %) | 31 (1) / 9 |
  | Mastermind, 32 | 23 / 24 (72 %) | 32 (100 %) | 25 (2) / 7 |
  | Legend, 12 | 9 / 9 (75 %) | 12 (100 %) | 9 (0) / 3 |
  | Daily, 40 dates | 33 / 33 (83 %) | 40 (100 %) | 40 (7 soft, 4 on the next seed) / - |

  The guard pup caused nearly every failure (0-2 of 10 pups proved per tier); the power cut, the bonus room and the moving safe (proved
  moved) passed (one Mastermind safe ran out of time in the proof; softened with the clock bonus it proved). "Played" =
  the bot on the level as played (scaled loop, real twist ticks): 100 % after.
  **The pup ignores echoes** (2026-12-25, both strengths): it reads its own scent map of live
  bodies only and doesn't hear echoes run. It changed no proof: re-sampled (tiers 1-4, 20 each,
  5 pups per tier; 20 dailies, 4 of them pups) every result is identical, before and after:
  full-strength pups proved 0/5, 0/5, 0/5, 1/5 (Casing to Legend) and 2/4 dailies; the rest
  went soft (1, 1, 1, 1; dailies 2) or to the power cut (4, 4, 4, 3). The bots are caught by the
  pup on their OWN fresh trail (it tracks the live bot to it, often in loop 1, before any echo
  exists) or after it heard them. Echo scent was not what failed them: the solver bots don't
  reason about the pup's nose. A trial (not kept) made the bot wait until crossing the pup's
  beat left no trail it would reach within its 6 s: the failures turned into timeouts and stuck
  syncs, still 0/5 proved on Casing. Making full pups provable needs the bot to plan around the
  beat (or a gentler full pup).
  **Pup-aware bots** (2026-12-26, `LevelSolver` "the guard pup"; the pup itself is unchanged).
  The pup's patrol is a timetable on a straight beat and it only sniffs the cell it stands on,
  so the solver knows, for every beat cell, when the pup will be there:
  - routes avoid beat cells (dearer when the pup comes back too soon to ever cross them
    unsniffed) and cells it can see from its beat (side rooms and doorways are preferred);
  - where a route enters the pup's sight zone, a space-time search on all watchers'
    timetables plans the stretch cell by cell, with waits (ducking into side rooms while the pup
    passes), never in sight and never on a beat cell the pup will reach while the trail is under
    its 6 s; a bot that falls 24 ticks behind re-plans; no plan = the old behaviour, with a
    bounded wait (one beat period) before a crossing;
  - the robber times the grab (the alarm) so the escape meets the pup least: an estimate on the
    escape route, then (if the final loop lost, or won short of the police slack) one replay of
    the final loop with the grab timed from where the escape really met the pup's zone;
  - timed waits (plans, the grab) don't count as stalls. All of it only runs with a pup in the
    level (plain proofs unchanged: sim_hash golden and levelgen_test as before). Deterministic:
    the same seed gives the same verdict; Net.PROTOCOL 8 (dealt twisted jobs differ from 7).
  `LevelSolver.pup_aware = false` (`--naive=1` in the sample) switches it off for A/B.
  Forced-pup sample, 2026-12-26 (`--twist=2 --n=10 --quick=1`, crew 1-3; full strength =
  "kept" on the dealt clock + "clock" with the clock bonus):

  | Sample | Full pup kept / clock | Full strength | Soft / power | fair_twist time |
  |---|---|---|---|---|
  | Casing, 10 | 3 / 5 | 8 (80 %) | 1 / 1 | 3-24 s |
  | Pro, 10 | 6 / 1 | 7 (70 %) | 2 / 1 | 2.5-37 s |
  | Mastermind, 5 (run cut short) | 0 / 4 | 4 (80 %) | 1 / 0 | 20-82 s |
  | Legend, 10 (before the last fixes) | 4 / 4 | 8 (80 %) | 2 / 0 | 7-50 s |
  | Daily pups, 6 dates | 5 / 1 | 6 (100 %), same seed | 0 / - | deal_ex 12-17 s |

  Before (the same Pro jobs, old bots): 1/10 kept. Times are on the busy dev laptop at low
  priority (plain Legend solves took 6-55 s there in the same session). What still fails:
  escapes with the money bag (1.5 tiles/s, slower than the pup) where no side room lets the
  robber let it pass (caught in sight); police slack a few tenths short (Casing's 7 s minimum);
  plans where crewmates bump each other in a narrow spot.
- Tests: `tests/daily_twist_test.gd`; online: `tests/net4.ps1 -Twist [-TwistKind move]` (a
  twisted dealt job over 4 copies). Shots: `tests/playtest/twist_shots.gd` -> `shots/twist_*.png`.
- Presentation: once the moving safe rolls it gets a soft warm light and a gold floor ring
  (`heist3d._safe_glow`), so it reads in the dark strongroom.

## Fairness gate (`levelgen_solver.gd`)

The solver uses the real `Level` and `Actor` simulation and mirrors `game.sim_tick`. Ghosts
replay exact inputs.

- Each placed device returns **tasks** through its registry solver hook. Tasks become
  **bodies**: sustained posts sorted by zone, filled lane by lane into loops 1..L-1. The final
  loop is the robber plus helpers for one-moment jobs (the second dual key). Solo, the helper
  becomes an echo of its own.
- Bots path-find (camera-seen cells cost more), sneak on the guards' and cameras' timetable
  (the suspicion meter must stay under 60%), wait at shut doors and live lasers, detour to type
  keypad codes (one typist per keypad, never over an echo), brace and climb vents, spin wheels,
  turn dual keys and chat up guards.
- One-moment jobs are timed in two passes: a probe pass records arrivals, then the real pass
  uses them (dual key = latest arrival + 20 ticks; Small Talk starts 0.5 s before the robber
  reaches the strongroom).
- The robber waits the tier's **crack budget** before cracking. WON means a careful human has
  at least that long. Reports: loops, police slack, crack budget, escape and alarm ticks, and
  the per-loop inputs (`levelgen_test` replays them through the real game).
- `LevelGen.deal()` tries up to 8 seeds. In the batch test the first seed passes almost always.

Typical solver time: Casing ~0.5 s, Pro 1-4 s, Mastermind 1.5-8 s, Legend 3-11 s (up to ~16 s
with every modifier). None of it runs on the main thread: `Predeal` proves each job as a
WorkerThreadPool task, and on the title, in the lobby, the hideout and the result screens it
pre-deals the next job of every unlocked difficulty (and the mode's forced job), one at a time,
so taking a contract is usually instant. A pre-deal only picks the random seed early; deal() is
a pure function of (tier, crew, seed, mods), so the job is the one a synchronous deal gives
(`tests/deal_thread_test.gd`: six jobs proved at once on workers equal the synchronous deals,
the main thread never waits over 50 ms). Bots and benches (`bot_driven`) never pre-deal.

## Co-op unlock devices in dealt jobs (docs/DEVICES.md)

| Registry kind | Device | Dealt from | How the solver works it |
|---|---|---|---|
| `relay_door` | Relay chain, 2 switches (3 from Mastermind), gap 1.8 / 1.5 / 1.3 s, latches a spine door | Pro | `Devices.plan_for` roles: one body per switch at T0 + 0.6 gap i. T0 comes from the second pass, so echoes from earlier loops take the early presses. |
| `breaker_laser` | Breaker: 3 fuses (4 at Legend) in the spine wall, fuse map in an earlier room, laser gate, 11 / 10 / 9 s cut | Mastermind | Whoever reaches the live beams flips the fuses from `Devices.plan_for("fuse")`. One flipper at a time, and never over an echo. |
| `tape_loop` | Tape terminal that blinds the first spine camera (half the time instead of the lever) | Pro | Optional for the crew. The bots sneak past the camera instead. |
| `cryptex_vault` | Cryptex rings on the vault door: one in the security office, one in the store (a third in the archive at Legend), back 6 / 5.5 / 5 / 4.5 s, sight glass in the antechamber | Pro (vault pick, odds 0.7) | One `press` body per ring in a sync group, like the relay; each bot turns its ring until it shows the seeded notch (`ring` step). Hands = rings. |
| `scale_floor` | The strongroom's west strip (2 columns, wall to wall) is a floor scale, limit one body | Pro (35 % of jobs) | Robber steps after the grab (`after`): `go` the throw spot, `throw` west out of the vault door, `fetch` the bag. |
| `mail_chute` | A belt from the strongroom along the spine's bottom row (slots through every wall) to a tray by the exit | Pro (30 %, never with the scale) | Robber drops the bag on the intake, walks out, `fetch`es it from the tray. |
| `twin_scanner` | Twin palm scanner: 2 panels in rooms before the gate, 9+ tiles apart, window 0.9 / 0.75 / 0.6 s, latches a spine door | Pro | `Devices.plan_for` roles with `same_player`: the solver's `_fit` puts both bodies in ONE seat's lane in two different loops; T comes from the second pass. Bodies for later zones go no earlier than the loop that completes the pair. |
| `keycard_reader` | Keycard pickpocket: a guard posted at a bank of screens in a room before the gate (his back to the room, smart from Mastermind), reader in the spine wall by the gate; the swipe latches the door for the loop. Card valid 22 / 18 / 15 s, lift 0.6 / 0.8 / 1.0 s | Pro | `plan_for` reader role: `lift` (the bot walks to the cell behind him and holds E until the card is in hand), `go` the reader, `use`. One body, early; its echo repeats the lift every loop. |
| `mirror_relay` | Mirror relay: emitter in a side wall, beam along a doorless wall of a side room, spring mirror that turns it into a receiver in that wall; the receiver opens the gate. Nobody else works in that room | Mastermind | `plan_for` mirror role: hold E at the generator's off-beam stand cell (`"stands"`), facing the mirror, for the whole loop. |
| `radio_lure` | Radio within 3.5-6.5 tiles of a smart patrol's line, away from every other button | Mastermind (aid, odds 0.5 / 0.8) | Optional: the bots don't need it (like the tape loop). |


Dealing: the last four use the registry's per-tier `"odds"` list (`[casing, pro, mastermind,
legend]`) via `_offer`, so no tier table edits are needed to tune them. Aids with `"odds"`
and a `"place"` hook are placed after the guards (`_place_threats`).

## Integration contract for new co-op devices (docs/DEVICES.md)

Register a device kind once, before dealing:

```gdscript
LevelGen.register("pulley_gate", {
	"role": "gate",            # gate | vault | threat | loot | aid | shortcut
	"min_tier": 1,             # first difficulty that may deal it
	"weight": 2.0,             # difficulty weight (metrics)
	"odds": 0.8,               # pick weight next to the tier's own kinds (or per tier: [0, 0.5, 0.6, 0.7])
	"hands": 2,                # sustained hands it needs: int, "var" (scales with crew), "crew"
	"needs": ["post_room"],    # placement constraints the generator must offer
	"place": ["res://scripts/devices/pulley.gd", "place"],   # static func place(gen: LevelGen, ctx: Dictionary) -> Dictionary
	"solve": ["res://scripts/devices/pulley.gd", "solve"],   # static func solve(solver: LevelSolver, dv: Dictionary) -> Array
	# built-in kinds use method names instead: "place": "place_plate_door", "solve": "solve_posts"
	"intel": "Two ropes, one gate.",                           # vague briefing hint
})
```

- `place` gets the generator and a context: `{"index", "boundary", "x" (the gate's wall
  column), "zone_before", "hands", "spec"}` for gates; `{"zone_before", "hands", "need", "spec"}`
  for vaults. Grid helpers on the generator: `at`, `put`, `lg` (adds a legend entry), `cells_of`,
  `post_rooms`, `make_plates`, `gate_cells`, plus the `reserved`, `posts` and `protect` lists.
  `place` writes into the map and returns the instance dict, or `{}` to make that attempt fail
  and retry. The generator adds `"kind"` and `"zone"`; add whatever the solver needs (cells,
  channels). Put every cell a body must hold into `posts` (or `protect`) so the sight checks
  keep it unwatched.
- Kinds with `"odds"` join the tier's pick list for their role from `min_tier` on; kinds with
  `"chance"` (and `"excl"`) are dealt on top of the plan by `_place_extras()`. A hook can return
  `"specs"` (levels.gd `"devices"` specs); `Level` loads them from `gen.devices`. A robber task
  with `"after": true` and a `"plan"` runs once the loot is in hand.
- `solve` returns tasks: `{"t": "post", "cell", "zone", "hold"?, "face"?, "group"?}` for a body
  that stays; `{"t": "rob", "step": "sync"|"spin"|"talk", ...}` for the robber's final-loop steps;
  `{"t": "sync", "cell", "group"}` for a one-moment helper. A new kind of action needs a bot
  step in `LevelSolver._step`.
- The level data must use legend types that `Level` already understands (or add them to
  `Level` first). The generator only writes level dicts in the levels.gd format.
- Then run `tests/levelgen_test.gd`. Every tier must keep dealing (first-seed pass rate and
  slack checks) and the real-game replay must stay WON.

## Tests and numbers (this branch)

- `tests/levelgen_test.gd` (fast: 12 layouts and 2 solved jobs per tier x crew, ~3 min; `--long`:
  200 and 25). It checks for no fallback, determinism, variety, that tiers grow
  (area, locks, guards), that every job is dealt, the first-seed pass rate, crack budget
  >= tier, police slack >= tier minimum, that crack room shrinks tier by tier, and that solver
  plans win in the real `game.sim_tick`.
- `tests/fuzz_collision.gd` fuzzes dealt jobs of every tier.
- `tests/net_test.gd ... gen` and `tests/net4.ps1 -Gen [-Drop|-Late]` play a dealt Pro job
  online.
- Bench (GTX 1660 Ti Max-Q, 1080p, crew 4 + 12 echoes): Casing / Pro / Mastermind 1% lows
  110-130 fps, Legend ~100 fps in the live loop. That matches the hand-made heists (100-140).
  The big maps cap the ceiling lamps at 56 (`Heist3D.MAX_LAMPS`).
