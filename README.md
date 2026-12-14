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
  diamond. The shapes are used on the minimap and in the HUD, so colour is never the only cue.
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
- Floating labels show what you can use: **STAND HERE** (plate), **PRESS [E]** (button),
  **ON/OFF [E]** (lever), **NEEDS KEY**, **SAFE: CRACK IT**. Walls and decorations are scenery.
- Guards and cameras fill a **?** while they watch you; lasers catch you instantly. If a *ghost* gets
  caught because someone changed what it relied on, it gets cuffed: go rescue your past self.
- **Solo:** same heists, you team up with your own ghosts (one loop per extra person).

| Input | Action |
|---|---|
| WASD / left stick | move (walk 4 m/s; the stick is analog) |
| Shift / left stick click / LT | sprint (6 m/s, but guards within 3 m hear you) |
| Mouse / right stick | look |
| E / gamepad A | use, grab, drop, crack the safe, set a pin, free a cuffed crewmate, snatch loot |
| F / gamepad X | throw what you're holding, or shove (empty hands) |
| Q / gamepad Y | ping (a beacon your ghost shows next loop) |
| Enter | "I'm done": vote to end the loop (all live players must agree) |
| Esc | back to the briefing / give up picking / leave |
| Backspace | undo the previous loop |
| V | first / third person · **M** mute · **R** restart |
| O (briefing) / SETTINGS (title) | look sensitivity, invert Y, field of view (saved) |

## Tests
A bot plays every level through the real game code:
```
godot --headless --path . --script res://tests/run_tests.gd
```
It checks that each heist can be solved by 2 players in 2 loops, that it can't be done in
one loop (you need your ghosts), that solo works in 3 loops, that bad timing gets you caught,
and that a ghost can cause a paradox.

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
- `scripts/hud.gd`: all on-screen UI (title, briefing, top bar, timeline, minimap, cards)
- `scripts/level.gd`: the deterministic simulation (also drawn as the minimap): map parsing, doors/plates/buttons/levers/lasers, guards, cameras, items
- `scripts/actor.gd`: the player/ghost body (both use the same code); input = look direction + WASD
- `scripts/gfx.gd`: palette, fonts, UI drawing helpers
- `scripts/levels.gd`: level data as ASCII maps (easy to add levels)

## Adding a level
Copy a block in `scripts/levels.gd`. The map key is at the top of that file.
Add a bot solution to `tests/run_tests.gd` so you know it's solvable.

See `DESIGN.md` for the long-term game plan.
