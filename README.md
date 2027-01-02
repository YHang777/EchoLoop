<p align="center">
  <img src="docs/media/banner.jpg" alt="Take It Back: three raccoon burglars in a bank vault full of money bags" width="100%">
</p>

<h1 align="center">Take It Back</h1>

<p align="center">
  <b>Raccoons rob a bank. Online with friends, or solo.</b><br>
  Find the keys, drill the vault and carry the loot to the van. Grabbed by a guard? Take the last 4 seconds back.
</p>

<p align="center">
  <a href="https://yhang777.github.io/TakeItBack/"><img alt="Play the free demo in your browser" src="https://img.shields.io/badge/%E2%96%B6%20PLAY%20THE%20FREE%20DEMO-in%20your%20browser-F5BD52?style=for-the-badge"></a>
</p>

<p align="center">
  <img alt="Godot 4.8" src="https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white">
  <img alt="Players 1-6" src="https://img.shields.io/badge/players-1%E2%80%936%20online%20or%20solo-5FD6A0">
  <img alt="Platforms" src="https://img.shields.io/badge/platforms-Windows%20%C2%B7%20browser%20%C2%B7%20phone-0078D6">
  <img alt="Status" src="https://img.shields.io/badge/status-in%20development-8B949E">
</p>

<p align="center">
  <a href="https://yhang777.github.io/TakeItBack/"><b>Play the demo</b></a> ·
  <a href="#-trailer">Trailer</a> ·
  <a href="#-how-it-plays">How it plays</a> ·
  <a href="#-screenshots">Screenshots</a> ·
  <a href="#-playing-online">Online</a> ·
  <a href="#-on-a-phone">Phone</a> ·
  <a href="#-run-it-from-source">Run from source</a> ·
  <a href="#-roadmap">Roadmap</a>
</p>

---

## 🎮 Play the free demo

