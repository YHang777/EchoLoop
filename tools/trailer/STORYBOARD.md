> The trailer in `docs/media` is the Take It Back one: `rush_trailer.gd` and `rush_trailer.py`. This page describes the older film of the time-loop heists.

# Echo Loop: trailer storyboard (v3)

**87.5 s · 1920x1080 at 60 fps · 112.5 BPM · plus a 15 s vertical cut (1080x1920)**

One beat is exactly 32 frames, so every cut lands on the beat grid. The source of truth is `sheet.gd`. The picture (`trailer.gd`), the score (`music.gd`) and the subtitles all read from it. All gameplay is real: bots drive the game's own simulation, and nothing is mocked up. Staged shots set up the save state a player would have (a wallet, a cleared Daily Job streak, earned trophies) and place the crew, but the game plays them out.

Version 3 keeps the length (164 beats) and the score's sections of v2, and swaps shots in for what the game gained since: heist twists, the Daily Job, star goals and records, the fail recap, pings and echo notes, the trophy shelf and hats, the walkable waiting lobby with the ready mat, and phone play in the browser. Gone from v2: the sticky-note code, the crate lift (the crate left Heist 4), the payout receipt, the Armory and Wardrobe screens and the separate solo shot (folded into the 4-player caption).

Score: unchanged from v2, the user-approved version played a minor third lower: an original caper in D minor (sounding B minor) on recorded CC0 instruments (`tools/audio/trailer_score.py`): pizzicato bass, piano, strings, clarinet, flute, horns, mallets and orchestral percussion, a 4-bar hook and a different rhythm in every section. The cut kept its length and section bars, so the score did not need re-timing. The game's own sounds sit under the music (new ones: the pup's sniff, the power cut, star pops, "New record!", the ready mat, the countdown beep, an emote).

| Time | Beats | Music section | Shot | On screen |
|---|---|---|---|---|
| 0:00.0 | 0–5 | **intro** | Story film: the rainy harbour skyline | *In Port Veyra, Aurum Bank never loses.* |
| 0:02.7 | 5–10 | intro | Story: the CEO on TV, his "SAME DEVICE" badge | *They've been cheating time.* |
| 0:05.3 | 10–15 | intro | Story: a crew member meets their own echo | *...wait. I've done this before.* |
| 0:08.0 | 15–20 | intro | Story: "SECOND RUN", the crew plus echoes | *Then we cheat back. Every loop, one more of us.* |
| 0:10.7 | 20–28 | **title** | Title card: ECHO LOOP, echo rings, the crew's 4 shapes | *A co-op time-loop heist* |
| 0:14.9 | 28–34 | **verse** | Heist 4: one robber alone at the 2-hand wheel | **Every heist needs *more hands* than you have.** |
| 0:18.1 | 34–38 | verse | A robber stuck at the guard's desk | *Always one body short.* |
| 0:20.3 | 38–40 | verse | Loop clock runs out (HUD, red) | — |
| 0:21.3 | 40–44 | **rewind** | The game's real rewind | *...so bring your past selves.* |
| 0:23.5 | 44–52 | **drop 1** | Loop 2: the robber and echo B1 turn the wheel (echo badges on) | chip *LOOP 2 · 2 LIVE + 2 ECHOES* · *Your echoes repeat every move.* |
| 0:27.7 | 52–56 | drop 1 | The crew walks out past A's echo note from loop 1; B pings "Danger!" on beat 1.5 | *Plan with pings and echo notes.* |
| 0:29.9 | 56–60 | drop 1 | Top-down map, then the scouting tablet | *Scout the map.* |
| 0:32.0 | 60–62 | **montage** (2 beats a device) | Keypad typed on the beat | *Split the code.* |
| 0:33.1 | 62–64 | montage | Leg-up into the vent on beat 0.5 | *Give a leg-up.* |
| 0:34.1 | 64–66 | montage | Small Talk holds the guard | *Distract the guard.* |
| 0:35.2 | 66–68 | montage | Both keys turn on the cut | *Turn both keys.* |
| 0:36.3 | 68–70 | montage | Heist 1: an echo holds the plate, the door stays open | *Hold the door.* |
| 0:37.3 | 70–72 | montage | Lockpick: pins on 0.5, 1, 1.5, open on 1.75 | *Crack the safe.* |
| 0:38.4 | 72–76 | montage | Twist: a guard pup ("Arf! Arf!") tracks a robber's fresh trail (dealt Mastermind job) | chip *HEIST TWIST · GUARD PUP* · *A guard pup sniffs out your trail.* |
| 0:40.5 | 76–80 | montage | Twist: the lamps go dark on beat 1, the HUD chip counts the cut down | chip *HEIST TWIST · POWER CUT* · *The lights go out.* |
| 0:42.7 | 80–84 | montage | Twist: the safe rolls across the strongroom from beat 1 | chip *HEIST TWIST · MOVING SAFE* · *The safe moves.* |
| 0:44.8 | 84–88 | montage | Twist: the side room's door opens on beat 1, BONUS ROOM sign, a robber walks in | chip *HEIST TWIST · BONUS ROOM* · *A bonus room opens.* |
| 0:46.9 | 88–92 | montage | A guard's "?" while a robber hides | *Don't get seen.* |
| 0:49.1 | 92–94 | **breakdown** | Cuffed on beat 0.5: red flash, HELP | *Get cuffed?* |
| 0:50.1 | 94–96 | breakdown | A crewmate frees them on beat 1 | *Get rescued.* |
| 0:51.2 | 96–100 | breakdown | Heist 3 solo: the BUSTED card with the recap line ("Spotted by a guard at 0:01, police at 0:32") and the map pin | *Busted? See what went wrong.* (top left, clear of the card) |
| 0:53.3 | 100–104 | **build** | Grabbing the bag; ALARM on beat 2 | *Grab the loot.* · **ALARM** |
| 0:55.5 | 104–108 | build | First person with the bag, police timer | — |
| 0:57.6 | 108–120 | **drop 2** | The escape, three cameras, speed-ramped to the exit | **RUN.** |
| 1:04.0 | 120–124 | drop 2 | Escaped, green flash | **ESCAPED** |
| 1:06.1 | 124–127 | **hideout** | The win card: stars pop on the beat (with NEW badges), then "New record!" | *Earn stars. Beat your record.* (left of the card) |
| 1:07.7 | 127–130 | hideout | Jobs board: today's Daily Job (Pro, a modifier, Twist: Guard pup), a 4-day streak, the best runs with stars | *A new Daily Job every day.* |
| 1:09.3 | 130–136 | hideout | The walkable hideout as a waiting lobby: you in a crown at the trophy shelf (its card up), the crew in a propeller cap, top hat and halo running about and emoting, then everyone onto the ready mat: ticks, "4/4 ready", the 3-2-1 | *Win trophies and hats.* · *Hang out. Ready up.* |
| 1:12.5 | 136–140 | **players** | 4 live robbers and their 4 echoes spin the vault wheel | *1–4 players, online or solo* |
| 1:14.7 | 140–144 | players | A plain phone outline (no real device) showing Heist 1 as a phone plays it: compact HUD, move stick with a thumb on it, the touch buttons | *Play free in your browser.* |
| 1:16.8 | 144–164 | **end** | End card over the blurred harbour | ECHO LOOP · *Your past runs are the crew.* · **Play free in your browser** · yhang777.github.io/TakeItBack · *1–4 players · online or solo · browser and Windows* |

