# Take It Back: design review (first-2-hours risk pass)

Date: 2026-12-23. Build: main @ 462d87a. Reviewer stance: a senior designer and playtester asking
"what would earn a refund or a negative Steam review in the first two hours?". No game code
was changed.

**Evidence sources** (all headless, `--no-save`, no GPU time used):

- `tests/playtest/design_probe.gd` (new) writes `tests/playtest/design_probe_log.txt`.
  - `variety 50`: 50 dealt layouts per tier at crews 2 and 4: device mix, vaults, themes,
    guard types, size, and distinct "puzzle signatures".
  - `solve 6`: 6 solver-proven jobs per tier at crews 1, 2 and 4: tuned clocks, crack budget,
    police slack, and what the echo bodies do.
  - `bypass`: one player, one gadget, no echo, at a dealt laser gate.
- Existing logs: `tests/playtest/slack_log.txt` (hand-made heists, loop and police slack) and
  `tests/playtest/study2_log.txt` (simulated human lock-pick times).
- Code reads of `levelgen.gd`, `levelgen_solver.gd`, `level.gd`, `actor.gd`, `gadgets.gd`,
  `progression.gd` and `levels.gd`, plus the docs.
- Screenshots from earlier QA passes in `shots/` (main checkout) and `docs/media/`.

Re-run with:
`godot_console --headless --path . -s res://tests/playtest/design_probe.gd -- --no-save variety 50 bypass solve 6`
(about 12 min).

---

## Headline numbers

