# Steam readiness: gap analysis and roadmap

_Snapshot: v0.1.3 (`145612f`), December 2026. Some work is in progress on parallel branches
(3 more devices, levelgen variety, performance, UI overhaul, 3D graphics upgrade, QA polish) and
is treated here as **in flight, not done**. Anything marked **(unverified)** needs checking against
the live Steamworks or GodotSteam docs before you rely on it._

## Where the game stands (honest summary)

**Strong already.** The hook is original and easy to explain. The deterministic lockstep for 1-4
players is solid, with a desync check, drop handling, late joins and abuse hardening
(`scripts/net.gd`, `docs/SECURITY.md`). There is a big automated test suite (bot solves, fuzzer,
net4 sync, gamepad-only flow `p2_shots.gd`). Settings are better than most indies ship: full
rebinding, hold/toggle, colourblind palettes, reduced flashing, HUD scale, FSR, safe-mode
renderer fallback (`scripts/settings.gd`, `docs/PERFORMANCE.md`). Saves are atomic
(`scripts/save_io.gd`). Generated jobs are proven solvable by a solver (`docs/LEVELGEN.md`).
A trailer exists.

**What holds it back for a paid Steam release:**
- **Online is direct IP plus a forwarded port.** On Steam that will cause refunds and "can't play
  with friends" reviews.
- **The content and variety are thin.** 4 hand-made heists, 4 generated tiers, 3 visual themes
  (`bank`, `docks`, `museum` in `heist3d.gd`) and one guard archetype (normal or "smart") plus
  cameras and lasers. 10 of the 50 catalogue items are built (`docs/PROGRESSION.md`).
- **Audio is the weakest area.** The whole soundtrack is one synthesized 4-bar loop (~9 s) plus
  the intro score (`sfx.gd::_build_music`). There is no voice acting.
- **No Steam layer:** no achievements, cloud saves, rich presence, leaderboards, dailies or
  Steam Input.
- **No localisation.** Every string is hard-coded English; there are no `tr()` calls.
- **Windows only, with OS fonts** (`Gfx._sys` uses `SystemFont`). Linux and Steam Deck will
  render different fonts or fall back.
- **The legal side is unfinished.** There is no LICENSE and no credits screen (Godot's MIT
  notice is required). `docs/PRIVACY.md` still has `[DATE]` / `[YOUR NAME]` / `[YOUR EMAIL]`
  placeholders. The **public GitHub repo with a build guide** means anyone can play it free.
  Decide on repo visibility and licence before charging.

---

## 1. Priorities

Effort: **S** is under a week, **M** is 1-3 weeks, **L** is more than 3 weeks (one developer).

### P0: must have before charging money

