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
the listening montage: `python tools/audio/demo.py` -> `shots/audio_demo.ogg`.

## The score

* **Echo motif**: a falling minor phrase (`MOTIF` in `tools/audio/music.py`) answered by its own
  dotted-eighth echo. Every cue quotes it (vibes in the title, celesta in the briefing, brass in
  chases, reversed in the rewind sting), so the whole game sounds like one score.
* **Title** (116 bpm swing, D minor): ride, walking bass, piano comping, vibes then harmon
  trumpet on the motif, brass shout chorus. **Hideout lounge** (92 bpm bossa, F): nylon guitar,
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
 |- Music      score + stingers (ducked under stingers, -3 dB under the near siren)
 |- SFX
 |   |- UI       menus, pings, local crew voice
 |   |- World    [Reverb per theme]  everything in the building
 |   |- Voice    [Reverb, lighter]   crew and guard voices
 |- Ambience   room beds
```

* Settings > Audio: Master, Music, Sound effects, Ambience (new), Interface, Voices, Output
  device, Mute when in background (settings_test covers the buses and sliders).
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
