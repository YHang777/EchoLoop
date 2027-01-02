# Take It Back: first-time player UX review

A walkthrough of the real game (not `bot_driven`). It used a fresh profile and default settings at 1920x1080, from launch through the intro, the title, the four training heists (loops, echoes, busts, retries, wins, receipts), the hideout's nine tabs and Settings. It covers what a new player sees in roughly their first 2 hours, compressed. Key presses were sent as real input events. Movement inside loops used the reference bot plans through `input_override`, with the camera following the bot.

- Walkthrough script: `tests/playtest/ftue_shots.gd`. Run it on a GPU with `godot --path . --script res://tests/playtest/ftue_shots.gd -- --no-save [intro title hideout0 h1 h2 h3 h4 hideout settings]`. Full-size shots go to `shots/ftue/`, which git ignores.
- Colour-blind check: `tests/playtest/cvd_sim.py`, which applies the Machado 2009 deutan and protan matrices in linear RGB.
- The screenshots cited below are committed (scaled to 1280 px) in `docs/playtest/shots/`. Shots 22 to 24 come from the existing `tests/playtest/ux_shots.gd` (`ghosts hud tags`).

Limitations: the bot plans did not win Heist 1 or Heist 3 under real-time play, so the won and payout screens are from Heists 2 and 4. The fail cards are a forced laser spot on Heist 1. A bot walking at the Heist 3 night guard's start cell was never spotted, and I could not tell why. Heist 3's fail is a forced spot as well.

---

## Time to first play

- Launch → story intro (about 40 s; hold Esc to skip, and a hint appears on any key) → title.
- Title → playing: **2 presses** (ENTER on SOLO opens the briefing, ENTER starts loop 1). It took 6.9 s from title to briefing. Solo is the default highlighted item, and its hint is "Team up with your own echoes". Good.
- **There is no tutorial and no in-context teaching.** The game teaches with:
  - a 9-key controls bar during loop 1;
  - a 2-line footer on the briefing;
  - riddle-style "Intel" paragraphs.

  There is no "walk here", "hold E on the scanner" or "now end the loop to make an echo" step.

---

## Top 20 UX issues (ranked by severity)

