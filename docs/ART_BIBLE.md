# Take It Back: art bible

Status: **Phase 2 rollout.** Approved: palette A, the Night Watchman guard. The new look is
the default (crew, guards, loot glow, props, converted districts in `Art.DISTRICTS`); the
previous look stays reachable with `art=old` until the rollout ends. Nothing here touches the simulation: every
piece is built from the same Level grid, and colliders, the grid and sim_hash are unchanged.

Code: `scripts/art.gd` (switch + global colour tokens), `scripts/art_kit.gd` (district kit,
surfaces, lighting recipe, loot halo), `scripts/cute.gd` (crew refinements, `watchman()`
guard), `scripts/props/prop_models.gd` / `prop_mesh.gd` (no photo albedo on props).
Shots: `tests/playtest/art_shots.gd` (same cameras before / after; see the bottom of this file).

---

## 1. The pitch

**"A toy heist diorama at night."** Small, chunky designer-toy thieves sneaking through a
lovingly built miniature of a real building after hours. Real light, not cartoon light: cool
moonlit shade, warm practical pools, one saturated accent per building. Everything looks
like it could be picked up: rounded edges, satin paint, no grime, no photo textures. The
crew are cute; the world around them is calm, expensive-looking and a little bit dangerous.

Three words for every decision: **chunky, lit, readable.**

## 2. Shape language

| Who / what | Shape | Why |
|---|---|---|
| Crew | **Loaves.** Wide round raccoons, round paws, tiny round eyes. | Friendly, stupid, ours (section 7). |
| Guards | **Rounded squares.** Stacked soft cubes, flat tops, square shoulders, a visor slab. | Authority, stability, "the system". Reads as *not crew* at any distance, even in silhouette. |
| Security tech (cameras, lasers, sensors) | **Wedges and triangles.** Pointed hoods, sharp cones, thin beams. | Danger; the only sharp things in the world. |
| Loot | **Faceted / glowing.** Gems, bars, bags with a warm halo. | Desire; the brightest warm thing in any room. |
| Architecture | **Bevelled boxes.** Every edge has a visible radius (bumpers, caps, pillowed blocks). | Toy scale; light catches edges, so shapes read without textures. |

## 3. Palette

Global tokens (`Art.*`, same meaning in every district):

| Token | Colour | Use |
|---|---|---|
| `THREAT_CALM` | ice blue `#9EDBFF` | guard visor at rest, cones at rest |
| `THREAT_CURIOUS` | amber `#FFAD2E` | suspicion rising |
| `THREAT_ALARM` | red `#FF3338` | alarm, spotted |
| `LOOT` | warm gold `#FFC74D` | loot halo, valuables, payout |
| `INTERACT` | mint `#6BFFD1` | co-op devices, plates, switches (Phase 2: unify the device lights on it) |
| `GRAPHITE` | `#292A30` | the crew's heist kit: gloves, soles |
| Crew colours | `Gfx.PLAYER` (blue / orange / green / pink) | stripes, beanie, glove cuffs, toe caps, iris tint |

Rule: **red, amber and ice-blue are reserved for threat.** No red props in the playable
space unless they are danger (fire extinguishers are allowed: small, wall-mounted). Gold is
reserved for loot and the UI's money.

Per district (60 / 30 / 10: dominant / secondary / accent):

| District | Dominant (shade) | Secondary (light) | Accent | Status |
|---|---|---|---|---|
| **Docks** - moonlit harbour warehouse | deep teal painted steel, slate concrete | warm sodium pools, putty-grey block | safety yellow (bumpers, keep-clear lines) | **slice done** |
| Bank - after-hours marble hall | bottle green, walnut | cream marble, warm brass light | brass | **done** |
| Museum - closed gallery | oxblood, warm stone | warm gallery spots, honey oak | gilt, cool moonlit skylights | **done** |
| Casino - back of house | aubergine, black lacquer | warm tungsten, taupe marble | one magenta-violet neon | **done** |
| Hideout - The Print Shop loft | ink-blue painted brick, deep ink ceiling | paper-white plaster, honey planks, warm desk lamps and string lights | crew colours on posters; painted steel-blue beam carrying the neon | **done** |

## 4. Value and contrast (readability rules)

1. **Value groups, not textures, carry the room:** floor = lightest mid value, lower walls =
   mid, upper walls = mid-dark, ceiling = darkest (but never black: the beams must read).
2. **Characters sit one value step off their background** and always get the cool rim
   (`SATIN rim_add`), so a crew member reads against a warm wall and a cool one.
3. **Interactables pop by colour, loot pops by light:** devices use the mint accent
   emissive; loot has the gold halo (`ArtKit.loot_glow`) plus its own small light.
4. **Threat is the only red** and the only thing that flashes (alarm bulb, visor).
5. **No high-frequency detail on anything smaller than a crew member** (it shimmers in
   motion and reads as noise at 1080p). Detail frequency: ~0.15 m minimum (corrugation),
   0.3 m blocks, 2 m slabs.
6. Squint test: blur a gameplay shot to 64 px wide. You must still see the crew, the
   guard (and its eye colour), the exit and the loot.

## 5. Lighting recipes

