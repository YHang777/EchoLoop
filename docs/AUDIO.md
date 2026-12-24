# Audio

Echo Loop's sound is one band and one toy box: a small spy-jazz combo (upright and funk bass,
brushes and sticks, vibraphone, Rhodes, piano, organ, strings, brass, a harmon-muted trumpet,
a surf guitar) and soft, rounded, slightly toy-like effects for a crew of eggs. Everything is
original and rendered offline from code (`tools/audio/`); nothing third-party ships
(docs/ASSETS.md). Audio is presentation only: it reads the sim and never writes to it
(`tests/audio_test.gd` plays heists with and without it and compares every tick's world_hash).

## Audit (before this pass)

What the game had: ~60 effects synthesised in GDScript at startup (22 kHz mono square / triangle
bleeps), one 4-bar loop for all music, and a 12-voice pool that dropped new sounds when full.

| Area | Before | Problem |
|---|---|---|
| Music | one 4-bar bass + hats loop for menus and heists alike | no title / hideout / briefing / per-heist music, no tension or chase, no stingers but a "win" arpeggio |
| Loop reset | a falling saw ("rewind") | no musical rewind sting, no echo-spawn cue |
| Footsteps | one noise burst, pitch-randomised | no surfaces, no vents, no guard or echo footsteps, no loot jingle |
| Voices | "huh" and "chat" as two triangle slides | no crew voices at all, no "Hey!" |
| UI | world sounds re-pitched (lever = hover, button = select, drop = error) | no tab, back, toast, purchase, rank-up, stamp sounds |
| Keypads | one beep pitched per digit | no per-key tone |
| Lockpick | reused "button" / "drop" | no pin click or scrape |
| Alarm / police | a 1 s square beep and a 2 s triangle whoop | no siren that closes in, no music reaction |
| Lasers / cameras | silent | no hum, no servo |
| Ambience | none (the intro's rain only) | rooms felt dead; no per-theme air |
| Mix | buses Music / SFX / UI / Voice straight to Master | no limiter or glue, no reverb, no Ambience slider, no ducking |
| Space | distance -> volume only | no pan, no room, a sound from behind = in front |
| Pile-ups | first 12 voices win | 4 players + 12 echoes on one plate could starve the alarm |

## Assets (`assets/audio/`, about 14 MB)

| Folder | What | Format |
|---|---|---|
| `music/` | title, lounge, briefing; `<theme>_calm / _tension / _chase` for museum, bank, casino, docks; `sting_*` (win, fail, spotted, rewind, go, rank_up, purchase) | 44.1 kHz stereo Ogg q6, -16 LUFS (cues) / -14 LUFS (stingers), -1 dBTP |
| `sfx/` | 113 events, 278 files: 1-6 variations each, mono, `name_N.ogg`; `loop_siren_far / near`, `loop_laser`, `loop_servo` | 44.1 kHz mono Ogg q5, one-shots at -20 LUFS (short-term max), mix level set in `Sfx.EVENTS` |
| `amb/` | museum, bank, casino, docks, vent, hideout beds (32 s, seamless) | stereo Ogg q5, -24 LUFS |

Every .ogg is streamed (Godot decodes Vorbis on the fly), so memory is the compressed size;
loops (cues, stems, beds, hums) are flagged `loop=true` in their `.import`.

Rebuild everything: `python tools/audio/build.py` (or `music`, `sfx`, `--only name,...`);
the listening montage: `python tools/audio/demo.py` -> `shots/audio_demo.ogg`; the interactive
montage: `python tools/audio/interactive_demo.py` -> `shots/audio_interactive_demo.ogg`.
The interactive layer's sounds live in `tools/audio/interactive.py` (extra stems, three
stingers, 32 one-shots, the hold tone and four room beds); `build.py` renders them with the rest.

## The score

* **Echo motif**: a falling minor phrase (`MOTIF` in `tools/audio/music.py`) answered by its own
  dotted-eighth echo. Every cue quotes it (vibes in the title, celesta in the briefing, brass in
  chases, reversed in the rewind sting), so the whole game sounds like one score.
* **Title and online lobby** (a light piano waltz, 3/4 at 138 bpm, F major, 72 bars, about 94 s),
  played on a real acoustic piano (FreePats Upright Piano KW, CC0, via `tools/audio/sampler.py`;
  docs/ASSETS.md). No section repeats another's rhythm: oom-pah-pah, rolling broken chords, quiet
  pedalled chords, a bouncy off-beat bridge, then the opening ornamented, its last bar leading
  back round. No drums, horns or synths. It replaced a busy 116 bpm swing cue with horns (kept as
  `cues.title_swing()`), which grated over the minutes a crew spends waiting in the lobby. **Hideout lounge** (92 bpm bossa, F): nylon guitar,
  Rhodes, rim clave, harmon melody. **Briefing** (100 bpm): clock-tick rims, sub pulses, pads,
  celesta motif.
* **Heists**: each theme has its own band and key, three stems of equal length played in sync
  (`AudioStreamSynchronized`):

| Theme | Feel | Calm | + Tension | + Chase |
|---|---|---|---|---|
| Museum | cool jazz, 96 bpm, D minor, big hall | upright half notes, brushes, vibes motif, pad | tremolo strings, pizzicato ostinato, ride, shaker, timpani | walking fills, swing kit, brass stabs and motif |
| Bank | spy-funk, 104 bpm, E minor | muted funk bass, rims, hats, Rhodes | busy 16th bass, clavinet, strings, shaker | funk kit with tom fills, brass, surf-guitar motif, sub |
| Casino | lounge swing, 112 bpm, G minor | upright, brushes, organ comping, vibes | harmon trumpet line, ride, vibes, strings | walking fills, shout-band hits, brass motif |
| Docks | dark surf-spy, 100 bpm, A minor | upright pulse, tremolo twang arpeggio, kick | low strings, timpani, congas, muted brass | driving kit, brass, twang motif, pumping sub |

  Layers: calm = calm; tension (a guard suspicious / investigating / tracking, or a crewmate
  cuffed; held 5 s) = calm + tension; chase (the police are coming) = all three. A change waits
  for the next beat, fades in over one beat and out over two bars. Each loop restarts calm.
* **Stingers** play on the Music bus and duck the score 10 dB: GO (loop start), spotted (the
  alarm), fail (police / out of loops, after the spotted hit), win, rewind (loop reset, the
  motif reversed into a vibes chord), rank up, purchase (on the UI bus).

## SFX coverage

`tests/audio_test.gd` scans the scripts for every `sounds.append(["..."])`, gadget `_say(..., "...")`
and `_play / _play_ui("...")` and fails if any name has no stream.

| Group | Events |
|---|---|
| Interface | ui_move, ui_select, ui_back, ui_tab, ui_error, ui_confirm, ui_toggle, ui_locked, ui_toast, ui_stamp, ui_tick, ui_type, ui_open, purchase, rank_up (menus' old generic names lever / button / drop / unlock / rattle map onto these) |
| Footsteps | step_wood (museum parquet), step_marble (bank), step_carpet (casino), step_concrete (docks), step_metal (vents), 6 each; step_guard (boots, 5); echoes' steps quieter on the theme surface; carry (loot jingle) |
| Crew voices (cute gibberish, per-seat pitch) | crew_yay (grab), crew_hey (ping), crew_eep (cuffed), crew_hmm (wrong code), crew_huff (vent climb), crew_cheer (win), crew_oops (fail) |
| Guards | huh ("Hm?"), guard_hey ("Hey!"), chat, radio (squelch + garbled call), static, snore, sniff, hoot, step_guard |
| Doors and locks | door, unlock, rattle, keyturn, lever, button, climb (vent), click (hidden latch), hum (hidden passage), pick_hit, pick_miss |
| Keypads | key_0 .. key_9 (DTMF-style pairs), beep, code_ok, code_bad |
| Devices (devices.gd) | clunk, creak, mirror, palm, swipe, tape, tape_end, fuse, power_off, power_on, relay, relay_ok, relay_fail, radio_on (a lo-fi jingle), radio_off, ring, ring_back, chute, scale_creak, scale_tip |
| Gadgets (gadgets.gd) | emp, dart, snore, grapple, bang, skates, box, anchor, veil, magnet, jam, goo, chirp, drone_beep, throw |
| Loot | grab, coin, throw, catch, drop, give, fall, carry |
| Alarm and police | alarm (bell), siren (dispatch call + far whoop), loop_siren_far -> loop_siren_near as the countdown runs out, spotted / fail stingers |
| Echoes | echo_spawn (loop start with echoes), paradox (an echo cuffed), rewind sting, ping |
| Security | loop_laser (nearest active laser, positional), loop_servo (nearest camera, louder mid-sweep) |
| Ambience | amb_museum (hall air, far steps, clock), amb_bank (HVAC, tubes), amb_casino (murmur, slot jingles, chips), amb_docks (water, gulls, far horn, rope creaks), amb_vent, amb_hideout (rain on the skylight) |

Repeated sounds have 3-6 variations plus per-event pitch and volume randomisation.

## Mix and engine (`scripts/sfx.gd`, `scripts/audio_buses.gd`)

```
Master  [Compressor -10 dB 2.5:1, HardLimiter -1 dB]
 |- Music      [LowPass, swept]  score + stingers (ducked under stingers, -3 dB under the near siren)
 |- SFX
 |   |- UI       menus, pings, local crew voice, hold tone, lockpick clicks
 |   |- World    [Reverb per theme x openness, LowPass swept]  everything in the building
 |   |   |- Occ1   [LowPass 1.9 kHz]  behind one wall
 |   |   |- Occ2   [LowPass 750 Hz]   behind two or more
 |   |- Voice    [Reverb, lighter]   crew and guard voices
 |   |- Ghost    [HighPass 280, LowPass 5.2k, slap taps 190 / 380 ms, long Reverb]  the echoes
 |- Ambience   [LowPass, swept]  theme beds + room beds
```

* Settings > Audio: Master, Music, Sound effects, Ambience, Interface, Voices; Music: Dynamic
  music, Echo ghost sounds (both on by default); Output device, Mute when in background
  (settings_test covers the buses and sliders; audio_test the two toggles).
* Rooms: `AudioBuses.ROOMS`: a tall stone gallery (museum), marble lobby (bank), damped carpet
  (casino), tin warehouse (docks), a tight duct while you crawl a vent (with the vent bed and
  metal footsteps).
* Space: sim sounds come with their position; `Sfx` pans each against the local player's camera
  (`AudioStreamPlayer2D` voices placed in listener space, re-panned every frame as you turn)
  and rolls them off (inverse distance from 1.5 tiles, soft fade to silence at each event's
  range; out-of-range sounds aren't started).
* Voices: 24 positional + 8 flat. Each event has a priority (alarm 9 ... footsteps 0-1), a voice
  cap and a cooldown; when the pool is full the lowest-priority oldest voice is stolen. The
  game already merges same-name sounds on one tick to the nearest; with the cap, the crew of
  4 plus 12 echoes cannot stack a sample. The Master limiter is the last guard.
* Deterministic sim: the director runs in `_process`, reads `game.state`, `level.guards`,
  `level.police_ticks`, `game.ghosts`, `level.lasers / cams`; it writes nothing back. Random
  variation uses its own RNG.

## Interactive audio

Everything below reads the game and the sim and writes nothing back (audio_test plays H1 / H2
with and without the director, its interactive part running every tick, and compares every
tick's world_hash). The one sim-side change is two sound *names*: a shove now emits `shove`
(was `throw`) and a thrown item landing emits `land` / `land_heavy` (was `drop`); sound lists
are not hashed.

### Signals (10 Hz, `Sfx._signals_tick`)

| Signal | From | Drives |
|---|---|---|
| `sus` | highest guard / camera suspicion meter | tension stem creeps in (up to 0.7) before anyone is alerted |
| `alerted` | guards suspicious / investigating / tracking | tension section (held 5 s) |
| `near` | nearest guard within 9 tiles and at most one wall away: 0 at 7 tiles, 1 at 3 | stalk stem up, the band ducks to 40 % (sneaking = the drums) |
| `carry` | the local player holds a valuable | groove stem; heavy items (bag, gold) also make footsteps heavier (pitch -7 %, +2 dB, a low thud) |
| `escape` | carrying a valuable with the exit within 10 tiles (or the police on the way) | lift stem |
| `left` | loop ticks left | last 10 s: tension at least 0.6 and a clock (tick / tock) on every beat, louder and brighter in the last 3 s |
| `police` | police countdown 0..1 | chase section, chase stem 0.8 -> 1.0 as they close in; siren far -> near |

### The score

* Six synchronised stems per heist (`AudioStreamSynchronized`): calm, tension, chase, plus
  **stalk** (percussion only: a heartbeat kick, brushes / hats / congas, a rim), **groove**
  (the bass gets busy, snaps on 2 and 4, hats), **lift** (high strings, celesta climbs, brass
  swells every two bars). Same song, key and length as the main stems; levelled against calm.
* Horizontal: calm / tension / chase change on the next **bar line**; a chase can't wait, so it
  goes on the next **beat** under the spotted sting. Vertical: a stem rises only on a beat (over
  one beat) and falls at once (over two bars for the main stems, one for the extras). The beat
  grid is the player's position plus `AudioServer.get_time_since_last_mix()` less the output
  latency (headless: a free clock from the cue start). Every section change is logged in
  `Sfx.transitions` (and printed with `--audio-log`).
* Stingers: **near miss** (a reversed cymbal into a suspended vibes chord, ducks 4 dB) when a
  guard's or camera's suspicion rose past 0.2 and faded back to zero without a catch; **vault**
  (strings swell, the door gives, brass and celesta bloom; ducks 7 dB) once a loop, when the
  vault door opens, its wheel turns home or the money bag is lifted; **triumph** (the echo motif
  turned major over a brass shout) replaces the win sting when the police came that loop.
* Filters (Music / World / Ambience low-pass, swept in the log domain over ~0.5 s, disabled at
  20 kHz so they cost nothing): crawling in a vent (music 2 kHz), the tablet up (music 1.5 kHz,
  beds 2.5 kHz), the pause or settings menu over a heist (650-900 Hz and the score -7 dB).
* The rewind: the score's pitch glides 1.0 -> 0.42 over 1.1 s while it fades (a tape slowing),
  under the rewind sting.

### Echoes as ghosts

A sound at a spot where an echo stands (within 1.25 tiles) and no live player is nearer is
the echo's: it plays on the **Ghost** bus 3 dB down (echo footsteps 4 dB up from their old
level), and half the time a **ghost swell** (a reversed reverb tail) rises into it. So you
hear your past selves' doors, keypads, grabs and steps around you. *Echo ghost sounds* off:
echo footsteps are silent and their other sounds play as before.

### Interaction feedback

| Action | Sound |
|---|---|
| Hold-to-use (tape hack, card lift, the vault wheel) | `loop_hold`: pitch 0.75 -> 1.55 and +5 dB as it fills; `hold_done` (two chimes up a fifth) or `hold_cancel` (a soft fall) |
| Lockpick | `pick_tick` tension clicks every 240 -> 50 ms and brighter as the needle nears the sweet spot. Cracking blind without the Contact Mic they tick evenly, so audio never gives the hidden spot away |
| Keypad | each digit its DTMF tone, a step brighter per digit typed; the sim's beep, code ok / bad |
| Devices | every step already sounds from devices.gd (belt, cryptex rings, scale creak / tip, relays, fuses, tapes, radios, mirrors, chute) and is now muffled by walls and ghosted for echoes |
| Gadgets | `gadget_ready` at the start of a loop with charges; `gadget_charge` + ready when a charge is spent and more remain; `gadget_empty` on the last one, and a dry click on pressing an empty slot |
| Pings | `ping` + the crew "hey"; the wheel opens with `wheel_open` and ticks (pitched per choice) as the pick moves |
| Throw | `windup` then `whoosh` from the local hands; the landing by surface and weight (`land_soft` carpet, `land_hard` stone / wood, `land_metal` docks, `land_heavy` for the bag and gold) |
| Shove / stumble | `shove` (a body bump and a huff) where it lands, then `stumble`; a stumble when you are shoved |
| Crew emotes | spotted: `crew_gasp` under the alarm; cuffed: eep; freed: `crew_phew`; the money bag lifted: `crew_high5` (a mitten clap and a squeak); "I'm done": `crew_ready`. Teammates' voices are placed where they stand (24-tile range) with their seat pitch |
| Interface | `ui_hover` on mouse hover in settings, hideout, modes and online rooms; `ui_slider` ticks pitched by the slider value (keys and drag); `ui_on` / `ui_off` toggles; `ui_swipe` tab changes; `ui_buzz` on locked rows (the menus' "rattle" alias); the receipt's counter rolls with `ui_count` ticks (rising) and lands on `ui_count_end` |

### The environment

* **Occlusion**: `AudioWorld.walls(a, b)` counts sight-blocking cells (walls, shut doors) on a
  Bresenham grid line, a thick wall counting once, capped at 3. Cached per cell pair (cleared
  past 8192 entries); re-checked at 10 Hz for the voices that are playing. 1 wall: Occ1
  (1.9 kHz) and -4 dB; 2+: Occ2 (750 Hz) and -8 dB or more. Guard boots, voices and devices
  behind walls are muffled and swell as they come round the corner.
* **Rooms**: `AudioWorld.openness(cell)` (floor share of the 9 x 9 cells around you) scales the
  reverb size and wet (x0.75 .. x1.2), so an alarm rings in the vault hall and stays tight in a
  back office. `room(cell)`: within 6 tiles of the safe and in sight of it = vault (a steel hum,
  electronics ticking); near a security terminal = office (HVAC, a tube buzz, keyboard
  clatter); an open hall = gallery hush (museum) or the gaming floor (casino: crowd, slots and
  chips, swelling -9 -> +1 dB with openness). A second bed crossfades over the theme bed.
* **Siren**: both siren loops are placed toward the nearest exit, so the police come from outside.
* Lasers hum and cameras whirr (louder mid-sweep) as before; doors creak (35 %).

### Cost and voice limits

The director's frame (`Sfx.perf_us`, a GPU run of H2 with bots): about 110 us a frame with
everything on, against about 93 us for the previous (non-interactive) director: the interactive
layer costs ~15-20 us a frame (0.1 % of a 60 fps frame). No raycasts, no
per-frame grid work: signals and occlusion at 10 Hz, rooms per listener cell (cached), filters
only enabled while swept. The pool is still 24 positional + 8 flat voices with per-event caps
and cooldowns (ghost swells: 2, cooldown 0.4 s), so 4 players and 12 echoes cannot pile up.

Live check (GPU, WASAPI, 60 s of H2 with bots, police called at 23 s): the chase entered
6 ms after a beat line, the stalk stem 4-7 ms after its beat, every last-10-s clock tick 0-6 ms
after its beat (the clock is the player position + time since the last mix - output latency).
Run it: `godot --path . -s res://tests/playtest/audio_live.gd -- --no-save --audio-log`
(bots play H2 for a minute; prints each section change and stem entry against the beat grid,
and the director's CPU time).
