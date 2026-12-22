<p align="center">
  <img src="docs/media/banner.jpg" alt="Echo Loop: the crew and their echoes in front of a SECOND RUN sign" width="100%">
</p>

<h1 align="center">Echo Loop</h1>

<p align="center">
  <b>A cute-but-modern co-op time-loop heist.</b><br>
  Every loop rewinds. Every run you made comes back as a ghost and joins the crew.
</p>

<p align="center">
  <img alt="Godot 4.8" src="https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white">
  <img alt="Players 1-4" src="https://img.shields.io/badge/players-1%E2%80%934%20co--op-F5BD52">
  <img alt="Online or solo" src="https://img.shields.io/badge/online%20%2B%20solo-ENet%20lockstep-5FD6A0">
  <img alt="Platform Windows" src="https://img.shields.io/badge/platform-Windows-0078D6">
  <img alt="Status prototype" src="https://img.shields.io/badge/status-prototype-8B949E">
</p>

<p align="center">
  <a href="#-trailer">Trailer</a> ·
  <a href="#-quick-start">Quick start</a> ·
  <a href="#-how-a-heist-plays">How it plays</a> ·
  <a href="#-screenshots">Screenshots</a> ·
  <a href="#-controls">Controls</a> ·
  <a href="#-playing-online">Online</a> ·
  <a href="#-hideout-and-progression">Hideout</a> ·
  <a href="#-tests">Tests</a> ·
  <a href="#-roadmap">Roadmap</a>
</p>

---

## 🎬 Trailer

<p align="center">
  <img src="packaging/trailer/EchoLoop_Teaser.gif" alt="Echo Loop teaser: the alarm, the chase, the escape and a four-player crew on the vault wheel" width="800">
</p>

<p align="center">
  <a href="docs/media/EchoLoop_Trailer.mp4">
    <img src="packaging/trailer/EchoLoop_Trailer_thumb.jpg" alt="Watch the full Echo Loop trailer (1:27)" width="640">
  </a><br>
  <b><a href="docs/media/EchoLoop_Trailer.mp4">▶ Watch the full trailer (1:27, 1080p)</a></b><br>
  <sub>All in-engine gameplay. Original music, composed in code for the game.</sub>
</p>

---

## What is Echo Loop?

A heist for **1–4 players**, online or solo. Every heist needs **more hands at the same moment
than your crew has**: two people holding plates, two turning keys, one cracking the safe. So you
cheat. Each loop lasts under a minute; when it ends, the level **rewinds** and each of you leaves
an **echo** (a ghost) that repeats exactly what you did. Next loop the crew is all of you *plus*
your ghosts. Your past selves are the plan.