All districts: Forward+ AgX tonemap, `Look` LUT per district, glow threshold 1.35 (emissives
bloom, lit bodies don't), SSAO on High+, volumetric fog on High+ only, no SDFGI / VoxelGI
in play (cost, leaks on thin generated walls); lightmaps are impossible on dealt maps.
"Baked-feeling" light is faked: floor contact-shadow map (`occ_map`), wall bounce emission,
soft AO bands at the wall foot and head.

**Docks (implemented, `ArtKit.THEMES["docks"]`):**
- Key: ceiling high-bay sodium spots `#FFB36B`, energy 7.2, 5 shadowed.
- Fill: ambient `#6688B8` x0.8 of the base play ambient (cool shade, not black).
- Rim: moonlight directional `#80ADFF`, 0.42, pitched -32 deg (rims the crew's tops and
  catches the corrugation).
- Fog: depth fog `#0D1620` (blue-black), volumetric albedo `#BDD6FF`.
- Grade: `docks_toy` (teal shadows, warm highlights, contrast 1.1, saturation 1.02).
- Compatibility: same recipe; the existing COMPAT ambient / exposure lift applies.

**Decided (Phase 1 review):** palette A (moonlit teal / slate with warm pools) is the template
for every district; the warm "sodium night" alternative was rejected and removed.

**Bank (`ArtKit.THEMES["bank"]`), "after-hours marble hall":**
- Surfaces: walnut raised-panel wainscot (`lo` 1) under bottle-green plaster bays framed by
  a raised moulding with a cream crown band (`up` 1); cream / pale-sage marble in 1 m tiles
  with bottle-green keystones and a brass inlay line (`floor` 1); bottle-green carpet with a
  low-contrast 1.4 m diamond lattice and a faded gold thread (`carpet` 2).
- Kit: a polished brass chair rail, rounded walnut pilasters with brass feet on convex
  corners, a coffered ceiling (beams both ways), brass pendant globes.
- Key: globes `#FFC280`, the same lamp rig as docks. Fill: ambient `#7A8C99` x0.72.
  Rim: moonlight `#99BDFF` 0.34. Fog `#0F1414`. Grade `bank_toy` (slight teal shadows,
  warm highlights, contrast 1.08, saturation 1.04).
- Iteration notes: the first pass read teal-monochrome (too much blue in the fill and the
  grade, cold marble); the carpet lattice at full brass was the loudest thing in frame and
  is now a 35 % faded thread.

**Museum (`ArtKit.THEMES["museum"]`), "closed gallery":**
- Surfaces: a warm sandstone ashlar dado (`lo` 2: 1.2 x 0.45 m courses, fine joint) under
  oxblood bays with a raised moulding and a gilt crown (`up` 1); honey-oak basket-weave
  parquet with a walnut border band (`floor` 3); a deep oxblood lattice carpet with a dull
  gold thread (`carpet` 2).
- Kit: a gilt rail, sandstone pilasters with gilt feet, black gallery track spots
  (`lamp` "track"), a coffered ceiling with every other bay a moonlit skylight (`sky`):
  the cool counterpoint to the warm spot pools.
- Key `#FFD6A3`; fill `#80859E` x0.75; rim moonlight `#8CB3FF` 0.42 pitched -40 deg (it falls
  through the skylights); fog `#0F0F14`; grade `museum_toy`.
- Iteration notes: the first carpet was bright orange-red with a loud gold thread (now deep
  oxblood, a dull thread); the skylights were a touch strong; the parquet read pink under
  the cool fill and was warmed.

**Casino (`ArtKit.THEMES["casino"]`), "back of house after the floor closes":**
- Surfaces: deep plum-black lacquer raised panels (`lo` 1) under aubergine bays with a
  champagne crown (`up` 1); warm taupe marble tiles with plum keystones and a champagne
  inlay line (`floor` 1); a plum ring-and-dot carpet with a dull thread (`carpet` 4).
- Kit: one neon accent: a slim magenta-violet tube along every wall (`rail` "neon",
  unshaded, it blooms; no light of its own); black lacquer pilasters with champagne feet;
  warm tungsten drum pendants (`lamp` "drum").
- Never red: the old casino was red damask on red carpet; red is reserved for threat.
- Key `#FFBD7A`; fill `#85789E` x0.75; rim `#9EA8FF` 0.3; fog `#120F17`; grade `casino_toy`.
- Iteration notes: the first pass read near-black (lacquer and aubergine too dark) with loud
  gold carpet rings and cold marble; walls lifted, rings quietened to 24 %, marble warmed.

## 6. Materials

- **Stylised PBR, not toon.** Satin paint and vinyl, roughness 0.3-0.7, metals 0.3-0.6 with
  broad highlights. No cel bands, no ink outlines (outlines fight the lighting and look
  retro).
- **No photo albedo on small props** (new look strips scan albedo to one painted colour,
  softens normals x0.45). Large surfaces use procedural, low-frequency patterns only:
  pillowed blocks, trapezoid corrugation, slab joints with a bevel.
- **Every edge has a radius.** Kit: hazard corner bumpers on convex wall corners, a rounded
  kick rail at dado height on every exposed face; seamless matte wall caps with a light
  "cut line" along every edge that faces a room (an architect's model cut through the
  walls: from above, rooms read as clean outlines, not a quilt of cushions).
- **Decals / trims as geometry or shader, not Decal nodes** (Compatibility has no
  decals): the keep-clear line is traced from the contact-shadow map, stripes are shader
  bands.
- Glass / water / neon (Phase 2): glass = dark tint + one bright fresnel edge, no refraction;
  water = flat deep colour + scrolling soft caustic bands + rim foam; neon = emissive tube
  + matching small light, never more than one neon colour per room.

## 7. Crew spec: the loaf raccoon

(Since 2027-01-02, chosen by the user. Everything below that still says "egg" is about the same
figure: the joints, moves and emotes are unchanged, only the body is new: `scripts/loaf.gd`.)

- **The joke is that nobody is home.** A very wide, flat-topped loaf; tiny eyes far apart, one
  looking at you and the other at something else; a mouth that is a short straight line. No smile
  at rest, no heavy lids (they read as sad), no blush. Scared: both arms straight up, two buck
  teeth, "aaa". Happy: eyes wide open, never squinting.
- About 1.0 m wide, 0.82 m to the top of the head; forward is -z. Ringed tail that wags with the steps.
- **One painted skin** (`Loaf.PAINT`): fur, mask, jumper and outfits are drawn by a shader on one mesh,
  so clothes never clip and a figure costs few draws. Fur is matte; black fur must not shine.
- **Arms** are one bendy tube each (`Loaf.NOODLE`), from the shoulder to the paw that
  `Cute.animate_thief` places; `Loaf.outside()` keeps the paw out of the belly.
- **Colour**: every player picks their own, free (wardrobe, first page); it is theirs everywhere, in the
  names and markers too (`Cosmetics.apply_colours`). "Surprise Me" is the seat's colour.
- **Outfits** may have any colours (the user: they needn't tell players apart). Plain clothes (stripes,
  dots, pinstripe, solid, camo) are in the chosen colour. A new outfit: an item in `Cosmetics.ITEMS`,
  a number in `Loaf.WEAR`, its paint in `cloth()`, its sleeves in `Loaf.sleeve()`, loose parts in
  `_costume()`. Banana and shark cover the head, so they take the place of the hat.
- First person: the arms hang out of sight while you walk. A paw on its sleeve reaches in from the
  corner to do something (one to use, throw or aim; both to carry, grip or pick a lock). Your belly
  shows only when you look down.
- Guard players are the same raccoons in a navy uniform and cap.
- Pictures: `tests/playtest/loaf_shots.gd` (moods, every item), `wardrobe_pages.gd`, `hand_shots.gd`.
- Emotes (Phase 2): wave, thumbs-up mitt, "shh" (mitt to mask), victory hop, slumped
  "busted"; each 0.6-1.2 s, squash-and-stretch first, then secondary motion on the pompom and
  mask tails.
- **Acting (`Cute.animate_thief`, render-only).** A hop in every step; squash-and-stretch on
  setting off (crouch, then stretch into the lean) and on pulling up (tip forward, settle);
  pupils lead into a turn; blinks. Reactions (`Cute.trigger`, timers in the character's dict,
  started from sim state Heist3D only reads): **spotted** = eyes squash then pop wide, a
  startled jump feet and all, mitts up, a sweat drop sliding down beside the eye; **loot** =
  a happy squish and bounce, happy squint, a wide grin, mitts up; **jump** (vent / grapple) =
  anticipation crouch then stretch; **land** = squash and settle; **shove** = rear back then
  lunge, both mitts forward; **toss** = wind up, fling; **shoved** = a stumble wobble;
  **cuffed** = dizzy rocking, swirling pupils, three little stars; **echo spawn** = a soft
  pop-in with overshoot. **Idle** after 3 s still: look around, a wobble with a toe tap, a
  stretch, a little hop (one every 4.5 s). Extra parts (drop, stars) are made on first use and
  hidden otherwise: no draws added at rest. Review sheet: `tests/playtest/crew_reactions.gd`.
- **Emotes (`Cute.emote`, `Cute.set_slump`, render-only):** wave (right mitt up, wagging),
  thumbs-up (a mitt pumped at the chest: the mitts have no thumbs), "shh" (mitt to the mask,
  a sly side look), victory hop (crouch, a high hop with a twirl, mitts up); "busted" is held:
  slumped forward, arms hanging, droopy eyes, a sulky tilt. Triggered from moments the game
  already shows (Heist3D._crew_moments): victory / thumbs-up staggered on the win card, the
  slump on a fail card, a wave from whoever pings; wave / thumbs-up / shh also come up among
  the idle fidgets (heist, lobby, hideout). **Loot twinkle:** four gold glints spiral up off
  the lifted loot. **Echo materialise:** the pop-in plus a ghost-tinted floor ring that
  spreads and fades; echoes standing when a loop starts (hud_fx "loop_start") pop again.
- **Mitts** are one mesh each (`Cute.mitt_mesh`: palm + a stubby thumb standing up on the
  inner side): one draw per hand, and the thumbs-up reads.
- **Hideout life:** crewmates in a menu sit on the lounge sofa (`Cute.set_sit`: lifted onto
  the cushion, leaning back, feet dangling, a foot swing among the fidgets); a crewmate
  arriving, or walking within 1.8 m of another, gets a wave both ways (10 s per pair).

## 8. Guard spec

**The Night Watchman** (`Cute.watchman()`, replaces the human-faced round guard in the new
look; the other archetypes keep their animal / robot models and get the same visor-light
treatment in Phase 2):
- Stacked rounded cubes (superellipsoid "squircles"), navy vinyl `#1C2445`, a reflective hi-vis
  band, belt + buckle, a shield badge, chunky graphite boots and gloves, flashlight and
  walkie-talkie (same rig keys as before: every pose and animation still drives it).
- **No face.** A black glass visor with two LED eye-slits. Slit shape and colour are the
  state: calm = ice-blue, half-closed slits; curious = amber, opening; alarm = red, wide,
  and the **siren bulb** on the cap flashes. Readable at 30 m, colour-blind safe through shape
  (slit height) as well as hue.
- ~1.5 m: a head taller than the crew, square silhouette, never towering.

**The other guard types** keep their characters (Snoozer dormouse, Sniffer robot pup, Radio
Chief walrus, Lamp Drone, Night Owl: non-human, expressive eyes) and all wear the same
security language (`Cute.threat_band` / `Cute.threat_update`):
- a black glass visor band with two LED pills: the Snoozer's is a sleep mask pushed up on its
  forehead, the Sniffer and the Owl wear it across the brow, the Chief under his cap; the
  Drone's own eyes become the pills;
- a siren bulb where the type already had a light: the Snoozer's pompom, the Sniffer's tail
  tip, the Chief's backpack blink;
- calm / curious / alarm exactly as the Watchman (colour + pill height, bulb flash on alarm).

**Vision cones** use the same ramp (`Art.threat`): ice-blue at rest, amber when curious, red
on alarm, for guards and cameras. The ramp lives in `Gfx.THREAT` and each colour-blind
palette swaps it (protan / deutan: sky blue, yellow, orange; tritan: white, pink, red).
Review sheet: `tests/playtest/guard_lineup.gd` (every type, three states).

**Guard acting (`Cute.guard_react`, every type, render-only):** turning suspicious = a
"huh?" double take (head jerk and tilt, a small hop); going to alert = a startled jump with
stretch and a landing squash, then an alert forward lean while it lasts. Driven on the
model node, which no type animates, so it layers on any guard's own animation.
**Guard emotes** (left hand, head and body only: the right hand holds the flashlight; never
what a guard sees): an "aha!" point at whoever it spotted, a puzzled head-scratch when a
"huh?" times out back to calm, and, rarely (every 25-50 s of calm patrol), a yawn and stretch
with the visor eyes shut.

**Reading as the opposition at 20 m in the dark** (round 5, render only, no new draws):
- every guard gets a **warm coral rim** (`Cute.guard_rim`, the SATIN `rim_tint` instance uniform,
  `Cute.GUARD_RIM`) against the crew's cool moonlight rim: warm edge = them, cool edge = us;
- the Watchman's outline is **top-heavy**: shoulder pads wider than the body and a flat,
  flared peaked cap wider than the head with a long peak, so it never reads as an egg;
- **posture**: a patrol strut, chest out and leaned back a touch (the crew lean forward and hop);
- a calm guard **"feels" a nearby echo** it cannot see: the head slowly turns towards it,
  holds, and when it has gone, a puzzled head-scratch (`Heist3D._echo_sense`; reads the
  actors, writes only the figure; not in the browser build).
Review: `tests/playtest/guard_shots.gd` (`old` = rim off), `crew_reactions.gd only=gsil`.

## 9. VFX language

- Soft, round, additive; no sparks or debris (toy world). Loot: pulsing gold halo with a
  slow four-point twinkle. Threat: hard-edged, flat-coloured cones and beams (the only
  sharp VFX). Gadgets (Phase 2): each gadget gets one signature colour from the token table
  and one shape (smoke = soft spheres, EMP = expanding ring, decoy = bouncing hologram egg).
- Every VFX must work unshaded / additive so it is identical under Compatibility.
- **HUD game feel** (`scripts/hud_fx.gd`, render only: it watches state, never writes it):
  loot = gold four-point twinkles and a `+$` chip that flies to the haul, which squashes;
  echoes = ghost-tint chips that pop in (rewind, the frozen LOOP N banner); threat = edge
  pulses (spotted: one hard red beat and a `!`; police: red / blue at 1.25 Hz for 3 s, then
  a slow red breath), never a full-screen strobe; success = mint / green rings. Sparkles are
  one polygon each, at most 28, none on Particle density Low. Reduce flashing (`Gfx.calm_fx`)
  keeps every wash faint; Reduce motion (`Ui.calm_motion`) turns squash, shake, hops and
  flying chips into fades. Review sheet: `tests/playtest/fx_shots.gd` (`calm`, `lite` args).
- **Reactive menus** (`Ui.hover_press`, `Ui.sel_bump`, `Ui.press_k`): a row or card hops when
  it gains focus (hover, keys, the stick, a tap) and squishes when confirmed (`Ui.pressed_at`,
  set by the HUD on Enter / A / a click: the focused `Ui.card` shrinks ~7 % and springs back).
  The **crew peek** (`scripts/menu_peek.gd`): on the title, every 9-16 s (18-30 s on `Ui.lite`)
  one of the egg crew leans in from the right edge, hangs upside down from the top or pops up
  under the job cards, looks at the menu, blinks twice, waves a graphite mitten and ducks back
  (2.8 s). Drawn flat in the crew palette (seat colour, cream stripes and cuff, ink mask band).
  A spot is used only if it clears every hit rect the HUD drew and the wordmark; gone the
  moment a menu opens over the title. Reduce motion: a fade and a blink, no slide or wave. Its
  own canvas layer above the browser's still title shot, so on the web a peek redraws only itself.
  Review: `tests/menus_music_shots.gd` (`pc`, or `--touch phone` at 1688x780).
- **Echoes** (the signature): the hologram shell (Cute HOLO) has a fresnel body, a tight bright
  rim on top, and a few math-only twinkles drifting up (no texture samples). The **tint ladder**
  says which loop an echo is from: loop 1 the echo teal, loop 2 periwinkle, loop 3 violet,
  loop 4+ pink (instance uniform `echo_k`, set in `Heist3D._make_character` from the echo's tag;
  never threat red or loot gold). A walking echo leaves a faint trail of 10 shrinking wisps in
  its ladder colour: one additive MultiMesh per echo (one draw), which drains away when it stands.
  Review: `crew_reactions.gd only=echoes`, `echo_shots.gd`.
- **Usable things breathe**: the LED on a safe that can be cracked, a keypad that is not yet
  solved, and a lever that is not yet thrown glow the interact mint (`Art.INTERACT`) with a slow
  0.65–1 breath (`Heist3D._idle_pulse`, steady under Reduce flashing). Red stays for threat
  (a keypad strike still flashes red). Floor buttons breathe in their channel colour.
- **Small life** (round 5, render only, none in the browser or on Particle density Low): one
  pooled additive MultiMesh (`Heist3D.puff`, 40 puffs, one draw) makes soft dust rings on
  landings and puffs behind sprint footfalls, and the vault door's **gold sparkle burst** as it
  clears the frame, after a heavy rumbling start. Ordinary doors stretch as they whoosh up and
  land with a squash; a vent grille squashes when someone climbs through.
- **Overlap** (round 5): the pompom and the mask tails ride a damped spring (`Cute._overlap`):
  they swing out on a turn and lag a hop; the carried loot bag sways with the waddle and
  thumps after each hop. `Cute.secondary = false` gives the "before" for review sheets
  (`crew_reactions.gd only=overlap [old]`). Gentler under Reduce motion.
- **The caught moment** (round 6): being cuffed pops the crew member up, squashes them flat and
  wobbles them into the dizzy stars, with the sweat drop (rx `caught`); the guard who got them
  does a "gotcha!" fist pump and a smug hop (rx `gotcha`). **The rewind**: the live crew run
  back along their path leaving the same ghost-teal trail as echoes (desktop only).
- **Hideout life** (round 6, desktop only, none in the browser): a mug on the coffee table
  steams (six additive wisps, one draw) and three plump fish potter about a lit tank east of
  the sofa (one merged mesh plus one MultiMesh).
- **Wardrobe in first person** (round 6): `Cute.fp_mitt(col, side, look)` and `fp_belly(col, look)`
  wear the outfit (knit, jet with its gold cuff, coloured mitts; the body pattern on the belly
  hint), so what a player bought shows where they see it most. Review: `fp_wardrobe.gd [old]`.
- **The emote wheel** (round 7; hold T, pad D-pad left): eight original, meme-flavoured emotes
  in wheel order, clockwise from the top (`Cute.WHEEL`; the order is part of the recording
  format: append, never reorder): Party (crouch, big jump, arms up, confetti), Twirl (two
  turns on one toe, arms out), Flex (belly puffed, mitts pumping at the shoulders), Smug slide
  (leaning back, half-lidded, gliding backwards on alternating feet), Faint (a wobble, a stiff
  keel over sideways, legs kicking in the air, a tiny ghost puff floats up, then a sheepish
  spring back), Egg roll (tuck, a forward roll about the body's centre, ta-da), Side-eye (a
  slow suspicious lean and a sidelong squint), Bonk (mitt up behind the head, then down on
  the nearest crewmate in front, who squashes flat with dizzy stars, rx `bonked`). Render and
  sound only: they never stop movement and the sim never reads them; the pick rides in the
  input frame (bit 31 plus the digit field, `Actor.emote_bits`), so other peers get it
  through the lockstep and **echoes replay their emotes** in later loops. Faint, roll and
  slide move the whole figure through the `model` node (feet included), reset once after.
  Browser: the body and hand motion only (existing nodes); no confetti, no ghost puff, no
  bonk stars. Review: `crew_reactions.gd only=wheel`, `emote_shots.gd`.
- **Hideout idlers** (round 7, desktop only): a seat nobody plays is filled by its crew member
  at a station, in the seat's colour: A tinkers at the workbench, B naps on the sofa (a "z"
  drifts up), C feeds the fish, D studies the city map. Decoration only, never players or in
  the sim; one steps away the moment a real crewmate takes the seat; awake ones wave when you
  walk up. **The wall clock** moved beside the street door (its lamp hid the lower half and
  the door's name tag the upper) and has a dial of our own (cream face, twelve ticks, ten
  past ten) with a red second hand that ticks once a second. Review: `hideout_art.gd solo`.
