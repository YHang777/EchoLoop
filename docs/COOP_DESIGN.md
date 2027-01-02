# Take It Back: co-op interaction design (2–4 players)

Status: design proposal; Phase 1 and the Phase 2 items below are built. It builds on the real systems in
`level.gd` (channels, plates/buttons/levers/doors/lasers, guards on a fixed timetable, cameras,
items, cuff/free/shove/snatch), `game.gd` (recordings, `sim_tick`, `_apply`, `world_hash`) and
`net.gd` (2-player lockstep, `DELAY` 4). Item numbers (#33 etc.) refer to `docs/PROGRESSION.md`.

### Phase 2 status (built)

What shipped, and where it differs from the proposal below:

- **F-GUARD** (`level.gd _update_guard`): PATROL -> SUSPICIOUS (0.6 s, turns to the sound) ->
  INVESTIGATE (BFS on the static grid, fixed neighbour order, max 18 steps) -> LOOK (2.5 s, head
  and flashlight sweep) -> RETURN (same route back) -> PATROL. The guard's `clock` only runs in
  PATROL, so the timetable is a pure function of it. Guards with no new keys keep `clock == tick`
  (the old timetable). Smart guards (`"smart": true`, the default for `"post"` guards) hear
  noises (items landing, a dropped crate) and **sprinting** within `"hear"` tiles (default 5);
  walking is silent. Ghost Bait (19) is built in: half-seen (>= 50 %) then lost -> investigate.
  **Radio:** a smart guard who cuffs someone, or spots a cuffed crewmate, radios in (1.7 s
  standing still): the police start, or arrive 4 s sooner (but not under 1 s). All guard
  fields, noises and radio reports are in `hash_into`.
- **Small Talk (18)**: a `talk` cell is a wall hatch / counter. Hold E within 1.4 tiles, facing
  the guard, with him within 4.5 tiles of the hatch: he turns to it, ignores the talker, and
  stops listening for footsteps. Patience is per loop (`"patience"` s, default 12); a shove
  breaks the talk. Ghost talkers work exactly like live ones.
- **Two-Person Carry (4)**: `crate` cells (`{"type":"crate","value":800}`). Two crew holding E
  on opposite sides (negative dot product about the crate) lift it; it rides at the midpoint,
  both move at x0.7 and can't sprint, and it **blocks sight** like a wall. It drops (a noise)
  if either lets go, is shoved, cuffed, or they drift outside 0.5-2.3 tiles apart. There is no
  rigid-bar clamp and no solo drag (kept simple and deterministic). Carried onto an exit, it
  banks its value. **Decision: a crate never weighs down plates.** Plates stay "a body
  stands here", so a crate can't replace a crewmate and the counting puzzles keep their
  answer; this is tested.
- **Ping kinds** (F-TABLET): no new bits. The kind rides in the keypad digit field on a PING
  frame (codes 11 danger, 12 wait; 0 is "go here"), so the frame layout is unchanged and ghosts
  replay the kind for free. Tap Q / Y = go here; hold = a wheel (up go, right danger, left wait,
  centre cancels) aimed with the mouse or right stick.
- **Seeded variation** (F-SEED): a level's `"variants"` lists vault cells and alternative guard
  and camera lists; the attempt seed picks one of each (`Level._apply_variants`). Every
  variant of every heist is bot-tested with the reference plans.
- Content: Heist 4's spring-lever stand-in is now a Small Talk hatch with a posted guard, plus
  an $800 crate in the vault; Heist 3's night guard is a smart guard.

### Co-op interaction pass (2026-12, built)

More player-to-player moments without changing the core heist or the loop. An **echo always
counts as the second person**: a recorded run standing or acting at the right spot and time
does the job, so a solo crew does all of it with its own echoes.

1. **Two-person actions.**
   - **Boost ledge** (`{"type": "ledge", "to": [x, y]}`): a waist-high wall (solid for people
     and items, never for sight). One crouches at its foot (hold E, facing it), the other
     presses E and vaults over (a 0.5 s arc). From the high side anyone hops down alone. Gold
     and the money bag don't go up (as the vent). Dealt as the `ledge_lever` gate from Pro up
     (registry odds 0.6 / 0.5 / 0.5): a control room's doorway is bricked up to the waist, the
     lever inside opens the gate; the solver plays it as the vent (`solve_vent`).
   - **Heavy crate** (Two-Person Carry, above) and **twin keys** (dual keys, 0.5 s window) are
     unchanged; tests now prove both work with your own echo as the partner.
   - Prompts: "Crouch for a boost (hold)", "Vault over off B's back", "Hop down"; the touch
     Use button names the action (Boost, Vault, Lift, Turn); coach card "Boost ledge".
2. **Rescue a caught teammate** (co-op only: `Level.coop_rescue()`, crew of 2+). A guard,
   camera or laser that catches a *live* player cuffs them where they stand, quietly: no
   alarm, and the guard holding them doesn't radio it in. They wait on a 7 s clock
   (`CUFF_HOLD_S`). A crewmate or an echo holding Use within reach for 1.5 s
   (`RESCUE_TICKS`) frees them; letting go starts it over. If the clock runs out, or every
   live player is caught at once, the loop is lost (`step()` returns the catch; the fail card
   says "Nobody came in time" / "The whole crew got caught"). Another guard who spots the
   cuffed body still radios it in (police on the way). Echo catches and solo keep the old
   rule (cuffed, the police called, one press frees). Shown: the cuffed pose, a floor ring
   (red: the clock running down; green: the rescue filling), a HUD marker with an edge arrow
   over every caught crewmate ("Free B  9 s  · 12 m") and the time left on your own cuffed
   panel. Coach card "Rescue" in crews of 2+.
3. **Pass and throw** (the F-GIVE hand-off and the throw were already sim; this pass makes
   them readable). E with an item hands it to the crewmate in front of you (Pass on the
   touch button); F throws it 12 m in an arc. While you carry something, a faint dotted arc
   shows where it would come down: `Level.throw_path` steps the sim's own flight (read only,
   no trig: the facing vector times the speed), so the preview lands exactly where the item
   will; it turns mint with "B catches" when a crewmate or an echo stands in its way. A
   landing is a noise (noise ring): curious guards within their "hear" range come to look.
   Echoes replay their throws, so a past run can throw you the key. Coach card "Pass and
   throw" in crews of 2+.