Ghosts are the most reliable teammates you'll ever have (perfect timing) and the least flexible
(they can't dodge, adapt or notice the guard). Plan with them, protect them, and fix their
mistakes, because you can't change them.

## 🔁 How a heist plays

```mermaid
flowchart LR
    B["📋 Briefing<br/>plan on the tablet"] --> L1["Loop 1<br/>everyone plays at once"]
    L1 -->|"time's up or<br/>all vote 'I'm done'"| R(("⏪ rewind"))
    R --> G["Your runs become<br/>ghosts"]
    G --> L2["Loop 2<br/>you + your ghosts"]
    L2 -->|rewind| L3["Loop 3…<br/>a bigger crew every time"]
    L3 --> E{"Loot out<br/>through the EXIT?"}
    E -->|yes| W["💰 Escaped"]
    E -->|"busted, or a ghost<br/>hits a paradox"| U["Backspace: undo the loop<br/>or try again"]
    U --> L2
```

1. **Briefing.** Pick the heist and read the intel. The map is fogged until someone has scouted it.
2. **Loop 1 (40–60 s).** Everyone plays at the same time. Open what you can, scout, set things up.
3. **Rewind.** Each live player leaves a ghost that replays their inputs exactly.
4. **Loop 2 and on.** Sync with your past self: your ghost holds the plate while you run the door.
   If you change something a ghost relied on, it gets caught. Go and rescue your past self.
5. **Escape.** Crack the safe, carry the **$ loot** out through the green **EXIT** before the
   police arrive.

## 📸 Screenshots

<table>
  <tr>
    <td width="33%"><img src="docs/media/crew_ghost_guard.jpg" alt="Crew A and B, an echo and a guard"></td>
    <td width="33%"><img src="docs/media/third_person_legup.jpg" alt="Third-person view of a leg-up into a vent"></td>
    <td width="33%"><img src="docs/media/intro_echo.jpg" alt="The story intro: meeting your own echo"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>The crew</b>: A, B, an echo of a past run, and a guard</sub></td>
    <td align="center"><sub><b>Third person (V)</b>: one braces, the other climbs into the vent</sub></td>
    <td align="center"><sub><b>Story intro</b>: "…wait. I've done this"</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/tablet_fog.jpg" alt="The planning tablet with fog of war"></td>
    <td><img src="docs/media/vault_wheel.jpg" alt="The vault wheel co-op device"></td>
    <td><img src="docs/media/lockpick_spotter.jpg" alt="The lock-pick minigame with a spotter"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Planning tablet (hold Tab)</b>: only what the crew has scouted</sub></td>
    <td align="center"><sub><b>Vault wheel</b>: hold E together or it slips back</sub></td>
    <td align="center"><sub><b>Crack the safe</b>: a spotter at the terminal shows the sweet spot</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/guard.jpg" alt="A guard with a flashlight next to a ghost"></td>
    <td><img src="docs/media/police_timer.jpg" alt="Carrying a gold bar with the police on the way"></td>
    <td><img src="docs/media/lobby_4p.jpg" alt="The four-seat crew lobby"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Guards</b> fill a ? while they watch you. Ghosts can't dodge</sub></td>
    <td align="center"><sub><b>Alarm!</b> The police arrive 20 s after the first grab</sub></td>
    <td align="center"><sub><b>Crew lobby</b>: 4 seats, ping, ready checks</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td width="50%"><img src="docs/media/payout.jpg" alt="The payout receipt after a heist"></td>
    <td width="50%"><img src="docs/media/hideout_armory.jpg" alt="The hideout armory with loadouts"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Payout receipt</b>: bonuses, the fence's cut, Crew Fund / Personal Cut, Heat</sub></td>
    <td align="center"><sub><b>Hideout armory (H)</b>: buy gadgets, set each player's loadout</sub></td>
  </tr>
</table>

## ✨ Features

| | |
|---|---|
| 👥 **1–4 players, online or solo** | Deterministic lockstep over ENet, seats A–D, friends can join between loops. Solo plays the same heists with only your own ghosts. |
| 👻 **Your past runs are the crew** | Up to 12 ghosts replay every input exactly, including held buttons, hand-offs and pings. |
| 🗺️ **Fog of war that remembers** | Whatever anyone (live or ghost) has scouted stays on the map for the whole attempt. Hold **Tab** for the planning tablet; a compass and objective marker stay on screen. |
| 🔐 **Co-op devices** | Dual key console, vault wheel, keypad + sticky note, leg-up vent, echo relay hand-off, dead-man's plate, spring lever, mirror relay, twin palm scanner (you + your echo), relay chain, keycard pickpocket, tape loop, breaker + fuse map, radio lure ([docs/DEVICES.md](docs/DEVICES.md)). |
| 🕵️ **Discover, don't read** | Hidden passages (a seam, a draft, scuffs, a hum), colour- and shape-matched switches, floor conduits that pulse when powered, door lamps for missing channels. |
| 🧷 **Lock-pick minigame** | Four pins, a gold zone, and a spotter at the terminal who shows the cracker the sweet spot. |
| 🚨 **Guards, cameras, lasers** | Getting caught cuffs you instead of ending the run. A crewmate (or a ghost, by accident) can free you. The police arrive 20 s after the alarm. |
| 🥚 **A cute round crew** | Egg-shaped burglars in striped jumpers and beanies; every colour also has a shape (● ▲ ■ ◆) so colour is never the only cue. |
| 💼 **Hideout and payout** | A payout receipt after every heist (bonuses, fence cut, 70/30 Crew Fund / Personal Cut). A hideout with CONTRACTS, ARMORY, WORKSHOP, ECHO LAB (Rank 5) and FENCE tabs, 10 working items, Heat 0–5 for risk and reward, and Crew Rank. |
| 🎬 **"Second Run"** | A ~90 s in-engine story intro on first launch. All sound and music are synthesized in code. |

## 🚀 Quick start

```
git clone https://github.com/YHang777/EchoLoop.git
godot --path EchoLoop
```

Or open **Godot 4.8**, click **Import**, pick `project.godot` in this folder, and press **F5**.

On the title screen choose a difficulty (A/D): Casing, Pro, Mastermind or Legend (Crew Rank 6).
The fence deals a fresh, solver-proven heist for it, and the job is revealed at the briefing.
On a first run the four hand-made training heists come first. Then **SOLO**, **PLAY ONLINE**, **DIRECT IP**,
**SETTINGS** or **STORY**.

## 🎮 Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move (walk 4 m/s) | WASD | left stick (analog) |
| Sprint (6 m/s, guards within 3 m hear you) | **Shift** | LT |
| Look | mouse | right stick |
| Use, grab, drop / give, crack the safe, set a pin, free a cuffed crewmate, snatch loot | **E** | A |
| **Hold** to brace, turn the vault wheel, keep a spring lever down | **hold E** | hold A |
| Planning tablet (slow walk while it's up) | **hold Tab** | hold Back |
| Throw what you're holding, or shove (empty hands) | F | X |
| Ping "go here" (a beacon your ghost shows next loop) | tap Q | tap Y |
| Ping wheel: go here / danger / wait | hold Q, aim with the mouse | hold Y, aim with the right stick |
| At a keypad: type a digit, clear | 0–9, Backspace | |
| "I'm done": vote to end the loop (press again to take it back) | **Enter** | RB |
| First / third person | **V** | right stick click |
| Pause menu: resume, settings, restart loop (host only online), leave to title. Online it doesn't pause the loop | **Esc** | Start (B outside a loop) |
| Give up lock-picking | Esc | B |
| Menus: confirm · back | **Enter** · Esc | A · B |
| Briefing: start loop · undo the previous loop · change heist | Enter · Backspace · `[` `]` | A · X or Back · LB / RB |
| Settings: look sensitivity, invert Y, field of view, guided labels (saved) | **O** in the briefing, SETTINGS on the title or the pause menu | |
| Hideout (from the title, briefing or results screens) | **H** | X on the title, else Start > Hideout |
| Mute · restart the heist (outside a loop; asks first if it would cost kit) | M · R | · Y |
| Type the host's IP (join screen) | digits, Backspace | D-pad ↑↓ digit, → add, X delete |
| Quit (title) | QUIT or Esc | B |
| Skip the story intro | hold Esc | hold B or Start |

## 🌐 Playing online

- **Room codes (the easy way, no router setup):** pick **PLAY ONLINE**, then **Host a room**. You get a
  short code like `K7Q-4MX` (**Copy invite** puts it on the clipboard). Up to 3 friends pick
  **PLAY ONLINE**, then **Join with code**, and type or paste it. The connection goes through Epic
  Online Services (P2P with NAT traversal and Epic relays). Nobody needs an Epic account and no
  port has to be forwarded. Builds without EOS credentials show "Online rooms unavailable in this
  build" and offer Direct IP. Setup and the Epic portal steps: [docs/EOS_PLAN.md](docs/EOS_PLAN.md).
- **Direct IP (LAN / advanced):** **DIRECT IP** on the title (or Play online, then Direct IP (advanced)).
  - **Host by IP:** The **Invite your crew** card beside the
    lobby shows your **Same Wi-Fi** address (press **C** to copy an invite) and, when your router
    allows it, your **Internet** address (**I** to copy, **P** to hide it while streaming).
  - **Join by IP:** up to 3 friends paste the invite (**Ctrl+V**) or type the
    address (`192.168.1.20`, `203.0.113.7:24680` or a whole invite all work), and press **Enter**.
  - **Same Wi-Fi** works straight away. **Direct IP over the internet is the advanced option:**
    when you host, Echo Loop asks your router to open UDP port **24680** by itself (UPnP; turn it
    off in Settings > Gameplay > Online). If the lobby says *Needs port forwarding*, forward UDP
    24680 by hand or use a virtual LAN (Tailscale, ZeroTier, Radmin VPN).
  - Press **F1** (gamepad **Y**) on the host or join screen for the illustrated **How to play
    online** guide. The full player guide is in [docs/ONLINE.md](docs/ONLINE.md).
  - Your public address only comes from your own router and is only shown on your own screen:
    Echo Loop never sends it to any server.
- The **crew lobby** shows the 4 seats, names, ping and who is ready (joiners press **Enter**).
  The host picks the heist with **A/D** and starts with **Enter** once everyone is ready.
- **The crew:** **A** blue circle (host), **B** orange triangle, **C** mint square, **D** magenta
  diamond. The shapes are used on the tablet and in the HUD.

<details>
<summary><b>Joining late, dropping out, the vote and the ghost cap</b></summary>

- **Joining later / leaving:** friends can join between loops (lobby, briefing, result cards),
  never in the middle of one. Someone who drops out mid-loop just stands still from that moment
  (and so does their ghost); their seat is free again at the next briefing. The crew size is
  locked when a heist starts: press **R** in the briefing to restart it for the new crew.
- **End-loop vote:** press **Enter** when you're done ("I'm done", press again to take it back).
  The loop ends when every connected, un-cuffed player is done, or when the timer runs out. The
  HUD shows `DONE 2/3` and a tick under each done player in the crew row.
- **Ghost cap:** at most 12 ghosts, so a heist has at most 1 + 12 / crew loops (4 players: 4,
  3 players: 5, 2 players: 7; never more than the heist's own limit).

</details>

<details>
<summary><b>Several copies on one PC</b></summary>

```
godot --path . -- host --name Ann              (opens the crew lobby at once)
godot --path . -- join 127.0.0.1 --name Bo     (connects at once; repeat for C and D)
```

</details>

## 🕹️ How to play

**Goal:** crack the safe, grab the **$ loot** and get it out through the green **EXIT**.
A marker on screen always points to it. There are four heists: *Hold the Doors*, *Over the Gap*,
*Eyes Everywhere* and *The Harbour Exchange*.

<details>
<summary><b>The full rules</b> (safe, spotter, cuffs, police, weight, tells, tablet)</summary>

- Each heist needs **more people at the same moment than you have** (usually 3: two holding plates
  or flipping switches, one cracking the safe).
- **Everyone plays at the same time** for one loop (40–60 s). When it ends, the level **rewinds**
  and each of you leaves a **ghost** that repeats exactly what you did. Next loop the crew is all
  of you **plus** your ghosts.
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
- Guards and cameras fill a **?** while they watch you; lasers catch you instantly. If a *ghost* gets
  caught because someone changed what it relied on, it gets cuffed: go rescue your past self.
- **Solo:** same heists, you team up with your own ghosts (one loop per extra person).

</details>

<details>
<summary><b>Co-op devices</b> (Heist 4, The Harbour Exchange, 52x30, 1–4 players)</summary>

| Device | How it works |
|---|---|
| **Dual key console** | Two keys far apart must be turned within half a second of each other (live + ghost works). |
| **Vault wheel** | Hold **E** on its handles; it needs 2 people (3 with a crew of 4) at once and slips back if you let go. |
| **Keypad** | The code is split between a monitor and a sticky note in different rooms, readable only up close, and changes every attempt. Type digits on the overlay; wrong codes call the police. |
| **Leg-up vent** | One braces (hold **E** under the grille), the other presses **E** to climb into the duct (empty-handed or carrying something light). |
| **Echo relay** | **E** with something in your hands gives it to the crewmate in front of you, so a ghost can hand you a key on cue. |
| **Dead-man's plate** | Once armed, leaving it empty for a moment trips the alarm and locks the door it holds. Swap someone on before you step off. |
| **Spring lever** | Only stays down while someone holds **E** on it. |

</details>

## 💼 Hideout and progression

After every heist a **payout receipt** adds up the take, the bonuses and the fence's cut, then
splits it 70/30 into the **Crew Fund** and each player's **Personal Cut**. Press **H** from the
title, briefing or results screens to open the **hideout**:

| Tab | What it's for |
|---|---|
| **CONTRACTS** | Pick a heist and set your Heat |
| **ARMORY** | Buy gadgets into the crew's stock and build each player's loadout |
| **WORKSHOP** | Tools |
| **ECHO LAB** | Echo-tech (opens at Crew Rank 5) |
| **FENCE** | Sell, the Cleaner, recent jobs |

**10 working items:** Tension Wrench Set, Contact Mic, Carry Harness, Police Scanner, Smoke Charge,
Door Wedge, Echo Trim, Delay Line, Paradox Damper, Extra Loop Cell. A gadget you use once is used
again by your ghost on every replay. **Heat 0–5** raises risk and reward; **Crew Rank** grows with
reputation. The full design is in [docs/PROGRESSION.md](docs/PROGRESSION.md).

## 🎬 Story intro ("Second Run")

A ~90 s in-engine cinematic plays the first time the game is launched (then never again; the
flag `intro_seen` lives under `[progress]` in `user://echo_loop_save.cfg`; delete that line to
see it again). Replay it any time from **STORY** on the title screen. Hold **Esc** (or gamepad
B / Start) for a second to skip. It never plays in tests, bot runs or headless.

<details>
<summary><b>Intro commands</b></summary>

- Play it directly and quit: `godot --path . -- intro`
- Record it as a video: `godot --path . --write-movie intro.avi -- intro` (add `--fixed-fps 30` for a lighter file)
- Shot list, timings, captions and sound cues: the `SHOTS` table at the top of `scripts/cinematic.gd`
- Headless check: `godot --headless --path . --script res://tests/intro_test.gd`
- Stills of every shot: `godot --path . --script res://tests/playtest/intro_shots.gd` (writes `tests/playtest/shots/intro_*.png`)

</details>

## 🧪 Tests

A bot plays every level through the real game code:

```
godot --headless --path . --script res://tests/run_tests.gd
```

It checks that each heist can be solved by 2 players in 2 loops, that it can't be done in one
loop (you need your ghosts), that solo works in 3 loops, that bad timing gets you caught, and
that a ghost can cause a paradox. Every co-op device is tested live and replayed by a ghost,
plus fog memory across loops, and Heist 4 with 2 players (2 loops) and solo (3 loops). The bot
tests also cover 3 and 4 players: a trio and a quartet solving heists, seats C/D spawns, the
ghost cap, and the end-loop vote (including disconnected and cuffed players).

Collision and glitch fuzzer (about 1.5 minutes; `--long` for a ~20-minute soak). Bots hug walls,
wedge into corners, camp in doorways while they slam, climb vents, carry and drop loot, shove and
replay all of it as echoes on every heist, layout and crew size. After every tick it checks that
nobody is inside a wall, boxed in or off the map, and that guards never walk through walls or get
lost. See [docs/QA.md](docs/QA.md) for what it found.

```
godot --headless --path . --script res://tests/fuzz_collision.gd -- --no-save
```

<details>
<summary><b>Online, 4-player and intro tests</b></summary>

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

Story intro (headless):

```
godot --headless --path . --script res://tests/intro_test.gd
```

</details>

<details>
<summary><b>Screenshots and README media</b> (need a GPU, not headless)</summary>

| Command | Writes |
|---|---|
| `godot --path . --script res://tests/shots.gd` | `shots/*.png`: every screen for visual review |
| `godot --path . --script res://tests/playtest/qa_shots.gd` | `shots/qa_*.png`: HUD at 720p to 4K and ultrawide, the third-person camera against walls, plus the real loop at 15 and 500 fps, resized, minimised and alt-tabbed |
| `godot --path . --script res://tests/shots_coop.gd` | `shots/coop_*.png`: each co-op device, the tells, the tablet and the HUD compass |
| `godot --path . --script res://tests/playtest/intro_shots.gd` | `tests/playtest/shots/intro_*.png`: every intro shot |
| `godot --path . --script res://tests/playtest/char_shots.gd` | `tests/playtest/shots/c_*.png`: character review shots |
| `godot --path . --script res://tests/playtest/readme_media.gd` | `docs/media/*.jpg`: the banner and gallery in this README (run the four above first) |

If a script fails with "Could not find type", run `godot --headless --path . --import` once.

</details>

## 🗂️ Project structure

| Path | What's there |
|---|---|
| `scripts/game.gd` | Loops, recording, ghosts, online/solo flow, input, cameras, safe puzzle hookup |
| `scripts/net.gd` | Online play for 1–4 seats: deterministic lockstep over any MultiplayerPeer (ENet direct IP, or EOS P2P for room codes) (inputs only; the host relays one bundle of all inputs per tick), ping-adaptive input delay, seats/lobby, joins between loops, mid-loop drops, desync check |
| `scripts/online_rooms.gd`, `scripts/room_code.gd`, `scripts/eos_transport.gd` | "Play online": room codes over Epic Online Services (lobby + P2P, Device ID login), Direct IP one level down; see `docs/EOS_PLAN.md` |
| `addons/epic-online-services-godot/` | The EOSG plugin 3.1.0 (MIT) with the EOS SDK DLL, Windows only |
| `scripts/level.gd` | The deterministic simulation (also drawn as the tablet map): map parsing, doors/plates/buttons/levers/lasers, guards, cameras, items |
| `scripts/levels.gd` | Level data as ASCII maps (easy to add levels) |
| `scripts/actor.gd` | The player/ghost body (both use the same code); input = look direction + WASD |
| `scripts/lockpick.gd` | The safe-cracking mini-game |
| `scripts/fog.gd` | Fog of war for the tablet (visual only; never read by the sim) |
| `scripts/player_view.gd` | The local player's viewport, camera, arms and look angles |
| `scripts/heist3d.gd` | The 3D world built from the level data (themes, decorations, lighting, objects) |
| `scripts/cute.gd` | The characters (crew, holographic echo, guard) built from shared meshes + PBR materials, and their procedural walk/idle animation |
| `scripts/hud.gd` | All on-screen UI (title, briefing, top bar, timeline, tablet, compass, keypad, prompts, cards) |
| `scripts/cinematic.gd` | The story intro (data-driven shot list, its own 3D sets, comic captions, post effects) |
| `scripts/sfx.gd` | All sound effects and the music, synthesized in code (no audio files) |
| `scripts/gfx.gd` | Palette, fonts, UI drawing helpers |
| `tests/` | Bot tests, online tests, screenshot scripts; `tests/playtest/` holds playtest, perf and render-review scripts |
| `docs/` | Design docs and `docs/media/` (README images) |

<details>
<summary><b>Adding a level</b></summary>

Copy a block in `scripts/levels.gd`. The map key is at the top of that file.
Add a bot solution to `tests/run_tests.gd` so you know it's solvable.

</details>

## 📐 Design docs

- [**DESIGN.md**](DESIGN.md): the long-term game plan (campaign districts, dailies, editor, Heat modifiers)
- [**docs/COOP_DESIGN.md**](docs/COOP_DESIGN.md): co-op interaction design for 2–4 players (pillars, the interaction catalog, discoverability)
- [**docs/PROGRESSION.md**](docs/PROGRESSION.md): meta-progression after the heist (hideout, payout, gear, Heat)
- [**docs/LEVELGEN.md**](docs/LEVELGEN.md): difficulty tiers, the level generator, the fairness solver and the device registry

## 🧭 Roadmap

**Shipped in the prototype**

- [x] Time-loop core: simultaneous play, rewind, ghosts that replay every input
- [x] Online co-op for 1–4 (lockstep ENet, lobby, late join between loops, drop handling)
- [x] Fog of war kept across loops, hold-Tab planning tablet, compass
- [x] Co-op devices: dual keys, vault wheel, keypad + sticky note, leg-up vent, echo relay, dead-man's plate, spring lever
- [x] Hidden passages and in-world tells, optional guided labels
- [x] Lock-pick minigame with a spotter, guards / cameras / lasers, cuffing and rescue, police timer
- [x] Cute round crew, holographic echoes, third-person camera
- [x] "Second Run" story intro
- [x] Progression MVP: payout receipt, hideout tabs, 10 items replayed by ghosts, Heat 0–5, Crew Rank
- [x] Smarter guards: they hear running and clatter, investigate, look round, chase half-seen echoes and radio in cuffed crew
- [x] Guard small talk, the two-person crate carry, ping kinds (go here / danger / wait), seeded layout variants per attempt

**Next for progression** (see [PROGRESSION.md](docs/PROGRESSION.md))

- [ ] The other 40 catalog items
- [ ] Intel, perks and cosmetics
- [ ] Contract modifiers
- [ ] Dailies and per-heist mastery
- [ ] A walkable hideout

**Planned** (see [DESIGN.md](DESIGN.md))

- [ ] Campaign of themed districts, each adding one mechanic
- [ ] Weekly heists from stitched room chunks, with leaderboards
- [ ] Heat modifiers / endless mode
- [ ] Level editor and Workshop sharing
- [x] Room codes over Epic Online Services instead of port forwarding (needs the product's EOS credentials)
- [ ] Steam lobbies through the same transport seam