| | Casing | Pro | Mastermind | Legend |
|---|---|---|---|---|
| Tuned loop length (crew 1 / 2 / 4) | 58 / 58 / 55 s | 73 / 78 / 75 s | 83 / 86 / 92 s | 92 / 104 / 104 s |
| Final-loop alarm → escape | ~19 s | ~28 s | ~35 s | ~43 s |
| Police slack over the bot | 11.2 s | 7.7 s | 5.7 s | 4.2 s (min 4.0) |
| Crack budget over the bot (incl. the loop's tail) | 22.8 s | 18 s | 15 s | 11-12.5 s (min 9.8) |
| Echo tasks: stand on a plate / timed press / sync (crew 2) | **100 / 0 / 0 %** | 64 / 29 / 7 % | 73 / 18 / 9 % | 50 / 39 / 11 % |
| Echo tasks, crew 4 | 100 / 0 / 0 % | 67 / 33 / 0 % | **85 / 13 / 2 %** | 75 / 25 / 0 % |
| Distinct device sets in 50 deals (crew 2 / 4) | **3 / 3** | 50 / 49 | 49 / 50 | 49 / 49 |
| Share of the most common set (crew 2 / 4) | **70 % / 90 %** | 2 % / 4 % | 4 % / 2 % | 4 % / 4 % |
| Keypad share of gates (crew 2), which need no echo | 0 % | **50 %** | 24 % | **47 %** |
| Guards per job (crew 2) | 0.2 | 1.2 | 2.4 | 3.2 |

Lock-pick humans (`study2_log.txt`, 400 simulated tries each):

| | median, with a spotter | median, blind | p90, blind |
|---|---|---|---|
| Good player | 3.4 s | 4.3 s | 8.0 s |
| Average player | 4.5 s | 7.4 s | 16.8 s |
| Casual player | 8.5 s | 15.3 s | 44.1 s |

Gadget bypass (`bypass`): **Grapple Line gets one player past a live dealt laser gate in 12 of
12 jobs, and EMP Puck does too (12 of 12). Neither needs an echo, and neither raises an alarm.**

---

## Top 15 weaknesses, ranked by likely impact on reviews

### 1. The echo's main job is "stand on a plate", so loop 1 is a chore (core-loop fun) - effort M
**Evidence.** Casing echo work is 100 % "stand on a plate" (every gate is a `plate_door`, every
vault is a `plate_vault`). At crew 4 the share is still 67 % at Pro, 85 % at Mastermind and
75 % at Legend. The design rule in `LevelGen._place_devices` is "sustained hands =
crew x (loops - 1)", and every post cell is kept out of all sight. So an echo's loop is:
walk to a safe tile, then stand there. In `slack_log.txt` the bot reaches its post 4-39 s into a
40-64 s loop. In dealt jobs a loop is 55-104 s, so the idle part is 40-80 s unless every live
player votes "I'm done".

**Why it matters.** The pitch is "your past selves are the plan". A reviewer's first hour is
Casing, and there the plan is "everyone stand on a square, press Enter, then one of you robs".
This mechanic should be the hook. Instead it reads as a tutorial step that never stops. Time-loop
players come for clever choreography, causality and "my past self saves me at the last second".
Static plate-holding gives none of that.

**Fix.**
- Put at least one *moving or timed* echo task on every job's critical path from Casing on. Good
  candidates: a relay or button that has to be pressed at a set second, an item handoff where your
  echo throws the key that you catch, a plate on a guard's beat that must be stepped off and back
  on, a "double" plate that has to be held twice, a door that only opens while an echo walks a
  pressure strip.
- Cap "stand" bodies at about 50 % of echo tasks per job (a generator knob: weight the kinds by
  `stand_share`).
- Fast-forward x3 (sim ticks per frame) while every live player is parked on a post, or has voted
  done, and nobody is near a guard. Lockstep can run the extra ticks deterministically.

### 2. Casing, the first generated tier, is one puzzle (variety) - effort S
**Evidence.** In 50 Casing deals there are only 3 distinct device sets. 70 % (crew 2) and 90 %
(crew 4) are exactly `camera, plate_door, plate_vault`. The tier table allows
`"kinds": {"plate_door": 1.0}, "vaults": {"plate_vault": 1.0}`. There are 0.2 guards per job at
crew 2 and 0.0 at crew 4. The whole of Casing is plates plus one camera, after training taught
about 20 mechanics.

**Why it matters.** Casing is the tier a new player picks right after training. Three samey jobs
in a row means "the procedural content is shallow", stated in the first 90 minutes. That is the
classic refund review for procedural games.

**Fix.** Give Casing a "lesson deck": each job draws one *taught* device from training (relay,
keypad + note, dual key, twin scanner, keycard, mirror) plus plates. Add at least one Snoozer
patrol (`guards: [1, 1]`, smart 0). The solver already proves all of these.

### 3. Gadgets let one player skip co-op laser gates without an echo (dominant strategy) - effort S
**Evidence.** `design_probe.gd bypass`: Grapple Line (Rank 5, $120) and EMP Puck (Rank 3, $110)
get one player past a live `laser_plate` or `breaker_laser` gate in **12 of 12** dealt jobs, with
no alarm. `Gadgets._gap()` treats any active laser cell as a gap to zip over. A gate is a single
3-cell column, well inside the 5-tile reach and the 2.5-tile EMP radius. Laser gates are
13-28 % of all gates at Pro and above. "Used once, used forever" then replays the bypass for
free on every later loop. Laser alcoves (side loot) fall to the same trick.

**Why it matters.** This is the "gadget spam trivialises the puzzle" pattern players find within
an hour. Once one player buys a grapple, a quarter of the co-op locks stop being co-op. The
solver doesn't model gadgets, so the fairness gate can't see it.

**Fix.** Mark spine-gate lasers as *grid* lasers: no grapple across (a full-height mesh is the
fiction) and shielded from EMP (a hardened emitter; EMP still works on alcove and room lasers).
Or let the bypass work but make it cost something: grappling a gate laser trips a silent alarm
(police timer). Add an exploit test: "no single gadget opens a dealt gate solo".

### 4. Detection takes 0.4 s, and one cuff usually ends the loop (fairness) - effort M
**Evidence.** `Level.SUS_FILL = 1/24`: "0.4 s of being watched -> caught". There is no
distance scaling inside the cone. A cuff sets the police timer at once (`Level.cuff`). Most
players will feel that alarm as the end of the loop. The solver keeps its own suspicion under
60 %, about 0.24 s of exposure, and the clocks are tuned to that bot.

**Why it matters.** "Instant fail when a guard glances at me" is the most common complaint
about stealth games on Steam. It reads as unfair, especially in third person when a cone clips a
corner. The cute tone makes it worse: the art promises a forgiving game. With loops of 75-100 s
at Pro and above, one 0.4 s mistake costs 1.5 minutes.

**Fix.**
- Fill time by distance: 0.4 s at 1 tile up to about 1.5 s at the edge of the cone.
- Two stages: "?" means the guard turns and walks over; "!" means a chase and a cuff on contact.
- Casing and Pro: the first spot per loop is an investigation, not a cuff.
- Keep Glass Cannon for players who want the old rule.
- This changes the sim: regenerate `sim_hash_golden.txt` and re-prove the tiers.

### 5. The clocks are tuned to a sprinting, frame-perfect bot, and the crack budget is below what casual players need (difficulty) - effort M
**Evidence.**
- `LevelGen.tune()` sets the loop to the bot's escape time plus `loop_pad` (6 / 4 / 3 / 2 s), and
  the police to the bot's alarm-to-exit time plus slack (11 / 7.5 / 5.5 / 4 s).
- The solver path-finds optimally and **sprints everywhere it isn't near a smart guard**
  (`levelgen_solver.gd:1079`, `var run := not _near_smart_guard(a)`).
- A Legend escape is about 43 s from alarm to exit, so a human 10 % slower than the bot uses all
  of the 4.2 s slack.
- The tuned crack budget at Legend is 9.8-12.5 s. That covers an average player with a spotter
  (4.5 s), but not a casual one blind (median 15.3 s, p90 44 s). Solo players always crack blind.
- Training H3 has a 6.9 s crack budget (`slack_log.txt`), below the average blind median of 7.4 s.

**Why it matters.** "Mastermind is impossible", "the timer is way too tight" and "solo is
unplayable at Legend" will be the negative reviews from the middle of the skill curve. Players
can't see that the clock was set by a bot, so it just feels unfair.

**Fix.** Tune against a *human model* bot instead:
- walk speed when a guard is within 6 tiles;
- route length times 1.15;
- an action delay of 0.3 s at every device;
- a crack time equal to the average player's p90 at that tier: about 10 s with a spotter, about
  17 s blind.

Then let the tiers differ in *what* they ask for, not in a razor-thin clock. Add an "assist"
contract option (+20 % clocks, -25 % payout).

### 6. Sprinting is free, so "always sprint" is the dominant strategy (degenerate strategy) - effort S
**Evidence.** RUN is 1.5x WALK (`actor.gd`). There is no stamina and no carry restriction except
crates. A guard hears a sprint only within 3 m (1.5 tiles) and only with a clear line
(`Level.NOISE_RANGE`). The tuned clocks assume sprinting (see #5).

**Why it matters.** Stealth should be a choice with a cost. Right now walking is never right
unless you are within 1.5 tiles of a guard. That flattens movement into "hold Shift", and the
footstep and noise systems the audio team is building have nothing to play off.

**Fix.**
- Sprint noise of about 4 tiles, shown as a visible ring.
- Carrying the bag blocks sprinting (or makes it loud).
- A short stamina meter (3 s, recovers while walking).
- Re-tune the clocks for walking, per #5.

### 7. Every job has the same goal and the same skeleton (variety) - effort L
**Evidence.**
- The goal is the constant `LevelGen.GOAL` ("Get the $ LOOT out through the green EXIT") on every
  dealt job.
- The layout is always: lobby and exits on the west, one 3-row spine east through gates in zone
  order, then the vault wing (antechamber, strongroom, security above, store below, archive and
  dock).
- The four themes change names, signs and props, not rules. Themes are spread evenly
  (20-30 % each), but no theme has a device of its own.
- The device *sequences* differ (49-50 of 50 at Pro and above), but each one is "gate, gate,
  gate, vault" along a line.

**Why it matters.** After about 5 dealt jobs players can predict the shape: "go east, the vault
is at the end". Genre fans expect objective variety: different targets, multiple vaults,
"steal X without anyone noticing", escort, plant, swap. The 12 device kinds are good content
hidden inside one template.

**Fix.**
- Objective types: a display piece (the scale floor already exists), a "swap the painting"
  that needs an echo to hold the replica, a data download where an echo holds a terminal for N
  seconds, two small safes instead of one vault, and an extraction by the dock or by the roof.
- Layout grammars: mirrored, a vault in the middle with a ring spine, two wings, vertical
  floors.
- One rule per theme: casino pit-boss rotations, museum display pressure plates, dock cranes
  that move crates on a timer, a bank time-lock.

### 8. Training crams 10 mechanics into Heist 4, and several dealt mechanics are never taught (onboarding) - effort M
**Evidence.** `levels.gd`:
- Heist 1 already mixes plates, a mirror relay and a twin scanner.
- Heist 4 alone introduces about 10 new mechanics: vent, keypad + monitor + note, dual key,
  Small Talk, crate, wheel, keycard reader, tape, dead-man plate and a secret button.

**Never taught, but in dealt jobs:**

| Mechanic | Share of dealt jobs where it appears |
|---|---|
| Cryptex vault | 14-40 % of vaults |
| Scale floor | 20-30 % |
| Mail chute | 18-48 % |
| Key room / key lock | 30-62 % |
| Laser alcove | 28-140 % (several per job at Legend) |
| Radio lure | rare |
| Sniffer, Radio Chief, Lamp Drone and Night Owl guards | about 40-48 % of guards at Pro and above (only the Snoozer is taught) |
| Every gadget, including "used once, used forever" | no training heist uses a gadget |

Also, Mastermind needs Rank 1 (`TIERS[2]["rank"] = 1`), so a new player can skip training
entirely and land in a 4-gate job.

**Why it matters.** "I don't know what this thing is or why I got caught" is the main
first-hour churn driver in systemic games. A sealed dossier makes this worse: the briefing
won't even name the device.

**Fix.**
- A first-encounter coach card per device kind and guard type: a 6 s looping clip and a one-line
  rule, shown once, in the briefing ("NEW: Cryptex rings, one ring per echo").
- Split Heist 4 into two heists, or move 3-4 of its mechanics into a short optional
  "Practice Yard" (the planned Training Room).
- Lock Mastermind until training heist 3 is cleared, and Legend until all four are.
- Add a "first gadget" moment in Heist 2 or 3: a free Door Wedge that teaches the echo replay.

### 9. Progression runs dry in about 3 hours (economy) - effort L
**Evidence.**
- Rank curve: `rep_for_rank(r) = 25 (r-1)(r+2)`. Rank 6 (Legend) needs 1,000 rep. Training
  alone gives about 900 (4 first clears at +100 each plus net/10), so Legend opens right after
  training.
- The last gadget unlock is at Rank 8 (1,750 rep).
- A Mastermind job with every valuable carried out nets about $6.4k (fund $4.5k, 665 rep). A
  Legend job nets about $12.5k (fund $8.8k, 1,276 rep). This is modelled from
  `compute_payout` and the tier loot tables.
- Everything that works costs about $31k of Crew Fund: about $11k of MVP items, about $8.7k of
  gadget Mk IIs, the Workshop at $10k and the Kit Bag at $1.2k. That is about 7 Mastermind or
  4 Legend clears.
- Rank 9-50 (63,700 rep) unlocks nothing that works. 40 catalog items are data only
  (README roadmap).

**Why it matters.** The two-hour refund window passes, then the next 3 hours empty the shop.
After that the only goals are dailies and stars. "Nothing to unlock after 4 hours" is a common
mixed-review line for co-op games at a premium price.

**Fix.**
- Stretch and widen the unlocks rather than add stat creep:
  - put the planned echo-tech items (Echo Swap, Stasis Field, Chrono Scrubber) on rank
    milestones 10-30;
  - add district or theme campaigns (each adds one mechanic, as DESIGN.md plans);
  - per-theme mastery that unlocks alternate entries;
  - prestige ("Promotion").
- Raise the Workshop III price or tie it to Legend clears.
- Make Legend need Rank 10 *and* a Mastermind clear.

### 10. In the final loop most of the crew has nothing required to do, and duos get fewer echo puzzles (co-op scaling) - effort M
**Evidence.**
- The solver's final loop is "the robber plus helpers for one-moment jobs", and all sustained
  posts are filled by echoes in loops 1 to L-1. At crew 4 Casing, 3 of the 4 live players have
  no required task in loop 2 (the only option is side loot: 1 gold bar, 0-1 gems).
- At Mastermind crew 4, 85 % of echo tasks are plates, so the final loop again has only
  1-2 live players with required work.
- Duos (the most common Steam co-op group) get more keypads, because the "hands over budget"
  rule swaps kinds for `keypad_door`. Keypads are 50 % of gates at Pro crew 2 and 47 % at
  Legend crew 2, against 10-29 % at crew 4. A keypad needs no echo.

**Why it matters.** "Two of us stood around while one person cracked the safe" is the classic
co-op review complaint. The time-loop also makes it structural: the setup loops are solo chores
and the payoff loop is one player's moment.

**Fix.**
- Give the final loop several roles on the critical path: spotter (already speeds the crack;
  make it required at Mastermind and above), a lookout with a sticky cam or tablet who calls
  patrols, a bag relay (a two-throw chain), and getaway driver and exit-holder (a door that
  must be held for the carrier).
- For duos, replace the keypad fallback with timed one-hand devices (relay, twin scanner) that
  still need an echo.

### 11. Loops get long at higher tiers, so a mistake costs too much (pacing) - effort M
**Evidence.**
- The marketing and README promise loops of "40-60 s" / "under a minute". Tuned dealt loops are
  55-58 s at Casing, 73-78 s at Pro, 83-92 s at Mastermind and 92-104 s at Legend.
- At Legend the alarm comes 48-57 s into the final loop, so the first minute of every retry is
  a replay of what already worked.
- A Legend crew-4 run is at least 3 x 104 s of play, plus briefings, plus retries.
- The only recovery is Undo (back one whole loop) or "retry this loop" from tick 0.

**Why it matters.** Repetition is the cost of the genre. Successful time-loop games keep the
repeat short or let you skip what's solved. Players who fail a crack at second 95 and must
re-walk 90 s will quit.

**Fix.**
- Cap dealt loops at about 75 s: split long jobs into two "acts" with an echo checkpoint at the
  strongroom.
- "Resume from the last checkpoint": the sim is deterministic, so replay to tick T at high
  speed and hand control back.
- Show the README promise honestly on the difficulty card ("loops ~90 s").

### 12. Online is friends-only: no quick play, no public lobbies, no voice (co-op) - effort L
**Evidence.**
- `docs/ONLINE.md`: Direct IP, or EOS room codes shared "in any chat app". Steam lobbies are
  planned, not done.
- Communication is three ping kinds plus a tablet. There is no voice and no quick-chat phrases.
- `Net.DELAY` is 4-10 ticks (67-167 ms) of lockstep input delay. That is fine on a LAN, but on
  a cross-region connection all four players feel the slowest one.

**Why it matters.** Steam buyers of a "1-4 co-op heist" expect to press Play and find a crew,
then invite friends from the Steam overlay. Solo play is real here (echoes fill the gaps),
which helps a lot. But "couldn't find anyone to play with" and "port forwarding?" reviews are
common for indie co-op games.

**Fix.**
- Ship Steam lobbies behind the existing transport seam: overlay invites, Rich Presence, and a
  public "looking for crew" list filtered by difficulty.
- A quick-chat wheel ("Hold here", "I'll crack", "Guard coming", "Go on 3") tied to pings.
- Show each player's ping and the current input delay in the lobby.

### 13. Early tiers barely have stealth (guard variety) - effort S
**Evidence.** Casing deals 0.2 guards per job at crew 2 and **0.0** at crew 4 (Snoozers only,
`smart 0`). Pro deals 1.2 guards, mostly plain (52-63 %), and a Lamp Drone in only 3-13 % of
jobs. Night Owls are 2-6 % of guards even at Legend. Sniffers and Owls only take side-room
guards, because the solver doesn't model scent. So the archetypes that would make an echo's
route interesting (hounds following an echo's scent, owls punishing echo plus live overlap)
never touch the critical path.

**Why it matters.** A "stealth heist" whose first 3-5 generated jobs have no guard on the route
plays like a walking puzzle. The archetypes are good, distinctive designs that most players
will rarely meet.

**Fix.**
- Casing: one Snoozer on the spine.
- Pro: 30 % chance of a Lamp Drone or Radio Chief on a critical-path room.
- Teach the scent mechanic in the solver (avoid fresh scent cells), so Sniffers can patrol the
  spine.
- Raise the Owl share at Mastermind and above to 10-15 %.

### 14. Registry content that the weights promise is never dealt (content hygiene) - effort S
**Evidence.**
- `breaker_laser` has weight 0.8-1.0 at Mastermind and Legend but appears in **1 %** of gates.
  The spine-wall width check (`mini(wl, wr) < nf + 5`) quietly turns it into a `laser_plate`.
- `radio_lure` shows up in 0-2 % of jobs (odds 0.5-0.8, but the placement fails).
- Small Talk at Legend crew 2 is 2 % (the hand budget drops it first).
- Breaker fuses are one of the more interesting timed co-op devices, and it is essentially
  missing from generated play.

**Why it matters.** Players read the store page and patch notes ("12 devices") and then never
see some of them. That is lost variety the team already paid for.

**Fix.**
- Relax the breaker placement: banks on the back wall, or a 2+2 split.
- Add a `levelgen_test` check that each kind's real deal rate is within x0.5 of its weight
  share.
- Keep the talk guard by dropping a plate instead.

### 15. Failure is binary: no "plan B" after the alarm (genre expectation) - effort M
**Evidence.**
- Any cuff, laser or theft starts the police timer, and the police arriving is a bust.
- There is no escalation phase. A cuffed echo or live player can be freed, but the timer keeps
  running.
- The only tools after the alarm are Bent Cop and the Police Scanner (a fixed +s) and running.

**Why it matters.** Heist fans expect the moment where it goes wrong and the crew improvises
(a lockdown, a chase, an alternative exit). Here going wrong means "retry the loop". That makes
loops feel like a puzzle-reset rather than a heist that can go wrong in a fun way.

**Fix.** Make the alarm a *lockdown* phase rather than a countdown to failure:
- shutters close the spine gates, so the echoes' held plates become the escape route;
- guards switch to chase;
- the secret exit or the mail chute become the clutch outs.

Police arriving is still the bust. Scoring keeps a "clean" medal for no alarm.

---

## Not weaknesses (checked, keep)

- **Echoes really are needed.** By construction no job can be done in one loop
  (`levelgen_test`), and the solver proves the plan in the real sim.
- **Determinism, extraction and soft-lock safety are strong** (`docs/QA.md`: 0 soft-locks in 512
  fuzz sessions).
- **Solo is viable.** Par 3-5 loops; the solver proves every tier at crew 1.
- **Echo drift is readable.** Guards react to echoes (cuffs, a paradox), and the design is good.
  A cuffed-then-freed echo no longer does its job (`study2_log.txt`), which teaches "protect
  your past self". Keep it.
- **The receipt, Heat and modes (Daily, Weekly, Spree)** are solid long-tail hooks. They just
  arrive before the content depth to support them (#9).

## Genre expectations (brief)

- **Co-op heist:** distinct roles every player is busy with, a stealth-to-loud escalation,
  readable detection (meters, two stages), a loadout that creates choices and not bypasses,
  quick matchmaking, and many objective types per map.
- **Time-loop:** short loops, satisfying cause and effect ("my past self throws me the key"),
  skipping or fast-forwarding solved parts, mistakes that become puzzles rather than resets,
  and a sense of mastery of a *fixed* space.
- Take It Back's procedural jobs sit in tension with that last point. Landmark (hand-made) deals
  and daily seeds help, and a "replay this exact job" button on the result screen would help
  more.

## Quick wins (S, about a day each)

1. Casing lesson deck: one taught device per job plus a Snoozer (#2, #13).
2. Grid and hardened spine lasers against grapple and EMP, plus an exploit test (#3).
3. Sprint noise of 4 tiles with a ring, and no sprinting with the bag (#6).
4. Lock Mastermind behind training H3 and Legend behind H4 plus Rank 10 (#8, #9).
5. Fix the breaker / radio / talk deal rates and add a deal-rate test (#14).
6. Distance-scaled suspicion fill (#4, the first half).
7. "NEW DEVICE" line on the dealt-job briefing for kinds the player has never met (#8, the
   cheap half).
8. Raise the tier crack budgets to the average player's blind p90, and training H3 to 9 s or
   more (#5, the cheap half).

## Big features (M/L)

1. Moving and timed echo tasks on every critical path, a stand-share cap, and parked
   fast-forward (#1).
2. A human-model tuning bot for clocks (#5).
3. Objective types, layout grammars and theme rules (#7).
4. First-encounter coach cards and a Practice Yard (#8).
5. Echo-tech and district progression to rank 30 or more, and prestige (#9).
6. Final-loop roles (spotter required, lookout, bag relay, exit holder) and duo-specific device
   pools (#10).
7. Checkpoint or resume inside long loops, and a loop cap of about 75 s (#11).
8. Steam lobbies, quick play and a quick-chat wheel (#12).
9. An alarm lockdown phase instead of a countdown to failure (#15).
