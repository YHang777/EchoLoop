<p align="center">
  <img src="docs/media/banner.jpg" alt="Echo Loop: the crew and their echoes in front of a SECOND RUN sign" width="100%">
</p>

<h1 align="center">Echo Loop</h1>

<p align="center">
  <b>A co-op time-loop heist for 1–4 players.</b><br>
  Every loop rewinds, and every run you made comes back as an echo that joins the crew.
</p>

<p align="center">
  <a href="https://yhang777.github.io/EchoLoop/"><img alt="Play the free demo in your browser" src="https://img.shields.io/badge/%E2%96%B6%20PLAY%20THE%20FREE%20DEMO-in%20your%20browser-F5BD52?style=for-the-badge"></a>
</p>

<p align="center">
  <img alt="Godot 4.8" src="https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white">
  <img alt="Players 1-4" src="https://img.shields.io/badge/players-1%E2%80%934%20online%20co--op-5FD6A0">
  <img alt="Platforms" src="https://img.shields.io/badge/platforms-Windows%20%C2%B7%20browser-0078D6">
  <img alt="Status" src="https://img.shields.io/badge/status-in%20development-8B949E">
</p>

<p align="center">
  <a href="https://yhang777.github.io/EchoLoop/"><b>Play the demo</b></a> ·
  <a href="#-trailer">Trailer</a> ·
  <a href="#-how-it-plays">How it plays</a> ·
  <a href="#-screenshots">Screenshots</a> ·
  <a href="#-playing-online">Online</a> ·
  <a href="#-run-it-from-source">Run from source</a> ·
  <a href="#-roadmap">Roadmap</a>
</p>

---

## 🎮 Play the free demo

