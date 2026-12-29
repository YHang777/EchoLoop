# Game modes: Daily Job, Weekly Heist, Crime Spree, modifiers, mastery

Code: `scripts/modes.gd` (rules, state, save), `scripts/modes_ui.gd` (hideout JOBS tab),
`scripts/modes_hud.gd` (HUD chips, briefing panel, run summary, lobby line, Lights Out look).
Hooks: `game.gd` (`"mode"` command, `deal_arg` / `with_level_arg` forced job + seed,
`max_loops`, `sim_tick` No Talking + `_mode_alarms`, snapshot), `gear.gd` (`mode_bits`:
patrols, police, weight, suspicion, cuffs, hashed), `progression.gd` (payout `extra`,
`on_won` / `on_lost`), `level.gd` (`theft_alarm`), `fog.gd` (`range_tiles`).
Tests: `tests/modes_test.gd`, section 5 of `tests/exploit_test.gd`. Shots: `tests/playtest/modes_shots.gd`.

## Modes (hideout JOBS tab, title "JOBS & HIDEOUT", lobby W / S)

| Mode | Job | Seed | Notes |
|---|---|---|---|
| Contract | any difficulty (CONTRACTS tab, title, lobby) | random (host) | the modifiers chosen on the board apply |
| Daily Job | Mon Casing, Tue/Wed/Fri Pro, Thu/Sat Mastermind, Sun Casing | `h3(UTC day)` | 1 modifier (2 at the weekend), first clear of the day +$600 / +120 rep |
| Weekly Heist | Mastermind | `h3(week)`, weeks start Monday | 2 modifiers, first clear +$2,500 / +400 rep |
| Crime Spree | 4 sealed jobs, rising tiers, the last is THE BIG SCORE | per-offer hash of the spree seed | bag, Spree Heat, boons, hires, cash out; a bust ends it |

Daily Job extras: a heist twist of the day (power cut, guard pup, moving safe, bonus room or night cat:
docs/LEVELGEN.md "Twists"), a streak (days in a row with a clear, saved as `streak` in the
`modes` section; alive while today or yesterday was cleared) and stars per run (Results goals)
on the board.

Daily / weekly: the same job for every crew of the same size, no server. Share code
`D<yyyymmdd>-<seed>` / `W<week>-<seed>`. A proven deal is cached, so replays start at once.
Local board per day / week: top 5 runs, score = loops vs par, run time, bonus valuables,
stealth (S nobody seen, A nobody cuffed, B one cuff, C more), times the modifier bonus.

## Modifiers (stack; each adds to the payout)

Lights Out +15 (emergency lights, tablet maps half as far), One Take +30 (loops = par),
No Talking +10 (pings dropped in the sim), Glass Cannon +35 (suspicion x2, any cuff is a bust),
Double Patrols +30 (every patrolling guard gets a twin), Speedrun +25 (only if the run clock,
all loops added, beats par x loop x 0.85), Greedy +10 (bonus valuables x2, carried weight
penalty x1.5), Ghost +40 (any alarm except lifting a valuable is a bust).

## Crime Spree

The fence fronts $600. Each stage offers 3 sealed contracts (SAFE / SPICY / RISKY: tier, a
theme hint, modifiers, payout), the finale 2. Half of every job's net also goes into the bag;
the Big Score pays the bag x2 into the Crew Fund. Between jobs: boons for the next job (Spare
Loop, Bent Cop +5 s police, Inside Man blueprint) and hires for the rest of the spree (Driver
+3 s police, Hacker cameras 25% slower, Lookout suspicion x0.85), paid from the bag. Cash out
keeps half the bag. Spree Heat (0-3): +1 per job with a cuff or a Mastermind+ job, -1 for a
ghost job; 2 adds Double Patrols, 3 adds Lights Out to every offer. A police bust ends the
spree at once (retrying the loop doesn't bring it back).

## Mastery (per job id; dealt jobs per difficulty)

Ghost (nobody seen or cuffed), Clean hands (at par, no gadget), Clean sweep (every bonus
valuable). First completion: +$250 on the receipt and +60 rep each. Earned looks (never sold):
Gold Beanie (6 stars), Mastermind Domino (15), Daily Gold Echo (3 dailies), Weekly Duffel
(1 weekly), Spree Mittens (1 spree).

## Lockstep and security

Everything the simulation reads is one int, the host-only `"mode"` command (not in
`Net.CLIENT_CMDS`), sent before every `"level"` and carried in the join snapshot. Every PC
decodes it (`Modes.sanitize`), Gear gets `mode_bits` before the level loads, and they are in
the world hash. A client's `"level"` request in a daily / weekly / spree is re-dealt by the
host to the mode's job and seed. Boards, mastery, the spree and chosen modifiers live in the
save's `modes` section (signed, every value type-checked and clamped on load).
