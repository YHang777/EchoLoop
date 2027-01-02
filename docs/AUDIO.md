# Audio

Take It Back's music is a small, warm chamber band played from recorded CC0 samples (upright
piano, pizzicato double bass, string sections, clarinet, bassoon, flute, oboe, French horn,
tuba, harp, vibraphone, marimba, xylophone, glockenspiel, timpani and an orchestral and hand
percussion kit; docs/ASSETS.md), and its effects are soft, rounded, slightly toy-like sounds
for a crew of eggs. Every composition is original, written note by note in `tools/audio/`
(cues.py, heists.py, stings.py, trailer_score.py) and rendered offline; only the rendered mixes
ship. The musical effects (interface, feedback, keypads, the alarm, the story intro's hits) are
played on the same recorded instruments (`tools/audio/sfx_rec.py`); foley (footsteps, doors,
impacts, voices, machines) is synthesised from code. Audio is presentation only: it reads the sim and never writes to it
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
| `music/` | title, lounge, briefing, intro (the story film); `<theme>_calm / _tension / _chase / _stalk / _groove / _lift` for museum, bank, casino, docks; `sting_*` (win, fail, spotted, rewind, go, rank_up, purchase, near_miss, vault, triumph) | 44.1 kHz stereo Ogg q6, -16 LUFS (cues) / -14 LUFS (stingers), -1 dBTP |
| `sfx/` | 113 events, 278 files: 1-6 variations each, mono, `name_N.ogg`; `loop_siren_far / near`, `loop_laser`, `loop_servo` | 44.1 kHz mono Ogg q5, one-shots at -20 LUFS (short-term max), mix level set in `Sfx.EVENTS` |
| `amb/` | museum, bank, casino, docks, vent, hideout beds (32 s, seamless) | stereo Ogg q5, -24 LUFS |

Every .ogg is streamed (Godot decodes Vorbis on the fly), so memory is the compressed size;
loops (cues, stems, beds, hums) are flagged `loop=true` in their `.import`.

Rebuild everything: `python tools/audio/build.py` (or `music`, `sfx`, `--only name,...`;
`ECHOLOOP_JOBS=2` caps the worker processes). The music needs the samples first:
`python tools/audio/fetch_samples.py` plus the piano archive (docs/ASSETS.md);
the listening montage: `python tools/audio/demo.py` -> `shots/audio_demo.ogg`; the interactive
montage: `python tools/audio/interactive_demo.py` -> `shots/audio_interactive_demo.ogg`.
The interactive layer's sounds live in `tools/audio/interactive.py` (extra stems, three
stingers, 32 one-shots, the hold tone and four room beds); `build.py` renders them with the rest.

## The score

The standard every cue meets: real instruments (recorded CC0 samples through
`tools/audio/sampler.py`; no synthesised keys, brass or vinyl hiss), an original composition
written note by note, and **no repeating rhythm inside a loop**: each section has its own
accompaniment pattern and its own tune rhythm, so a loop never sounds like one bar going round.
Soft and warm for the menus; the tension and chase layers are urgent but stay musical.

* **Echo motif**: a falling minor phrase (`MOTIF` in `tools/audio/music.py`) the score quotes:
  the creeping bassoon in tension stems, the horns in chase stems, reversed on vibes and harp
  in the rewind sting, turned major on horns in the triumph sting.
* **Title and online lobby** (a light piano waltz, 3/4 at 138 bpm, F major, 72 bars, about 94 s)
  on the upright piano alone. No section repeats another's rhythm: oom-pah-pah, rolling broken
  chords, quiet pedalled chords, a bouncy off-beat bridge, then the opening ornamented, its last
  bar leading back round.
* **Hideout lounge** (a ballad bossa, 92 bpm, F major, 32 bars, about 83 s): upright piano,
  pizzicato bass, soft vibraphone, clarinet, harp, glockenspiel, shaker, woodblock. A: bossa
  bass and piano comping, a vibes tune; B: a walking bass under rolling piano eighths, a long
  clarinet tune; C: quiet, harp spreads and half-note bass, vibes with a glock echo; D: a
  Charleston lilt with woodblock, clarinet and vibes together, a C7 back to the top.
