# Gadgets and guard archetypes

Code: `scripts/gadgets.gd` (roster, sim effects), `scripts/gear.gd` (kit slots, charges,
input bits), `scripts/gadget_models.gd` (3D models + shared FX materials),
`scripts/gadgets3d.gd` (3D/minimap FX, mitten pops, aim preview), `scripts/gear_fx.gd`
(smoke, wedges), `scripts/gadget_icons.gd`, `scripts/gear_hud.gd` (kit chips), sounds in
`scripts/sfx.gd` (docs/AUDIO.md), `scripts/guards/guard_types.gd` (archetype sim +
prediction), `scripts/guards/guard_models.gd` (figures, animation, barks).
Tests: `tests/gadgets_test.gd`, the gadget section of `tests/exploit_test.gd`.
Screens: `tests/shots_gadgets.gd` (GPU) -> `shots/gad_*.png`; the look review
`tests/shots_gadget_look.gd` -> `shots/gadget_after_*.png` (deployed / held first and third
person / mid-effect / icons, museum bank casino docks). Bench: `tests/bench_gadgets.gd`.

## Kit

- Each player carries up to **3 kit slots** (keys 1/2/3, pad: left/up/right on the d-pad).
  A slot holds one gadget and 1-3 charges. Gadgets have a kit **weight** (1 or 2, Ghost Veil 3);
  capacity is 3, +1 with the Workshop **Kit Bag**.
- Input: bits 29-30 of a frame are the slot field (0 none, 1-3 slot). The legacy `Gear.SMOKE`
  and `Gear.WEDGE` constants are slot 1 and slot 2.
- Net: the `loadout` command keeps tools/echo/cell/Heat; per-seat `kit` commands
  (host-only, `Gear.encode_kit`) carry slots and Mk II bits. Decoding always clamps to legal
  kits (known gadgets, 0-3 charges).
- **Used once, used forever**: a live use spends a charge and is recorded; the echo replays it
  for free every later loop. A use that does nothing (no door to wedge, no gap to cross) keeps
  the charge and is not recorded. A dart that misses is still spent (and the echo misses too).

## Roster (15)

| Gadget | What it does | Counter / catch | Mk II |
|---|---|---|---|
| Smoke Charge | cloud blocks sight, clears suspicion, wipes scent | drones see you outside it | longer, wider |
| Door Wedge | an open door stays open | guards use it too | wedge from 2.5 tiles |
| Decoy Egg | chirps: guards stare, smart ones come, sleepers wake | Radio Chief calls everyone | 5 s, 6 tiles |
| EMP Puck | cams, lasers, drones off | living guards don't care | 9 s, wider |
| Tranq Dart | first guard on the line naps 8 s | drones immune; chief spots nappers | 12 s |
| Grapple Line | zip over chasm / live laser / crate | empty hands only | 7 tiles |
| Bump Key | opens a key lock | LOUD | silent |
| Sticky Cam | wall camera: guards it sees show through walls | fixed angle | 360 degrees |
| Speed Skates | x1.4 speed | sprinting on them is as loud as ever | longer |
| Cardboard Box | unseen standing still, slow | lasers and hounds' noses | hidden while creeping |
| Echo Anchor | your echo holds still at the spot for 6 s; its tape waits | the rest of that echo's run slides 6 s later | 10 s |
| Ghost Veil | echoes inside are unseen | live players aren't | longer, wider |
| Magnet Glove | pulls a light item to you | no gold | gold too |
| Signal Jammer | radios hiss: no chief calls, no radio | short reach | longer, wider |
| Sticky Goo | first guard into it is stuck 5 s | single use per splat | 8 s |

## Gate laser grids (design pass 2)

A dealt co-op gate's laser is a full-height grid (`"grid": true` in the legend, training
heists 2-3 too). The Grapple Line can't zip over it and an EMP Puck doesn't shut it: a
gate stays a co-op puzzle. Room and alcove beams still fall to both. Checked by
tests/exploit_test.gd (one player alone, 12 dealt gates: 0 bypassed).

## Look and effects (presentation only)

Nothing below writes sim state: `world_hash` is unchanged (gadgets_test / sim_hash_test).

- **Design language** (`GadgetModels`): rounded toy housings in charcoal-slate gloss plastic,
  a crew-gold trim on each (rings, bezels, screws), rubber grips, and one per-gadget
  `ACCENT` colour for the glow parts, its effects, its icon detail and its HUD sweep. Built
  from PropMesh slots (gloss, gold, matte, brushed, glass, glow), one cached ArrayMesh per
  gadget, 230-2350 triangles (budget 3k).
- **Hold to aim**: the thrown / aimed gadgets (`GadgetModels.AIMED`: smoke, decoy, EMP, dart,
  grapple, sticky cam, magnet) aim while their key is held and go on release; the rest go on
  press. Only the tick the slot bit is sent changes. The preview uses the very functions the
  use calls (`Gadgets._land`, `_dart_target`, `_grapple_to`, `_magnet_target`) and its
  constants (`SMOKE_R`, `DECOY_R`, `EMP_R`, `CAM_R`...): marching dots along the throw arc
  (`gadgets3d.arc_point`, which the deployed model also flies), a dashed ring of the exact
  effect radius, a target ring (red when there is nothing to grapple / pull).
