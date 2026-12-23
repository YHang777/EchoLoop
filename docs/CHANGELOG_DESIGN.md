# Design changelog

Rule changes from the design passes, newest first. Each line is a change a player can
feel; the doc that owns the rule is named in brackets.

## Design pass 2 (from docs/playtest/DESIGN_REVIEW.md and UX_REVIEW.md)

### Detection (level.gd) [COOP_DESIGN.md]
- A guard's or camera's meter fills by distance: 0.4 s to full right in front of it, 1.5 s
  at the edge of its sight (was a flat rate). After a near miss the meter drops back to 30%.
- Two visible stages over every watcher: "?" while the meter fills (or the guard is coming
  to look), "!" for 1.5 s once it is full. `Level.watch_stage()`, drawn by design_hud.gd.
- Forgiving first spot: Casing and Pro jobs, and all four training heists, have
  `"grace": 1`. The first full meter of each loop doesn't cuff: the guard comes to look
  and the feed says "nearly spotted... next time it's the cuffs". Mastermind and Legend
  (and the Glass Cannon modifier) have no grace.
- Every catch is recorded in `Level.last_catch` (cause, culprit, culprit position, tick),
  and the cause of the alarm that brought the police. Drives the fail card.

### Sprint (actor.gd, level.gd, guard_types.gd) [COOP_DESIGN.md]
- A sprint is heard 4 tiles away (`Level.SPRINT_NOISE`, a ring on the floor), through walls
  only within 2 tiles. Plain guards turn to look; curious guards come over.
- No sprinting while carrying the money bag, gold or a crate.
- Stamina: 3 s of sprint, refills in 6 s; run dry and you can't sprint until 1 s is back
  (`Actor.stamina`, `winded`). Short bar under the crosshair while it isn't full.
- The solver's bots obey all of it (they can't sprint with loot, plan around the ring).

### Gadget bypass (gadgets.gd, levels.gd) [GADGETS.md]
- A co-op gate's laser is a full-height grid (`"grid": true`): no Grapple Line over it,
  and an EMP Puck doesn't drop it. Ordinary room and alcove beams are unchanged.
  Before: one player alone passed 12/12 dealt laser gates with either gadget; now 0/12
  (tests/exploit_test.gd `_gadget_gate_bypass`).

### Tuning (levelgen.gd, levelgen_solver.gd) [LEVELGEN.md]
- The fairness bots now play like people (`"human"` profile): walk within 5 tiles of
  guards, routes 15% longer, an 18-tick beat before each use, sprint-free near curious
  guards, and a riskier-than-a-bot sight budget is refused. Clocks are fitted to that bot.
- Per-tier clock pads (loop / police slack): Casing 2.5 s / 9 s, Pro 2.0 / 6.5,
  Mastermind 1.5 / 5.0, Legend 1.0 / 3.5. Crack budget targets 17 / 14 / 11 / 8.5 s.
- The tuned clocks take 14 bits of the job seed (loop up to 315 s, police up to 127.5 s).

### Gating (progression.gd, levelgen.gd) [PROGRESSION.md]
- Mastermind needs Crew Rank 3 and training heist 3 cleared; Legend needs Rank 6 and all
  four training heists. `Progression.tier_lock_reason()` says which is missing.
- Rep curve: total Rep for rank r = 100 (r-1)^2 + 300 (r-1): Rank 2 at 400, Rank 5 at
  2800, Rank 10 at 10 800, Rank 30 at 92 800 (was 25 (r-1)(r+2): Rank 5 after two
  training clears).
- Rank 10-30 unlocks: 17 catalog items that used to be data now work in the sim (see
  below). `Progression.unlock_track()` lists every unlock by rank for the hideout.
- Districts: bank (Rank 1), museum (Rank 2), docks (Rank 4), casino (Rank 6). The deal only
  draws seeds from open districts. Each has a signature, forced in from Pro up:
  bank = dual-key vault, museum = floor scale, docks = mail chute + a secret exit on every
  job, casino = cryptex vault.
- Local leaderboards: best time, fewest loops and biggest haul per hand-made heist, per
  tier and per daily / weekly day, by crew size. `Progression.record_run()`,
  `leaderboard()`; saved under [progression] records. The payout reports new bests.