* **Briefing** (100 bpm, D minor, 16 bars, 38 s): tiptoeing pizzicato celli and violins with a
  woodblock clock and a staccato bassoon; marimba eighths under a clarinet; held strings, harp
  climbs and a glock line over a timpani roll; walking pizzicato with bassoon and clarinet in
  octaves.
* **Story intro** (`scripts/cinematic.gd`; 76 bpm, A minor, 8 bars, 25.3 s, seamless loop): the
  old synth loop's shape and level (Am9 - Fmaj7 - Cmaj7 - Em7, two bars each, -19.4 LUFS) so the
  film's per-shot mix holds, now on upright piano, held violas and celli, harp, vibes and
  pizzicato bass: low piano in 3+3+2 / harp rolling eighths / piano on 1 and 2& over a walking
  bass with a vibes echo of the tune / piano triplets under a string swell. The film's musical
  hits are recorded too (`sfx/intro_*.ogg`, at the synth versions' loudness): the freeze-frame
  stinger (a low piano chord, timpani, pizzicato), the echo shimmer (rolled vibes and glock),
  the device clamp (vibes rising), the tape rewind (a reversed piano swell into a cymbal) and
  the title boom (timpani, bass drum, low strings and a vibes A chord). `Sfx` loads them over
  the runtime-built foley (rain, drone, sirens, glass, whoosh, paper, TV).
* **Trailer** (`tools/audio/trailer_score.py`, 112.5 bpm, B minor (written in D minor, played a minor third lower), 164 beats = 87.47 s): an
  original caper written against the cue sheet (`tools/trailer/sheet.gd`), one rhythm per
  section: held strings and a lone piano for the cold open; a timpani, bass drum and horn title
  hit; a tiptoe verse on pizzicato bass and marimba; a reversed piano swell for the rewind; a
  bass drum and snare groove with a clarinet and xylophone hook; spiccato violins, bongos and a
  flute answer through the montage; tremolo celli for the cuffed breakdown; snare and timpani
  rolls and horn stabs for the alarm; sixteenth shaker, spiccato strings and the hook up an
  octave for the escape; a bossa for the hideout; the hook on piano over warm strings for the
  end card. `tools/trailer/music.gd` lays the game's own sounds on top (decoded from the .ogg
  files by ffmpeg) and writes `build/trailer/work/score.wav` (the v3 cut of 2026-12-26 kept the
  length and the section bars, so the same score plays under it); to swap the audio of an
  existing film: `ffmpeg -i film.mp4 -i score.wav -map 0:v -map 1:a -c:v copy -c:a aac out.mp4`.
* **Heists** (`tools/audio/heists.py`): each theme is one 24-bar song in three 8-bar sections
  (A, B, C) with its own band and key, rendered as six stems of identical length played in sync
  (`AudioStreamSynchronized`). Every stem changes its pattern at each section, and the tunes are
  through-composed, so no stem repeats within the loop; all six share one chord sequence, so any
  stack is in harmony.