| # | Gap (current state) | Why it matters on Steam | Effort | How, in this codebase |
|---|---|---|---|---|
| 1 | **Steam lobbies, invites, Join Game, P2P.** Today it is `ENetMultiplayerPeer` + `PORT 24680` (`net.gd::host/join`). | Co-op games live or die on "invite friend, click join". Port forwarding means refunds and bad reviews. | M | GodotSteam + a transport abstraction (section 2). Lockstep, RPCs and auth stay as they are. |
| 2 | **Content to justify the price.** 4 heists + 4 tiers, 3 themes, 1 guard type. | "Fun but only 2 hours" is the most common negative review for indie co-op games. Refunds are allowed under 2 h played. | L | See section 3. Target 6-10 h of first-time content plus a replay loop. |
| 3 | **A music and audio pass.** One 9 s loop. | Audio is heard every second of play. Repetition gets called out in reviews and makes streams feel cheap. | M | Commission or license 4-6 tracks (menu, planning, heist low/high tension, alarm, results, hideout) with vertical layers driven by `Level` alert state. Keep the synth SFX. Add short guard barks (VO or gibberish voices fit the cute art). |
| 4 | **Steam Deck / controller / Linux basics.** `SystemFont`, Windows-only export, no on-screen keyboard for player names. | Deck owners are a large share of buyers of cute co-op games. A "Verified" or "Playable" badge helps visibility. | M | Bundle fonts (OFL: e.g. Nunito/Inter plus a CJK fallback later) instead of `SystemFont`. Test the Windows build under Proton first, then decide on a native Linux export. Use Steam's on-screen keyboard (`Steam.showGamepadTextInput`) for names. Make sure 1280x800 (16:10) works; `aspect="expand"` is already set. |
| 5 | **Onboarding for solo and online newcomers.** The training heists exist, but the time-loop concept is subtle. Solo is "you plus your own echoes". | The first 15 minutes decide refunds. Solo players are probably half the buyers, even of a co-op game. | M | Watch 5-10 cold playtests (Steam Playtest is free). Add a contextual first-loop coach ("Your echo will repeat this. Press Enter to rewind"). Rate solo par on every tier. Have the hint system escalate after repeated busts. |
| 6 | **Legal and store hygiene.** No LICENSE or credits, privacy placeholders, public repo. | Steam requires an accurate content survey and a working privacy policy URL if you collect data. Godot and font licences need attribution. A public free build undercuts sales. | S | Add a credits screen (Godot MIT, FreeType/ENet notices via `Engine.get_license_info()`, music, fonts). Fill in PRIVACY.md and update it for Steam (Steam IDs and persona names are shared with lobby members). Make the repo private, or keep the code public under a licence that excludes assets. Fill in the Steam content questionnaire. |
| 7 | **Steam achievements + cloud saves.** None today. | Players expect them. Cloud saves stop "lost my progress" reviews and are required for Deck/PC hand-off. | S | Achievements: about 30-40, fired from the payout/progression hooks (`progression.gd`) on the local machine only. Steam Auto-Cloud on `user://echo_loop_save.cfg` + `settings.cfg` (paths from the Windows `%APPDATA%\Godot\app_userdata\Take It Back`; set a custom user dir in project settings first so the path is stable). |

### P1: should have for launch