### Rank 10-30 items (gear.gd, level.gd, progression.gd) [PROGRESSION.md section 3]
Sim items ride in the seat's kit code (`Gear.X_*`, bits 50-57) and crew bits (`Gear.C_*`,
bits 58-62): replayed by echoes, in the world hash.
- Soft Soles (R10, tool): guards' meters fill 25% slower on you.
- Shoulder Pads (R11): shove every 0.45 s (was 0.75 s), harder.
- Partial Combination (R12, intel): the lock-pick starts with its first pin set.
- Light Feet (R13, perk): +5% speed with empty hands.
- Steady Rig (R14, tool): the first lock-pick miss on a safe keeps the pin.
- Pitching Arm Brace (R15): throws go 35% further.
- Phase Coat (R16, echo tech): cameras don't see your echoes.
- Spotter Earpiece (R17): the security terminal works from 2.5 tiles (was 1.25).
- Loop Stretcher (R18, consumable): +5 s on every loop of one heist.
- Hot Tip (R19, intel): one extra diamond next to the safe.
- Quick Hands (R20, perk): snatch and rescue reach +50%.
- Ghost Whisperer (R21, perk): guards never hear your echoes sprint.
- Inside Man (R22, intel): the door nearest the spawn starts wedged.
- Residual Copy (R23, echo tech): end a loop holding a key or keycard and a copy waits at
  your spawn next loop.
- Bent Cop (R24, intel): police 8 s slower.
- Thermal Drill (R26): hold E at a safe 12 s to open it without the lock-pick; loud every
  second.
- Silver Tongue (R27, perk): the fence takes 5% less.
- Removed (didn't fit or did nothing): Echo Swap, Stasis Field, Chrono Scrubber, Splice
  Point (need new inputs and break replay), Alternate Entry (Inside Man covers it), and
  the data-only cosmetics Tailored Suit, Matte Mask, Echo Tint, Lounge Decor, Trophy Case
  (the wardrobe covers them). Catalog: 74 items, 47 working -> 64 items, all working.

### Training heist clocks (levels.gd)
No sprinting with the bag and the stamina bar make every getaway slower, so the hand-made
heists got longer clocks (loop / police, was -> now): H1 40 / 19 -> 46 / 24 s; H2 50 / 24 ->
72 / 32 s; H3 45 / 21.5 -> 56 / 31 s (and its night guard sees 3.5 tiles, was 4: the hall
crossing is walkable now that running is heard); H4 64 / 11 -> 70 / 12 s. Police left at
the reference escape: 4.3-5.3 / 6.4 / 4.7 / 4.4 s (tests/playtest/slack.gd).

### Onboarding (levels.gd, onboarding.gd) [LEVELGEN.md]
- Training heist 1 is a guided echo tutorial: stand on the plate; "that was you"; turn
  the mirror; walk through the door your echoes hold (`Onboarding.tutorial_beat`).
  Its twin palm scanner was removed (taught in heist 2's dealt cousins via coach card).
- Training heist 4 was overloaded: its dead-man plate, door and crate are gone; the
  secret door stays as the par route.
- One-time coach cards for every device, guard type, gadget and the sprint / echo rules,
  shown the first time each appears in a briefing (`Onboarding.new_cards`,
  `Progression.coach_seen`). `Onboarding.untaught()` must be empty for every dealt job.

### Idle loops (game.gd)
- A loop where nobody did anything (no action, never 1.5 tiles from the spawn) is flagged
  (`game.idle_loop`): the rewind says "Loop 2 did nothing. Press Backspace in the briefing to
  undo it" instead of silently burning it. Recordings are unchanged (lockstep and echo
  order stay exactly as before); undo is the existing net command.
- Otherwise the rewind says what was kept: "Loop 1 saved as Echo A1".

### Echo task variety (levelgen.gd) [DEVICES.md #11]
- New gate: shuttle switches (two timer switches 4-9 tiles apart that only work in turn:
  someone keeps pacing). A moving echo task.
- At most half a job's gates (rounded up) are plate-standing; the rest become shuttle,
  relay or twin gates. Casing jobs include a lesson gate (relay or shuttle) and always a
  sleepy patrol. Duos get shuttle switches instead of the keypad fallback.

### Fail feedback (level.gd, onboarding.gd)
- `game.fail_info` = `Onboarding.fail_info(level.last_catch)`: cause, title, one line of
  advice per cause (laser, camera, each guard type, police, theft alarm, out of time /
  loops, an echo caught replaying), and the culprit's position for "show on map".