| Theme | Feel | Calm (A / B / C) | + Tension | + Chase |
|---|---|---|---|---|
| Museum, 96 bpm, D minor, 60 s, big hall | cool chamber jazz, swung | pizzicato bass two-feel / walking / whole notes; brushed snare, ride, triangle; vibes comping, harp eighths, held violas and celli; vibes, clarinet, flute tunes | tremolo violins and a pizzicato ostinato, celli and violas tick-tock with a creeping bassoon motif, high and low tremolo with harp ticks; timpani | spiccato celli in eighths, violins in 3+3+2, syncopated pushes; kit; horn motif, stabs and held chords |
| Bank, 104 bpm, E minor, 55 s | a clockwork caper, straight | marimba tick-tock and woodblock / pizzicato violins off the beat with bongos / harp ostinato with a sixteenth shaker; staccato bassoon, clarinet, xylophone tunes | chattering pizzicato over low tremolo, a bassoon running bass with snare taps, ticking clarinets under held tremolo; timpani | four-on-the-floor gallop under spiccato violins, a cello gallop with tambourine and the horn motif, tutti hits in 3+3+4+2+4 |
| Casino, 112 bpm, G minor, 51 s | lounge swing | piano Charleston / off-beat piano with a walking bass / rolled piano chords; ride, foot hat, ghosted snare; vibes, flute, clarinet tunes | off-beat violin pizzicato with bongos, celli and violas with a high tremolo, tremolo strings with marimba and timpani | walking spiccato celli and a swinging kit, pumping eighths with the horn motif, a horn-and-strings shout chorus with a fill |
| Docks, 100 bpm, A minor, 58 s, tin warehouse | a harbour shanty-spy | rocking harp and tuba oom / walking tuba with marimba off-beats and bongos / held celli and harp spreads; oboe, flute, clarinet tunes | low cello tremolo with timpani and tumba, a creeping bassoon with congas in 3-3-2, tremolo violins with a ticking harp | spiccato celli and bass in 3-3-2 with tambourine, violins over a straight four with the horn motif, tutti pushes with timpani |

  Layers: calm = calm; tension (a guard suspicious / investigating / tracking, or a crewmate
  cuffed; held 5 s) = calm + tension; chase (the police are coming) = all three. A change waits
  for the next beat, fades in over one beat and out over two bars. Each loop restarts calm.
* **Stingers** (`tools/audio/stings.py`) play on the Music bus and duck the score 10 dB: GO
  (loop start: a pizzicato pickup into a horn and string chord), spotted (the alarm: a horn
  diminished stab over tremolo violins, timpani and a cymbal), fail (police / out of loops,
  after the spotted hit: a bassoon and tuba sigh down by half steps), win (a marimba run into
  a horn and string D major, timpani and glock), rewind (loop reset: the echo motif on vibes and
  harp played backwards into a vibes chord), rank up (a glock and vibes climb, a horn chord),
  purchase (two glock notes and a jingle of sleigh bells and tambourine, on the UI bus).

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
| Keypads | key_0 .. key_9 (marimba double-stops on a D major pentatonic), beep, code_ok, code_bad |
| Devices (devices.gd) | clunk, creak, mirror, palm, swipe, tape, tape_end, fuse, power_off, power_on, relay, relay_ok, relay_fail, radio_on (a lo-fi jingle), radio_off, ring, ring_back, chute, scale_creak, scale_tip |
| Gadgets (gadgets.gd) | emp, dart, snore, grapple, bang, skates, box, anchor, veil, magnet, jam, goo, chirp, drone_beep, throw |
| Loot | grab, coin, throw, catch, drop, give, fall, carry |
| Alarm and police | alarm (xylophone and glockenspiel ringing over a snare roll), siren (dispatch call + far whoop), loop_siren_far -> loop_siren_near as the countdown runs out, spotted / fail stingers |
| Echoes | echo_spawn (loop start with echoes), paradox (an echo cuffed), rewind sting, ping |
| Security | loop_laser (nearest active laser, positional), loop_servo (nearest camera, louder mid-sweep) |
| Ambience | amb_museum (hall air, far steps, clock), amb_bank (HVAC, tubes), amb_casino (murmur, slot jingles, chips), amb_docks (water, gulls, far horn, rope creaks), amb_vent, amb_hideout (rain on the skylight) |

Repeated sounds have 3-6 variations plus per-event pitch and volume randomisation.

### Musical effects on recorded instruments (`tools/audio/sfx_rec.py`)

The sounds that are little pieces of music play on the score's samples, so they sit with it
instead of beeping over it. Each keeps its old role, length, variation count and loudness
(-20 LUFS short-term; the dB in `Sfx.EVENTS` is unchanged); `build.py` renders them in place of
the synth versions (`ECHOLOOP_SYNTH_SFX=1` brings those back for comparison).