| # | Gap | Why | Effort | How |
|---|---|---|---|---|
| 8 | **Guard behaviour variety.** Only `smart` vs normal (`level.gd`). | "More meaningful systems" is what turns a puzzle game into a replayable one. | M | Add 3-4 archetypes as data on the guard dict, each deterministic and hashed: **Sleepy** (naps on a timer, wakes on noise), **Hound/robot dog** (follows scent trails left by live players *and echoes*, which is perfect for the loop theme), **Radio Chief** (raises the alarm if a guard misses a check-in, so it pairs with the Radio lure device), **Spotlight drone** (fixed route, can't be shoved). Each needs a solver step in `levelgen_solver.gd`. |
| 9 | **Daily and weekly seeded jobs + leaderboards.** The generator is already seeded and deterministic (`LevelGen.generate(tier, seed, crew)`). | It is the cheapest replay hook you have, and a reason to come back on day 7 and day 30. | S-M | `seed = hash(UTC date)`. Same job for everyone, with a modifier of the day. Steam leaderboards: fewest loops, then time, per crew size (1, 2, 3-4). Store the input recording as a UGC attachment so players can download a top run and watch it as echoes (a unique feature of this game). |
| 10 | **Contract modifiers** (the README roadmap lists them as not started). | Replay variety at almost no content cost. | S | Examples: "Blackout", "Double patrols", "No tablet", "One loop fewer", "Loud floors", "Echoes fade after 2 loops". Use the `contract_mult` pattern. They must be part of the deal seed so lockstep stays identical. |
| 11 | **The rest of the progression loop.** 10/50 items, plus intel/perks/cosmetics MVP. | A satisfying progression curve keeps players playing past the 2-hour refund window. | M | Ship about 20 items, each changing a *decision*, not just a number. Per-heist mastery challenges (PROGRESSION.md 5.4). Add cosmetics unlocked by achievements and dailies (no paid cosmetics at launch). |
| 12 | **Rich presence** ("Mastermind job, loop 3/4, crew 3/4") + **Join Game** from the friends list. | It drives organic invites and is close to free once lobbies exist. | S | `Steam.setRichPresence("status", ...)`, `connect` key = lobby id; handle `join_requested` and the `+connect_lobby` launch argument. |
| 13 | **Steam Input.** Pad rebinding is custom today (`settings.gd` slots), and glyphs are Xbox/PS only. | Deck, Steam Controller and Switch Pro users. Needed for Deck Verified glyph correctness. | S-M | Minimum: ship a default Steam Input config (gamepad template) and show the right glyphs on Deck (`Steam.isSteamRunningOnSteamDeck()` → Deck/Xbox glyphs). Full Steam Input action sets are optional. |
| 14 | **Crash reporting, opt-in.** Crash detection exists (`Gfx.boot`, safe mode), but nothing reaches you. | You can't fix what you never see. Early reviews hit launch-day crashes hard. | S | On the next launch after a detected crash, offer "send report" (log tail + `version()` + GPU name). Use a Sentry/Backtrace Godot SDK or a simple HTTPS endpoint. Make it opt-in, and update the privacy policy to match. |
| 15 | **Localisation.** None. | Store pages in German, French, Spanish, Portuguese-BR, Simplified Chinese, Japanese, Korean and Russian widen reach a lot, and Steam lists languages on the page. | M-L | Wrap strings with `tr()` (HUD, hideout, settings, briefing), export a CSV, start with store page + UI in 5 languages. Use bundled fonts with CJK coverage. Text is drawn on a fixed 1280x720 canvas, so check that German text doesn't overflow. |
| 16 | **Remote Play Together.** Not a "free" win for this game. | RPT only works for games with **local** multiplayer: the host's game must accept 2-4 controllers on one PC. Take It Back has no split-screen (`game.split_active()` returns `false`, though per-seat render layers already exist). | M | Optional: local split-screen for 2 players would unlock RPT and couch co-op, which is a strong selling point. If skipped, don't tick RPT on the store page. |
| 17 | **Accessibility gaps.** Captions cover only the intro (`captions` setting). Guard barks and alarm cues have no text. Ultrawide is pillarboxed (QA "Still open"). | Steam now shows accessibility features on the store page *(feature added 2025, unverified)*. Players notice. | S | Subtitles for barks and radio, plus directional sound indicators (also good for Deck speakers). Add text-size and font-scale options. Fix the third-person crawl camera (QA open item). |

### P2: post-launch

- **Level editor + Steam Workshop** (DESIGN.md 5). This has the biggest long-term value and fits
  because levels are ASCII dicts and the solver can validate uploads. **L.**
- **Endless / Heat ladder / roguelite "The Run"** (PROGRESSION 5.6). **M.**
- **Ghost Mail / async echoes:** upload a recording; friends play alongside your echo. **M.**
- **New districts** as free updates (each adds one mechanic plus one theme) to restart the
  Steam update visibility cycle. **M each.**
- **Paid cosmetic DLC / supporter pack** only after reviews are stable. **S.**

---

## 2. Steam integration plan

### 2.1 GodotSteam on Godot 4.8
- GodotSteam is now hosted on **Codeberg** (the GitHub repo is archived). Asset Library builds
  are labelled "GodotSteam GDExtension **4.4+**". The most recent seen is GodotSteam 4.18 /
  Steamworks SDK 1.64 (March 2026).
- **Compatibility with Godot 4.8 is (unverified).** GDExtensions built for 4.4 usually load in
  later 4.x versions, but check the Codeberg releases page and godotsteam.com first. Run a
  one-day spike: load the extension, `Steam.steamInitEx()`, create a lobby, open an overlay.
- **Use the GDExtension, not the module build.** The module needs custom engine and export
  template builds, which is extra maintenance for one developer. Only switch if the extension
  lags behind Godot 4.8.
- **MultiplayerPeer options:**
  - GodotSteam's own `SteamMultiplayerPeer`. Whether it ships in the current GDExtension build
    is **(unverified)**; check the docs.
  - The separate **expressobits `steam-multiplayer-peer`** GDExtension, built on
    `ISteamNetworkingSockets`. It doesn't support channels or mesh. Neither is a problem here:
    `net.gd` uses a star topology and the default channel.
- Development: `steam_appid.txt` with your App ID next to the editor / exe (480 "Spacewar"
  only for early experiments). Don't ship `steam_appid.txt` in the depot.

### 2.2 Transport abstraction in `net.gd` (lockstep unchanged)

Everything above the peer stays the same: seats, `_hello`, the bundle relay, desync hash, rate
limits, the `SceneMultiplayer` auth handshake (works with any `MultiplayerPeer`). Only these
parts touch ENet today: `host()`, `join()`, `kick_peer()` (casts to `ENetMultiplayerPeer`) and
`local_ips()`.

```
scripts/transport/transport.gd      # base: host(), join(target), kick(id), display_address(), close()
scripts/transport/enet_transport.gd # today's code: direct IP, port 24680 (MS Store, LAN, tests)
scripts/transport/steam_transport.gd# lobby + SteamMultiplayerPeer; target = lobby id / friend
```

1. `Net.host()` → `transport.host()` returns a `MultiplayerPeer`; then `_setup_auth()` and
   `multiplayer.multiplayer_peer = peer` exactly as now.
2. The Steam host does `Steam.createLobby(LOBBY_FRIENDS_ONLY, 4)`. On `lobby_created` it creates
   a host peer and sets lobby data (`version`, `PROTOCOL`, `tier`). Joiners use
   `joinLobby(id)` → on `lobby_joined` they create a client peer to the lobby owner's Steam ID.
3. Invites: `Steam.activateGameOverlayInviteDialog(lobby_id)`. Handle `join_requested`
   (overlay / friends list "Join Game") and the `+connect_lobby <id>` command line for cold
   starts.
4. `kick_peer`: replace the ENet cast with `transport.kick(id)`. Also check the Steam ID
   against the lobby member list in `_on_auth`, so the auth payload can't be spoofed.
5. Names: default `my_name` to `Steam.getPersonaName()`. Keep `clean_name()`.
6. Pick the transport at runtime: `Steam.isSteamRunning()` → Steam transport (ENet still
   available as "Direct IP" under an Advanced menu). The MS Store/MSIX build has no Steam DLL,
   so use a feature tag (`steam`) in `export_presets.cfg` and only load GodotSteam in the Steam
   preset.
7. Tests: keep `net_test.gd` / `net4.ps1` on ENet, plus one manual two-account Steam test per
   release. The world-hash checks prove that the transport doesn't change the simulation.
8. Bump `PROTOCOL` when you ship, and use lobby data to filter out wrong-version lobbies before
   connecting.

Steam relays traffic (SDR), so players need no port forward, and **IP addresses are no longer
shared**. Update PRIVACY.md for that.

### 2.3 Steamworks checklist

| Step | Notes |
|---|---|
| Steam Direct fee | **$100 per app**, recoupable after $1,000 adjusted gross revenue (verified, Steamworks docs). Tax and bank forms + identity checks first. A waiting period of about 30 days between paying and being allowed to release is commonly cited **(unverified)**, so pay early. |
| App ID, depots, branches | Separate Windows depot (+ Linux depot later). `default` branch plus a password-protected `beta`/`playtest` branch. |
| SteamPipe upload | `steamcmd` + `app_build_<id>.vdf`. Add `packaging/build_steam.ps1` next to `build_msix.ps1`: Godot export (steam preset) → `content/` → `steamcmd +run_app_build`. |
| Store page assets (verified, Steamworks docs) | Header capsule **920x430**, small **462x174**, main **1232x706**, vertical **748x896**, library capsule **600x900**, library header **920x430**, library hero **3840x1240** (no logo), library logo **1280 wide and/or 720 tall** PNG, event cover **800x450**, screenshots min **1920x1080** 16:9 (5+ recommended), shortcut icon 256x256, app icon 184x184, optional page background 1438x810. Capsules: logo + artwork only, no review quotes or "Sale" text. Trailer: existing 1:27 MP4 works; lead with gameplay in the first 5 s. |
| Coming Soon page | Must be live **at least 2 weeks** before release (verified). Submit it for review **7+ business days** before you want it live (verified). In practice, aim for 3-6 months of wishlist collection. |
| Release review | The build and store page each get reviewed. Allow about a week **(unverified, typical 3-5 business days)**. |
| Steam Next Fest | Needs a Coming Soon page and a public demo (2-3 training heists + 1 Casing job, solo + online). It's the best wishlist driver for small games. Register a cycle ahead **(check the dates on the Steamworks events page)**. |
| Playtest app | Free "Steam Playtest" sub-app for closed or open tests before the demo. |
| Steam Deck | Valve tests and rates it once released or on request. Main criteria: default controller config, correct glyphs, readable text at 1280x800, the on-screen keyboard for text entry, no warnings at launch. |
| Steam Input | Publish a default gamepad config in Steamworks. The game already reads `Input` joypad events, so the template mode works without code. |
| Achievements / stats | Define them in Steamworks. Call `Steam.setAchievement()` + `storeStats()` at the end of the payout. |
| Cloud | Auto-Cloud root `WinAppDataRoaming/Godot/app_userdata/Take It Back` (or the custom user dir) for `*.cfg`. **Exclude** `launch` crash-state files. |
| Rich presence | Localisation tokens file (`#Status_Heist` etc.) uploaded in Steamworks. |
| Remote Play Together | Only after local multiplayer exists (P1 #16). |
| Content survey / age | Steam uses its own content survey. Cartoon theft and no blood should land at a low age rating. The MS Store already needed **IARC**; reuse those answers. |

---

## 3. Content and retention

**The price-point benchmark.** At **$9.99-$14.99**, comparable co-op puzzle games (e.g.
Operation: Tango, Escape Simulator, We Were Here) earn positive reviews with about **5-10 hours**
of first-time content and a clear reason to replay. Recommended for 1.0 at $12.99-14.99 (or
**Early Access at $9.99** if launching sooner):

| Area | Now | Launch target |
|---|---|---|
| Hand-made heists | 4 (training) | **12-16**, arranged as 3-4 districts with a boss heist each. Every district adds one mechanic and one theme. |
| Generated jobs | 4 tiers, 1 layout grammar | Keep. Use the levelgen variety work (in flight) plus district-themed room sets so dealt jobs don't all look like one bank. |
| Environments / themes | 3 (bank, docks, museum) | **5-6**: add casino, research lab, train/airship, mansion. Theme = palette + props + 1 signature hazard. |
| Guard behaviours | 1 (+ smart flag), cameras, lasers | **4-5 archetypes** (see P1 #8) + 2-3 security systems (pressure floors, motion sensors, timed vault). |
| Gadgets | 10 | **20-25**, each opening a new way to solve a job (grapple, echo decoy, signal jammer, glass cutter, noise maker), not just stat boosts. |
| Co-op devices | 14 listed + 3 in flight | Good. Spread them over districts so something new arrives every 45-60 min. |
| Replay hooks | Stars, Heat | Dailies/weeklies + leaderboards, modifiers, mastery challenges per heist (no echoes, under N loops, ghost job, pacifist), Heat ladder. |
| Achievements | 0 | 30-40: progression, mastery, funny moments ("Rescued by your own echo", "Shoved your past self off the plate"). |
| Unlocks / cosmetics | ~25-31 cosmetics | 60+, some only from challenges and dailies so they show off skill. Hideout decor tied to big scores. |
| Solo | Plays with your own echoes | Rate every tier for solo. Make sure solo par is fair. Consider a solo "AI accomplice" item post-launch. |
| Story | 90 s intro | Short comic-panel beats between districts (reuse `cinematic.gd`) give a reason to finish. |

---

## 4. Quality bar

- **Audio:** music (P0 #3); short barks per guard archetype with subtitles; adaptive music on
  alarm; a sting when an echo gets caught; a satisfying "loop rewind" swoosh plus a payout
  counting sound.
- **Accessibility:** already have rebinding, hold/toggle, colourblind palettes, reduced
  flashing, HUD scale, shape-coded crew colours. **Add:** subtitles beyond the intro, text
  size, a "slower loops / longer police timer" assist (solo only, or host-chosen, part of the
  deal so lockstep is safe), aim/interaction assist, and fill the store page accessibility
  tags.
- **Controller / Deck:** gamepad-only flow already passes (`p2_shots.gd`). **Add:** Deck
  glyphs, on-screen keyboard, 1280x800 shots in QA, a Deck-friendly default preset (30/40 fps
  cap, FSR) via `isSteamRunningOnSteamDeck()`.
- **Localisation:** P1 #15.
- **Telemetry and crash reporting:** opt-in only (P1 #14). Anonymous funnel events (tutorial
  done, first win, tier reached, quit point) are worth having for a small team, but the opt-in
  must be explicit and in the privacy policy.
- **Save robustness:** atomic writes and corrupt-file backup already exist. **Add:** Steam
  Cloud, a save-version field + migration, and a backup rotation (`.bak1..3`).
- **Performance:** the bench shows 100-140 fps on a 1660 Ti Max-Q (`docs/PERFORMANCE.md`); perf
  work is in flight. **Add:** a low-end iGPU target (Intel Iris Xe / Deck at 800p 40 fps),
  shader-compilation stutter check (Godot 4 pipeline caching), and min/recommended specs for
  the store page.
- **Anti-cheat:** none needed for a co-op game. The host-authoritative command checks already
  exist. Leaderboards are the only exposure: submit the **input recording + seed** with each
  score, re-simulate the top N headlessly (the simulation is deterministic) and remove scores
  that don't reproduce. The lock-pick and keypad are client-side (`SECURITY.md`), which is fine.
- **Legal:** a short EULA (Steam's default subscriber agreement is enough at first), privacy
  policy updated for Steam IDs and crash reports, credits/licences screen, trademark search
  on "Take It Back" (common name; check Steam for name clashes before buying the App ID), age
  rating via Steam survey / reuse IARC.
- **Marketing:**
  - Coming Soon page as early as possible.
  - Recut the trailer for Steam: hook in 3 s, show the echo reveal and 4-player chaos.
  - Short GIF clips for social media (the replay system can export them).
  - A demo for Next Fest.
  - A press kit page (presskit() format).
  - A Discord with a playtest role.
  - Outreach to co-op streamers and YouTubers. Steam keys via Keymailer/Lurkit.
  - Daily-challenge clips as recurring content.

---

## 5. Phased plan (one developer, about 6-8 months to 1.0)

| Phase | Weeks | Goal and exit criteria |
|---|---|---|
| **0. Business setup** | 1 | Steamworks account, fee paid, App ID, name/trademark check, repo private or licensed, credits + privacy fixed. |
| **1. Steam spike + transport** | 2-4 | GodotSteam loads in 4.8, `transport/` abstraction, Steam lobby/invite/Join Game + rich presence. net4 still green on ENet; 4 Steam accounts finish a dealt job in sync. Cloud + first 10 achievements. |
| **2. Coming Soon page** | 4-6 | Capsule art set (commission one key art piece), 6+ 1080p screenshots from the 3D upgrade, Steam trailer recut, page submitted 7+ business days early. Discord + press kit live. **Wishlists start counting.** |
| **3. Vertical slice → demo** | 6-12 | District 1 polished (4 heists + 1 theme + 2 guard archetypes), music tracks 1-3, onboarding coach, Deck pass, bundled fonts. Steam Playtest with 30-100 players. Fix the top 10 issues. |
| **4. Next Fest** | next cycle | Public demo, streamer outreach, daily seeded job in the demo for return visits. Target: 7-10k wishlists before launch is a common indie bar *(rule of thumb, unverified)*. |
| **5. Content production** | 12-24 | Districts 2-4, 20+ gadgets, 4-5 guard archetypes, 5-6 themes, modifiers, dailies + leaderboards, 30-40 achievements, localisation into 5 languages, crash reporting. |
| **6. Release candidate** | 24-28 | Content freeze, the full test suite per build, closed beta branch, store page localised, launch discount (10-20 %) set, release date ≥2 weeks after Coming Soon (long met). Submit the build for review a week early. |
| **7. Launch + live ops** | 28+ | Patch in week 1 and 2, first free content update at about +6 weeks, Workshop/editor as the big post-launch beat. |

**Shorter option:** ship **Early Access** after phase 4, with district 1-2 + dailies at $9.99. This
is honest about scope and earns sooner, but the Early Access page must say what is missing and
updates must be steady.