- **First-person mitts** react like the third-person crew: a squish on a grab, a flinch up and
  out when spotted, a lunge on a shove, plus the walk bob. All are scaled to 30% under Reduce motion.

### Round 8: social moments, guard fidgets, emote sounds, district ambience
- **Crew and echoes** (`Heist3D._crew_social`, every 6th frame, render only): each figure gives
  its nearest neighbour (within 2.6 m) a 1.6 s glance (pupils plus a small head turn). An echo
  meeting its own live player gets a startled hop with wide eyes ("meet"). The alarm edge makes
  the live crew hop with the sweat drop. The rewind makes everyone dizzy: spinning pupils, a
  woozy wobble and a slow blink. Loot pick-up adds a proud chest-out after the twinkle.
- **High five:** a Party within 1.8 m of a crewmate's running Party. Both lean in and slap with
  the near mitt while the other mitt fist-pumps, with `crew_high5` and a gold spark (the spark
  is desktop only).
- **Guards:** calm fidgets every 14–30 s rotate yawn, watch check (wrist up, head down, taps)
  and stretch (tiptoe, arms up, shake out). "Gotcha" ends in a smug twirl. The sign builds from
  a gold "?" that warms and trembles faster, to "?!" above 0.72, to a red "!" that pops in
  with an overshoot.