| Sound | Was | Now |
|---|---|---|
| ui_move / select / back / tab / tick / open, ui_hover, wheel_open / tick | sine "marimba" plinks, glassy sine chimes | recorded marimba, a glock fifth on select, a woodblock tick on tab |
| ui_error, ui_buzz, ui_locked, ui_toggle | triangle and square buzzes, noise clicks | low marimba bonks, low woodblock taps, high / low woodblock |
| ui_confirm, ui_toast, ui_on / off, hold_done / cancel, gadget_ready, ui_count / count_end | sine chimes | vibes arpeggios, glock answers, marimba pairs, a glock ding and tambourine |
| clock_tick / tock (last ten seconds) | sine marimba + noise | woodblock high / low |
| key_0 .. 9 | DTMF sine pairs | marimba double-stops |
| beep, code_ok, code_bad | sine beep, chimes, a square-wave buzz | glock, marimba run, a comic bassoon "uh-uh" |
| alarm | a resonant-filter bell ringer | xylophone and glock ringing in alternation over a snare roll, 2.4 s |
| ping, grab, unlock, ring, palm, chute, scale_tip | sine chimes | glockenspiel |
| echo_spawn, paradox | sine arpeggio, wobbling sines | harp and glock with an echo, a wavering vibes chord |
| relay_ok / fail, drone_beep, jam, radio_on | sine marimba, square blips, a triangle fall | marimba, xylophone, vibes and pizzicato bass (radio still lo-fi) |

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
| `sus` | highest guard / camera suspicion meter | the eased **tension** level (below): tension stem creeps in before anyone is alerted |
| `alerted` | guards suspicious / investigating / tracking | tension section (held 5 s) |
| `near` | nearest guard within 9 tiles and at most one wall away: 0 at 7 tiles, 1 at 3 | stalk stem up, the band ducks to 40 % (sneaking = the drums) |
| `carry` | the local player holds a valuable | groove stem; heavy items (bag, gold) also make footsteps heavier (pitch -7 %, +2 dB, a low thud) |
| `escape` | carrying a valuable with the exit within 10 tiles (or the police on the way) | lift stem |
| `left` | loop ticks left | last 10 s: tension at least 0.6 and a clock (tick / tock) on every beat, louder and brighter in the last 3 s |
| `police` | police countdown 0..1 | chase section, chase stem 0.8 -> 1.0 as they close in; siren far -> near |

### The score

