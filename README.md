# Echo Loop (prototype)

A co-op time-loop heist for 1–4 players. Your crew plays at the same time; every loop the level
rewinds and all your runs become **ghosts** that join the crew, repeating exactly what you did.
Heists need more hands than you have, so your past selves (and your crewmates') are the plan.

## Run it
1. Open Godot 4.8, click **Import**, and pick `project.godot` in this folder.
2. Press **F5**.

Or from a terminal: `godot --path C:\Users\User\EchoLoop`

## How to play (online co-op for 2–4, or solo)
**Goal:** crack the safe, grab the **$ loot** and get it out through the green **EXIT**.
A marker on screen always points to it.

- **Online:** one player picks **HOST ONLINE** on the title screen; up to 3 friends pick
  **JOIN ONLINE** and type the host's IP (shown in the host's lobby). Same Wi-Fi works straight
  away; over the internet the host must forward port 24680 (the Steam version will use Steam
  networking instead). The **crew lobby** shows the 4 seats, names, ping and who is ready
  (joiners press SPACE); the host picks the heist with A/D and starts with SPACE once all are ready.
- **The crew:** **A** blue circle (host), **B** orange triangle, **C** mint square, **D** magenta
  diamond. The shapes are used on the tablet and in the HUD, so colour is never the only cue.
- **Joining later / leaving:** friends can join between loops (lobby, briefing, result cards),
  never in the middle of one. Someone who drops out mid-loop just stands still from that moment
  (and so does their ghost); their seat is free again at the next briefing. The crew size is
  locked when a heist starts: press **R** in the briefing to restart it for the new crew.
- Each heist needs **more people at the same moment than you have** (usually 3: two holding plates
  or flipping switches, one cracking the safe).
- **Everyone plays at the same time** for one loop (45–55 s). When it ends, the level **rewinds**
  and each of you leaves a **ghost** that repeats exactly what you did. Next loop the crew is all
  of you **plus** your ghosts.
- **End-loop vote:** press **Enter** when you're done ("I'm done", press again to take it back).
  The loop ends when every connected, un-cuffed player is done, or when the timer runs out. The
  HUD shows `DONE 2/3` and a tick under each done player in the crew row.