- **Emotes:** an anticipation squash and a springy settle on each. Each emote has a short
  piano gesture on the score's recorded piano (`tools/audio/emote_sfx.py` writes
  `sfx/emote_<kind>.ogg`). A quiet crew voice sits under Party, Flex, Faint and Side-eye.
- **District ambience** (`Heist3D._build_ambience`): one additive MultiMesh of 32–320 specks,
  shader-animated with no CPU. Museum: warm dust. Bank: fine cool dust. Casino: chip-colour
  winks. Docks: teal spray on the wind. Specks fade out within 2.5 m of the camera.
  **Desktop only:** none in the browser, on phones or at Particle density 0.

### Round 9: the end of a heist, loot grabs, echo poofs, doors and lasers
- **End scenes** (`game._crew_beat`, `Heist3D._end_scene`, `Hud._draw_tally`). These are
  render only: local display timing off the result the sim already decided, so online peers
  never wait. Any key, button or tap skips to the card. Each beat fires once as the scene
  clock passes it.
  - **Win, 4.0 s:**
    - A low hero shot drifts round the crew and eases in.
    - 0.2–1.4 s: each egg's own celebration, staggered (victory, twirl, flex, thumbs, party).
    - 1.25 s: the carrier hoists the bag over its head and shakes it.
    - 1.5–3.0 s: nine coins and gems pop out, one every 0.16 s. They arc down into the
      "Haul" plate, which counts up with a squash per landing.
    - 3.3 s: a group cheer (crouch, leap, arms up, a gold ring of dust).
  - **Caught, 0.55 + 3.2 s:**
    - The "!" flash, then an eep freeze.
    - 0.6 s: a panic hop.
    - 1.0 s: the bag slips off, bounces and tips over, and the nearest guard does its gotcha
      twirl.
    - 1.6 s: a soft slump. The egg rocks, wet eyes become a sad squint, a tear rolls and
      dizzy stars circle.
    - The camera frames just the caught egg and pushes in.
  - **Caught, review fixes:**
    - The camera (`game._caught_frame`) sits at face height, a touch below the eyes, 3/4 in
      front of the caught egg. It takes the side away from the nearest guard, so the guard
      twirls in the background, and avoids crewmates and walls. It pushes in from 2.7 m to
      1.9 m.
    - The egg turns to face the camera (`yaw_over`) and slumps by sitting back and tilting
      sideways, so the face, the tear, the squint and the stars stay in view.
    - The dropped bag lands on the floor at the egg's side and stays there.
    - Only the caught egg slumps. The others raise their mitts to their cheeks ("oh no").
  - **HUD:** during both scenes the top bars and the timeline dim to 12%. They come back with
    the card. The Haul tally stays bright, and its pieces fly from the bag's projected screen
    position.
  - **Browser and phone:** the same poses and timing. World sparkles are dropped (`puff()`
    is off there), and the HUD tally keeps its icons with sparks set by the particle density.
