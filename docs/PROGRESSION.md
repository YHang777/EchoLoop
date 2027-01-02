# Take It Back: meta-progression ("after the heist")

Status: design proposal. Nothing here is implemented yet. Numbers are starting points for tuning.

Tone: a sleek, professional crew. Think tailored jackets, matte masks, a converted print shop
as the hideout, a vinyl player in the lounge. Items have plain, credible names ("Tension
Wrench", "Delay Line"), not jokes. The comic signs in `levels.gd` can stay as flavour in the
levels, but the hideout UI should look like a well-run operation.

---

## 0. What the best games do, and what we take from them

| Game | What keeps people playing | What Take It Back borrows |
|---|---|---|
| **Payday 2 / 3** | Money buys gear, masks and safehouse rooms. Skill trees create player "builds". Heat and stealth bonuses pay for playing clean. Multi-day heists. | A stealth bonus in the payout, crew perks as builds, multi-job "Big Scores" where prep jobs set up the finale. |
| **Monaco 1 / 2** | Each character is one clear rule-breaker (Locksmith, Hacker...). Every level ranks you, and there are coins to collect. | Each tool or perk breaks **one** rule. Bonus valuables are placed on risky routes. |
| **GTFO** | Little or no persistent power. You progress by getting better as a team. Rundowns rotate on a schedule, and some sectors are optional and harder. | Keep power progression shallow. Use contract modifiers and optional objectives instead of stat creep. Rotating weekly contracts. |
| **Deep Rock Galactic** | A walkable space-rig hub. Cosmetics only you and your crew see. Weekly "deep dives". Promotions (prestige). Overclocks that change how a weapon works, not just its numbers. | A walkable hideout. Your ghost wears your outfit. Weekly heists. Crew Rank with promotions. **Echo-tech works like overclocks: it changes rules.** |
| **Hades** | A permanent but small Mirror upgrade tree. A choice of boons on every run. Heat gives opt-in difficulty and pays for itself. Story moments arrive in the hub between runs. | A Workshop tree of small bonuses, a "Heat" (Notoriety) slider you can opt into, and new crew dialogue/briefings unlocked in the hideout. |
| **Lethal Company** | A quota creates pressure. The shop is simple, and every tool solves one problem. What you lose on death really hurts. | The Fence's weekly "orders" create pressure, the shop items are single-purpose, and gear can be impounded when you're busted. |
| **Teardown** | Tools are permanent and upgraded with money. Each upgraded tool opens new routes through old levels. | Permanent tools that open new routes in heists you already solved (replay value). |
| **Hitman (WoA)** | Mastery levels per map unlock starting locations, hidden items and disguises **for that map**. Challenges teach you how the level works. | Per-heist mastery tracks unlock alternate spawns, smuggled items and new bonus valuables on that heist. |
| **Escape from Tarkov** | Hideout stations take long upgrade chains and passively produce resources. You lose your loadout when you die. | Hideout stations upgraded in tiers. A soft risk: when busted you lose the consumables you brought (and Heat goes up), but not your progress. |

**The patterns that make people continue:**
1. **Visible next goal**: there is always one affordable thing and one aspirational thing in view.
2. **Choices before the job** (loadout) that the job then tests. Players feel smart when the plan works.
3. **Opt-in risk for opt-in reward** (Heat, modifiers, stealth bonus). Never forced grind.
4. **Horizontal unlocks over vertical power**: new options, not bigger numbers.
5. **Things your friend can see** (cosmetics on ghosts, a shared hideout). In co-op, showing off is a strong motivator.
6. **Old content becomes new** (mastery, tools that open routes, modifiers, dailies).
7. **Loss that stings but doesn't reset** (impounded gear, Heat), so success still feels earned.

---

## 1. The core meta loop

```
 CONTRACT BOARD ──► PLANNING (buy intel, pick modifiers) ──► ARMORY (loadout)
        ▲                                                         │
        │                                                         ▼
  HIDEOUT (spend: workshop, echo lab, decor)              THE HEIST (loops)
        ▲                                                         │
        │                                                         ▼
   FENCE (payout, cut, Heat) ◄──────────── ESCAPED / BUSTED / OUT OF LOOPS
```

### 1.1 Currencies (keep it to two plus one meter)
- **Cash ($)**: the one spendable currency. It is split into:
  - **Crew Fund**: shared and kept in the host's save. It pays for gear, intel and hideout stations.
  - **Personal Cut**: kept in each player's own save. It pays only for cosmetics. A personal cut
    means the guest in online co-op also progresses, even when they're playing in someone else's campaign.
- **Rep**: XP that can't be spent. It raises **Crew Rank**, which unlocks items, stations and contracts.
  You earn it even when busted (at a lower rate), so a bad night still moves you forward.
- **Heat** (meter, 0–5): how much attention the crew draws. See 1.4.

### 1.2 Payout formula

What's already in the sim: the money bag (`loot`) is worth $1000, gold $400, the diamond $250 and coins $10
(`Level.ITEMS`, `level.haul`, `level.coins_taken`).

```
Take      = loot_value + haul (bonus valuables out through EXIT) + coins * 10
Gross     = Take * contract_mult * (1 + 0.10 * Heat)
Bonuses   = + 25% of Take  if no alarm was ever raised (police_ticks never started)  "Ghost Job"
            + 15% of Take  if won at or under par loops                             "Clean Plan"
            + 10% of Take  if no crew member (live or ghost) was cuffed              "No Cuffs"
            + mastery challenge rewards (flat, first completion only)
Expenses  = consumables actually used in the final timeline
            + intel bought for this contract
            + bail: $150 per actor still cuffed when the loot escapes
Fence cut = 25% of Gross (lowered by Fence upgrades / perks to as little as 10%)
Net       = Gross + Bonuses - Fence cut - Expenses
Split     = 70% Crew Fund, 30% Personal Cut (split equally between the players)
```

Example: heist 1, won in 2 loops, no alarm before the safe, diamond carried out, 3 coins.
Take = 1000+250+30 = 1280. Clean Plan +192, (alarm was raised by taking loot, so no Ghost Job).
Fence 25% = -320, smoke charge used = -60. Net = 1092, so 764 to the Crew Fund and 164 to each player.

Note: taking any valuable currently starts the police timer, so "no alarm" means "no alarm before the
loot leaves the vault". Proposed rule: **Ghost Job = nobody was cuffed and no guard/camera fill reached 100%**.
The police timer from taking loot is the normal heist clock, not an alarm.

### 1.3 Failure costs (risk)
| Outcome | Consequence |
|---|---|
| **Escaped** | Full payout. Heat +1 if any alarm/cuff happened, +0 if Ghost Job. |
| **Busted** (police arrive) and the crew walks away | Retrying the busted loop costs nothing. Walking away from a bust on the **first loop** (nothing kept) only uses up the gadgets that loop threw: no Heat. From loop 2 on: no payout. Every consumable in the loadout is lost (not just the used ones). One equipped **tool** is **impounded**: buy it back from the Fence at 40% of its price, or wait 3 contracts for it to come back. Heat +2. Rep x0.5. |
| **Out of loops** | No payout. Only the consumables you used are lost. Heat +0 ("you walked away clean"). Rep x0.5. |
| **Give up (Esc)** before the first loop ends | Nothing lost, nothing gained. |

Undo (Backspace) refunds any consumables used in the undone loop. This keeps undo a planning tool, not a cheat.

### 1.4 Heat (notoriety)
Heat 0–5. It's shown as five bars on the contract board, and it **adds content, not stat padding**:

| Heat | Effect (modifiers applied to every contract) | Payout |
|---|---|---|
| 0 | none | x1.0 |
| 1 | police arrive 2 s sooner | x1.1 |
| 2 | + cameras sweep 20% faster | x1.2 |
| 3 | + one extra guard on contracts that have guard slots | x1.3 |
| 4 | + guards fill suspicion 25% faster | x1.4 |
| 5 | + "Lockdown": the security terminal is offline for the first 10 s of every loop | x1.5 |

Heat drops by 1 for every **Ghost Job**, or you can pay the **Cleaner** in the Fence room
($300 x current Heat) to drop it by 1. Players who chase money will keep Heat high on purpose
(as in Hades): that is the endgame difficulty slider.

### 1.5 Money sinks (so cash stays meaningful)
1. **Hideout station tiers** (largest sink: $2k–$25k per tier).
2. **Consumables** (restocked every heist).
3. **Intel** (bought per contract).
4. **Bail + impound buy-back** (punishes sloppy play without resetting progress).
5. **Cleaner** (Heat reduction).
6. **Contract reroll** ($100, then doubling per day).
7. **Cosmetics and decor** (endless sink from Personal Cut; also prestige items in the $50k+ range).
8. **Crew Overhead** (optional, "Syndicate" difficulty only): $500 hideout rent every 3 contracts.

Target: a careful crew can afford **one meaningful purchase after every 1–2 heists**, and the
last Workshop tier needs 25–35 hours of play.

---

## 2. The hideout

**Form:** a small walkable map built from the same ASCII level format (`levels.gd` + `heist3d.gd`
theme "hideout"). No guards, no timer. Both online players walk around in it together. Each station
is a new legend type `{"type": "station", "id": "armory"}` that opens a HUD panel when you press E.
Crew Rank unlocks rooms, so the space grows over time (the DRG rig and Hades House pattern).
A cheaper first version is a menu screen with the same stations as tabs (see MVP).

| Room / station | Unlock | What it does |
|---|---|---|
| **Planning Table** | start | The contract board: 3 offered contracts + the daily + the weekly. Shows the map, par, modifiers, payout multiplier and Heat. You buy **intel** here. Starting a contract here takes both players to the Armory and then the briefing. |
| **Armory** | start | Buy consumable gadgets and build each player's **loadout** (section 4). Shows the slot/weight budget. Both players' loadouts can be seen side by side. |
| **Workshop** | start (tier 1) | Buy permanent **tools** and their upgrade tiers. Station tiers (I–III) unlock better tools. Tier upgrades cost $2k / $8k / $20k. |
| **Echo Lab** | Crew Rank 5 (finish district 1) | Buy and slot **echo-tech** (ghost-manipulation items). It's the room that makes Take It Back unlike any other heist game. Upgrading the lab adds a second echo slot. |
| **Fence** | start | Payout screen after each heist. Sets the fence's cut. Sells impounded gear back. The **Cleaner** (Heat removal) works from here. Posts **Orders**: weekly requests ("Collector wants a diamond from a Museum job: +$1500"), the Lethal Company quota idea without a fail state. |
| **Training Room** | start | A sandbox: practice the lock-pick and test any owned gadget or echo-tech against a dummy guard, camera and laser. Free. It cuts the "I bought it and don't understand it" frustration. |
| **Garage** | Crew Rank 10 | Getaway vehicles. Each one changes the **exit** rules: e.g. "Bike: a second exit cell appears, but only one carrier fits", "Van: police timer +4 s, but EXIT moves farther away". |
| **Lounge** | start (decor slots) | Cosmetics wardrobe (outfits, masks, ghost tints), a trophy shelf that shows every bonus valuable you've ever carried out, and the **Replay Wall**: watch your best run of each heist with every ghost at once (the recordings already exist). |
| **Crew Board** | Crew Rank 3 | Perk points (one per rank) and respec. Each player has their own perk tree. |

---

## Design pass 2 changes

The rep curve, the Mastermind / Legend gates, districts, local leaderboards and the 17
rank 10-30 items (with the 10 removed ones) are listed in docs/CHANGELOG_DESIGN.md. Every
item in the catalog now works; the "mvp" flag is kept for old saves.

## 3. Item catalog (50 items)

Difficulty (S/M/L) is judged against the current code:
- **S** = a constant or one check (e.g. `lockpick.gd` width, `level.gd speed_mult`, `def["police_seconds"]`).
- **M** = a new input bit or new world state in the deterministic sim (`actor.gd` flags, `level.gd` step, `game.gd _apply`), net sync for the loadout and a HUD prompt.
- **L** = new AI, a new system or new 3D/UI work.

**Determinism rule (important for online play):** anything that changes the simulation must be part of
the loadout that the host sends with the `"level"` / `"start"` command before the loop, and its state must be
included in `world_hash()`. Lock-pick items are free of this because `Lockpick` is local UI: only the
`CRACK` bit enters the sim.

**Ghosts and gadgets ("used once, used forever"):** a gadget use is an input bit, so the ghost replays it
every following loop. The world rewinds, so the smoke charge is "unthrown" and the ghost throws it again.
**A charge is spent once per recording, not once per replay.** So a gadget used in loop 1 becomes a fixed
part of the plan. This is the item rule that only Take It Back can have, and it should be taught in the
first gadget tutorial.

### 3.1 Gadgets (consumable, used during the heist, restocked in the Armory)

| # | Name | Price | Effect (mechanical) | Unlock | Diff |
|---|---|---|---|---|---|
| 1 | **Smoke Charge** | $60 | Thrown like an item (uses `throw` arc). For 4 s a smoke cloud of radius 1.5 tiles `blocks_sight` for guards and cameras and resets their `sus` to 0. | start | M |
| 2 | **Camera Jammer** | $80 | Use on any camera within 4 tiles: it is treated as `on = false` for 8 s (the same state its channel already uses). | start | S |
| 3 | **Door Wedge** | $50 | Use at an open door: that door cell stays open for the rest of the loop even when its channel goes off. Doesn't work on key-locked doors. | start | M |
| 4 | **Pressure Weight** | $200 | A heavy carriable item (weight 0.6, like gold). On a plate, it holds the plate's channel on. It replaces a body, so it is expensive, slow to carry and max 1 per crew. | Rank 6 | M |
| 5 | **Laser Prism** | $90 | Place on a laser cell: that laser is off for 6 s. The 6 s start when placed, so timing matters. | district 2 | M |
| 6 | **Button Clip** | $40 | Use on a button: its timer (`seconds`) is doubled for this press. | start | S |
| 7 | **Grapple Line** | $120 | Cross exactly one chasm (`~`) tile in a straight line. You can't carry loot heavier than the diamond across. | district 2 | M |
| 8 | **Decoy Phone** | $70 | Thrown. When it lands it rings for 3 s; any guard within 5 tiles stops and faces it for 3 s (pause on its `path` timetable, which then resumes). | Rank 4 | L |
| 9 | **Cuff Shim** | $100 | Passive, one use: the first time you're cuffed this heist, you free yourself after 3 s. The police are still called. | Rank 3 | S |
| 10 | **Scanner Spoof** | $150 | Use once after the alarm: police arrival is pushed back 6 s. Max 1 per heist. | Rank 8 | S |

(This first table is the original design list; the shipped roster is `Gadgets.DEFS`, see
docs/GADGETS.md. Added 2026-12: **Laser Pointer**, $50, weight 1, Crew Rank 2; Mk II "Bright
Pointer" $300 from Workshop I. Cheap and early on purpose: it only matters on jobs with the
Night Cat twist, which Mastermind contracts and the Daily deal.)

### 3.2 Tools (permanent, bought once in the Workshop, then equipped in tool slots)

| # | Name | Price | Effect (mechanical) | Unlock | Diff |
|---|---|---|---|---|---|
| 11 | **Tension Wrench Set** | $600 | Lock-pick sweet spot width +20% (`Lockpick.width`). Tier II ($1.8k): +35%. | start | S |
| 12 | **Contact Mic** | $900 | Cracking blind: the needle gives an audible tick inside the sweet spot, and the blind speed factor goes from 0.8 to 0.65. Without a spotter you are blind but no longer guessing. | Workshop I | S |
| 13 | **Steady Rig** | $1,200 | A missed press doesn't drop a pin on the first miss per safe (`pin = maxi(0, pin-1)` skipped once). | Workshop II | S |
| 14 | **Carry Harness** | $800 | Loot weight penalties cut by 40% (money bag 0.75 → 0.85, gold 0.55 → 0.73). | start | S |
| 15 | **Soft Soles** | $700 | Guards and cameras fill suspicion 25% slower on you (`SUS_FILL` x0.75 per actor). | Workshop I | S |
| 16 | **Pitching Arm Brace** | $500 | Throw range +35%. Opens new throw routes over chasms. | district 2 | S |
| 17 | **Shoulder Pads** | $400 | Shove cooldown -40% and shove impulse +30% (`shove_cd`, `push`). | start | S |
| 18 | **Spotter Earpiece** | $1,000 | Equipped by the **spotter**: the terminal's range goes from 1.25 to 2.5 tiles (`spotter_for` / `_near`). The spotter has more freedom to dodge a guard. | Workshop II | S |
| 19 | **Police Scanner** | $1,100 | Police arrive 4 s later on every heist, and the HUD shows the exact ETA. | Workshop II | S |
| 20 | **Thermal Drill** | $2,500 | An alternative to the lock-pick: plant it on a safe and the safe opens after 12 s with no mini-game. The drill is loud: guards within 6 tiles turn toward it. Someone must stay within 2 tiles, or it stops. | Workshop III | L |

### 3.3 Echo-tech (the signature category: items that bend the time loop)

They're slotted in the Echo Lab: **1 crew-wide echo slot** (2 at Lab tier II). Most are permanent
equipment and so are judged on "breaks one rule", not on power.

| # | Name | Price | Effect (mechanical) | Unlock | Diff |
|---|---|---|---|---|---|
| 21 | **Echo Trim** | $1,500 | In the briefing, cut the tail of any ghost's recording: it stops at the chosen second and **stands still** there for the rest of the loop. (Fixes "my ghost walked off the plate at 38 s".) Implemented by truncating `frames`. | Echo Lab I | S |
| 22 | **Delay Line** | $1,500 | In the briefing, start any ghost up to 3 s later (prepend `NEUTRAL` frames). This edits timing without re-playing a whole loop. | Echo Lab I | S |
| 23 | **Echo Anchor** | $2,000 | Press the gadget key during a loop to drop an anchor: next loop your ghost **holds** that spot for 2 s before carrying on (inserts 120 `NEUTRAL` frames at that tick). One per loop. | Echo Lab I | M |
| 24 | **Extra Loop Cell** | $300 (consumable) | +1 `max_loops` for this heist. Doesn't change par, so stars still require a clean plan. | start | S |
| 25 | **Loop Stretcher** | $250 (consumable) | +5 s of loop time for this heist (`loop_seconds`). Ghosts recorded in shorter loops just stand still at the end. | start | S |
| 26 | **Paradox Damper** | $2,500 | The first time a **ghost** is cuffed each loop, the police are not called (the cuff still happens). Your past mistakes stop ending your present. | Echo Lab I | S |
| 27 | **Phase Coat** | $3,000 | Your ghosts (not live players) are invisible to **cameras**. Guards still see them. Changes how camera rooms are planned. | Echo Lab II | S |
| 28 | **Echo Swap** | $4,000 | Once per loop, swap places with one of your own ghosts within 8 tiles (both keep what they carry). Instant relays across chasms or closed doors. | Echo Lab II | M |
| 29 | **Stasis Field** | $3,500 | Once per loop, all ghosts within 3 tiles of you freeze for 3 s (their `frame_i` doesn't advance). Lets you sync a partner's ghost to your timing. | Echo Lab II | M |
| 30 | **Chrono Scrubber** | $2,000 | In the briefing, drag a timeline and see every ghost, guard, camera and door at that second (runs the deterministic sim headless from tick 0 without lives). Pure planning power. | Echo Lab I | M |
| 31 | **Residual Copy** | $5,000 | If you are holding a **key** when a loop ends, next loop an echo copy of that key appears at your spawn (single use). The key's original also stays where it was. | Echo Lab III | M |
| 32 | **Splice Point** | $6,000 | In the briefing, pick a ghost and a second: next loop **you take over** that ghost from that moment (its first part plays as a recording, then you control it). Replaces a whole loop of redo work. One splice per heist. | Echo Lab III | L |

### 3.4 Intel and planning (bought per contract at the Planning Table)

| # | Name | Price | Effect (mechanical) | Unlock | Diff |
|---|---|---|---|---|---|
| 33 | **Guard Rota** | $150 | Guard routes and timetables are drawn on the minimap and on the timeline bar for the whole heist. | start | S |
| 34 | **Camera Schematics** | $150 | Camera cones and their channels are shown, and the wire from each camera to its switch is shown. | start | S |
| 35 | **Inside Man** | $400 | One chosen door (not a locked vault door) starts the heist wedged open. | Rank 7 | S |
| 36 | **Partial Combination** | $350 | The safe's first pin is already set (`pin = 1` at start). | Rank 4 | S |
| 37 | **Bent Cop** | $500 | `police_seconds` +8 for this contract. Raises Heat by 1 if the heist is busted anyway. | Rank 9 | S |
| 38 | **Hot Tip** | $250 | Adds one extra bonus valuable (gold or diamond) to the map at a risky, designer-placed spot (`tip` cell in the level legend). | Rank 5 | S |
| 39 | **Alternate Entry** | $300 | Unlocks a second spawn point (also a mastery reward; see 5.4). | mastery 2 | S |

### 3.5 Crew perks (Crew Board: 1 point per Crew Rank, per player, free respec)

| # | Name | Cost | Effect (mechanical) | Unlock | Diff |
|---|---|---|---|---|---|
| 40 | **Light Feet** | 1 pt | +5% move speed when not carrying anything. | Rank 3 | S |
| 41 | **Packmule** | 2 pts | The diamond and coins don't slow you, and you can carry a key in addition to one valuable. | Rank 6 | M |
| 42 | **Quick Hands** | 1 pt | Snatch and rescue range +50% (`_holder_near`, `_cuffed_near`). | Rank 3 | S |
| 43 | **Cool Head** | 2 pts | Suspicion on you decays 2x faster (`SUS_DECAY`). | Rank 8 | S |
| 44 | **Ghost Whisperer** | 1 pt | Ghost action marks (button pressed, safe cracked) also show a countdown in the world, so you know exactly when your ghost will act. | Rank 4 | S |
| 45 | **Silver Tongue** | 2 pts | The fence takes 5% less (stacks with Fence upgrades, minimum 10%). | Rank 10 | S |

### 3.6 Cosmetics and hideout decor (Personal Cut; ghosts wear what you wear)

| # | Name | Price | Effect | Unlock | Diff |
|---|---|---|---|---|---|
| 46 | **Tailored Suit set** (charcoal, navy, oxblood) | $1,500 each | Outfit swap on your character and your ghosts. | start | M |
| 47 | **Matte Mask line** (ceramic white, carbon, brushed gold) | $800–$5,000 | Mask swap. The gold one requires mastery of 5 heists. | various | M |
| 48 | **Echo Tint** | $600 | Colour and trail style of your ghosts (smoke, scanline, chromatic). Your partner sees it. | Echo Lab I | S |
| 49 | **Lounge decor** (vinyl player, leather sofa, neon crew sign) | $500–$3,000 | Hideout props. The vinyl player unlocks extra hideout music tracks (`sfx.gd` synth). | start | M |
| 50 | **Trophy Case** | $2,000 | Shows each bonus valuable you carried out, plus a plaque for every 3-star / mastery-complete heist. | Rank 5 | M |

**Built (Dec 2026): the trophy shelf and trophy hats** (`scripts/trophies.gd`). The walnut case right of
the street door holds 14 small procedural trophies: First Score, Graduate (all four training heists),
one per difficulty cleared (Casing / Pro / Mastermind / Legend), Gold Star, Triple Star (all three star
goals on one heist), Star Jar (12 stars), Silent Night (a no-alarm clear), Regulars (10 clears), Record
Keeper (5 record boards), Daily Grind and Spree Survivor. A locked slot is a faint frosted outline of its
trophy; walking up to the case shows a card listing every trophy (how to earn it, progress, its hat).
Eight of them unlock a hat in the wardrobe (Party Cone, Boppers, Propeller Cap, Chef Hat, Top Hat, Crown,
Flower Crown, Halo: cosmetics.gd items with a `"trophy"` key, never sold; locked ones show a padlock and
the unlock line). Trophies are earned from the saved progress (clears, star goals, records, the game-mode
counters), so an old save earns what it already qualifies for on load; once earned they're kept in
`[progression] trophies`. Visual and save only: never read by the sim; hats travel like every other look.

---

## 4. Loadout rules

Every player brings:

| Slot | Count | Notes |
|---|---|---|
| **Tools** | 2 (3 at Workshop III) | Permanent items from the Workshop. Max 1 lock-pick tool. |
| **Kit** | capacity 4 | Gadgets have a kit cost: light ones (Clip, Jammer, Wedge, Shim) cost 1, the rest cost 2, and the Pressure Weight costs 3. |
| **Perks** | all you have points for | Personal and always active. |

Crew-wide:
- **Echo slot**: 1 (2 at Echo Lab II). The crew picks one rule to bend per heist.
- **Intel**: max 2 per contract.
- **Consumable echo items** (Extra Loop Cell, Loop Stretcher): max 1 of each per heist.

### How the items keep heists from becoming trivial
1. **Gadgets never replace the "more hands than you have" rule.** Only the Pressure Weight holds a plate, it costs 3 kit (most of one player's kit), is heavy, and there's only one per crew.
2. **Stars and mastery ignore items for par.** Extra Loop Cell gives you more attempts but par stays the same, so 3 stars still require a clean plan.
3. **"Clean" mastery challenges** (5.4) need you to finish with no kit, so players who love puzzles have a reason to leave the gear at home.
4. **Contract modifiers ban categories** ("No Echo-tech", "Kit capacity 2") in exchange for a payout multiplier.
5. **Heat scales security**, so a rich crew with good gear chooses harder conditions.
6. **Countermeasures**: a heist on which you've used the same gadget 3 times starts with a counter (e.g. cameras with IR that ignore smoke) until you change your approach. This pushes variety, like the Hitman mastery loop.
7. **Echo-tech is 1 slot** and each item bends exactly one rule.
8. **Cost-to-payout ratio**: a full loadout on an early heist costs more than you gain, so on easy jobs, overgearing loses money.

---

## 5. Long-term retention

### 5.1 Contract board
- 3 offered contracts at a time, picked from the campaign heists you've unlocked, each with **0–2 modifiers**
  (DESIGN.md heat modifier list: shorter loops, one loop each, no ghost paths, ghost lag 0.2 s, fragile loot,
  plus "Lockdown", "Extra guard", "No spotter terminal", "Kit capacity 2", "No Echo-tech").
- Each modifier adds +15% to +40% payout. The board refreshes after each heist. Reroll for $100.
- **Big Scores** (Payday multi-day): 2 prep contracts and a finale. What you take from a prep job carries into the finale
  (a keycard opens the vault door from the start; the guard rota you stole works as free intel).
  The finale pays x3.

### 5.2 Daily and weekly heist
- The **daily** uses the room-chunk generator from DESIGN.md, the same seed for everyone, a fixed loadout
  (so the leaderboard is fair) and a Steam leaderboard for loops and time.
  The first clear of the day pays $500 + Rep. A streak of 5 dailies gives a cosmetic.
- The **weekly** is bigger, has 3 fixed modifiers and pays a unique Echo Tint or mask.

### 5.3 Crew Rank (1–50, then promotions)
- Rep comes from payouts (1 Rep per $10 net), first clears, mastery and dailies.
- Every rank gives 1 perk point. Milestones unlock stations, items and contract tiers.
- After rank 50: **Promotion** (as in DRG). Rank goes back to 1 and you keep everything,
  plus a visible badge on your mask and on your ghost and a +5% Rep multiplier (up to 5 promotions).

### 5.4 Per-heist mastery (Hitman pattern)
Every heist has 5 mastery levels, each reached by completing challenges on that heist:

| Example challenge | Teaches |
|---|---|
| Win at par | The intended plan |
| Ghost Job (no cuffs, no detection) | Stealth |
| Carry out every bonus valuable | Risky routing and weight |
| Crack the safe blind (no spotter) | Lock-pick skill |
| Win with no kit and no echo-tech | Pure puzzle |
| Have a ghost rescue a live player | Ghost interactions |
| Relay the loot through 3 different carriers | Snatching and throwing |

Mastery rewards are **for that heist**: alternate spawn points, a smuggled item already in a hidden spot
(a Pressure Weight in a vent), a new bonus valuable, the "Hot Tip" spot, and finally a gold heist plaque in the
Trophy Case.

### 5.5 Fence Orders (light quota)
Each week the Fence posts 3 Orders ("2 diamonds from the Museum district", "a Ghost Job at Heat 3+"). Each one
pays a large bonus. There's no penalty for missing one. In "Syndicate" difficulty, Orders become a quota
you must meet, as in Lethal Company: miss it and the hideout loses a decor item and a station tier is locked for a week.

### 5.6 Roguelite mode: "The Run" (post-launch)
5 heists back-to-back starting with $0 and no tools. Between heists you visit a stripped-down Fence. At each
stop you choose 1 of 3 random echo-tech items (Hades boon pattern). Busted means the run ends. Complete runs
unlock exclusive cosmetics. It reuses every item in this catalog at no extra content cost.

---

## 6. Recommended MVP slice

Goal: a complete loop (heist → payout → spend → next heist feels different) with the least new code.
The hideout starts as a **menu screen with tabs** in `hud.gd`. The walkable hideout comes later.

### 6.1 Systems first
1. **Economy and save** (new `scripts/progression.gd`, a static catalog like `levels.gd` plus
   save/load in the existing `user://echo_loop_save.cfg` via `game.gd _save`): Crew Fund, Personal Cut, Rep, Heat,
   owned items, current loadout.
2. **Payout card** in `game.gd _win()` / `_fail()` and `hud.gd`: shows the formula from 1.2 line by line
   (the receipt is part of the fun).
3. **Hideout screen** (`hud.gd`, new state in `game.gd State`): tabs for Contracts (only campaign levels +
   2 modifiers at first), Armory/Loadout, Workshop, Echo Lab. Between WON and the next briefing.
4. **Loadout sync** (`net.gd` / `game.gd run_cmd`): the host sends the crew loadout as a bitmask `arg` with a new
   `"loadout"` command before `"start"`. Include gadget state in `world_hash()`.
5. **Tests** (`tests/run_tests.gd`): every level must still be solvable with an **empty** loadout. Add one test
   per sim-affecting item.

### 6.2 The 10 MVP items

| # | Item | Category | Why it's in the MVP | Files |
|---|---|---|---|---|
| 1 | **Tension Wrench Set** | Tool | First purchase. Felt instantly. No sim/net risk. | `lockpick.gd` |
| 2 | **Contact Mic** | Tool | Makes solo/blind cracking a choice. | `lockpick.gd`, `sfx.gd` |
| 3 | **Carry Harness** | Tool | Uses the weight system. Changes who carries what. | `level.gd` (`speed_mult`) |
| 4 | **Police Scanner** | Tool | Directly touches the police timer, the heist's main tension. | `level.gd` (`_took`, `cuff`), `hud.gd` |
| 5 | **Smoke Charge** | Gadget | First consumable. Teaches "used once, used forever" with ghosts. | `actor.gd` (new `GADGET` bit 19), `game.gd _apply`, `level.gd _detect`/`blocks_sight`, `heist3d.gd` (smoke VFX) |
| 6 | **Door Wedge** | Gadget | Cheap. Creates new ghost plans (no plate holder needed after the door opens once). | `actor.gd`, `level.gd _closed`, `heist3d.gd` |
| 7 | **Echo Trim** | Echo-tech | The cheapest echo-tech that feels magic. Only trims the `frames` array. | `game.gd` (recordings), `hud.gd` (briefing timeline) |
| 8 | **Delay Line** | Echo-tech | Same UI as Trim. Fixes timing without replaying a whole loop. | `game.gd _spawn`/recordings, `hud.gd` |
| 9 | **Paradox Damper** | Echo-tech | Tied to the game's best moment (ghost gets caught). One `if`. | `level.gd cuff()`, `game.gd` |
| 10 | **Extra Loop Cell** | Echo consumable | A simple safety net for new players that doesn't touch stars. | `game.gd max_loops()` |

Next after the MVP: Echo Anchor, Camera Jammer, Guard Rota, Heat 0–3, per-heist mastery (3 challenges each),
then the walkable hideout and the daily.

### 6.3 Implementation notes
- Ghost-edit items (Trim, Delay Line) change `recordings[i]["frames"]` before `_prepare_loop()`. Online,
  they must be a host command (`"trim"`, arg = recording index * 10000 + tick) so both peers apply the same change.
- New sim item state (smoke clouds, wedged doors) is reset in `Level.reset()` and re-created by ghost replays.
  That's how "used once, used forever" works without any extra code.
- Charges: count `GADGET` bits in the **kept** `recordings` for each live player. Undo removes the recording, so the charge returns.
- Don't change `levels.gd` maps for the MVP. Items must work on the 3 existing heists.