- **Ghost cap:** at most 12 ghosts, so a heist has at most 1 + 12 / crew loops (4 players: 4,
  3 players: 5, 2 players: 7; never more than the heist's own limit).
- **The safe:** press E at it to start the lock-picking puzzle: press E (or click) when the pick
  is in the gold zone, 4 pins, a miss drops a pin. You stand still while picking.
- **Spotter:** the safe is far easier when a crewmate (or a ghost!) stands at the green
  **TERMINAL**: then the cracker sees the sweet spot. Without one you crack blind: the pick only
  glows when it's in the sweet spot.
- **Cuffed, not game over:** a guard, camera or laser that catches someone (live or ghost) cuffs
  them where they stand: they drop what they carry and the police are called. Press **E** next to a
  cuffed crewmate to free them. A ghost can free you by accident, too.
- **Shove and snatch:** **F** with empty hands shoves whoever is in front of you (off a plate, and
  they drop what they hold). **E** next to someone carrying loot snatches it, even from your own
  ghost, so you can relay loot across loops.
- **Police:** the moment anyone takes something valuable, the alarm goes off and the police arrive
  20 seconds later. Get the loot out before then or you're **BUSTED**.
- **Weight:** the money bag slows you 25%, a **gold bar** ($400 bonus) 45%, a **diamond** ($250) 8%.
  Bonus valuables count when carried out through the EXIT. Grab coins too.
- **Read the room, not labels:** a small **[E]** + icon appears only when you're close to something
  and looking at it. Switches and what they drive share a colour and an engraved shape, a floor
  conduit runs between them and pulses when powered, and lamps over each door frame show which
  channels it still needs. Some passages are hidden: look for a seam in the wall, a draft, scuffs on
  the floor, a soft hum or click. **Settings > Guided labels** brings back explicit labels.
- **Planning tablet (hold Tab):** the map your crew has scouted (live or ghost, kept across loops
  of this attempt), crew, ghost marks and pings, and the next objective. You walk at half speed
  while it's up. During play a compass and an objective marker stay on screen.
- **Co-op devices** (Heist 4, The Harbour Exchange, 52x30, 1–4 players):
  - *Dual key console:* two keys far apart must be turned within half a second of each other
    (live + ghost works).
  - *Vault wheel:* hold **E** on its handles; it needs 2 people (3 with a crew of 4) at once and
    slips back if you let go.
  - *Keypad:* the code is split between a monitor and a sticky note in different rooms, readable
    only up close, and changes every attempt. Type digits on the overlay; wrong codes call the police.
  - *Leg-up vent:* one braces (hold **E** under the grille), the other presses **E** to climb into
    the duct (empty-handed or carrying something light).
  - *Echo relay:* **E** with something in your hands gives it to the crewmate in front of you, so
    a ghost can hand you a key on cue.
  - *Dead-man's plate:* once armed, leaving it empty for a moment trips the alarm and locks the
    door it holds. Swap someone on before you step off.
  - *Spring lever:* only stays down while someone holds **E** on it.
- Guards and cameras fill a **?** while they watch you; lasers catch you instantly. If a *ghost* gets
  caught because someone changed what it relied on, it gets cuffed: go rescue your past self.
- **Solo:** same heists, you team up with your own ghosts (one loop per extra person).

| Input | Action |
|---|---|
| WASD / left stick | move (walk 4 m/s; the stick is analog) |
| Shift / left stick click / LT | sprint (6 m/s, but guards within 3 m hear you) |
| Mouse / right stick | look |
| E / gamepad A | use, grab, drop / give, crack the safe, set a pin, free a cuffed crewmate, snatch loot; **hold** to brace, push a wheel, keep a spring lever down |
| Tab / gamepad Back | hold: planning tablet (slow walk) |
| 0-9, Backspace | at a keypad: type a digit, clear |
| F / gamepad X | throw what you're holding, or shove (empty hands) |
| Q / gamepad Y | ping (a beacon your ghost shows next loop) |
| Enter | "I'm done": vote to end the loop (all live players must agree) |
| Esc | back to the briefing / give up picking / leave |
| Backspace | undo the previous loop |
| V | first / third person · **M** mute · **R** restart |
| O (briefing) / SETTINGS (title) | look sensitivity, invert Y, field of view, guided labels (saved) |

## Tests
A bot plays every level through the real game code:
```
godot --headless --path . --script res://tests/run_tests.gd
```
It checks that each heist can be solved by 2 players in 2 loops, that it can't be done in
one loop (you need your ghosts), that solo works in 3 loops, that bad timing gets you caught,
and that a ghost can cause a paradox. Every co-op device is tested live and replayed by a ghost,
plus fog memory across loops, and Heist 4 with 2 players (2 loops) and solo (3 loops).

Screenshots: `godot --path . --script res://tests/shots_coop.gd` writes `shots/coop_*.png`
(each co-op device, the tells, the tablet and the HUD compass).

The bot tests also cover 3 and 4 players: a trio and a quartet solving heists, seats C/D
spawns, the ghost cap, and the end-loop vote (including disconnected and cuffed players).

Online test (two copies of the game connect over the network and must end in exactly the same
world state as an offline run):
```
godot --headless --path . --script res://tests/net_test.gd -- host
godot --headless --path . --script res://tests/net_test.gd -- join     (in a second terminal)
```
4-player online test (a host and 3 joiners, each a separate process; all four must end with the
offline run's world hash). Variants: `-Drop` (seat D disconnects mid-loop; the other three must
finish in sync) and `-Late` (D connects during loop 1 and joins for loop 2):
```
powershell -ExecutionPolicy Bypass -File tests\net4.ps1 [-Drop | -Late] [-Lag 100]
```

### Several copies on one PC
```
godot --path . -- host --name Ann              (opens the crew lobby at once)
godot --path . -- join 127.0.0.1 --name Bo     (connects at once; repeat for C and D)
```

Screenshots of every screen for visual review: `godot --path . --script res://tests/shots.gd` (writes `shots/`).

## Story intro ("Second Run")
A ~90 s in-engine cinematic plays the first time the game is launched (then never again; the
flag `intro_seen` lives under `[progress]` in `user://echo_loop_save.cfg` — delete that line to
see it again). Replay it any time from **STORY** on the title screen. Hold **Esc** (or gamepad
B / Start) for a second to skip. It never plays in tests, bot runs or headless.
- Play it directly and quit: `godot --path . -- intro`
- Record it as a video: `godot --path . --write-movie intro.avi -- intro` (add `--fixed-fps 30` for a lighter file)
- Shot list, timings, captions and sound cues: the `SHOTS` table at the top of `scripts/cinematic.gd`
- Headless check: `godot --headless --path . --script res://tests/intro_test.gd`
- Stills of every shot: `godot --path . --script res://tests/playtest/intro_shots.gd` (writes `tests/playtest/shots/intro_*.png`)

## Code map
- `scripts/game.gd`: loops, recording, ghosts, online/solo flow, input, cameras, safe puzzle hookup
- `scripts/net.gd`: online play for 1–4 seats: deterministic lockstep over ENet (inputs only; the host relays one bundle of all inputs per tick), ping-adaptive input delay, seats/lobby, joins between loops, mid-loop drops, desync check
- `scripts/lockpick.gd`: the safe-cracking mini-game
- `scripts/player_view.gd`: the local player's viewport, camera, arms and look angles
- `scripts/heist3d.gd`: the 3D world built from the level data (themes, decorations, lighting, objects)
- `scripts/cute.gd`: the characters (crew, holographic echo, guard) built from shared meshes + PBR materials, and their procedural walk/idle animation
- `scripts/sfx.gd`: all sound effects and the music, synthesized in code (no audio files)
- `scripts/cinematic.gd`: the story intro (data-driven shot list, its own 3D sets, comic captions, post effects)
- `scripts/hud.gd`: all on-screen UI (title, briefing, top bar, timeline, tablet, compass, keypad, prompts, cards)
- `scripts/level.gd`: the deterministic simulation (also drawn as the tablet map): map parsing, doors/plates/buttons/levers/lasers, guards, cameras, items
- `scripts/fog.gd`: fog of war for the tablet (visual only; never read by the sim)
- `scripts/actor.gd`: the player/ghost body (both use the same code); input = look direction + WASD
- `scripts/gfx.gd`: palette, fonts, UI drawing helpers
- `scripts/levels.gd`: level data as ASCII maps (easy to add levels)

## Adding a level
Copy a block in `scripts/levels.gd`. The map key is at the top of that file.
Add a bot solution to `tests/run_tests.gd` so you know it's solvable.

See `DESIGN.md` for the long-term game plan.