- **Loot grab:** the loot hops over the head into the bag (0.3 s). The bag pops on with an
  overshoot and grows 8% fuller with each grab in the loop (up to 5).
- **Echoes:** a teal poof of motes when an echo pops in at the loop start, or leaves mid-loop.
- **Vault door:** grey dust kicked off the sill under the gold burst.
- **Lasers:** switching takes a 0.4 s stutter. Switching off, the beams sputter and thin;
  switching on, they blink in.

### Round 10: the guard cast's uniforms, a real walk, first-person mitts, the briefing's framing
Render only. No sim, collider or protocol change.
- **Fitted clothes** (`GuardModels.zone` / `patch` / `on`): clothes are cut from the ellipsoid
  they sit on, a few cm proud, with a rounded hem. Never put a second sphere inside the body
  for a belly or a coat: only a jagged sliver of it shows (the Chief's navy uniform, the
  Owl's chest and the Snoozer's tummy were all buried that way).
- **The cast:** the Chief wears a double-breasted dress coat (gold hem, belt, tie, medal
  ribbons, epaulettes, cuffs), a brush moustache and real tusks. The Snoozer has a cream tummy,
  striped pyjama bottoms, slippers and a badge. The Owl has a navy night-shift cape, a barred
  chest, a heart-shaped facial disc, wings on joints and toes. The Sniffer has a K9 harness;
  the Drone a navy lid and prop guards. The cat's ears are pointed and all tails are attached.