| # | Sev | Screenshot | What's wrong | Fix | Effort |
|---|-----|-----------|--------------|-----|--------|
| 1 | Critical | `02_h1_briefing_loop1.jpg`, `03_h1_loop1_go_controls_bar.jpg` | **No onboarding for the core mechanic.** Heist 1 drops you in with 40 s on the clock and four riddles ("mirrors don't hold themselves", "wants both of their hands at once. Bring yourself."). The echo idea is explained once, in small grey text under the crew list. Nothing tells you that loop 1 is *meant* to be a helper run. | Make Heist 1 a guided first run with 3 to 4 scripted beats. Loop 1: "Stand on the plate / hold the mirror until the timer runs out". Rewind: "That was you. Your echo will do it again". Loop 2: "Now walk through the door your echo is holding". Put the beats on the HUD at the moment they matter, not in the briefing. | L |
| 2 | Critical | `08_h1_loop1_5s_idle` (`shots/ftue`), `06_h1_briefing_loop2_echo.jpg` | **An idle or wasted loop is silently banked as an echo.** I stood still for the whole of loop 1, and it became Echo 1 of 6 loops without a word. A new player burns loops without understanding why the loop counter moved. | Show "This loop did nothing useful. Undo it? (Backspace)" when an echo recorded no interactions. Also make the loop-end rewind say "Loop 1 saved as Echo A1". | S |
| 3 | High | `03_h1_loop1_go_controls_bar.jpg`, `20_h3_find_the_vault_over_vent.jpg` | **The objective has no direction.** "FIND THE VAULT" has no arrow and no compass marker until the vault is seen. In every training heist it also sits right above a ceiling vent prop, so it reads as "the vault is in the vent". | Give a soft direction (a compass wedge or "Vault: east wing") until the vault is scouted, at least in training. Move the label below the compass, or nudge spawn yaw off the vent. | S |
| 4 | High | `05_h1_spotted_card.jpg` | **The fail card doesn't say what to try next.** "Player A was caught by a laser at 0:04. Stay out of the light, or move while it looks away." A laser doesn't "look away", and the card does not point at the laser. The same generic advice appears for every cause. | Write per-cause advice (a laser: "Lasers switch off with their breaker / a held keycard"). Show a freeze-frame arrow at the culprit, and a "Show me on the map" key that opens the tablet at the spot. | M |
| 5 | High | `01_title_first_launch.jpg`, `14_hideout_opens_on_jobs_fresh.jpg` | **Meta overload on first launch.** Title: Fund $500, Rank 1, Heat and five difficulty cards ("×1.6", "Crew 2-3", "Hand-built") before any play. The hideout opens on **Jobs** (Daily / Weekly / Crime Spree / 8 modifiers) with all 9 tabs visible at Rank 1. | Hide Hideout, Heat and the difficulty cards until Training 1 is cleared ("Training first" lock with a reason). Unlock tabs progressively: Contracts, then Armory after T2, then Workshop / Intel after T4, and so on. Open the hideout on Contracts for new profiles. | M |
| 6 | High | `10_h2_payout.jpg`, `11_hideout_after_h2_rank_mismatch.jpg` | **Rep numbers disagree.** The receipt says "Rank up! Crew Rank 3 · 327 / 450 to rank 4". The hideout one screen later says "Rank 3 · 447 / 450 rep" (the +100 first clear seems to land outside the receipt's bar). | Fold the First-clear rep into the receipt's bar and total, or animate it as a second fill. | S |
| 7 | High | `13_h4_payout_rank5.jpg`, `18_echo_lab_locked_overlay.jpg` | **Unlock pacing is too fast and unexplained.** Two training clears took me from Rank 1 to Rank 5. Each receipt shouts "Rank up!" but never says *what* unlocked. Echo Lab opens, and Legend is one rank away, before the player has met a guard. | Rescale the rep curve for training (aim for about Rank 2 after T4). Add an "Unlocked: Echo Lab · Tranq Dart · Sticky Cam" line to the receipt, with a NEW badge on the tab. | M |
| 8 | High | `09_h2_won_card_bleeds_through_receipt.jpg` | **The win moment is stepped on.** The receipt slides over the "Heist complete" card within 1 s. The card's stars and "Escaped in loop 3 · par 3" bleed through the receipt behind the Rep row, and the net figure keeps counting ($1,831 → $1,877). | Hold the win card (stars, time) for about 2 s, or until a key press, then show the receipt as a separate step. Draw the receipt opaque. | S |
| 9 | Medium | `10_h2_payout.jpg` | **The receipt is an accountant's spreadsheet.** It shows take, gross × contract, 4 bonuses, fence cut, a 70/30 split, rep, heat and first clear. New terms all at once: *gross, contract ×1.15, fence cut, crew fund, personal cut, heat*. | For the first 3 receipts, show a collapsed view ("You earned $1,877 · Crew +$1,314 · You +$563") with "Details (Tab)". Add a one-line tooltip per term the first time it appears. | M |
| 10 | Medium | `07_h1_feed_A_and_As_echo.jpg`, `24_hud_carry_police_feed.jpg` | **Player letters read as English articles.** The feed says "ALARM! A set off the alarm." and "Two palms, one print: A and A's echo opened the scanner lock". In ALL-CAPS feed lines it reads as broken grammar. | Use "Player A" / "Echo A1", or the crew's names, in all feed and fail text. Bold or colour-chip the tag. | S |
| 11 | Medium | `03_h1_loop1_go_controls_bar.jpg` | **The controls bar shows 9 bindings at once**, including Ping wheel, Throw / shove and Camera, on a heist that needs Move + Use. "ENTER: I'm done" ends the loop on the key players press to confirm menus, and Enter is also how they just started the loop. | Show only what the heist needs (Move, Sprint, Use, Tablet). Add the rest as contextual prompts the first time each matters. Make "I'm done" a hold (0.5 s) or confirm it the first time. | S |
| 12 | Medium | `02_h1_briefing_loop1.jpg`, `12_h4_briefing_under_load_curtain.jpg` | **The briefing map is mostly an empty hatched slab.** The unscouted level is a huge blue-striped plane, with the scouted room pushed to a corner. On Heist 4, "Casing the joint..." is still fading *over* the briefing. | Frame the camera on the scouted area plus the known exit. Draw unscouted space as subtle darkness, not a loud stripe. Let the curtain finish before the briefing panel animates in. | S |
| 13 | Medium | `02_h1_briefing_loop1.jpg` | **Mastery and loadout panels on the very first briefing.** "Ghost / Clean hands / Clean sweep", "No echo-tech slotted", "Heat ▢▢▢▢▢", "Par 3". Four jargon terms before the first step. | Hide Mastery, Heat and Echo-tech on training briefings until the heist is first cleared. Explain "Par 3" in plain words: "Par: win in 3 loops". | S |
| 14 | Medium | `15_intel_guard_schedule_no_guards.jpg` | **You can buy useless intel.** Intel sells a "Guard Schedule $150" and "Camera Feed" for Training 1, which has no guards. That spends 30% of a new player's $500 for nothing. | Grey out intel that does not apply ("No guards on this job"). Hide Intel for training. | S |
| 15 | Medium | `17_workshop_upgrades_for_locked_gadgets.jpg`, `16_armory_wall_of_locks.jpg` | **The Workshop sells Mk II upgrades for gadgets the Armory still locks** (Sticky Cam, Speed Skates and Sticky Goo upgrades at $350-400, while the gadgets need Rank 2/3). The Armory is a 4×5 wall where 13 of 20 tiles are padlocks, which reads as "grind". | Hide upgrades for gadgets you can't buy yet. In the Armory, show only the unlocked items plus the *next* 2 unlocks ("Rank 2: Tranq Dart, Sticky Cam"). | S |
| 16 | Medium | `22_tablet_loop1_unscouted.jpg` | **The tablet is nearly useless on loop 1.** It is a black rectangle with one room. "Unscouted" has a grey legend dot on black. The "NEXT: FIND THE VAULT" pill has no direction either (same root as #3). | On the first loop, show room outlines (doors, no devices) or the Blueprint silhouette greyed out. Put the objective on the tablet as a "?" zone. | M |
| 17 | Medium | `23_tp_camera_inside_echo.jpg` | **The third-person camera goes inside translucent echoes.** Giant see-through egg shells fill half the screen. Overlapping tags ("B2 A3", "B1 A2") are hard to parse. | Fade or dither echoes closer than about 1.2 m to the camera to around 15%. Stack tags vertically instead of gluing them. | S |
| 18 | Medium | `04_h1_rewind_text_over_map.jpg` | **The Rewind subtitle is unreadable.** "Your runs become echoes that join the crew" is thin grey text over the bright checkered floor. | Back it with a dark pill or a scrim. This is also the right moment for #2's "Loop 1 saved as Echo A1". | S |
| 19 | Low | `08_blank_terminal_screen.jpg`, `25_h2_casing_the_joint_black.jpg` | **Screens that look cheap.** The security terminal up close is a flat pastel-blue rectangle (no UI or scanlines). The load screen is plain black with one gold line. | Give the terminal screen a fake UI texture or a CRT shader. Add a crew-silhouette or tip card to the loading screen ("Tip: echoes can't react"). | S |
| 20 | Low | `01_title_first_launch.jpg`, `14_hideout_opens_on_jobs_fresh.jpg` | **Copy and capitalisation drift.** The menu items, tabs ("CONTRACTS", "JOBS & HIDEOUT", "DIRECT IP") and feed alerts ("ALARM!") are ALL-CAPS at body size, which breaks the "ALL-CAPS only for small eyebrows" rule. Heist names are caps too. The same idea appears as "Hand-built" (title) and "Built by hand" / "Hand-made heist 1 of 4" (hideout). "Two-man rule" is gendered for an egg crew. "Ghost" means four things (echoes, the Ghost mastery, the Ghost Job bonus, the Ghost modifier, and the Ghost Veil gadget), while the game itself calls replays "echoes". | Use sentence case for menu, tab and feed text, and keep caps for eyebrows. Pick one of "Hand-built" / "Built by hand". Use "two-person rule". Rename the Ghost bonus and mastery to "Unseen" and keep "ghost" out of the echo vocabulary. Move "Direct IP" under Play online. | S |

Smaller notes:
- The title highlight lags. Two items glow at once right after moving: SOLO keeps its bar while Jobs & Hideout highlights.
- "BACKSPACE Undo" on the briefing doesn't say what it undoes ("Undo last loop").
- Fence on a fresh profile is a giant empty panel ("Nothing to sell yet"), and its footer prompt "ENTER Pay the Cleaner" shows even at Heat 0. *(`19_fence_empty.jpg`)*
- On the H2 / H4 receipts, Ghost Job (+25%) is paid even though the police were dispatched (POLICE 0:06 in the HUD). Players will read "ghost" as "no alarm" and call it a bug.
- Pressing ENTER on the receipt goes "To the hideout", where the selected contract is Training 1 again, not the next unplayed training heist.

---

## HUD and readability

- **Guard states:** the gold vs red-orange cone and the "Being watched / Detected" chips are clear. The cone colours are distinguishable under deutan and protan because they differ in lightness. Good.
- **Echoes:** blue-white translucent shells with tags (A1, B2) read well at mid range. Up close they are a mess (#17). There is no per-echo "what it will do next" hint; the dotted path on the briefing map is the only plan view.
- **Timeline bar:** labelled "TIMELINE" with tiny tick marks and echo-action pips. Nothing explains it, and the pips are about 3 px tall at 1080p. Add a hover or tablet legend ("blue ticks = an echo uses something here").
- **Top bar:** "LOOP 1/6 · PAR 3 · CREW A · ECHOES ×2". Par sits *on* the loop progress bar as a white tick, which is clever but unlabelled the first time. A new player won't know that 6 is the hard cap.
- **Information overload vs missing info:** too much is shown at the meta level (title, briefing, receipt) and too little in the 3D view (no direction, no device highlights). Hold-E prompts appear only at very close range. Add a soft highlight on interactables within about 3 m during training.

## Colour-blind check (`tests/playtest/cvd_sim.py`)

| Screen | Finding |
|---|---|
| Contracts minimap (`cvd_contracts_loot_vs_exit.jpg`) | **Loot (gold) and Exit (green) squares become identical yellow** under deutan and protan. The legend relies on colour only. Use shapes ($ / arrow) on the map cells. |
| Briefing objective (`02_h1_briefing_loop1.jpg`) | The text says "through the **green** EXIT", so the copy itself relies on colour. Say "through the EXIT (↗)". |
| Payout (`cvd_payout.jpg`) | Green bonuses and the red fence cut both become olive. This is readable thanks to the +/− signs, so it is fine, but the "PAID" green stamp turns grey. |
| Difficulty cards | Easy green vs Hard orange collapse, but the chevrons (1/2/3) and text carry the tier. OK. |
| Tablet legend | "Your echoes' marks" (yellow) vs "Ping" (red) are close under protan. Give pings a ring shape. |
| Guard cones | Gold calm vs red alert remain distinct (lightness). OK. |

A colour-blind palette option exists (Settings › Gameplay) but is off by default, and nothing mentions it at first launch.

## Controls and feel

- First person is the default ("Start in third person" is off). That's fine, but V (switch camera) is mentioned only in the controls bar. Many players of a cute co-op game will expect third person, so ask on first launch.
- Default FOV is 100 (range 70 to 110). Head bob and camera shake are on by default, and each has a toggle. Good.
- The first-person mittens plus a big bright belly arc at the bottom centre take about 10% of the screen. The belly arc reads like a UI glitch (`03_h1_loop1_go_controls_bar.jpg`).
- Hold / toggle: Sprint and Tablet have both modes. **Use (hold E)** has no toggle option, and the lock-pick, wheel and palm scanner all need sustained holds.
- Gamepad: the glyph option exists (Auto / Xbox / PlayStation) and binds are remappable. I didn't test a pad. "I'm done" on RB is easy to hit by accident.

## Accessibility gap list (Steam)

| Item | Status |
|---|---|
| Subtitles / captions for in-game audio (guard barks, alarm, police siren, echo cues, radio) | **Missing.** Only "Intro captions" exist. Add closed captions for gameplay sound cues ("[Footsteps approaching, left]", "[Alarm]"). |
| Text size | **Missing.** "HUD size" only *shrinks* (75 to 100%). Add a UI / text scale of 100 to 150%, which matters for the dense receipt and hideout panels on the Steam Deck. |
| Remapping | Present (keyboard + pad, 3 slots). Good. |
| Hold vs toggle | Partial: sprint and tablet only. Add Use / hold interactions and the ping wheel. |
| Screen shake toggle | Present (Camera shake). |
| Head bob toggle | Present. |
| Flashing / photosensitivity | A "Reduce flashing" option exists but is **off by default**, and **there is no photosensitivity warning** at first launch, although police and alarm lights strobe. Add the standard warning screen, and offer the toggle there. |
| Colour-blind palette | Present (off by default). Also fix the colour-only legends above. |
| Slower timer / assist | **Missing.** Add an assist option (loop time +50%, slower guards, a wider lock-pick sweet spot) that is flagged on the receipt or excluded from leaderboards. |
| Aim / throw assist | Missing (throwing keys and decoys has no arc preview that I saw). |
| Mono audio / visual cue for off-screen threats | Missing. Add a directional "noise" indicator. |
| Gamepad-only menus | Supported (Q/E and LB/RB tabs). |

## Steam page readiness: what a reviewer screenshots to mock

- The huge empty hatched briefing plane with a postage-stamp room in the corner (`02_h1_briefing_loop1.jpg`).
- A 3D view filled by a giant translucent egg (`23_tp_camera_inside_echo.jpg`).
- The receipt with 15 line items for a $1,000 bag (`10_h2_payout.jpg`).
- "ALARM! A set off the alarm." (`24_hud_carry_police_feed.jpg`).
- The Armory's wall of padlocks (`16_armory_wall_of_locks.jpg`).

### Likely negative reviews
1. "Cute, but I spent my first 20 minutes not knowing what I was supposed to do. The 'intel' is riddles and the game never tells you your loop was wasted."
2. "Why does a game about four egg buddies need a fence cut, heat, crew fund, personal cut, rep AND mastery on the first receipt? I'm here to rob a bank, not do taxes."
3. "'Find the vault' with no arrow, on a 40-second timer. Every loop I just wandered until the timer ran out."
4. "Rank 5 after two tutorial heists, and nothing told me what I unlocked. The progression feels like it was tuned by a slot machine."
5. "No subtitles for guard sounds, text can only get *smaller*, and the alarm strobe is on by default. Accessibility is half done."

### Likely positive reviews
1. "The moment your past self holds the door for you is pure magic. It's the best co-op 'aha' since Portal 2."
2. "Gorgeous cosy-noir look. The striped egg crew in beanies is adorable, and the levels look like a toy heist movie."
3. "The rewind and echo replay is clever and readable: you watch every echo do its thing and plan around it."
4. "Lots of settings (FSR, remapping, head bob / shake toggles, colour-blind palette) and it runs well."
5. "Daily job, weekly heist and crime spree give it legs once you get it. My friends and I keep coming back."