**[yhang777.github.io/TakeItBack](https://yhang777.github.io/TakeItBack/)**: no download or account needed. Click
**Click to start**, and pick **The Rush**. It has five buildings; the last two are
full heists: the bank First National, and a museum at night. The demo also has the four training heists of the original
loop mode and a run of Casing jobs.

- Works in desktop Chrome, Edge and Firefox (WebGL 2), with keyboard and mouse or a gamepad.
- **On a phone:** turn it sideways and play with on-screen controls ([more below](#-on-a-phone)).
- **Online co-op in the browser:** *Play online* gives you a room code to share with friends.
- **Friend's pass:** a friend with the full game can host, and you join free from the browser.
- Your progress is saved in the browser.

## 🎬 Trailer

<p align="center">
  <img src="docs/media/Teaser.gif" alt="Take It Back teaser: a guard grabs a raccoon, another gets shoved over, and two raccoons carry a golden statue out of a dark museum" width="560">
</p>

<p align="center">
  <b><a href="docs/media/Trailer.mp4">▶ Watch the trailer</a></b><br>
  <sub>All in-engine, with music composed for the game.</sub>
</p>

## 🔁 How it plays

You are a round raccoon in a striped jumper, and the building is full of other people's money.

- **Rewind yourself.** Press **R** and you are back where you were 4 seconds ago, out of a
  guard's hands but without your loot. It takes 15 seconds to be ready again.
- **No clock.** Look around first. The guards get tougher with everything you take and every
  time they see you, so when to leave is up to you.
- **Caught isn't the end.** You land in a cell. Pick the lock, or let a friend get you out faster.
  When the whole crew sits in the cell, the guards win.
- **Defend yourself.** Shove guards over, throw a money bag at them, or hide in a rubbish bin.
  Your tail sticks out a bit.

**The Rush** is the quick version, in three buildings: pick a power (Safecracker, Bomber, Sneak,
Bruiser and more) and fill the van. **First National** is the first full heist: keys to find,
locked rooms, and a vault with bags of $2,000 that takes a drill, which the guards hear. In
**The Golden Raccoon** you crank open a museum's great hall and steal a statue that is half the
goal: two raccoons carry it, one alone can only drag it. Once the big loot is free the lights go
out and the guards run to the fuse box, so you have 18 seconds to get away.

**Guards can be players too.** Everybody guards once per match. A guard freezes thieves with a
cold shot, follows paw prints and noises, and looks into bins. Or leave the guarding to the computer.

<details>
<summary><b>The original mode: time-loop heists</b></summary>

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

Between loops you choose: **Rewind replay** plays the loop you just finished back on the map
(every route, door, alarm and cuff), or **Start** the next one. If nobody picks, the loop
starts by itself after 3 seconds.

</details>

## ✨ Features

| | |
|---|---|
| ⏪ **A rewind of your own** | Four seconds back, whenever you need it. Every player has their own, so nobody waits for a loop to end. |
| 🚓 **Guards: computer or players** | Play together against the computer, or split the group: thieves against guards, and everybody guards once. Guards see clues, never where you are. |
| 👥 **1–4 players online (up to 6 in The Rush), or solo** | Deterministic lockstep netcode. Wait for the crew in a walkable lobby: step on the ready mat, watch the ✓ marks fill in, and a 3-2-1 countdown starts the heist. Friends join between loops. Solo plays the same heists with your own echoes. |
| 👻 **Loop heists: your past runs are the crew** | Up to 12 echoes replay every input: held buttons, hand-offs, pings and gadgets. Each echo wears a badge with its loop number, and a ring warns you a second before it grabs, presses or opens something. |
| 📣 **Co-op without voice chat** | Aimed pings that know what they're on (Guard!, Loot!, Door!, Here!), crewmates' name tags, and echo notes you leave for the next loop ("Wait here"). |
| 🔐 **Co-op devices** | Dual keys, vault wheel, split keypad codes, leg-up vents, hand-offs, dead-man's plates, spring levers, mirror relays and more ([DEVICES.md](docs/DEVICES.md)). |
| 🎲 **Fresh heists every time** | Pick a difficulty (Casing, Pro, Mastermind, Legend) and the fence deals a new heist that a solver has proven can be beaten. Four districts each have their own signature rule. |
| 🌀 **Heist twists and the Daily Job** | Some jobs come with a twist: a **power cut**, a **guard pup** that follows your scent, a **moving safe** or a **bonus room** that opens for a while. The Daily Job is the same job for every crew that day, with a modifier, a twist and a streak to keep. |
| 🕵️ **Stealth you can read** | Guards notice you in stages (**?** then **!**) and their vision cones fill up as they do. Noise rings and footsteps show what they can hear. Sprinting is loud and uses stamina. Getting caught cuffs you instead of ending the run. |
| ⭐ **Stars, records and trophies** | Loot pops up as you grab it, and every heist ends on a win or caught scene. Each has 3 star goals, a best time and a *New record!* moment. A busted run gets one clear recap line ("Spotted by the guard at 0:42"). The hideout's trophy shelf holds 14 trophies, and 8 of them unlock a hat for the crew. |
| 🏠 **A walkable hideout** | *The Print Shop*: walk up to the contracts board, the armory, the workshop, the Echo Lab, the trophy shelf and the fence. Your purchases appear in the room. |
| 💼 **Progression** | Payout receipts, the Crew Fund, 64 gadgets and items, Heat, Crew Rank with unlocks to 30, Daily, Weekly and Crime Spree jobs, and local leaderboards. |
| ♿ **Comfort settings** | Colour-blind modes (deuteranopia, protanopia, tritanopia), screen shake strength, sound captions with an arrow to where each sound came from, and tap-to-toggle for hold actions. Every crew colour also has a shape (● ▲ ■ ◆), so colour is never the only cue. |
| 🦝 **A cute crew** | Loaf-shaped raccoon burglars in striped jumpers and tiny beanies. Pick any colour, dress up in the wardrobe and wear the hats you earn. Loading screens rotate short tips. |
| 🎵 **Music that follows the heist** | Original music that gets tenser as the guards close in, its own piano sounds for the newer features, and a 90-second in-engine story intro, *Second Run*. |

## 📸 Screenshots

<table>
  <tr>
    <td width="33%"><img src="docs/media/heist_crew.jpg" alt="Three raccoons in the lobby of First National"></td>
    <td width="33%"><img src="docs/media/heist_drill.jpg" alt="The drill running at the vault door while two raccoons keep watch"></td>
    <td width="33%"><img src="docs/media/heist_vault.jpg" alt="Inside the open vault, with money bags, gold bars and jewels"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>First National</b>: look around first</sub></td>
    <td align="center"><sub><b>The drill</b> is loud: keep the guards off it</sub></td>
    <td align="center"><sub><b>The vault</b>: one bag at a time</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/heist_bin.jpg" alt="A raccoon's tail sticking out of a rubbish bin, with a guard close by"></td>
    <td><img src="docs/media/heist_bin_inside.jpg" alt="Looking out from under the lid of a bin at a guard"></td>
    <td><img src="docs/media/heist_throw.jpg" alt="Holding a gold bar with a guard ahead and the hint to throw it"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Hide in a bin</b>: the tail never quite fits</sub></td>
    <td align="center"><sub><b>From inside</b>: wait until he has gone</sub></td>
    <td align="center"><sub><b>Throw your loot</b> and he is out cold</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/guard_round.jpg" alt="A guard player's raccoon in front of a thief frozen in ice"></td>
    <td><img src="docs/media/wardrobe.jpg" alt="The wardrobe with colours and outfits for your raccoon"></td>
    <td><img src="docs/media/hats.jpg" alt="Eight crew members wearing the eight trophy hats"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Your turn to guard</b>: freeze them, then catch them</sub></td>
    <td align="center"><sub><b>Wardrobe</b>: any colour you like</sub></td>
    <td align="center"><sub><b>Trophy hats</b>: 8 to unlock</sub></td>
  </tr>
</table>

<details>
<summary><b>More screenshots: the loop heists and the hideout</b></summary>

<table>
  <tr>
    <td width="33%"><img src="docs/media/ready_mat.jpg" alt="The crew on the ready mat in the walkable waiting lobby"></td>
    <td width="33%"><img src="docs/media/echoes_pings.jpg" alt="Echoes with loop badges and action warnings, and crew pings"></td>
    <td width="33%"><img src="docs/media/twist_guard_pup.jpg" alt="The guard pup heist twist on patrol"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Waiting lobby</b>: step on the mat, ✓ when ready</sub></td>
    <td align="center"><sub><b>Echoes</b> with loop badges, warnings and pings</sub></td>
    <td align="center"><sub><b>Twist: guard pup</b> on the trail of your scent</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/results_stars.jpg" alt="The results card with star goals, best time and New record"></td>
    <td><img src="docs/media/trophy_shelf.jpg" alt="The trophy shelf in the hideout with its trophy list"></td>
    <td></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Results</b>: 3 star goals and a new record</sub></td>
    <td align="center"><sub><b>Trophy shelf</b>: 14 trophies to earn</sub></td>
    <td></td>
  </tr>
  <tr>
    <td><img src="docs/media/loop_choice.jpg" alt="Between loops: Rewind replay or Start, with a countdown"></td>
    <td><img src="docs/media/vault_wheel.jpg" alt="The vault wheel co-op device"></td>
    <td><img src="docs/media/third_person_legup.jpg" alt="Third-person view of a leg-up into a vent"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Between loops</b>: watch the replay, or start</sub></td>
    <td align="center"><sub><b>Vault wheel</b>: hold together or it slips</sub></td>
    <td align="center"><sub><b>Leg-up</b>: one braces, the other climbs</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/media/crew_ghost_guard.jpg" alt="Crew A and B, an echo and a guard"></td>
    <td width="33%"><img src="docs/media/tablet_fog.jpg" alt="The planning tablet with fog of war"></td>
    <td width="33%"><img src="docs/media/police_timer.jpg" alt="Carrying a gold bar with the police on the way"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>The crew</b>, an echo of a past run, and a guard</sub></td>
    <td align="center"><sub><b>Planning tablet</b>: only what the crew has scouted</sub></td>
    <td align="center"><sub><b>Alarm!</b> Get the loot out before the police</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/payout.jpg" alt="The payout receipt after a heist"></td>
    <td><img src="docs/media/intro_echo.jpg" alt="The story intro: meeting your own echo"></td>
    <td><img src="docs/media/lockpick_spotter.jpg" alt="The lock-pick minigame with a spotter"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Payout receipt</b>: bonuses, the fence's cut, rep</sub></td>
    <td align="center"><sub><b>Story intro</b>: "…wait. I've done this"</sub></td>
    <td align="center"><sub><b>Crack the safe</b> with a spotter at the terminal</sub></td>
  </tr>
  <tr>
    <td><img src="docs/media/lobby_4p.jpg" alt="The four-seat crew lobby"></td>
    <td><img src="docs/media/guard.jpg" alt="A guard with a flashlight next to an echo"></td>
    <td><img src="docs/media/hideout_armory.jpg" alt="The hideout armory with loadouts"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Crew lobby</b>: 4 seats, ping, ready checks</sub></td>
    <td align="center"><sub><b>Guards</b> notice you in stages; echoes can't dodge</sub></td>
    <td align="center"><sub><b>Armory</b>: buy gadgets, set each player's loadout</sub></td>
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

## 📱 On a phone

The browser demo plays on phones in landscape, with on-screen controls: a move stick, USE,
RUN, THROW, PING, NOTE, EMOTE, TABLET, VIEW and DONE. Prompts follow what you use ("Tap USE
to open"), and the menus and HUD have compact layouts for a small screen.

<p align="center">
  <img src="docs/media/phone_touch_edit.jpg" alt="Editing the touch layout on a phone: drag buttons, resize them, reset or save" width="640">
</p>

- **Touch layouts** in **Settings > Touch**: *Default* (move on the left, buttons on the right),
  *Left-handed* (mirrored) or *Compact* (smaller buttons, more view), plus button size and opacity.
- **Edit layout**: drag any button where your thumbs want it and pinch or slide to resize it.
- Phones get a lighter download (smaller textures) and join the same browser rooms as everyone
  else.

## 🕹️ Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move · sprint · look | WASD · Shift · mouse | left stick · LT · right stick |
| Use, grab, crack, free a crewmate (hold to brace or turn) | **E** | A |
| Throw, or shove with empty hands (guards: freeze) | F | X |
| The Rush and First National: rewind yourself 4 s | **R** | LB |
| Ping what you aim at (hold for the wheel: go here / danger / wait) | Q | Y |
| Loop heists: echo note for the next loop (hold to pick one) | Z | LB |
| Emote (hold for the wheel) | T | D-pad left |
| Gadgets in your kit | 1 · 2 · 3 | D-pad up · down · right |
| Planning tablet | hold **Tab** | hold View |
| Vote to end the loop, or to give up the round | **G** | RB |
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
| Between loops: watch the rewind replay | P | D-pad left |
| Waiting lobby: ready up (or stand on the ready mat) | R | Y |
| Mute · restart the heist (outside a loop) | M · R | · Y |
| Skip the story intro | hold Esc | hold B or Start |

All keys can be rebound in **Settings > Controls**. In **Settings > Comfort**, hold actions can be
switched to tap to toggle.

</details>

## 🚀 Run it from source

```
git clone https://github.com/YHang777/TakeItBack.git
godot --path TakeItBack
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

- [x] The Rush: no loops, a rewind of your own, guards that can be players, rooms for six
- [x] First National, the first full heist without loops: keys, a drill, bins to hide in
- [x] The Golden Raccoon, a museum heist with a statue that two carry
- [x] A new name: Take It Back (it was Echo Loop)
- [x] The raccoon crew, with free colours and a bigger wardrobe
- [x] Time-loop core: everyone plays at once, rewind, echoes that replay every input
- [x] Online co-op for 1–4: room codes (Epic Online Services), Direct IP, browser rooms, desktop ↔ browser cross-play
- [x] Co-op devices, hidden passages and in-world tells, lock-picking with a spotter
- [x] Generated, solver-proven heists in four difficulty tiers, with districts that each have a signature rule
- [x] Fair stealth (staged detection, sprint noise and stamina), cuffs and rescue, police timer
- [x] Hideout and progression: payout, 64 working items, Heat, Crew Rank to 30, daily and weekly jobs, local leaderboards
- [x] Walkable 3D hideout, *The Print Shop*
- [x] Interactive music and sound, gadget effects, polished UI with bundled fonts
- [x] Free browser demo on GitHub Pages, playable on phones with touch controls and editable layouts
- [x] Walkable waiting lobby with a ready mat; skippable guide; Rewind replay between loops
- [x] Co-op without voice: aimed pings, name tags, echo notes, echo badges and action warnings
- [x] Star goals, best times, trophy shelf and trophy hats; Daily Job streaks; heist twists
- [x] Comfort settings (colour-blind modes, screen shake, sound captions, tap to toggle) and adaptive music

**In progress**

- [ ] More heists without loops, each in a building that plays differently
- [ ] A story that fits the new heists

**Planned**

- [ ] Relay for browser rooms behind CGNAT