## The 15 s vertical cut (1080x1920)

Beats 108–136 of the film (14.93 s, its own music): RUN., the chase, ESCAPED, the win card, the Daily Job and the lobby. The 16:9 picture sits in the middle over a blurred copy of itself, with ECHO LOOP and "A co-op time-loop heist" above and "Play free in your browser" and yhang777.github.io/TakeItBack below.

## Phone shot (two passes)

`render.ps1` first renders the phone pass: the trailer script with `--phone --touch --web-dpr=2` in a 1560x720 window (a 780x360 CSS phone in landscape at 2x), which turns on the real touch mode (compact UI canvas, on-screen controls) and writes PNG frames to `build/trailer/work/phone/`. The main pass draws those frames, frame for frame, inside the phone outline it draws itself.

The phone pass plays loop 2 of Heist 1 from a window where robber A walks the whole shot (`_phone_walk_start`: a dry run from tick 300 finds the first tick that A keeps walking for the shot's length plus 12 ticks), and the drawn thumb pushes the stick knob in A's walking direction, relative to the view, eased (72 % of the throw while walking, 10 % at rest), so the knob stays under the thumb while the egg walks.

The 4-player shot gives the crew the same varied hats as the lobby shot (crown, top hat, propeller, halo): `Cosmetics.seat_outfits` is set after `_wheel_crew` loads the level, because `load_level` -> `Progression.begin_attempt` -> `refresh_outfits()` rebuilds it from the profile (the old assignment came first and was overwritten, so every robber wore the default).

`music.gd`'s click check runs on the pads and bass only (the score's own joins); the game sounds mixed on top are checked separately for a step at each join ("game sound joins: N, with a step: M"). The ~30 candidates near beat 50 the old check flagged were the vault creak sample's own stick-slip pulses and the clunk's impact (the raw creak files hold hundreds of the same spikes): no join in the mix, so the music was left as it was (score.wav byte-identical).

## Transitions

| Name | Effect |
|---|---|
| flash | Short white flash (cyan on the echo reveal) with a zoom punch |
| whip | Horizontal smear and pan out of one shot and into the next |
| punch | Zoom and chroma kick |
| rewind | Desaturated cyan wash, scanlines, chroma wobble |
| fade | Used on the cold open and the end |

Speech bubbles and name tags are kept 5% inside every frame edge; any that would cross the edge are hidden for that frame. The load curtain and the first-loop tip cards are kept off the film (they fade on the wall clock and are for players). The lobby is a pretend room on one PC with no room code: the crew corner says CREW, no code or address shows anywhere.

Kinetic type is set in Bahnschrift (condensed bold) with amber accent words. It pops in word by word, lower left, with a small scrim (raised or moved aside over result cards).

## Render

`powershell -ExecutionPolicy Bypass -File tools\trailer\render.ps1` (needs the score samples: `python tools/audio/fetch_samples.py`, piano by hand; see docs/ASSETS.md). Outputs in `build/trailer/` (git-ignored): `EchoLoop_Trailer_1080p60.mp4`, `EchoLoop_Trailer_1080p30.mp4`, `EchoLoop_Social_15s_1080x1920.mp4`, `EchoLoop_Teaser.gif`, `EchoLoop_Trailer_thumb.jpg`, `EchoLoop_Trailer_contact_sheet.png`, `EchoLoop_Trailer.srt`. Preview stills: add `--shots id,id --snap` to the trailer command (see trailer.gd).