- **The visor band** curves round the brow (`threat_band(..., bend)`) and has a strap.
- **Merged figures** (`GuardModels.bake`, in `Heist3D._make_guard`): one mesh per colour and
  joint. A part that something animates by itself must be on the `keep` list (lids, `blink`).
- **Walks come from the ground covered** (`Cute.gait`, `Cute.step_foot`, `GuardModels.GAIT`):
  planted foot flat, the other peels off heel first and lands toe up; the body rolls over the
  standing leg and the head stays level. A guard standing still breathes (the Watchman used to
  march on the spot). Dogs and the cat trot on diagonals.
- **Body language:** the Snoozer nods off on its feet and jerks awake; the Owl holds its head
  still, snaps to a new heading, and lifts its wings on alarm; the Drone noses into its own
  thrust with the lamp on a gimbal, so its pool of light stays put.
- **First-person mitts** (`Cute.fp_mitt_mesh`): fingers reach forward, thumb along the inner
  side, matte. The figure's own mitt read as a bomb with a fuse from behind the wrist.
- **The briefing frames what is scouted** (`game._scouted_bounds`), growing each loop, in the
  clear column between the cards when the map is compact.
- Review: `guard_lineup.gd [walk]`, `guard_cast_shots.gd`, `art_shots.gd ov_only`.
  Test: `tests/guard_look_test.gd`.