4. **Echo combos** (`scripts/combos.gd`, sim). A live player and an echo pulling off a
   timed move together: Echo boost (vault/climb off your echo's back), In sync (twin keys
   turned with your echo inside the window), Echo catch (you catch your echo's throw), Echo
   hand-off, Heavy lifting (the crate with your echo), Echo rescue (your echo frees you),
   Held for you (you walk through a door only your echo's plate holds open) and Slipped
   past (you pass within 3 tiles of a guard your echo is chatting up, or lured off with a
   throw) and Cat-sitter (you walk within 4 tiles of a Night Cat while it chases your echo's
   laser dot; docs/GADGETS.md "Night Cat and Laser Pointer": a crewmate's newer dot also
   takes the cat over from you, and a dot draws a cat off a cuffed crewmate). Each moment counts once a loop (kind + player + subject) into `Level.combos`,
   which the world hash folds in, so online every PC agrees. A combo plays a bright sting
   and cheer, pops an "ECHO COMBO" toast on the HUD and a burst of gold and mint stars with
   a bouncy label in 3D. The winning loop's combos pay +5 % of the take each (at most 6:
   +30 %, "Echo Combos" on the payout); the win card says the heist's count; a new trophy
   "In Sync" for 3 in one heist (save: `combo_best`, `combo_total`).

### Sharper guards (2026-12, built)

Three reactions to what the crew does during a loop (`scripts/guards/guard_smarts.gd`, sim,
protocol 10). Every loop still starts with the same patrols, so echoes keep working; the
reactions only follow from this loop's events. On in dealt jobs from Pro up (`Level.sharp`,
or a level's own `"sharp"`); Casing, the training heists and the web demo keep the plain guards.
Details and tuning: docs/GADGETS.md "Sharper guards".

1. **Notice evidence.** A smart guard (not the Lamp Drone or the guard pup) who sees, in his
   own cone and range, a door left open that was shut at the start of the loop (a key door, a
   solved keypad / vault / dual-key door, a lever door; never a plate someone holds), an empty
   display or safe, or a darted / gooed colleague: a 0.9 s "Huh?" with a line ("Who left
   this open?", "The case is empty!", "Hey! Wake up!"), an amber "?" mark on it (3D, tablet),
   he walks up to it, looks round, wakes a colleague, and the alert goes up a step (0-3:
   suspicion fills 20 % faster per step). The Radio Chief radios it in: two steps, and his
   crew comes to look. Once a loop per piece. **Doors shut by hand:** [use] by an open key
   door, keypad door or lever door (facing it, not in it) pulls it shut; [use] again opens
   it (no key or code again). Touch button: Close / Open.
2. **Search as a team.** A guard who cuffs someone, or goes to look where he nearly saw
   someone (a forgiven spot, Ghost Bait), shouts. Up to two smart guards within 8 tiles who
   can hear join, picked by distance to the spot then guard order: the nearer sweeps (a BFS
   route over two far points round the spot, a look round at each), the other holds the
   nearest doorway or exit by the spot for 6 s ("I'll cover the door!"). Then they go back.
3. **Guard the cuffed** (co-op). The guard who cuffs a crewmate stands within 2 tiles of them
   for 5 of the 7 s, facing them and scanning both ways: a walk-up in his sight is a second
   catch. A lure, a thrown item (even a plain guard on watch goes to look), a dart, smoke or
   an echo's noise frees the way.

Tone: cute-but-modern. A competent crew with soft round characters, clean UI, dry humour in props
and signs, never in the controls.

---

## A. Design pillars

| Pillar | What it means in Take It Back | Test question for any new mechanic |
|---|---|---|
| **1. Bodies are the currency** | Every lock costs "hands at the same moment". Live players and ghosts both pay. The heist is a budget of bodies over time. | Does it need ≥ 2 bodies at once, or ≥ 2 bodies in a tight timing relation? |
| **2. Asymmetric information** | One player *knows*, another *acts* (Keep Talking, We Were Here). Information is shown only on the screen of the actor standing at the source. | Would this be trivial if one person could see everything? |
| **3. Talk or die** | Callouts are the fun: "3… 2… NOW", "4-7-1-9", "he's turning!". Give every mechanic a natural sentence. Pings and a ping wheel cover players without voice. | What will players shout? |
| **4. Physical cooperation** | Boosting, lifting, carrying together, handing things over (It Takes Two, PICO PARK). Bodies touching bodies. | Is there a moment where two characters visibly work as one? |
| **5. Ghosts are crew, not replays** | A ghost is the most reliable teammate (perfect timing) and the least flexible one (can't adapt). The best combos use both properties: "sync with your past self", "relieve your ghost", "your ghost is the bait". | What does a ghost do with this, and what breaks when the world differs? |
| **6. Trust and betrayal-lite** | Shove, snatch, the personal cut. Players can grief a little, and the game makes it funny instead of fatal (cuffs are rescuable, undo exists). | Is the worst-case outcome a laugh, not a quit? |
| **7. Comedic failure** | Failure is loud and readable: a ghost dropping its half of the painting, a guard turning mid-sentence, the wheel spinning back. The "blame cam" shows who changed what. | Does failure produce a story? |
| **8. Discover, don't read** | No instructional text in the world. Cause and effect are shown with cables, lamps, icons and sound (section F). | Could a new player work it out by looking and listening? |

---

## B. Catalog of interactions (24)

### B.0 Shared foundations (built once, used by many entries)

| Id | Foundation | Mechanics | Size |
|---|---|---|---|
| **F-HOLD** | New input bit 22 `USE_HELD` (E held this tick). `INTERACT` stays the press edge. Holds replay exactly in ghosts. | `actor.gd` consts + `encode_axes`, `game.gd _read_input` | S |
| **F-GIVE** | E with an item while facing an empty-handed, un-cuffed crewmate within 40 px gives it (checked before drop in `Level.interact`). Ghosts give at their recorded tick; if nobody is in reach the ghost **fumbles** (drops it). | `level.gd interact/interact_preview` | S |
| **F-LATCH / F-AND** | Legend `"latch": true` keeps a channel on once it has been on. A door's `"ch"` may be an array: open only when all are on. | `level.gd _update_world` | S |
| **F-CREW** | Any legend entry, guard or camera may carry `"crew": [min, max]`. It is filtered out at `load_level` when the attempt's crew size is outside it. Counted mechanisms take `"hands": {"1":2,"2":2,"3":2,"4":3}`. | `level.gd load_level`, `levels.gd` | S |
| **F-SEED** | `level.seed` (int) set by the host with the `level`/`start` command and kept for the whole attempt. Every random-looking value is the pure function `Level.h3(seed, id, k)`. There is no RNG state across ticks. | `level.gd`, `net.gd` command arg, `game.gd` | S |
| **F-DIGIT** | Bits 23–26: keypad digit this tick (0 = none, 1–10 = digits 0–9, 15 = clear). Set by the local keypad overlay, like `CRACK` is set by the lock-pick UI. | `actor.gd`, `game.gd`, `hud.gd` | M |
| **F-VIEW** | Per-viewer rendering: `Heist3D.visible_to(view_actor, info_id)`. Secrets (codes, patterns, camera feeds) are drawn only on the screen whose actor meets a **sim** condition (standing at the source). The sim itself never branches on what a player can see. | `heist3d.gd`, `hud.gd`, `player_view.gd` | M |
| **F-GUARD** | Each guard gets its own `clock` (ticks of patrol time) instead of the global `tick`. The clock pauses while the guard is **TALKING** or **INVESTIGATING**, so the timetable stays a pure function of the clock. Investigate = BFS on the static grid to the target cell, wait, return the same way. | `level.gd _update_guard` | L |
| **F-DONE** | `END` (bit 20) becomes a "done" toggle per live player (see C.4). | `game.gd sim_tick` | S |
| **F-TABLET** | Bit 27: tablet raised (walk ×0.5, no interact). Bits 28–29: ping kind (here / wait / go / danger). | `actor.gd`, `game.gd`, `hud.gd` | S |

Free input bits after this: 30–31. All new sim state must go into `world_hash()`.

### B.1 Physical co-op

**1. Leg-Up (vent boost)**: legend `V` = `{"type":"vent","to":[x,y]}`, `_` = `{"type":"crawl"}`
- *Mechanics:* a vent mouth sits high in a wall cell. The **booster** stands on the floor cell in front of it and holds `USE_HELD` while facing it (brace pose). A second actor within 1 tile presses E within the brace: they climb in over 30 ticks and appear on the crawl cell `to`. Crawl tiles: walk ×0.6, nothing carried except light items (gem, key), invisible to guards and cameras. Leaving at the far mouth is a free drop. You can't climb in without a booster.
- *Crew:* 2.
- *Ghosts:* a ghost booster braces at its recorded tick, so you can be **your own ladder**: loop 1 you brace at t = 4 s, loop 2 you climb on your own ghost. If you arrive late, the ghost has already moved on. A ghost climber with no booster under it bonks the wall and walks its path on the wrong side ("paradox: stuck outside").
- *Fun:* a classic co-op beat. The booster is left behind, which forces the split.
- *Size:* M. `level.gd` (vent/crawl, climb state), `actor.gd` (crawl flag), `heist3d.gd` (grille, crawl tube, climb anim), `cute.gd` (brace pose).

**2. Two-Hand Shutter**: `H` = `{"type":"shutter","ch":n,"handles":2}` (2 handle cells beside a heavy door)
- *Mechanics:* the shutter opens 1 tile-height per second while **≥ 2 handle cells** have an actor holding `USE_HELD`. On release it falls at 3× speed. Passable while lift ≥ 0.7. It closes on nobody (same rule as doors), but it **cuffs** anyone carrying loot under it when it drops (alarm).
- *Crew:* 2 lifting + 1 runner (3).
- *Ghosts:* ghost lifters hold at their recorded ticks; a live runner must dash through in that window. A live player who releases early drops it on their partner's ghost. Classic "who let go?".
- *Fun:* a tense held moment with a countdown everyone can see.
- *Size:* M. `level.gd`, `heist3d.gd`, `sfx.gd` (strain, slam).

**3. Vault Wheel** (counted hands): `O` = `{"type":"wheel_hub","ch":n,"spin_s":5,"hands":{...}}`, `w` = spoke stand cells
- *Mechanics:* progress rises at 1/`spin_s` per second while the number of actors holding `USE_HELD` on spoke cells is ≥ `hands(crew)`. It decays at the same rate when below. At 100 % the channel latches. Extra hands beyond the requirement give +25 % speed each.
- *Crew:* `hands` (2 to 3) + whoever else must be busy at that moment.
- *Ghosts:* ghosts hold spokes perfectly. The wheel is the natural place for "add one more hand every loop". If a ghost's earlier job slips (the door it walked through is shut), it never reaches its spoke and the wheel spins back. Very readable failure.
- *Fun:* everyone piles on; the needle and the creak sell it.
- *Size:* M. `level.gd`, `heist3d.gd` (wheel mesh rotation from progress), `sfx.gd`.

**4. Two-Person Carry** (heavy loot): `P` = `{"type":"heavy","item":"pallet","value":800}`
- *Mechanics:* a heavy item has two grip points. One actor who presses E can only drag it (×0.25 speed, and loud: guards in 4 tiles hear it). With 2 grips held (`USE_HELD`) it lifts: the item sits at the midpoint, both carriers move at ×0.7, and each carrier's movement is clamped so they stay 0.8–1.6 tiles apart (a rigid bar). If one lets go or is shoved, it drops (loud). Carriers can't sprint. A carried crate or painting also **blocks guard/camera sight** like a wall cell (a moving cover).
- *Crew:* 2.
- *Ghosts:* carry with your own ghost: it holds its grip along its old path, so you must follow its route exactly or the item rips out of its hands. A ghost carrying is also a moving shield for live players walking behind it.
- *Fun:* Overcooked-style couch chaos; bumping into door frames together.
- *Size:* L. `level.gd` (two-carrier item, coupled movement in `step` after `apply_move`), `actor.gd`, `heist3d.gd`, `cute.gd` (carry pose), `game.gd world_hash`.

**5. Window Pass / Human Chain**: `|` = `{"type":"window"}` (barred window)
- *Mechanics:* blocks actors **and** thrown items (bars), but F-GIVE works across it (reach 1.3 tiles). Laser rooms with a "no-entry" floor (`{"type":"laser_floor"}`) let you stand at the edges only, so loot crosses the room hand to hand.
- *Crew:* 2+ (chain length = number of gaps + 1).
- *Ghosts:* a ghost receiver reaches out at its recorded tick. If the loot arrives late, the ghost catches nothing and walks on empty-handed. Chains of your own ghosts across loops are the "bucket brigade through time".
- *Fun:* simple, social, timing-sensitive.
- *Size:* S. `level.gd` (blocks_actor/blocks_item + give range), `heist3d.gd` (bars).

**6. Counterweight Bridge**: `T` = `{"type":"counterweight","bridge":"b"}`, `b` = bridge cells over `~`
- *Mechanics:* bridge tiles over a chasm extend while **weight on the counterweight plate ≥ weight on the bridge**. Weight per actor = 1 + the item's weight (gold 0.45, money bag 0.25, pallet 1.0). It retracts 1 tile per 0.5 s when unbalanced, and anyone on a retracted tile is "stuck" (cuffed by the fall net, alarm).
- *Crew:* 2 (2–3 when the loot crosses).
- *Ghosts:* ghosts are weight. A loaded live carrier needs 2 bodies on the counterweight: often your two ghosts.
- *Fun:* the loot carrier is literally the heaviest person on the team; "who has to stand on the scale?".
- *Size:* M. `level.gd` (sum weights per tick), `heist3d.gd`.

**7. Anchor Rope**: `a` = `{"type":"anchor","span":3}`
- *Mechanics:* an anchor point on one side of a chasm. While someone holds `USE_HELD` at it, the 3 chasm tiles in front of it are walkable at ×0.5 (rope walk, no sprint). If the holder lets go mid-crossing, the walker falls (cuffed, alarm).
- *Crew:* 2.
- *Ghosts:* your ghost anchors you; a shove on the anchor ghost drops whoever is on the rope (funny betrayal).
- *Fun:* trust fall.
- *Size:* S. `level.gd` (tile walkability depends on anchor hold), `heist3d.gd`.

**8. Laundry Cart**: `u` = `{"type":"cart"}`
- *Mechanics:* E on an empty cart = hop in (hidden: guards and cameras ignore you, can't act). A second actor holding `USE_HELD` behind it pushes (×0.8). Guards ignore carts on their "service" route but investigate a cart that is moving outside it. E again = hop out.
- *Crew:* 2.
- *Ghosts:* a ghost pushes its cart along its old path. If you hop in, **you are chauffeured by your past self**. If you skip the cart in loop 2, the ghost pushes an empty cart, which is a free decoy.
- *Fun:* comedy and stealth in one.
- *Size:* M. `level.gd` (cart item with occupant), `actor.gd` (hidden flag), `heist3d.gd`, `cute.gd`.

### B.2 Asymmetric information

**9. Keypad + Monitor (split code)**: `k` = `{"type":"keypad","code":"vault","ch":n,"len":4,"strikes":2}`, `M` = `{"type":"monitor","code":"vault","digits":[0,1]}`, `N` = `{"type":"note","code":"vault","digits":[2,3]}`
- *Mechanics:* the code is `h3(seed, "vault", i) % 10` per digit. It is fixed for the attempt and rerolled on restart. Digits are drawn (F-VIEW) only for an actor within 1.2 tiles of the monitor or note who is looking at it. E at the keypad opens a local overlay. Digits go into the sim with F-DIGIT. After `len` digits the sim checks: right = channel on (latch), wrong = strike, 2 strikes = alarm (police called). Optional `"rotate_s": 15`: the code changes every 15 s of loop time, so it must be called out live.
- *Crew:* 2 (reader + typist), or 3 with the code split over two rooms.
- *Ghosts:* a ghost re-enters the same digits at the same ticks. Because the code is fixed per attempt (and rotation is tied to loop time), **the ghost is always right**. Once solved, a code is part of the plan forever. If you restart, the seed changes and old knowledge is worthless.
- *Fun:* the purest "talk me through it". With rotation, it's a real-time calling game.
- *Size:* M. `level.gd`, `game.gd` (overlay → bits), `hud.gd` (keypad UI), `heist3d.gd` (screens/notes via F-VIEW).

**10. Laser Caller**: `z` = `{"type":"laser_grid","group":"g1","phases":4,"phase_s":1.5}`, plus a monitor `m` of the same group
- *Mechanics:* a grid of laser cells cycles through 4 seeded patterns. To someone inside the grid, the beams are barely visible (thin shimmer that is only drawn within 1.5 tiles). The person at the monitor sees the whole grid as a top-down pattern plus "next pattern in 0.8 s".
- *Crew:* 2.
- *Ghosts:* a ghost that walked through safely walks through safely again (patterns depend on the tick). A ghost is a living demonstration of a safe path: follow your ghost.
- *Fun:* Keep Talking-style guidance under pressure.
- *Size:* M. `level.gd` (laser active = f(tick, seed)), `heist3d.gd`, `hud.gd`.

**11. Split-Combo Dial Safe**: `D` = `{"type":"dial_safe","info":["i1","i2"]}`, info posts `i1`/`i2`
- *Mechanics:* a replacement for the lock-pick on some safes. The dial is **sim state**: while at the dial, strafe input turns it (±1 notch per 4 ticks at full stick) and E clicks a number in. Combination: 4 numbers 0–39 from the seed. Info post `i1` shows numbers 1 and 3 to whoever stands there; `i2` shows 2 and 4. The cracker sees no marks on the dial and only feels a "thunk" (sound and rumble) near the right notch. Two wrong clicks = reset. Three resets = alarm.
- *Crew:* 3 at full difficulty (cracker + 2 readers); 2 if one reader runs between posts.
- *Ghosts:* a ghost cracker turns the same notches and succeeds, as long as it is at the dial at the right time. The readers' information was only needed once.
- *Fun:* a "different dial per player" set-up. Every player holds a piece.
- *Size:* M. `level.gd`, `game.gd`, `hud.gd` (dial UI), `heist3d.gd`, `lockpick.gd` stays for other safes.

**12. Camera Room (eyes and loop)**: `E` = `{"type":"camera_desk","cams":[0,1,2]}`
- *Mechanics:* whoever stands at the desk gets a camera-feed overlay (F-VIEW; rendered from each camera's pose) and sees guards through walls within the feeds. E cycles the feeds. `USE_HELD` for 1 s on a feed **loops** that camera for 8 s (its `on = false`, the same state as its channel). One loop per camera per loop. Fog of war (D.1) is revealed in every cone the desk watches.
- *Crew:* 2 (eyes + hands).
- *Ghosts:* a ghost at the desk does not watch anything (no human), but its recorded camera loops replay, so camera loops become fixed in the plan.
- *Fun:* the Monaco "hacker" fantasy, played as a role.
- *Size:* M. `level.gd`, `heist3d.gd` (extra SubViewport, low-res, 10 Hz), `hud.gd`.

**13. Uniform (disguise)**: `U` = item `{"kind":"uniform","weight":0}`
- *Mechanics:* E to put it on (it occupies your hands slot: you can't carry). Guards fill suspicion at ×0.2 on you, and cameras ignore you, unless you are sprinting, carrying (impossible), or within 2 tiles of the vault. One per level. Shove knocks it off (it drops).
- *Crew:* 1 wearer + others who need a guide or a talker.
- *Ghosts:* a ghost wearing the uniform keeps the disguise. If loop 2's live player grabs the uniform first, **your ghost walks into the guard naked** (cuffed, paradox). Great accidental comedy.
- *Fun:* asymmetric role, "you're the inside man".
- *Size:* M. `level.gd _detect`, `cute.gd` (outfit), `heist3d.gd`.

### B.3 Simultaneous actions

**14. Dual Key Console**: `y` = `{"type":"dualkey","ch":n,"window":0.5}` (two or more `y` cells, ≥ 8 tiles apart)
- *Mechanics:* each slot stores `last_turn_tick`. When every slot of the group has a turn within `window` seconds (30 ticks) of each other, the channel latches. This is order-independent (ghost/live processing order doesn't matter). Each slot glows for the window after a turn, so you can see your partner's half.
- *Crew:* 2 (3–4 slot variants for bigger crews via F-CREW).
- *Ghosts:* **sync with your past self**: the ghost turns at its recorded tick; you watch its slot light up and hit yours within 0.5 s. Solo play turns this into a rhythm game with yourself.
- *Fun:* "3, 2, 1, TURN": the most-shouted line in the game.
- *Size:* S. `level.gd`, `heist3d.gd`, `sfx.gd`.

**15. Vault Rhythm (time-lock drum)**: `t` = `{"type":"beat_pad","group":"r1","order":k}` + `{"type":"metronome","bpm":80}`
- *Mechanics:* a seeded sequence of beats (every 0.75 s). Each pad must be pressed on *its* beats (±6 ticks); the drum shows the sequence as lamps. A miss resets the bar. Completing 2 bars latches the channel. Pads are ≥ 5 tiles apart.
- *Crew:* one per pad (2–4 pads via F-CREW).
- *Ghosts:* ghosts are perfect metronomes. Record pad 1 in loop 1, add pad 2 in loop 2; it is Rock Band with your past selves. A live player who is off-beat breaks the ghost's bar.
- *Fun:* music plus co-op; satisfying when it lands.
- *Size:* M. `level.gd`, `heist3d.gd`, `sfx.gd` (the beat is the music stem).

**16. Dead-Man's Plate (swap)**: `!` = `{"type":"deadman","ch":n,"grace":0.2}`
- *Mechanics:* a pressure plate that **triggers the alarm** if, once occupied, it is empty for more than `grace` seconds. To leave, someone must step on within 12 ticks. It can guard a pedestal (Indiana Jones idol swap) or a door that must stay powered.
- *Crew:* 2 (in a rotation).
- *Ghosts:* **relieve your ghost**: your ghost from loop 1 leaves the plate at t = 31 s; you must be on it by t = 31.2 s. Missing it is an instant, very readable paradox.
- *Fun:* precise and tense; it creates hand-offs.
- *Size:* S. `level.gd`.

### B.4 Distraction and decoys (need F-GUARD)

**17. Desk Phone Lure**: `p` = `{"type":"phone","rings":"p2"}`, `p2` = ringing phone
- *Mechanics:* E at a phone rings its partner phone for 4 s. Guards within 6 tiles (path length) of the ringing phone switch to INVESTIGATE: walk to it, wait 3 s, walk back, then resume their clock. Cooldown 10 s per phone.
- *Crew:* 2 (caller + sneaker).
- *Ghosts:* a ghost dials at the same tick every loop, so the distraction becomes a **scheduled event**. If live players change the guard's position (talking to him earlier), the ghost's call may pull him the *wrong* way.
- *Fun:* "call him NOW".
- *Size:* M (on top of F-GUARD L). `level.gd`, `heist3d.gd`, `sfx.gd`.

**18. Small Talk**: `n` = `{"type":"talk","guard":i}` (a desk or counter cell next to a posted guard)
- *Mechanics:* standing on `n` and holding `USE_HELD` while facing the guard puts him in TALKING: he turns to face the talker, his clock pauses, and he fills no suspicion on the talker. Max 12 s per loop per guard, then he gets bored and returns (`"patience"`). The talker can't do anything else.
- *Crew:* 1 talker + the rest.
- *Ghosts:* **a ghost holding the guard's attention** is the signature combo. The live crew works behind the guard's back while your past self chats. If a live player bumps into the talking ghost (shove), the guard turns round.
- *Fun:* social, silly (speech bubbles with icons: weather, football, cats).
- *Size:* M (on F-GUARD). `level.gd`, `cute.gd` (talk anim), `heist3d.gd`.

**19. Ghost Bait**: no new tile; a rule for guards.
- *Mechanics:* when a guard's suspicion on someone passes 50 % and that actor then breaks line of sight, the guard INVESTIGATES the last-seen cell (walk, look around 2 s, return). Cuffing still needs 100 %.
- *Crew:* 1 bait + others.
- *Ghosts:* deliberately "get half-seen" in loop 1 and duck away; in every later loop your ghost repeats the exact tease and pulls the guard off his post. If the live crew changes the guard's path, the bait ghost might be caught for real (rescue it).
- *Fun:* using yourself as a lure is the heist-movie trick.
- *Size:* M (on F-GUARD). `level.gd _detect/_update_guard`.

### B.5 Tools that need two

**20. Thermal Drill**: item `R` = `{"kind":"drill","weight":0.3}`; plants on a `V`-style vault door
- *Mechanics:* E plants it on a drill point. Progress takes 15 s. Every 4 s it **overheats** (lamp turns red) and stops until someone presses E on the coolant valve `o` (2 tiles away) within 1.5 s, otherwise it jams (10 s restart). Drill noise: guards within 6 tiles INVESTIGATE.
- *Crew:* 2 (cooler + whoever handles the guard), 3 with a noisy guard.
- *Ghosts:* a ghost plants and cools on schedule. The drill becomes a background process that "just runs" in later loops, but if the ghost's cooling taps drift by one tick because it was shoved, it jams.
- *Fun:* a Payday-style "defend the drill" in miniature.
- *Size:* M. `level.gd`, `heist3d.gd`, `sfx.gd`.

**21. Hacking Relay**: `H` = `{"type":"uplink","nodes":"r"}`, `r` = relay nodes
- *Mechanics:* E at the uplink sends a packet along a fixed wire path at 2 tiles/s (visible as a light pulse). Each relay node `r` on the path must have an actor within 1 tile **when the packet reaches it**, or the packet is lost. Delivery opens the channel (latch). Nodes are in risky spots (camera cones, guard paths).
- *Crew:* nodes + 1 (2–4 via F-CREW).
- *Ghosts:* ghosts are ideal relays (they stand still on time). Each loop you add one node.
- *Fun:* a visible relay race; everyone watches the pulse.
- *Size:* M. `level.gd`, `heist3d.gd`.

### B.6 Rescue and risk

**22. Carry and Cut (cuffed teammates)**: changes the current cuff rules
- *Mechanics:* freeing becomes a 1.5 s `USE_HELD` (bolt cutters, interruptible) instead of a single E. Alternatively, E grabs a cuffed crewmate for a **fireman carry** (×0.5 speed, hands full), and E again sets them down. A cuffed **live** player sees the "cuff cam": the guard rota and camera cones become visible to them through walls, so they become the spotter while waiting.
- *Crew:* 2.
- *Ghosts:* a cuffed ghost's recording is paused (current behaviour). Carry it **back onto its plate**, free it, and it resumes from there, displaced. You can "repair" a broken ghost plan by moving the ghost. It is the most Take It Back thing in the list.
- *Fun:* rescue drama; a cuffed player stays useful.
- *Size:* M. `level.gd interact/_cuffed_near`, `actor.gd` (carried flag), `game.gd`, `hud.gd` (cuff cam).

### B.7 Ghost-specific combos

**23. Echo Relay (cross-loop hand-off)**: rules on top of F-GIVE and snatch
- *Mechanics:* formalises giving to and taking from ghosts. A **hand-off marker** (ping kind "here") left by a live player at the moment of a give becomes a glowing ring on the floor in later loops, showing the time ("A1 hands off at 0:31").
- *Crew:* 1 live + ghosts.
- *Ghosts:* loop 1 you carry the loot halfway and stand at P at t = 31 s. Loop 2 you wait at P and receive from your ghost (or snatch), halving the run against the police timer. Chains with 3–4 players make "loot rivers".
- *Fun:* time-travel teamwork that looks impossible to spectators.
- *Size:* S. `level.gd` (give), `heist3d.gd` (rings from recordings' `marks`), `hud.gd`.

### B.8 Competitive spice

**24. Personal Cut and Bag Tags**
- *Mechanics:* every valuable carried through EXIT is credited to the carrier's **player** (ghost deliveries count for their owner). Coins are per player. Small "skim" valuables (watches, `w$`) can be **pocketed** (no hands used, +5 % weight each, max 3) and go 100 % to your personal cut, but they count for nothing in the crew's "clean" bonus. The win card shows MVP, "Most Shoved", "Best Ghost" (most useful replay). The split follows PROGRESSION §1.2: the Personal Cut part uses tags instead of an equal split.
- *Crew:* any.
- *Ghosts:* your ghost earns for you, so planning your ghost to carry the gold is a greedy move.
- *Fun:* light rivalry; snatching from a teammate at the exit becomes a meme, not a grief.
- *Size:* S. `level.gd` (credit), `hud.gd` (win card), save file.

### B.9 Summary

| # | Name | Hands | Ghost hook | Size |
|---|---|---|---|---|
| 1 | Leg-Up vent | 2 | be your own ladder | M |
| 2 | Two-Hand Shutter | 3 | ghosts lift, live runs | M |
| 3 | Vault Wheel | 2–3 + | add a hand per loop | M |
| 4 | Two-Person Carry | 2 | carry with your ghost; moving cover | L |
| 5 | Window Pass / chain | 2+ | brigade through time | S |
| 6 | Counterweight Bridge | 2–3 | ghosts are weight | M |
| 7 | Anchor Rope | 2 | ghost anchor | S |
| 8 | Laundry Cart | 2 | chauffeured by past self | M |
| 9 | Keypad + Monitor | 2–3 | ghost always knows the code | M |
| 10 | Laser Caller | 2 | follow your ghost | M |
| 11 | Split-Combo Dial | 2–3 | ghost cracker | M |
| 12 | Camera Room | 2 | loops become scheduled | M |
| 13 | Uniform | 1+ | steal your ghost's disguise | M |
| 14 | Dual Key Console | 2 | sync with your past self | S |
| 15 | Vault Rhythm | 2–4 | ghost metronomes | M |
| 16 | Dead-Man's Plate | 2 | relieve your ghost | S |
| 17 | Desk Phone Lure | 2 | scheduled distraction | M+ |
| 18 | Small Talk | 1 + rest | ghost holds the guard | M+ |
| 19 | Ghost Bait | 1 + rest | your past self is the lure | M+ |
| 20 | Thermal Drill | 2–3 | background process | M |
| 21 | Hacking Relay | 2–4 | ghost relay nodes | M |
| 22 | Carry and Cut | 2 | carry a broken ghost back | M |
| 23 | Echo Relay | 1 + ghosts | hand-off rings | S |
| 24 | Personal Cut | any | ghost earns for you | S |

---

## C. 4-player support

### C.1 Scaling "more hands than you have"

Let N = live players (1–4). The rule becomes: **peak hands = N + 1** (min 3), so N live players
can never do it in one loop, and 2 loops are always enough with good play (par 2 for N ≥ 2).

| Option | Pros | Cons |
|---|---|---|
| a. Separate levels per crew size | full control | 4× content; Workshop authors won't do it |
| b. Ghost limits (e.g. 4p keeps only 1 ghost per player) | no level changes | feels arbitrary; breaks "your ghost is crew" |
| c. Only make maps longer for 4p | simple | doesn't raise *simultaneous* need; 4 players just split up |
| **d. One map, crew-tagged elements + counted mechanisms (recommended)** | one layout per heist; the designer adds 1–2 `"crew":[3,4]` locks and `hands` tables; testable | needs the F-CREW filter and a 4-bot solution per level |

**Recommendation: d.** The crew size is **locked when an attempt starts** (sent with `start`). Then:
- `"crew": [3,4]` elements appear only for 3–4 players (an extra plate, camera, guard or dual-key slot).
- Counted mechanisms read `hands[N]` (wheel, rhythm pads, relay nodes).
- Solo uses the 2p layout and needs par = peak hands (3 loops), as today.
- Loop length stays at 45–55 s. Bigger maps (D) give 4 players somewhere useful to be.
- A level must declare `peak` per N and the test suite checks it (C.6).

### C.2 Identity, spawns, ghosts

| Player | Colour (`Gfx.PLAYER`) | Shape icon (colour-blind) | Spawn char | Fallback |
|---|---|---|---|---|
| A (host) | blue `#5CA3F2` (existing) | circle | `1` | — |
| B | orange `#F29A4D` (existing) | triangle | `2` | next floor cell east of `1` |
| C | mint `#59D98C` | square | `3` | south of `1` |
| D | magenta `#EB6BBF` | diamond | `4` | south of `2` |

- Ghost tag stays `A1`, `C2`… Ghosts use the player tint plus the echo hologram. Older loops are more transparent (α 0.85 → 0.55).
- **Ghost cap: 12 ghost bodies.** `max_loops = min(def.max_loops, 1 + floor(12 / N))`: 4p = 4 loops (12 ghosts), 3p = 5, 2p = 6 (10), solo = 6. 16 actors is the budget to profile against the `tests/playtest/perf_*` probes. Beyond 8 ghosts, use a cheap LOD (no shadows, a shared material).
- `game.gd` constants `L_SELF`/`L_ARMS` and `views` grow to 4 entries. `heist3d.gd` `counts` and `hud.gd` `["A","B"][local_idx]` become `Net.SEATS[local_idx]`.

### C.3 HUD and tablet
- Top-left **crew strip**: 4 chips (icon, colour, status: carrying / cuffed / done / disconnected).
- The always-on minimap is **removed** and replaced by the **planning tablet** (hold Tab, F-TABLET bit): the fog-of-war map of revealed cells (D.1), ghost paths per player (filter by chip), pings, discovered links (F.5) and intel notes (codes seen, guard rota once read). While it's up you walk at half speed and can't interact.
- **Ping wheel** (hold Q): here / wait / go / danger, in the player's colour, replayed by ghosts.
- The feed and the timeline marks are coloured per player. The timeline shows each ghost's key marks (`marks`) as icons.

### C.4 End-loop votes, lobby, join and leave
- **End loop:** G (pad RB, rebindable) toggles *done* (F-DONE). The loop ends when every **connected, un-cuffed live** player is done, or the timer expires. The HUD shows "2/3 done". Cuffed players are excluded, so they can't block it.
- **Briefing votes** (3–4p): undo, restart and "back to heist select" need a majority (host breaks ties), with a 10 s timeout. Starting the next loop needs everyone ready or the host forcing it after 10 s. Heist choice: host.
- **Lobby:** the host creates a crew (ENet now, Steam lobby later). Joiners get the lowest free seat (B, C, D). Seats show a ready toggle, a ping (ms) and an outfit. The host picks a heist and starts when all are ready.
- **Late join:** only in the lobby or the briefing, never mid-loop. The host sends a snapshot: level index, seed, attempt, locked crew size, loop number, and `recordings` (frames as `PackedInt32Array.to_byte_array().compress(ZSTD)`: about 1–3 KB per recording because inputs repeat). The joiner plays from the next loop. If that raises N above the attempt's lock, the extra player helps but crew-tagged locks don't appear; the briefing offers "restart to rebalance".
- **Disconnect mid-loop:** the host chooses `T` = first tick it hasn't bundled yet and broadcasts `drop(seat, T)` inside the input stream. From `T` that seat's input is `NEUTRAL` for every PC, so all stay identical. Its recording is kept (the ghost stands still after T). At the briefing, the seat is freed. If the host leaves, the session ends (MVP; host migration is not planned for ENet).

### C.5 Lockstep networking
- **Topology:** a star. `create_server(port, 3)`; `multiplayer.server_relay = false`. A 5th connection gets "crew full" and is closed.
- **Inputs:** each client sends `_up(epoch, t, f)` to the host only. The host builds a **bundle** `_down(epoch, t, PackedInt32Array[N])` when it has all N inputs for tick t (its own included) and broadcasts it. Clients simulate only from bundles, so disconnects and ordering are decided at a single point. Use reliable-ordered channels for the MVP. Later: unreliable with the last 8 unacked ticks repeated in each packet.
- **Input delay:** the client→host→client trip is about 1 RTT. In the lobby the host measures the RTT to each seat and sets `DELAY = clamp(ceil(max_rtt_ms / 16.7) + 2, 4, 10)` per attempt (sent with `start`). `MAX_AHEAD` = DELAY + 8. A stall of more than 3 s shows "waiting for C…". After 15 s the host may drop the seat.
- **Bandwidth:** a bundle is about 8 B header + 4 × 4 B = 24 B payload (~60 B with UDP/ENet), so 60 Hz ≈ 3.6 KB/s down per client and ≈ 11 KB/s up for the host with 3 clients. Batching 2 ticks per packet halves the overhead. That's trivial.
- **Desync check:** every 60 ticks every peer sends its `world_hash()` to the host. The host compares all of them and broadcasts the first mismatch with the seat. In debug builds, peers dump a state JSON to `user://desync_<tick>.json` for diffing. `world_hash()` must cover all new state: wheel progress, guard clocks/states, two-carrier items, dual-key ticks, keypad strikes, cart occupants, done flags.
- **Determinism rules:** the order of ghosts + lives stays fixed (ghosts by recording index, then lives by seat). Every new mechanic resolves "simultaneous" checks by stored ticks (order-independent), never by who was processed first. No floats from `Time`, no `randomize()` in the sim (the lock-pick UI keeps its local RNG because only `CRACK` enters the sim).

### C.6 Test strategy
- `tests/run_tests.gd`: generalise `_expect(name, level, n_players, loops, want)` and `bot_inputs(plans, sts)` to 4 plans (both already take arrays). For each level and each N in {1, 2, 4}: **can't win in 1 loop**, **wins in par**, and the F-CREW filter produces the expected element counts. Per mechanic: one "ghost replays it" test and one "world differs → paradox" test.
- Determinism: run the same 4 recordings twice offline and in reversed seat order (where the rules say order doesn't matter), and compare `world_hash()` at every 60 ticks. Bit round-trip test for the new input bits.
- `tests/net_test.gd`: add `-- host 4` and `-- join` (seat auto). A `tests/net4.ps1` launcher starts 4 headless copies. They all must finish with the offline hash. Variants: `--quit-at 600` on seat C (disconnect handling), and `--fake-lag 120` (debug delay in `Net`) to exercise `DELAY` and stalls.

---

## D. Level design guidance

### D.1 Fog of war, tablet, bigger maps, variation
- **Fog** is visual only and is not part of the sim, so there's no determinism risk. At 10 Hz, every cell within 7 tiles of any live player **or ghost** with a clear line (`_clear_line`) is marked seen. The seen set persists across loops for the whole attempt and is shared by the crew. Undo keeps it, and a restart clears it. Ghosts scout for you: a ghost's walk keeps re-revealing its route.
- **Scouting is a loop job:** the first loop is often "split up, look, ping, read the code".
- **Maps:** 48×30 to 64×40, 3–5 wings, with a 15–25 s walk from spawn to vault. The loop length stays at 45–55 s, so the crew can't cover everything: they must divide.
- **Seeded variation** (F-SEED, deterministic within an attempt, new on restart): codes, laser patterns, guard `offset`, which of 2–3 `"variant"` cells holds the safe, key or hidden latch.
- **Smarter guards:** F-GUARD (talk, investigate, noise), guard posts with `"post"` + `"face"`, and 4p-only extra guards via F-CREW.
- **Guidance:** each wing should have one physical, one information and one timing element. Put the "information" and the "hands" for the same lock in different wings, so the crew must split and talk. Every peak moment should be readable from one spot (the wheel room) so the crew sees the payoff.

### D.2 Sample heist: "The Harbour Exchange" (52×30)

```gdscript
{
	"name": "The Harbour Exchange",
	"hint": "Intel: the vault is on a two-man rule. The night guard is chatty. Someone in Security writes everything down.",
	"goal": "Get the $ LOOT out through an EXIT",
	"theme": "bank",
	"loop_seconds": 55, "police_seconds": 25, "max_loops": 6, "par": 2, "par_solo": 3,
	"peak": {"1": 3, "2": 3, "3": 4, "4": 5},
	"map": [
		"####################################################",
		"#...........##.............##......................#",
		"#...........##...M.........##..N...................#",
		"#..1.2......V_.............##......................#",
		"#...........##.....................................#",
		"#..3.4......##.............##......................#",
		"#...........##.c.........q.##..c...................#",
		"#...........##.............##......................#",
		"#...........########.###############################",
		"#...........##.....................#################",
		"#...........##.....................#...............#",
		"#..................................#...............#",
		"#...........##....................k#...............#",
		"#...........##.....................#...............#",
		"#X..........##.....................d...............#",
		"#...........##......c..............#...............#",
		"#...........##.....................#...............#",
		"#...........##.....................###y####e####y###",
		"#..................................#..............C#",
		"#...........##.....................#..........w....#",
		"######.#######.....................#.n.......wOw...#",
		"#...........############.###########..........w....#",
		"#...........##.....................#...............#",
		"#...........##.....................###########v#####",
		"#...........##.....................###.............#",
		"#.............................c....###...........J.#",
		"#...........##.....................sss..P..........#",
		"#........c..##.....................###........$....#",
		"#...........##...................X.###h...........c#",
		"####################################################",
	],
	"legend": {
		"V": {"type": "vent", "to": [13, 3], "secret": true, "tell": "draft"},
		"_": {"type": "crawl"},
		"M": {"type": "monitor", "code": "vault", "digits": [0, 1]},
		"N": {"type": "note", "code": "vault", "digits": [2, 3]},
		"k": {"type": "keypad", "code": "vault", "ch": 1, "len": 4, "strikes": 2},
		"d": {"type": "door", "ch": 1, "latch": true},
		"y": {"type": "dualkey", "ch": 2, "window": 0.5},
		"e": {"type": "door", "ch": 2, "latch": true},
		"n": {"type": "talk", "guard": 1, "patience": 30},
		"O": {"type": "wheel_hub", "ch": 3, "spin_s": 5.0, "hands": {"1": 2, "2": 2, "3": 2, "4": 3}},
		"w": {"type": "wheel_spoke"},
		"v": {"type": "door", "ch": 3, "latch": true},
		"q": {"type": "plate", "ch": 5, "crew": [3, 4]},
		"P": {"type": "heavy", "item": "pallet", "value": 800},
		"s": {"type": "door", "ch": 6, "latch": true, "secret": true, "tell": "seam"},
		"h": {"type": "button", "ch": 6, "seconds": 1.0, "secret": true, "tell": "scratch", "variant": [[38, 28], [50, 24]]},
	},
	"guards": [
		{"path": [[16, 14], [32, 14]], "speed": 1.4, "range": 4.5, "fov": 70.0},
		{"post": [39, 20], "face": 20.0, "range": 8.0, "fov": 80.0},
	],
	"cameras": [
		{"cell": [14, 9], "from": -10.0, "to": 80.0, "period": 5.0, "range": 7.0, "fov": 40.0},
		{"cell": [50, 22], "from": 180.0, "to": 270.0, "period": 4.0, "range": 7.0, "fov": 45.0, "ch": 5, "crew": [3, 4]},
	],
}
```

**Wings:** Lobby (W, spawns, main exit `X` at 1,14) · Security office (N: monitor `M`, 4p plate `q`; secret vent from the lobby) · Records (NE: sticky note `N`) · Atrium (centre, patrolling guard, camera on the office door) · Vault corridor (E: keypad door `d`, dual keys `y`…`y` 10 tiles apart) · Antechamber (posted guard facing the wheel, talk desk `n`, terminal `C`, 4p camera) · Vault (`$`, gem, 2-person pallet `P`, hidden latch `h`) · Service corridor (S: loading-bay exit `X` at 33,28, secret door `sss` into the vault).

Interactions used: **Keypad + Monitor/Note (9)**, **Dual Keys (14)**, **Small Talk (18)**, **Vault Wheel (3)**, **Two-Person Carry (4)**, **Leg-Up vent (1)**, plus the existing spotter terminal and safe.

**2 players (peak 3, par 2):**
- *Loop 1 (scout + set up):* A boosts B into the vent (t ≈ 3 s). B reads digits 1–2 on the monitor, then the sticky note in Records (digits 3–4) and calls them. A waits at the keypad for the patrol to pass and enters the code (≈ 16 s, `d` latches). B leaves Security through its door, dodging the camera; A and B take the two keys and turn together (≈ 20 s, `e` latches). A slips into the antechamber **along the north wall** (outside the guard's cone), stands at `n` and holds the talk (≈ 24 s → the guard turns west). B holds a spoke: nothing moves (2 hands needed). Done.
- *Loop 2:* ghosts A1/B1 repeat all of that. Live A reaches the second spoke by 24 s, and the wheel spins 24–29 s (`v` latches). Live B is at terminal `C` as spotter. A cracks (≈ 29–35 s) and takes the loot (police: 25 s). The fast escape uses the hidden latch `h` → secret door → loading bay `X` (≈ 7 s). The main route back through `d` takes ≈ 19 s of loaded sprinting: possible but desperate. Peak at 24–29 s: talker ghost + spoke ghost + live A = 3.
- *Solo (3 loops):* L1 code (memorised; no vent, so through the office door), west key, talk. L2 sync the east key with your ghost, then a spoke. L3 second spoke, crack blind, escape.

**4 players (peak 5, par 2):** `q` and the antechamber camera appear, and the wheel needs 3 hands.
- *Loop 1:* A boosts B; B reads the monitor and stays on plate `q` (camera off). C reads the note in Records and calls digits 3–4, then heads for the talk desk. A types the code. C and D are waiting at `d` and take the dual keys (C west, D east; ≈ 19 s), then C talks and D and A take two spokes (2 of 3 hands).
- *Loop 2:* all four ghosts repeat. Live D takes the third spoke (wheel 23–28 s). Live A spots at `C`, live C cracks, and live B and live D carry the pallet out together through the secret door (+$800) while C runs the loot. Peak at 23–28 s: B1 on `q` + C1 talking + A1, D1, D on spokes = 5.
- Personal-cut spice: whoever runs the pallet out earns the most.

---

## E. Implementation order (MVP)

| Phase | Content | Files | Determinism and test risks |
|---|---|---|---|
| **1. Co-op core** | **Foundations** F-HOLD, F-GIVE, F-LATCH/AND, F-CREW, F-SEED, F-DONE. **Top 6 interactions:** Dual Key (14), Vault Wheel (3), Keypad + Monitor/Note (9, needs F-DIGIT + F-VIEW), Leg-Up vent (1), Echo Relay/give (23), Dead-Man's Plate (16). **4-player netcode** (C.5 star topology, seats, bundles, drop, votes, lobby UI, colours C/D, spawns 3/4, ghost cap). **Fog of war + tablet** replacing the minimap. **Discovery pass 1** (F: short prompts, assist toggle, briefing rewrite). One 48×30+ level (D.2 without talk/carry: use a lever-held door in place of the talk). | `actor.gd` (bits), `level.gd` (new legend types, latch, crew filter, seed, give, hash data), `game.gd` (players 1–4, done vote, `world_hash`, views ×4, `L_SELF/L_ARMS`), `net.gd` (rewrite: seats, bundles, delay, drop), `hud.gd` (crew strip, tablet, keypad UI, lobby, prompts), `heist3d.gd` (new props, F-VIEW, fog, hint labels behind assist), `gfx.gd` (colours), `cute.gd` (brace pose), `levels.gd` (legend 3/4, new level), `tests/run_tests.gd`, `tests/net_test.gd`, `tests/net4.ps1` | **High.** Input-bit layout changes invalidate old recordings (no saved replays exist yet, so acceptable). The net rewrite is the riskiest part: land it behind the existing 2p net test first, then 4p. Keep the old order "ghosts then lives". F-VIEW must never feed back into the sim. Existing 3 levels must still pass with `crew` defaulting to all. |
| **2. Guards and distraction** | F-GUARD (guard clock, talk, investigate, posts), Small Talk (18), Desk Phone (17), Ghost Bait (19), Camera Room (12), Carry and Cut (22), the full D.2 level. Discovery pass 2 (secret walls, tells, discovered links on the tablet). | `level.gd` (guard state machine + BFS), `heist3d.gd`, `cute.gd`, `hud.gd`, `sfx.gd`, `levels.gd`, tests | **High.** Guards stop being a pure function of `tick`. Clock and state must be in `world_hash`. BFS ties are broken by a fixed neighbour order. Bot plans for level 3 shift if the guard rules change: keep the old timetable for guards with no new keys. |
| **3. Physical toys** | Two-Person Carry (4), Two-Hand Shutter (2), Counterweight (6), Anchor (7), Window chain (5), Laundry Cart (8), Uniform (13). | `level.gd`, `actor.gd` (coupled movement, hidden), `heist3d.gd`, `cute.gd` | **Medium.** Coupled movement needs a fixed resolve order (lower seat/recording index first) and quantised positions (`Actor._q`). Add perf checks: carry + 16 actors. |
| **4. Info and tools** | Laser Caller (10), Split Dial (11), Vault Rhythm (15), Drill (20), Hacking Relay (21), progressive hints + intel tie-in. | `level.gd`, `hud.gd`, `heist3d.gd`, `sfx.gd` (beat stem) | **Low–medium.** All time-driven state is a function of tick + seed. The music/beat must follow the sim tick, not the audio clock. |
| **5. Spice and polish** | Personal Cut (24), MVP card, blame cam per player, hand-off rings, Steam lobby peer. | `hud.gd`, `game.gd`, save, `net.gd` (peer swap) | Low. |

Phase 1 is the playable answer to both pieces of feedback: real two-person moments (keys, wheel, code, boost, hand-offs, swaps), 4 seats, and a map you have to scout.

---

## F. Discovery instead of instructions

Today every object explains itself: `heist3d.gd _hint()` floats "STAND HERE", "PRESS [E]",
"OPEN 2.5s", "ON/OFF [E]", "NEEDS KEY", "SAFE: CRACK IT [E]", "TERMINAL: STAND HERE TO GUIDE…" (≈ lines 740–980).
The briefing `hint` in `levels.gd` gives the solution, and the minimap draws plate→door lines
(`level.gd _draw_wires`). The secret-looking wall door in L2 (`##T#`) is then explained anyway.
Goal: **the world shows, the crew tells each other.** The "aha" should be a player pointing and shouting.

### F.1 Hidden mechanisms that are actually hidden
Legend flag `"secret": true` on any door, button, lever or vent, plus `"tell": "<kind>"`. A secret is rendered as ordinary wall or prop. The **sim is unchanged** (E works if you are close enough). Only rendering and prompts change, so there's no determinism risk.

| Secret | Looks like | Tells (pick 1–2 per secret) | Size |
|---|---|---|---|
| Secret wall panel (door) | wall | a wall seam 2 cm off; cooler colour temperature; a draft line of dust motes drifting toward it | M |
| Fake bookshelf (door) + hidden book (lever) | bookshelf prop | one book sticks out / a different colour; a worn floor arc in front of the shelf | M |
| Vent (Leg-Up) | wall with poster | poster corner flapping (draft); faint hum; dust streak below | S |
| Service door | wall with fuse box | scratch marks at hand height; a strip of light under it; muffled radio behind it | S |
| Hidden latch (button) | wall lamp / ornament | scratch marks; brass polished from use; a soft click when within 1 tile | S |

A secret is **discovered** (for the whole crew, for the attempt) when anyone uses it, or a ghost uses it in view. From then on it gets the normal prompt and appears on the tablet. Tells are tuned so they are seen at 2–4 tiles, which gives players something to point at with pings.

### F.2 Diegetic hints instead of labels

| Cue | Replaces | How | Size |
|---|---|---|---|
| **Conduits** | minimap lines, "STAND HERE" | the existing 3D wires (`heist3d.gd _wire`, `_wire_mats`) are re-routed as floor/wall conduits along grid edges (Manhattan path) and partly hidden behind walls. Dim when off; a light pulse runs plate→door when the channel turns on. Players trace them. | M |
| **Door-frame lamps** | "OPEN 2.5s" | one lamp per required channel (AND-doors show 2–3). Lit = satisfied. A button's lamp drains like a fuse to show its timer. | S |
| **Engraved icons** | channel colours | each channel gets a shape (circle, triangle, square, star, moon, bolt) engraved on the switch and the door it drives. Works for colour-blind players. | S |
| **Sound** | "NEEDS KEY", "ON/OFF" | plate click + door clunk played at the **door's** position (you hear where it is); locked door rattles; key fits with a "chk"; the safe tumbler tick. `sfx.gd` already positions sounds via `level.sounds`. | S |
| **Clipboard** | Guard Rota text | a clipboard prop on the guard desk. Reading it (look + 1 s) pins that guard's route on the tablet for the attempt (free in-level version of intel #33). | S |
| **Sticky note / monitor** | code in text | split codes (B #9) on props readable only up close (F-VIEW). | (in #9) |
| **Terminal glow** | "TERMINAL: STAND HERE…" | the terminal screen shows the safe's pin graphic; when someone stands there, the safe's dial glows green. | S |

### F.3 The interaction prompt
- It shows only when within the interaction range (1.2–1.6 tiles, the same as `_near`) **and** the object is within 25° of the view centre.
- Short and neutral: `[E]` / pad glyph + one icon (hand, key, gear, ear for "listen", lock). No verbs-as-instructions, and no prompt at all for plates (you discover them by stepping on them: the click and the conduit pulse).
- `interact_preview()` already exists; the HUD maps its result to an icon instead of text.
- Size S. `hud.gd`, `heist3d.gd` (remove `_hint` labels unless assist is on), `game.gd interact_prompt`.

### F.4 Briefing text, progressive hints, assist
- `hint` becomes **intel/flavour** that suggests without solving: "Intel: the vault doors are on a dead-man circuit." "The night guard never stops talking." "Security keeps the codes close."
- **Progressive hints** (new `"hints": [tier1, tier2, tier3]` in `levels.gd`): tier 1 unlocks after 2 loops that ended without escaping, tier 2 after 4, and tier 3 points at the secret ("Check the wall behind the vault, low down."). Each tier can also be **bought** at the Planning Table as intel (new item "Building Plans", $200: reveals all secrets on the tablet; it extends PROGRESSION §3.4 next to #33 Guard Rota / #34 Camera Schematics). Hints never state the full solution.
- **Assist toggle** (Settings → "Guided labels", default ON for the first 3 heists, then OFF with a one-time notice): restores today's `_hint` labels and plate→door lines. It is a per-player setting and visual only.
- Size S–M. `levels.gd`, `hud.gd` (briefing, settings), `game.gd` (failed-loop count, settings save).

### F.5 Tablet and map
- Fog of war hides unseen cells (D.1).
- **Links** (switch → door) appear only after someone saw both ends *and* saw the effect (the door moved while the switch was active), or traced the conduit (looked along it). Undiscovered links aren't drawn.
- **Secret passages never show** until discovered (F.1). Ghost paths through an undiscovered secret are drawn as "?" ending at the wall: a free clue for the crew.
- Size M. `hud.gd` / tablet, `level.gd` (draw code only; no sim change).

### F.6 In the sample heist (D.2)

| Hidden thing | Tell | How players find it |
|---|---|---|
| Lobby vent `V` (12,3) | a poster with a flapping corner, dust drifting toward it, a hum | someone notices the draft; the booster tests it |
| Secret loading door `sss` (35–37,26) | service-corridor side: a misaligned seam, worn floor arc, light strip under it | spotted while scouting the south; tier-3 hint |
| Hidden latch `h` (seeded: 38,28 or 50,24) | scratch marks + polished brass lamp; a click within 1 tile | the cracker, searching the vault after loot |
| Code split `M` / `N` | the monitor glows in Security; the sticky note is on a Records monitor | read up close only; the crew must call digits |
| Dual keys `y` → door `e` | same engraved star icon; 2 lamps on `e`'s frame | turn one key, a lamp lights; the other stays dark |
| Wheel `O` | a "TWO-PERSON RULE" plaque with a 2-hands icon (3 in 4p); the needle creeps then falls back | one person tries alone |
| Posted guard + talk desk `n` | the guard idles on his phone; a "…" speech bubble when you reach the desk | someone walks up to the bored guard |
| 4p plate `q` → antechamber camera | a ceiling conduit across 3 wings, lit only while held | traced by the "eyes" player on the tablet |
| Patrol clipboard | on the atrium desk near (22,15) | reading it pins the patrol on the tablet |

**Phase plan additions:** Phase 1 = F.3 prompts, F.4 briefing rewrite + assist toggle, F.2 lamps, icons and positional sound (all S). Phase 2 = F.1 secrets + tells, F.2 conduit re-route + clipboard, F.5 discovered links, progressive hints. Phase 4 = "Building Plans" intel in the hideout.
Risks: none to the sim (all rendering/UI), but **tests and screenshots** (`tests/shots.gd`) that read `message` or the prompt text need updating. Bots don't read prompts. Playtest risk: too-subtle tells. Measure "time to discover" in `tests/playtest` logs and tune tell strength per secret.