* Six synchronised stems per heist (`AudioStreamSynchronized`): calm, tension, chase, plus
  **stalk** (percussion only: a soft heartbeat bass drum with the theme's hand percussion:
  triangle, snare taps, claves, woodblocks, bongos, congas, log drums), **groove** (the bass
  gets busy over hats, shaker, tambourine or claves), **lift** (high violins and flute, glock
  and xylophone climbs, horn swells and harp glissandi). Written with the main stems in
  heists.py (same song, key and length, a new pattern each section); levelled against calm.
  On a phone (the browser demo) the same six stems play on separate players instead
  (`Sfx.split_stems`): a synchronized stream decodes every stem all the time, and in the
  browser that runs on the game's thread. The calm stem is the clock; each other stem's player
  starts at its position (within 1.5 ms) when the stem starts to rise and stops after a second
  of silence, at most four at once (docs/WEB_DEMO.md "Phone score: six stems, only the heard
  ones decoded"). Same files, same notes, same gains.
* Horizontal: calm / tension / chase change on the next **bar line**; a chase can't wait, so it
  goes on the next **beat** under the spotted sting. Vertical: a stem rises only on a beat (over
  one beat) and falls at once (over two bars for the main stems, one for the extras). The beat
  grid is the player's position plus `AudioServer.get_time_since_last_mix()` less the output
  latency (headless: a free clock from the cue start). Every section change is logged in
  `Sfx.transitions` (and printed with `--audio-log`).
* Stingers: **near miss** (a cymbal swell into a quiet suspended vibes chord, ducks 4 dB) when a
  guard's or camera's suspicion rose past 0.2 and faded back to zero without a catch; **vault**
  (a timpani roll and string swell, then the door gives: horns, crash, glock and harp bloom;
  ducks 7 dB) once a loop, when the
  vault door opens, its wheel turns home or the money bag is lifted; **triumph** (the echo motif
  turned major on horns and violins over a snare march) replaces the win sting when the police
  came that loop.
* Filters (Music / World / Ambience low-pass, swept in the log domain over ~0.5 s, disabled at
  20 kHz so they cost nothing): crawling in a vent (music 2 kHz), the tablet up (music 1.5 kHz,
  beds 2.5 kHz), the pause or settings menu over a heist (650-900 Hz and the score -7 dB).
* The rewind: the score's pitch glides 1.0 -> 0.42 over 1.1 s while it fades (a tape slowing),
  under the rewind sting.

### Tension (`Sfx.tension`, every frame)

One smoothed level, 0..1, that the score leans on (presentation only, like everything here):

* **Target** (`Sfx.tension_target`): the highest suspicion meter x 0.9 (a "?" filling, a
  camera looking), at least 0.55 while a guard is suspicious / investigating / tracking, a
  quarter of `near`; capped at 0.9. A spot (a guard's or camera's "!", `alert_t`), the alarm
  or the police: **1.0**.
* **Easing** (`Sfx.tension_ease`): rises at 1.6 / s (0 -> 0.9 in about half a second), jumps
  straight to 1 on a spot, falls at 0.22 / s (about 4.5 s from the top), so the band settles
  back gently after a scare instead of dropping out. Zero outside a heist.
* **What it moves**: the tension stem follows it (x 0.85); the calm stem dips up to 30 % under it
  (before the chase); from 0.7 up the chase stem creeps in (up to 0.4), so a spot has its urgent
  layer on the very next beat, before the chase section lands on the bar; and the heist score
  rises up to +1.5 dB. *Dynamic music* off: none of it. The player's Music volume (the bus) is
  never touched. `tests/menus_music_test.gd` checks the rise, the ease back, the alarm and that
  the world hash and the Music bus are unchanged.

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

### The newer features' own sounds (`tools/audio/feature_sfx.py`)

26 small one-shots (32 files, about 234 KB) for the features that used to borrow menu clicks
or were silent. They're played on the upright piano (the emote wheel's sampler), with a few soft
synthesised touches: a bubble pop, a paper flutter, a swish, a small wooden knock. All are
in D major like the score, mono, Ogg q4, at -20 LUFS short-term, and stay under 24 KB each.
They play on the UI bus (Interface slider), except echo_warn and note_bounce, which are
positional on World.
Rebuild: `ECHOLOOP_PIANO=<UprightPianoKW folder> python tools/audio/feature_sfx.py [--only a,b]`.
`tests/sound_pass_test.gd` checks every hook, file size and caption, and that the guide watcher
leaves the sim hash unchanged.

| Moment | Sound |
|---|---|
| Payout receipt: "New trophy" line (after the counter lands) | `trophy_new`: a sparkling run up into a soft high chord |
| The trophy shelf's card opens | `trophy_card`: a swish and two notes up a fourth |
| Wardrobe: put on a hat / anything else | `hat_on` (a bubble pop and a plink) / `wear_on` (a fabric swish and a plink) |
| A pin lands (ping.gd), by what it says | `ping_here` (two notes up), `ping_guard` (a careful pair, a step down), `ping_loot` (a three-note glint), `ping_door` (knock-knock); echoes' pins 7 dB quieter. Captions: "Ping: Here / Guard! / Loot / Door" (not for echoes) |
| Echo notes | `note_drop` (a paper flutter and a note); `note_bounce` where the note stands, at its moment, once a loop |
| An echo's action warning ring appears | `echo_warn`: one faint high ting with a soft echo, positional (10 tiles), once per action |
| The ready mat | `ready_step` stepping on; `ready_on` ready (the tick); `count_beep` 3-2-1 on A, B, C#; `ready_go` lands on a D major chord |
| Results card | `star_lo` / `star_mid` / `star_hi`, one step higher for each star met (`Sfx.star_pop`); `record_new` for "New record!"; `loot_tick` when a valuable's "+$" pop-up floats |
| Loop choice | `rewind_whoosh` (a short reversed piano phrase) for Rewind replay; `start_swish` for Start; `choice_tick` on the auto-start's 2 and 1 |
| The guide | `guide_step` each time its tip moves on to something new (`Sfx._guide_watch`, read-only, 10 Hz); `guide_skip` |
| The title's peeking crew | `peek_boop`, one tiny boop as the mitten waves, the quietest sound in the table (-22 dB) |