## Round 11: the title's crew and the big floors

- **Title** (`scripts/title_scene.gd`): the camera stands at eye level in the most open spot of the map behind the
  menu; the four crew eggs wait there and player A's echo copies A's emotes 0.55 s later. The first screen shows who
  you play and what an echo is. The crew keeps right of the menu and above the job cards. On a phone the
  job cards fill that half: two of the crew and the echo stand in the job grid's empty last place, through a shifted
  lens (turning the camera there stretched the eggs). Lights Out jobs keep the view of the whole map. New clothes from
  the wardrobe show here at once. Web lite holds the picture still once it settles, as
  before, and gets no key light.
- **Floors** (`scripts/props/floor_art.gd`): up to four flat centrepieces per map: a brass medallion (bank), painted
  bay markings (docks), a parquet star (museum), card suits (casino). They must stay **flat**: a big floor may look
  furnished, never like it offers cover. They keep clear of walls, plates, consoles, belts and every other device.
- Tests: `tests/title_scene_test.gd` (both), `tests/props_test.gd` (the meshes). Review shots:
  `tests/playtest/title_shots.gd`, `tests/playtest/floor_shots.gd`.

## Round 13: the win's group shot, the grin and the hideout's walls

- **The win** (`Heist3D.plan_huddle`): the crew near whoever has the loot scamper into a row beside them, and the camera
  stands low and only as far off as the row needs (`game.hero_dist`). Render only: `render_pos` is offset, the sim's
  places never change. Nobody walks through a wall; an egg round a corner celebrates where it stands.
- **The grin** (`Cute.grin_mesh`): an open smile with a tongue for a win (`c["joy"]`), a loot grab and the cheerful
  emotes. The resting face is a small curved smirk (`Cute.smirk_mesh`; the old straight tilted line read as a frown); the "o" stays for a fright.
- **The hideout's walls** (`scripts/props/wall_art.gd`): a gig poster of the crew, a night print of an egg and its fading
  echoes, a city map with tonight's route, and real tools on the workshop's board. Pictures show the game's own cast
  and idea, never abstract filler.
- **The ready mat's** words slide round its edge to face whoever looks.
- Tests: `tests/win_scene_test.gd`. Review shots: `tests/playtest/end_scene_shots.gd` (`crew=1` for solo),
  `tests/playtest/wall_art_shots.gd`.

## Round 15: a wall at your back, and the egg world's old masters

- Third person (heists and the hideout): with less than ~1.7 m behind you the camera rises 0.6 m and steps
  out to 0.85 m, eased, so it looks past your body instead of through it (`PlayerView.TP_TIGHT*`,
  `game._tp_xform`, `HideoutWorld._player_cam`). Right against a wall your egg is out of the picture.
- Heist paintings: eight canvases after long out-of-copyright classics, with egg townsfolk (never the masked
  crew), in the plain and the museum frames (`WallArt.master`). Everything is cut at the canvas's edge.
- Tests: `tests/tp_camera_test.gd`. Review shots: `tests/playtest/r15_shots.gd`.

## Round 16: the way into the vault

- One door in the building is round: the vault's (`VaultEntry.cell`). Gold ring, lit "VAULT" board on both
  sides, a lamp per thing to do (red, then green), the channel marks its switches carry. Glowing
  materials only, no light nodes, so the web build draws it too.
- The door itself takes no key press, and says so: a "Vault locked" card with what opens it.
- The goal chip turns from "Find the vault" to "Open the vault: ..." once the door has been seen. A marker
  only ever stands on a switch someone on the crew has seen, and sits over it, never on it.