- **Mittens**: on every use (live or echo; `Progression.use_gadgets -> gadgets3d.on_use`) the
  gadget pops into the user's mitten with a squash-and-stretch and a sparkle, then holsters;
  first person (game.gd `_update_held_view`) shows it in the right mitten, winding back with
  orbiting sparkles while an aimed throw charges. An empty slot: a dim model, a fizzle and a
  dud click; the HUD chip shakes.
- **Effects** (shared materials, per-instance looks via instance uniforms): `burst` (GPU
  billboard sparks / sparkles / motes / pull-in), `ring` (floor rings, shockwaves, sound
  rings, range circles; thin ones on an annulus band), `holo` (scanline / fresnel domes and
  beams; one side only), `arc` (electric arcs, field lines, dart streaks), `cable` (the
  sagging, humming grapple rope), `smoke` (billowing lit-edge puffs, soft against the floor).
  Activation bursts, in-use loops and an expiry fizzle per gadget (see the header of
  gadgets3d.gd).
- **HUD** (`gear_hud.gd`): an icon tile per slot with charge pips, the key as a badge, an
  accent sweep while its effect runs, a charge ring while aiming, a flash on use, the gold
  ready pulse + hint when it would do something here, grey when empty.
- **Performance**: every model and FX material is drawn once behind the briefing card
  (`GadgetModels.warm`, Heist3D's shader warm-up), particle meshes come in a few prebuilt
  sizes; Particle density Low / Medium draws 35% / 65% of the particles. Worst case (16 users
  at once, `tests/bench_gadgets.gd`, GTX 1660 Ti Max-Q): +0.42-0.45 ms GPU on average at High,
  +0.28 ms at Low; the first frame with all of them is as slow as rebuilding them (no compile).

Prices, ranks and Workshop levels live in `Gadgets.DEFS`; the shop builds its catalog from it
(gadget + `<id>_mk2` upgrade each).

## Guard archetypes

A guard's `"type"` is data on its level entry (`guard` by default). Everything stays a pure
function of ticks and sim state, so lockstep and echoes are unaffected.

- **Snoozer** (`sleepy`, lavender dormouse in a nightcap): naps on a timer where he stands
  (clock pauses, eyes shut). Noise wakes him. `GuardTypes.clock_at`/`awake_at` predict it.
- **Sniffer** (`hound`, teal robot pup): follows fresh scent (7 s) laid by everyone, echoes
  included. Smoke wipes scent. The box doesn't fool it.
- **Radio Chief** (`chief`, walrus with a backpack radio): when he turns curious he calls the
  smart guards within 9 tiles; lures reach him twice as far; he spots napping guards. Jammers stop the call.
- **Lamp Drone** (`drone`, quad-rotor saucer): sees a pool of light just ahead, deaf, flies
  over gaps; EMP drops it.
- **Night Owl** (`watcher`, owl with amber eyes): posted, long narrow gaze sweeping on a
  timetable; seeing a thief and their echo at once fills suspicion 3x faster.

Hand-made: Heist 2's dock guard is a Snoozer. Generated jobs: registry entries
`*_guard` (role `guard_type`, `tier_chance` per tier) turn placed guards into archetypes via
`GuardTypes.gen_assign`, seeded from the job seed. Sniffers and Owls only take side-room guards
(the solver doesn't model scent). The solver reads sight through `GuardTypes.sees_at` and
hearing through `GuardTypes.ear`.

## Sharper guards (2026-12)

`scripts/guards/guard_smarts.gd` (sim, DMath only, hashed). Reactions only: `Level.reset`
puts every guard back on his timetable, so the start of every loop is identical
(tests/guard_smarts_test.gd checks two seconds of every guard's pose against the last loop's).

| | Who | Where | Numbers |
|---|---|---|---|
| Notice evidence | smart guards, not drone / pup | Pro+ dealt jobs | looked for every 3rd tick, own cone + range; 0.9 s "Huh?"; alert +1 (Radio Chief +2, max 3), suspicion x(1 + 0.2 alert); once per piece a loop; mark 8 s |
| Search as a team | up to 2 smart guards, not drone / pup, within 8 tiles of the shouter | Pro+ | shout cooldown 10 s; hold a doorway / exit 2-10 cells from the spot for 6 s; sweep 2 far points within 7 cells, 0.75 s look at each |
| Guard the cuffed | the guard who cuffed (any type but the drone) | Pro+, co-op | 10 s of the 13 s, within 2 tiles, facing them +-66 deg sweep |

- **Evidence:** a door is evidence when it was shut at the loop start and is now open with
  nobody holding it (every channel latched, or a lever left ON; or an unlocked key door).
  Plate doors, wedged doors and doors open from the start never count. Loot / gold / gems
  off their spot, and a darted or gooed guard (not a Snoozer's own nap), count too.
- **Counter:** shut the door behind you ([use], facing it). The bots (levelgen_solver.gd)
  push a hand-shut door open again with [use] when it is in their way. Measured: the fairness
  bots trigger next to no evidence (they're never seen and leave gates open where no smart
  guard looks: `GuardSmarts.tally` is printed by levelgen_test), so solvability is unchanged.
- **Why Pro and up:** Casing, the training heists and the web demo (training + Casing) teach
  the basics with plain guards; nothing there gets harder without being taught. Pro deals
  smart guards in 30 % of slots, Mastermind 60 %, Legend all.