**[yhang777.github.io/EchoLoop](https://yhang777.github.io/EchoLoop/)**: no download or account needed. Click
**Click to start**, and play the four training heists plus a run of Casing jobs.

- Works in desktop Chrome, Edge and Firefox (WebGL 2), with keyboard and mouse or a gamepad.
- **Online co-op in the browser:** *Play online* gives you a room code to share with friends.
- **Friend's pass:** a friend with the full game can host, and you join free from the browser.
- Your progress is saved in the browser.

## 🎬 Trailer

<p align="center">
  <img src="packaging/trailer/EchoLoop_Teaser.gif" alt="Echo Loop teaser: the alarm, the chase, the escape and a four-player crew on the vault wheel" width="800">
</p>

<p align="center">
  <b><a href="docs/media/EchoLoop_Trailer.mp4">▶ Watch the full trailer (1:27, 1080p)</a></b><br>
  <sub>All in-engine gameplay, with music composed for the game.</sub>
</p>

## 🔁 How it plays

Every heist needs **more hands at the same moment than your crew has**: two people holding
plates, two turning keys, one cracking the safe. So you cheat. Each loop lasts about a minute.
When it ends, the level **rewinds** and each of you leaves an **echo** that repeats exactly what
you did. Next loop the crew is all of you *plus* your echoes.

```mermaid
flowchart LR
    B["📋 Briefing<br/>plan on the tablet"] --> L1["Loop 1<br/>everyone plays at once"]
    L1 -->|"time's up or<br/>everyone is done"| R(("⏪ rewind"))
    R --> G["Your runs become<br/>echoes"]
    G --> L2["Loop 2<br/>you + your echoes"]
    L2 -->|rewind| L3["Loop 3…<br/>a bigger crew every time"]
    L3 --> E{"Loot out<br/>through the exit?"}
    E -->|yes| W["💰 Escaped"]
    E -->|"busted, or an echo<br/>hits a paradox"| U["Undo the loop<br/>or try again"]
    U --> L2
```

Echoes are perfect teammates (exact timing) and terrible ones (they can't dodge or adapt). If
you change something an echo relied on, it gets caught, so go and rescue your past self.

## ✨ Features

| | |
|---|---|
| 👥 **1–4 players online, or solo** | Deterministic lockstep netcode. Friends join between loops. Solo plays the same heists with your own echoes. |
| 👻 **Your past runs are the crew** | Up to 12 echoes replay every input: held buttons, hand-offs, pings and gadgets. |
| 🔐 **Co-op devices** | Dual keys, vault wheel, split keypad codes, leg-up vents, hand-offs, dead-man's plates, spring levers, mirror relays and more ([DEVICES.md](docs/DEVICES.md)). |
| 🎲 **Fresh heists every time** | Pick a difficulty (Casing, Pro, Mastermind, Legend) and the fence deals a new heist that a solver has proven can be beaten. Four districts each have their own signature rule. |
| 🕵️ **Stealth that's fair** | Guards notice you in stages (**?** then **!**) based on distance. Sprinting is loud and uses stamina. Getting caught cuffs you instead of ending the run. |
| 🏠 **A walkable hideout** | *The Print Shop*: walk up to the contracts board, the armory, the workshop, the Echo Lab and the fence. Your purchases appear in the room. |
| 💼 **Progression** | Payout receipts, the Crew Fund, 64 gadgets and items, Heat, Crew Rank with unlocks to 30, daily and weekly jobs, and local leaderboards. |
| 🥚 **A cute crew** | Egg-shaped burglars in striped jumpers and beanies. Every crew colour also has a shape (● ▲ ■ ◆), so colour is never the only cue. |
| 🎬 **"Second Run"** | A 90-second in-engine story intro, with original music and an interactive soundtrack. |

## 📸 Screenshots

<table>
  <tr>
    <td width="33%"><img src="docs/media/crew_ghost_guard.jpg" alt="Crew A and B, an echo and a guard"></td>
    <td width="33%"><img src="docs/media/third_person_legup.jpg" alt="Third-person view of a leg-up into a vent"></td>
    <td width="33%"><img src="docs/media/vault_wheel.jpg" alt="The vault wheel co-op device"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>The crew</b>, an echo of a past run, and a guard</sub></td>
    <td align="center"><sub><b>Leg-up</b>: one braces, the other climbs</sub></td>
    <td align="center"><sub><b>Vault wheel</b>: hold together or it slips</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/tablet_fog.jpg" alt="The planning tablet with fog of war"></td>
    <td><img src="docs/media/police_timer.jpg" alt="Carrying a gold bar with the police on the way"></td>
    <td><img src="docs/media/payout.jpg" alt="The payout receipt after a heist"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Planning tablet</b>: only what the crew has scouted</sub></td>
    <td align="center"><sub><b>Alarm!</b> Get the loot out before the police</sub></td>
    <td align="center"><sub><b>Payout receipt</b>: bonuses, the fence's cut, rep</sub></td>
  </tr>
</table>

<details>
<summary><b>More screenshots</b></summary>

<table>
  <tr>
    <td width="33%"><img src="docs/media/intro_echo.jpg" alt="The story intro: meeting your own echo"></td>
    <td width="33%"><img src="docs/media/lockpick_spotter.jpg" alt="The lock-pick minigame with a spotter"></td>
    <td width="33%"><img src="docs/media/lobby_4p.jpg" alt="The four-seat crew lobby"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Story intro</b>: "…wait. I've done this"</sub></td>
    <td align="center"><sub><b>Crack the safe</b> with a spotter at the terminal</sub></td>
    <td align="center"><sub><b>Crew lobby</b>: 4 seats, ping, ready checks</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/guard.jpg" alt="A guard with a flashlight next to an echo"></td>
    <td><img src="docs/media/hideout_armory.jpg" alt="The hideout armory with loadouts"></td>
    <td></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Guards</b> notice you in stages; echoes can't dodge</sub></td>
    <td align="center"><sub><b>Armory</b>: buy gadgets, set each player's loadout</sub></td>
    <td></td>
  </tr>
</table>

</details>

## 🌐 Playing online

| Way to connect | Best for | Setup |
|---|---|---|
| **Room code** (desktop) | Desktop friends anywhere | None. Host a room, share the 6-character code. Runs on Epic Online Services; no Epic account needed. |
| **Room code: browser friends** | Desktop + browser players together | None. Same room-code flow; browser and desktop play the same heists, in sync. |
| **Browser demo rooms** | Playing in the browser | None. *Play online* in the demo. |
| **Direct IP** | Same Wi-Fi / LAN, advanced | The game opens the router port itself where the router allows it (UPnP, NAT-PMP or PCP). It also checks whether friends can reach you, and says so if they can't. |

Desktop room codes work behind any connection, because Epic relays the traffic when a direct link
isn't possible. A relay for browser rooms behind a shared ISP connection (CGNAT) is on the way. The player guide is in [docs/ONLINE.md](docs/ONLINE.md).
How it works: [docs/EOS_PLAN.md](docs/EOS_PLAN.md) (Epic) and [docs/WEB_ONLINE.md](docs/WEB_ONLINE.md) (browser rooms
and cross-play).

## 🕹️ Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move · sprint · look | WASD · Shift · mouse | left stick · LT · right stick |
| Use, grab, crack, free a crewmate (hold to brace or turn) | **E** | A |
| Throw, or shove with empty hands | F | X |
| Ping (hold for the wheel: go here / danger / wait) | Q | Y |
| Planning tablet | hold **Tab** | hold View |
| "I'm done": vote to end the loop | **G** | RB |
| First / third person | V | right stick click |
| Hideout · settings · pause | H · O · Esc | Start |

<details>
<summary><b>All controls</b> (keypad, briefing, menus, intro)</summary>

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| At a keypad: type a digit, clear | 0–9, Backspace | |
| Give up lock-picking | Esc | B |
| Menus: confirm · back | Enter · Esc | A · B |
| Briefing: start the loop · undo the previous loop · change heist | Enter · Backspace · `[` `]` | A · X · LB / RB |
| Mute · restart the heist (outside a loop) | M · R | · Y |
| Skip the story intro | hold Esc | hold B or Start |

All keys can be rebound in **Settings > Controls**.

</details>

## 🚀 Run it from source

```
git clone https://github.com/YHang777/EchoLoop.git
godot --path EchoLoop
```

Or open **Godot 4.8**, click **Import**, pick `project.godot` and press **F5**.

Desktop room codes need the Epic Online Services plugin binaries and your own credentials,
which are not in this repo ([docs/EOS_PLAN.md](docs/EOS_PLAN.md)). Without them the game runs
normally and offers browser-friend rooms and Direct IP. The browser demo build is described in
[docs/WEB_DEMO.md](docs/WEB_DEMO.md).

<details>
<summary><b>Tests</b></summary>

Bots play every heist through the real game code: each heist is solvable with its echoes and
impossible without them, bad timing gets you caught, and every co-op device works live and on
replay. Other suites cover the level generator and solver, a collision fuzzer, a
bit-identical simulation check (3,700+ checkpoints, the same on desktop and in the browser),
4-player online sync with drops and late joins, network abuse, saves and settings.

```
godot --headless --path . --script res://tests/run_tests.gd -- --no-save
godot --headless --path . --script res://tests/sim_hash_test.gd -- --no-save
powershell -ExecutionPolicy Bypass -File tests\net4.ps1
```

See [docs/QA.md](docs/QA.md) for the full list.

</details>

<details>
<summary><b>Project structure</b></summary>

| Path | What's there |
|---|---|
| `scripts/game.gd` | Loops, recording, echoes, online and solo flow, input, cameras |
| `scripts/level.gd`, `scripts/levels.gd` | The deterministic simulation, and the hand-built heists as ASCII maps |
| `scripts/levelgen*.gd` | The heist generator and the solver that proves every dealt job |
| `scripts/dmath.gd` | Deterministic maths, so every platform simulates bit-identically |
| `scripts/net.gd` | Lockstep online play for 1–4 seats over any transport |
| `scripts/eos_transport.gd`, `scripts/webrtc_transport.gd` | Room codes over Epic Online Services, and over WebRTC for the browser |
| `scripts/heist3d.gd`, `scripts/cute.gd` | The 3D world, and the crew and guards |
| `scripts/hideout_world.gd` | The walkable hideout |
| `scripts/hud.gd`, `scripts/ui.gd`, `scripts/gfx.gd` | The UI and its design system |
| `scripts/sfx.gd` | The audio director: interactive music, sound effects, occlusion |
| `tools/signal/` | The room-code server for browser play (Cloudflare Worker) |
| `tests/`, `docs/` | Tests, and design docs |

</details>

## 📐 Design docs

[DESIGN.md](DESIGN.md) (the long-term plan) ·
[COOP_DESIGN.md](docs/COOP_DESIGN.md) (co-op interactions) ·
[PROGRESSION.md](docs/PROGRESSION.md) (hideout, payout, gear) ·
[LEVELGEN.md](docs/LEVELGEN.md) (tiers, generator, solver)

## 🧭 Roadmap

**Done**

- [x] Time-loop core: everyone plays at once, rewind, echoes that replay every input
- [x] Online co-op for 1–4: room codes (Epic Online Services), Direct IP, browser rooms, desktop ↔ browser cross-play
- [x] Co-op devices, hidden passages and in-world tells, lock-picking with a spotter
- [x] Generated, solver-proven heists in four difficulty tiers, with districts that each have a signature rule
- [x] Fair stealth (staged detection, sprint noise and stamina), cuffs and rescue, police timer
- [x] Hideout and progression: payout, 64 working items, Heat, Crew Rank to 30, daily and weekly jobs, local leaderboards
- [x] Walkable 3D hideout, *The Print Shop*
- [x] Interactive music and sound, gadget effects, polished UI with bundled fonts
- [x] Free browser demo on GitHub Pages

**In progress**

- [ ] Art redesign, "a toy heist diorama at night": a polished designer-toy crew, a new Night Watchman guard, and each district rebuilt with its own palette and lighting

**Planned**

- [ ] Relay for browser rooms behind CGNAT
- [ ] Steam release (Steam lobbies through the same transport seam)
- [ ] Linux and Steam Deck builds
- [ ] Level editor and Workshop sharing
- [ ] Heat modifiers and endless mode