- Guards' speech bubbles show only for guards the crew can see.
- Key doors are ordinary doors with a big brass padlock. Every shut door says what opens it up close.
- Anything set in a wall (switch, keypad, sensor) has its marker and prompt on the wall's face, not in the
  middle of the wall cell. A goal behind a wall is marked at the doorway on the way there.
- Props never look like something to use: cash machines are switched off. Switches glow in unlit rooms.
- A drop has lit upper walls, light bands and a low chain of posts: flat dark walls read as floor.

Blind playtests (subagents with screenshots and keys only) found all of these; retest with a fresh one.

## 10. Camera and post

- FOV 62 play / 40-50 for close-ups and menus. Third person over the shoulder at the crew's
  face height (`TP_PIVOT` 0.85 m): the world is seen at toy scale.
- Bloom threshold 1.35, intensity 0.6: emissives only. Vignette + fine grain stay as is.
- LUT per district (`Look.GRADES`), alarm and police grades as before.
- **DOF / tilt-shift only in menus, the title, the hideout preview and the briefing
  overview** (sells the miniature from above); never in play (readability).
- **The diorama from above (title + briefing overview):** the whole map stands on a dark
  lacquered plinth with a brass band under its top edge, on a dark table with a soft pool
  of the district's shade colour round it (`ArtKit.build_plinth`, unshaded: no shadow
  breakup, cheap; shown only by `Heist3D.set_overhead`). Unscouted cells are a dark felt
  dust sheet, softly quilted per cell, with a fine ice-blue frontier line (the calm
  threat colour) where it meets what the crew has seen; it gives nothing away about what
  is under it. Thin lines are at least ~2 px at 1080p so they hold up without MSAA.

## 11. Do / don't

| Do | Don't |
|---|---|
| Round every edge you can see | Knife-edged boxes and flat untextured planes |
| Low-frequency procedural patterns | Photo-scanned albedo on small props, grime overlays, noise speckle |
| Cool shade + warm pools + one accent | A single colour cast over the whole room (the old orange docks) |
| Reserve red / amber / ice-blue for threat | Red decoration in playable space |
| Keep the crew round, small and non-human | Humanise them, scale them up, add arms or faces |
| Squint-test every shot | Judge a room from a still with no characters in it |
| Geometry or shader trims | Decal nodes (no Compatibility support) |
| Lights: few, shadowed keys + cheap fills | SDFGI / VoxelGI / extra shadowed lights in play |

## 12. Research notes (techniques, no copied art)

- Valve, *Illustrative Rendering in Team Fortress 2* (Mitchell, Francke, Eng, NPAR 2007) and
  *Stylization with a Purpose* (GDC 2008): readability in three tiers (colour grouping,
  silhouette, detail where the eye goes), a view-dependent rim term on characters, warm / cool
  world split. Basis for the crew rim and the shape table.
  <https://www.advances.realtimerendering.com/s2007/Mitchell-IllustrativeRenderingInTF2(Siggraph07%20Course%20Notes).pdf>,
  <https://cdn.fastly.steamstatic.com/apps/valve/2008/GDC2008_StylizationWithAPurpose_TF2.pdf>
- GDC Art Direction Bootcamp, *Building Worlds Through Shape Language*: abstract shape
  families per faction. <https://www.gdcvault.com/play/1025897>
- GDC 2017, *Art Directing VFX for Stylized Games*: VFX pillars per game (our §9).
  <https://gdcvault.com/play/1024715/Art-Directing-VFX-for-Stylized>
- Godotfest 2025, *Art Direction Crash Course (for non-artists)*: palette limits, value
  first. <https://media.ccc.de/v/godotfest2025-art-direction-crash-course-for-non-artists>
- Godot docs, *Introduction to global illumination*: LightmapGI cheapest but static (dealt
  maps rule it out), SDFGI / VoxelGI real-time but costly and leaky on thin walls.
  <https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/introduction_to_global_illumination.html>
- Trim sheets / modular kits: Roblox environment-art curriculum and polycount: chunkier
  bevels for stylised hard surfaces, reuse over unique detail.
  <https://create.roblox.com/docs/tutorials/curriculums/environmental-art/develop-polished-assets>,
  <https://polycount.com/discussions/tagged/trim-sheet>
- Miniature faking / tilt-shift: blur bands and a high camera read as "toy"; reserve it
  for overview / menu cameras. <https://en.wikipedia.org/wiki/Diorama_effect>;
  stronger ambient for a "figure-like" feel (Unity blog on a diorama-style RPG):
  <https://unity.com/blog/games/ambitious-art-how-mistwalker-fulfilled-their-magnificent-vision-for-fantasian>

## 13. Review shots

```
godot --path . --resolution 1920x1080 --script res://tests/playtest/art_shots.gd -- --no-save tag=before art=old only=docks,h2
godot --path . --resolution 1920x1080 --script res://tests/playtest/art_shots.gd -- --no-save tag=after only=docks,h2
# web demo renderer: add --rendering-method gl_compatibility
```
Views per job: `_overview` (briefing), `_fp`, `_tp`, `_room` (eye level, free camera),
`_crew` (close-up), `_guard`, `_guard_alarm`.
