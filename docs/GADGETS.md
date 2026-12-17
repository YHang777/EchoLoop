# Gadgets and guard archetypes

Code: `scripts/gadgets.gd` (roster, sim effects), `scripts/gear.gd` (kit slots, charges,
input bits), `scripts/gadgets3d.gd` (3D/minimap FX), `scripts/gadget_icons.gd`,
`scripts/gadget_sfx.gd`, `scripts/guards/guard_types.gd` (archetype sim + prediction),
`scripts/guards/guard_models.gd` (figures, animation, barks).
Tests: `tests/gadgets_test.gd`, the gadget section of `tests/exploit_test.gd`.
Screens: `tests/shots_gadgets.gd` (GPU) -> `shots/gad_*.png`.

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
