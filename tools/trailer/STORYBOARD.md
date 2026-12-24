# Echo Loop: launch trailer storyboard

**87.5 s · 1920x1080 at 60 fps · 112.5 BPM**

One beat is exactly 32 frames, so every cut lands on the beat grid. The source of truth is `sheet.gd`. The picture (`trailer.gd`), the score (`music.gd`) and the subtitles all read from it. All gameplay is real: bots drive the game's own simulation, and nothing is mocked up.

Score: an original caper in D minor (Dm9, Bbmaj9, Gm9, A7) on recorded CC0 instruments (`tools/audio/trailer_score.py`): pizzicato bass, piano, strings, clarinet, flute, horns, mallets and orchestral percussion, with a 4-bar hook and a different rhythm in every section. The game's own sounds sit under the music.

| Time | Beats | Music section | Shot | On screen |
|---|---|---|---|---|
| 0:00.0 | 0–5 | **intro**: held strings, a lone piano tune, harp, rain; a timpani roll in | Story film: the rainy harbour skyline (letterboxed, fades in) | *In Port Veyra, Aurum Bank never loses.* |
| 0:02.7 | 5–10 | intro | Story: the CEO on TV, his "SAME DEVICE" badge | *They've been cheating time.* |
| 0:05.3 | 10–15 | intro | Story: a crew member meets their own echo | *...wait. I've done this before.* |
| 0:08.0 | 15–20 | intro, reverse cymbal into the title | Story: "SECOND RUN", the crew plus echoes | *Then we cheat back. Every loop, one more of us.* |
| 0:10.7 | 20–28 | **title**: timpani, bass drum, crash and a horn chord; glock sparkle | Title card: ECHO LOOP with cyan echo trails, a ring per beat, the crew's 4 shapes, glitch out | *A co-op time-loop heist* |
| 0:14.9 | 28–34 | **verse**: tiptoe pizzicato bass, marimba ostinato, hat and shaker, piano tune | H4 lobby: one robber alone at the 2-hand wheel, guards chatting | **Every heist needs *more hands* than you have.** |
| 0:18.1 | 34–38 | verse | A robber stuck at the guard's desk | *Always one body short.* |
| 0:20.3 | 38–40 | verse | Loop clock runs out (HUD shown, red) | — |
| 0:21.3 | 40–44 | **rewind**: a reversed piano swell, the game's rewind sound | The game's real rewind: a desaturated cyan map scrubs back | *...so bring your past selves.* |
| 0:23.5 | 44–52 | **drop 1**: bass drum and snare groove, walking bass, piano comping; the hook on clarinet and xylophone | Loop 2: the live robber and echo B1 turn the wheel together; the door opens on beat 7 | chip *LOOP 2 · 2 LIVE + 2 ECHOES* · *Your echoes repeat every move.* |
| 0:27.7 | 52–56 | drop 1 | The crew walks out beside its echoes | *Plan with them.* |
| 0:29.9 | 56–60 | drop 1 | Top-down map of the floor (exposure opened, blue shadow lift, moonlight rim), then the scouting tablet UI | *Scout the map.* |
| 0:32.0 | 60–64 | **montage**: spiccato violins, the hook on marimba, then bongos, tambourine and the flute's answer | Sticky note with half the code, then the keypad typed on the beat | *Split the code.* |
| 0:34.1 | 64–68 | montage | Leg-up into the vent | *Give a leg-up.* |
| 0:36.3 | 68–72 | montage | Small Talk distracts the guard while the partner slips by | *Distract the guard.* |
| 0:38.4 | 72–76 | montage, funk bass | Close on A at the left key, whip to B at the right key on beat 74: both keys turn together and the door between them opens | *Turn both keys.* |
| 0:40.5 | 76–80 | montage | Two crew lift the heavy crate and carry it together | *Lift together.* |
| 0:42.7 | 80–84 | montage | An echo holds the pressure plate; the door stays open | *Hold the door.* |
| 0:44.8 | 84–88 | montage | Lockpick minigame: pins land on beats 1, 2, 3, OPEN on 3.5 | *Crack the safe.* |
| 0:46.9 | 88–92 | montage | A guard's "?" while a robber hides | *Don't get seen.* |
| 0:49.1 | 92–96 | **breakdown**: drums out, tremolo celli, a few piano notes | Cuffed: red flash, "Control, I've got one in cuffs!", HELP | *Get cuffed?* |
| 0:51.2 | 96–100 | breakdown | A crewmate un-cuffs them | *Get rescued.* |
| 0:53.3 | 100–104 | **build**: snare and timpani rolls, a cymbal swell, horn stabs, climbing tremolo strings | Grabbing the money bag in the vault; red ALARM slam on beat 2 | *Grab the loot.* · **ALARM** |
| 0:55.5 | 104–108 | build | First person carrying the bag, police timer in the HUD | — |
| 0:57.6 | 108–120 | **drop 2**: sixteenth shaker, spiccato strings, running bass, horn stabs, the hook an octave up, footsteps on the 8ths | The escape: chase cam, front cam, low corner cam; the bot is speed-ramped to reach the exit on the downbeat | **RUN.** |
| 1:04.0 | 120–124 | drop 2 | Escaped, with a green flash | **ESCAPED** |
| 1:06.1 | 124–136 | **hideout**: a soft bossa: piano, vibes, shaker and woodblock | Payout receipt counting up; hideout Armory; Wardrobe (4 outfits, one per beat) | *Get paid.* · *Gear up.* · *Dress up.* |
| 1:12.5 | 136–144 | **players**: the groove returns, lighter, glock and violins on top | 4 live robbers and their 4 echoes crowd the vault wheel and spin it home (low orbit); then one solo robber with 3 of their own echoes on the same wheel | *1–4 players* · *Online or solo* |
| 1:16.8 | 144–164 | **end**: the hook slowly on piano over warm strings and harp, a held D minor, fade | End card over the blurred harbour | ECHO LOOP · *Your past runs are the crew.* · **Available on the Microsoft Store** · github.com/YHang777/EchoLoop · *1–4 players · online or solo · Windows* |

## Transitions

| Name | Effect |
|---|---|
| flash | Short white flash (cyan on the echo reveal) with a zoom punch |
| whip | Horizontal smear and pan out of one shot and into the next |
| punch | Zoom and chroma kick |
| rewind | Desaturated cyan wash, scanlines, chroma wobble |
| fade | Used on the cold open and the end |

Speech bubbles and name tags are kept 5% inside every frame edge; any that would cross the edge are hidden for that frame.

Kinetic type is set in Bahnschrift (condensed bold) with amber accent words. It pops in word by word, lower left, with a small scrim.