**The echo-combo sting** (`combo_sting`, `Sfx._combo_sting`) is the one sound made in code
at runtime ("@combo_sting" in the mix table, built once on the first briefing, about 25 ms):
0.86 s in D major, a bright mallet arpeggio up D-F#-A-D with a high A on top, a sprinkle of
tiny pentatonic pings, a soft rising breath of air, all through a 125 ms darkening echo. RMS
levelled to about -20 dBFS like the feature sounds, a one-shot (never looped, it ends on
silence), on the Interface bus as a flat voice (it never cuts a stinger off) with a 4 dB,
0.6 s duck of the score. The crew's little cheer (`crew_yay`, -9 dB) still plays under it.
`tests/sound_pass_test.gd` checks it.

The menus' hover and press ticks (`ui_hover`, the alias set) already cover the title rows the
peek works around.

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

## Sound pass 2 (guard voices, floors, the outside, loot and gadgets)

All synthesised in `tools/audio/sound_pass2.py` (numpy / scipy, reusing `tools/audio/sfx.py`'s
gibberish voice and footstep models; nothing downloaded), 120 one-shots in `sfx/` (mono, Ogg q3,
-20 LUFS short-term like the rest; `Sfx.EVENTS` sets each level) and one bed, about 1.37 MB in the
main pack and 234 KB in the browser's heist music pack. The script decodes every file it wrote
again and writes `assets/audio/sound_pass2_report.json` (length, peak, RMS of what ships), which
`tests/sound_pass2_test.gd` checks: no silent or clipping sound, and the report matches the files.
Rebuild: `python tools/audio/sound_pass2.py [--only name,...]`, then `godot --headless --import`.
Everything below is presentation only (the test hashes two heists with the director on and off).

### Guard voices (`scripts/guard_voice.gd`, `GuardVoice`)

Short non-word barks on the Voice bus, positional (panned, rolled off, muffled behind walls like
every world sound), each guard in **its own pitch**: its type's base pitch x 0.9-1.12 from its
index (golden-ratio spread, so neighbours differ; deterministic, never the sim's RNG).

| Key | When | Night guard (`bark_*`) | Pups (`dog_*`) | Lamp drone (`bot_*`) | Night Owl (`owl_*`) |
|---|---|---|---|---|---|
| idle | on his beat, within 11 tiles, now and then (9-18 s each, 6 s between any two) | a hum or a whistled tune | panting | a two-note warble | "hoo-hoo" |
| sus | a "?" starts (the sim's own `huh` is routed to the guard standing there) | "Hm?" | "Wuf?" | "bwee?" | "Hoo?" |
| hey | his "!" (alert_t), or the nearest guard when the alarm goes | "Hey!" | "Arf! Arf!" | beep-beep-BEEP | "HOO!" |
| search | investigate / look / sweep / a scent trail | a low mutter | (the sniff) | a scanning burble | (guard's) |
| giveup | back to his route | a sigh | a whine | "bwoo" | (guard's) |
| gotcha | standing over a cuffed crewmate, or nearest (4 tiles) when one is cuffed | "Ha-ha!" | yip yip yip | (its hey) | (guard's) |
| talk | chatting with a colleague (every ~2.6 s, taking turns), holding a door for a team search | nattering | - | - | (guard's) |
| sleep | darted, a Snoozer's nap (every ~3.4 s, within 8 tiles) | the snore | the snore | - | (guard's) |

The Night Cat (2026-12, its own "cat" set): idle a little purring trill (`cat_idle`), sus "Mrrp?"
(`cat_sus`, also its search), hey and gotcha "MREOW!" (`cat_hey`), sleep a purr (`purr`, also
while it grooms), paws for steps; the sim's `meow` when it spots a laser dot (an excited
"mew-mew!") and `purr`; the Laser Pointer's `pointer` (a click and a thin bright ziing). All
synthesised in `tools/audio/sound_pass2.py` (`mew`, `purr_buzz`); nothing downloaded.

Types: guard, Snoozer (pitch x0.9), Radio Chief (x0.84) use the night guard's set; Sniffer
(x0.86) and Guard Pup (x1.18) the pups'; the drone its beeps; the Night Owl its hoots (the rest
from the guard's set). **A new guard type** adds one line to `GuardVoice.TYPES` (set, base pitch);
for its own sounds a set in `GuardVoice.SETS` (keys it leaves out fall back to the guard's, `""`
stays quiet), events in `Sfx.EVENTS`, a function in `sound_pass2.py`, caption words in
`GuardVoice.WORDS`.

Limits (a crowd takes turns): 1.8 s between two barks of one guard, 0.3 s between any two, at
most 3 in any 1.5 s ("Hey!" skips the gaps but not the window); only guards within 18 tiles;
each event's own voice cap and cooldown in the pool. Ten guards starting to search at once
produce one mutter. Captions (Settings > Comfort > Sound captions): `Hud.SOUND_CAPS` g_hey,
g_search, g_giveup, g_gotcha, g_talk, g_idle, g_sleep (and huh), with each set's words
("Guard: "Hey!"", "Pup: "Wuf?"", "Drone scans"); "Hey!" and "Ha-ha!" get the danger edge.

### Footsteps by floor

The floor is `StealthFx.floor_kind` (carpet, metal for vents and the vault plate, tile, wood,
concrete, from the theme and the carpet rule); `Sfx._floor_at(pos)`.

* Guards: boots per floor (`gstep_carpet / marble / wood / metal / concrete`, 4 each, heavy and
  low), pups' quick paws (`step_paw`, a smaller stride), drones none (they fly). Only within
  9 tiles.
* The local crew: the floor's step as before, plus the gait from the actor's speed: sneaking
  (under 2.6 m/s) is 7 dB softer and a touch higher with a tiny tiptoe tap (`step_tiptoe`);
  sprinting adds a rubbery pitter-patter scuffle (`step_run`); a step in sticky goo squelches
  (`step_goo`).
* Teammates (online, split screen's other seats) step where they walk, on their floor
  (`cstep_*`, positional); the echoes' steps follow the floor under each echo.
* Landings: coming down from a climb (a vent leg-up, a grapple line) lands by the floor
  (`land_soft` carpet, `land_metal` metal, `land_hard` the rest).

### The outside and the far-off one-shots

* **City at night** (`amb/amb_city`, 20 s seamless stereo: a far traffic wash, a breeze, cars
  passing) on the Ambience bus, placed at the nearest exit: -15 dB inside, rising to -7 dB within
  12 tiles of the way out; off in vents. It ships in the browser's heist music pack
  (`addons/echo_web_export` `SIDE_MUSIC`): until the pack is mounted the director asks for it
  once a second and starts it when it arrives.
* **Far-off one-shots** every 9-22 s (own RNG), placed 10 tiles away and rolled off, on the
  Ambience bus: the city's (a siren, a dog, a car; from the exit's direction) and each theme's:
  museum a clock bell, the old building creaking, pipes ticking; bank a phone ringing in an
  empty office, pipes, the clock; casino a far jackpot jingle; docks a foghorn, gulls, a buoy
  bell, creaks (`Sfx.AMB_SHOTS`; an unknown theme gets the bank's).
* The bank's marble lobby now gets the gallery hush room bed too (as the museum's halls).

### Loot, gadgets, echoes

* Lifting a valuable: `loot_sparkle` (a glittery run up the D major pentatonic), pitched by its
  worth (`Sfx.value_pitch`: diamond 1.0, gold bar 1.1, money bag 1.27), then `kaching` (a toy
  register: key clack, drawer, bell, coins) as its "+$" lands on the haul plate (HudFx.FLY);
  loot carried out (the haul grows) rings the register again.
* Gadgets, read off the sim (gear.clouds / gear.fx / doors, 10 Hz): `smoke_hiss` where the smoke
  charge lands, `decoy_land` (an egg bonk) for the decoy, `cam_stick` (a suction thwop, a servo
  and a beep) for the sticky cam, `wedge` (a squeak and a thunk) when a door is wedged. The
  lockpick's tension clicks and the keypad tones were already there.
* `echo_whoosh` (a reversed airy swish with a glassy shimmer, Ghost bus) where each of the first
  three echoes stands as a loop starts.
