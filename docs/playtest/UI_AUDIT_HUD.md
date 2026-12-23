# In-heist HUD detail audit

Scope: everything on screen during a heist: the briefing, top bar, compass, objective, feed,
carry chip, prompt, hold bar, lockpick, keypad, device screens, ping wheel and world pings,
tablet, timeline, the "I'm done" vote, rewind, cuffed state, police HUD, mode badges,
world-space labels and ultra-wide. Nothing in the game code was changed. These are findings only.

**How the shots were made.** `tests/playtest/hud_audit_shots.gd` drives real play states
(sim ticks, real levels, dealt jobs per theme) and saves full-resolution PNGs to
`shots/hudaudit/<size>_<name>.png`. `shots/` is git-ignored, so regenerate them with:

```
godot --path . --script res://tests/playtest/hud_audit_shots.gd -- --no-save                 # 1920x1080: core + extras + 4 themes
godot --path . --script res://tests/playtest/hud_audit_shots.gd -- --no-save 1280x720 3440x1440
godot --path . --script res://tests/playtest/hud_audit_shots.gd -- --no-save 1920x1080 only=n  # online pill / modes / hold bar only (n, m or h)
godot --path . --script res://tests/shots_devices.gd -- --no-save relay,tape,fuse,belt,cryptex,scale,twin   # device screens (1600x900)
```

**Notation.**
- Shot names drop the `shots/hudaudit/` prefix. `1080/b01` means `shots/hudaudit/1920x1080_b01_carry_police_feed_fp.png`.
- Crops are `[x0,y0,x1,y1]` in that image's pixels.
- Sizes in fixes are **HUD units**: the canvas is 648 units tall, so 1 unit = 1.667 px at 1080p and 2.22 px at 1440p.
- Contrast is the WCAG ratio, measured on the real scene pixels. The text colour is the
  median of the 3 % most extreme pixels in the crop, and the background is the crop's median.
  Deuteranopia shots use the Machado 2009 matrix.
- Severity:
  - **high**: wrong or colliding information, or text you can't read.
  - **medium**: visibly off, or confusing.
  - **polish**: premium finish.

The shot set: a01 to a03 calm H1 (first and third person); b01 to b13 H4 loop 2 (gold carried,
police called, feed, last 10 s, vote, cuffed, tablet, ping wheel, world pings, long name);
c01 to c04 4 players + 12 echoes on loop 4 (briefing, HUD, rewind); d01 and d02 briefing and
out of loops; e01 to e04 lockpick, keypad prompt, keypad; n01 online seat pill; n02 guided
prompt; m01 and m02 a Daily with Lights Out, Double Patrols and Speedrun; h01 and h02 the
keycard-lift hold bar; t_{bank,museum,casino,docks}_{0..4} a dealt job per theme (briefing,
first person, third person, alarm while carrying, tablet). There are also three consecutive
frames of a02, b02 and b06 for jitter.

---

## 0. Split-screen (2, 3 and 4 players on one screen)

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 0.1 | high | — | **There is no local split-screen.** `split_active()` always returns false, and `_layout_views` gives the one local view the whole window. The 2, 3 and 4-player layouts can't be audited because they don't exist. Local co-op is not possible, though the brief and store copy may imply it. | Decide: (a) state "online co-op only" in the store copy, or (b) build split-screen. For (b), the HUD must lay out per view: top bar, timeline, feed, vote, police edge bars and the tablet all read the global `Hud.W/H` today, not `v.rect`. | game.gd:890 `split_active`, game.gd:1822 `_layout_views`, hud.gd:154 `_draw` (dead divider code at 160–161) | won't fix: online co-op only for now (owner decision); no UI text claims local split-screen |
| 0.2 | medium | — | The per-view overlays already take `v.rect` (prompt, objective, compass, carry chip), but `_draw_top_bar`, `_draw_timeline`, `_draw_feed`, `_draw_vote` and `_draw_police` do not. In a split, they would draw once across the seam. | If split-screen is built: pass a `Rect2` to each, draw a compact top bar per view, and use one shared timeline at the bottom. | hud.gd:298, 476, 512, 426, 997 | won't fix: online co-op only for now (see 0.1) |

## 1. Top bar (job title, loop, crew, echoes, haul, police, time left)

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 1.1 | high | 1080/c02 `[1590,15,1650,110]`; 720/c02 `[960,10,975,65]` | With a long job name, the centre plate is pushed right until it **overlaps the right plate by ~3 units**. `cx0` is clamped below by `title_end + 24` and above by `rp.x - 16 - cw`. When the two limits cross, the lower one wins. | Truncate the title first: `title_max = rp.position.x - 16 - cw - 24 - 22`, then ellipsize with `Gfx.fit_text` (or reduce the display size from 20 to 16). Then clamp with `minf(maxf(...), rp.x - 16 - cw)` so the right plate always wins. | hud.gd:303–309, 363 | fixed |
| 1.2 | high | 1080/b05, b09 `[1630,30,1900,100]` | At 0:10 left the clock is still white. `urgent` starts at `< 300` ticks (5 s), so the last-10-s cue is half as long as players expect. The red pulse lasts only 5 s. | `urgent = remaining < 600`. Add a softer amber stage at `< 1200` (20 s): `tcol = Gfx.GOLD`. | hud.gd:318 | fixed |
| 1.3 | high | 1080/b01 `[1460,20,1560,110]` | **HAUL says $0 while you carry a gold bar.** Only bonus valuables taken out and coins count, so the most important number reads as "you've got nothing". | Show the carried value as a second line or a ghost value: `$0 +$500 carried` (11-unit TEXT_DIM, under the value). Or rename the label "BANKED". | hud.gd:470 `haul`, 321–330 | fixed |
| 1.4 | medium | — (probe) | **Figures are proportional.** In the display font at 22, "1:11" is 21 px wide and "0:00" is 31 px. Clocks, haul, "×12" and the loop number change width as they count. The loop bar's x depends on the loop digit's width (`bar.x = x + vw + 14`), so **the loop bar moves and resizes between loop 1 and loop 2** (a01 vs b01). | Turn on tabular figures in `Gfx.display()`, `heading()` and `bold()`: `v.opentype_features[name_to_tag("tnum")] = 1` (Bahnschrift and Segoe UI Variable both have tnum). Make the loop bar's x fixed: `x + text_w("8/88") + 14`. | gfx.gd:86–95, 61–83; hud.gd:368–375 | fixed |
| 1.5 | medium | 1080/c02 `[1225,40,1370,105]` | The cuffed ring (DANGER, 2 px, grow 2.5) on chip C touches B's done tick, which sits at `r.end - (1,1)` and pokes 4.5 units into the 6-unit gap. | Move the tick inside the chip: `bc = r.end - Vector2(4, 4)`, radius 4.5 → 4.0. Raise `cgap` 6 → 8 when any chip carries a badge. | hud.gd:415–420 | fixed |
| 1.6 | medium | deuteranopia `[1080,20,1460,100]` of c02 | Under deuteranopia, B (orange) and C (green) both turn mustard, and the red cuffed ring on C turns gold and disappears. | Give cuffed a non-hue cue: draw a small cuff glyph (two 3-unit rings) or a diagonal slash over the letter and dim the chip to 0.55. Keep the ring at 2.5 px. | hud.gd:414–415, ui.gd `crew_chip` | fixed |
| 1.7 | medium | 1080/b01 `[1200,15,1800,100]` | During police the right plate is tinted DANGER. But in the alarm scenes (casino, museum, red light) the tint and the red POLICE dot vanish into the red scene: the police dot measured 2.67:1 against the plate in t_casino_3 `[1585,28,1610,50]`. | Back the plate with INK_1 at 0.80 (now 0.62) while tinted, and give the police dot a 1.5-unit white outline. | hud.gd:396–399, 337–338 | fixed |
| 1.8 | medium | 1080/b02 frames | The police dot alternates red and blue every 0.4 s. That's fine, but the POLICE eyebrow also changes colour with it (`pc.lightened`), so the label flickers. | Keep the eyebrow at a steady `Color(0.95,0.45,0.45)`. Flash only the dot. | hud.gd:339 | fixed |
| 1.9 | medium | 1080/c01, c02 | The final loop is not called out anywhere ("4 / 4" looks like any other loop). | When `loop_no == max_loops()`: show a DANGER eyebrow "FINAL LOOP" in place of `PAR n`, and add it to the briefing's loop line. | hud.gd:378–380, 1250 | fixed |
| 1.10 | polish | 1080/b01 `[1990,0,...]` | The time-left meter (2 units) sits 4 units above the plate's bottom edge and crosses the rounded corner at both ends (it starts at `x + 10` while the corner radius is 12). | Inset it to `rp.x + 14` and `width - 28`, at `rp.end.y - 6`. | hud.gd:350 | fixed |
| 1.11 | polish | 1080/b01 | The heist title has a shadow (`shadowed=true`) but the HEIST eyebrow doesn't. Over a bright ceiling (t_museum_1) the eyebrow measured 4.1:1. | Add the same 1-unit shadow to `Ui.eyebrow` when it's drawn over 3D, or extend the top `vfade` alpha 0.34 → 0.45. | hud.gd:302, 308 | fixed |
| 1.12 | polish | 1080/a01 | "PAR 2" is gold and every other eyebrow is TEXT_DIM, so PAR reads as a heading and LOOP reads as secondary. | Make PAR TEXT_DIM and the par tick on the bar gold, or keep it gold at 0.75. | hud.gd:380 | fixed |
| 1.13 | polish | 1080/c02 | The ECHOES eyebrow is GHOST_TINT and the others are TEXT_DIM, so the plate has three eyebrow colours (dim, gold, cyan). | Use TEXT_DIM for all eyebrows. Keep the colour only on the glyph and the value. | hud.gd:390 | fixed |
| 1.14 | polish | 1080/b01 | The "/ 6" after the loop number is the display font at 16 against a 22 number, and its baseline matches, so it looks set in italics. | Use `Gfx.heading()` at 15, TEXT_DIM 0.8. | hud.gd:372 | fixed |
| 1.15 | polish | 1080/b05 | The urgent glow pulses with `sin(t*8)`, but the slow layer redraws at 20 Hz, so the pulse steps visibly. | Move the glow into the fast layer, or use `Ui.light` with a time-free alpha. | hud.gd:345–346 | fixed |

## 2. Compass

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 2.1 | high | 1080/b01 `[740,118,870,140]` | The intercardinals (NE, SE…) are 9 units at 0.5 alpha with a distance fade. They measured **1.95:1** (b01) and 1.79:1 (docks). The edge letter "N" measured 1.48:1. | Minor letters at 10 units, alpha 0.75, floor the fade at 0.45: `a = (0.45 + 0.55*(1-|rel|/span))*ka`. | hud.gd:633–636 | fixed |
| 2.2 | medium | 1080/t_museum_1 `[700,100,1220,150]` | The backing is only a 0.42 horizontal fade. Over beige or lit walls the strip has no plate. | Draw a 22-unit rounded plate (INK_1 0.55, radius 11) under the hfade. | hud.gd:624–626 | fixed |
| 2.3 | medium | 1080/b01 | Gold "N" next to white letters reads as "objective", because gold is the objective colour everywhere else (the objective diamond is drawn on the same strip). | Make N white with a 2-unit underline tick, and keep gold for the objective diamond only. | hud.gd:636 | fixed |
| 2.4 | polish | 1080/a01 | The compass fades out 1.5 s after you stop, and the objective text under it stays. The pair looks unbalanced when only the objective is left. | Fade the "find the …" text with the compass to 0.6, or keep the compass at 0.35 when idle. | hud.gd:616 | fixed |
| 2.5 | polish | n01 | Online, the compass moves down to y=100 and the objective to y=134. They now share a band with the "Waiting for…" pill (y=140, see 9.2). | Use one constant `TOP_STACK_Y` shared by the compass, objective and wait pill. | hud.gd:621, 960, 450 | fixed |

## 3. Objective text and marker

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 3.1 | high | dev_7_fusemap `[720,138,880,162]` (1600x900); 1080/t_museum_1 `[870,168,1050,194]` | "FIND THE VAULT" is gold 12-unit text with no plate. It measured **1.72:1** on H3 wallpaper, 2.09:1 (dev_6), 2.38:1 (museum) and 2.60:1 (docks). | Put it on a pill: `Gfx.pill(..., Color(Ui.INK_1, 0.7), col, 8)` at 12 units. AA needs ≥ 4.5:1, and gold on INK_1 is 9.6:1. | hud.gd:960–963 | fixed |
| 3.2 | high | a02 frames: 797 px change between frames in `[887,173,1035,186]` | Its alpha pulses 0.40–0.90 (`0.65 + 0.25*sin(t*2.4)`), so it flickers across frames and half the time it's below AA even on dark walls. | Make it steady at 0.95. If attention is needed, pulse a 4-unit dot before the text instead. | hud.gd:961 | fixed |
| 3.3 | medium | all | The labels are ALL CAPS sentences: "FIND THE VAULT", "EXIT (with loot)" (mixed case in one label), and the tablet adds "NEXT: FIND THE VAULT". | Use sentence case for the floating label ("Find the vault", "Exit with the loot"). The tablet badge can stay caps as an eyebrow, but uppercase "(WITH LOOT)" there too. | game.gd:2239–2251 | fixed |
| 3.4 | medium | — | The marker label "LOOT  12m" uses proportional digits (see 1.4) and is centred, so it shuffles every metre. | Use tabular figures, or left-align the distance at a fixed offset from the diamond. | hud.gd:986–988 | fixed |
| 3.5 | medium | 1080/h01 `[860,150,1060,200]` | In first person a nearby character (the guard's hat) covers the text. It's drawn under no world-occlusion rule, but it has no plate, so the 3D reads through it. | Same plate as 3.1. | hud.gd:962 | fixed |
| 3.6 | polish | — | The off-screen arrow tip is 7 units long, and the edge rect inset is `grow(-40)`, `+50` top and `-140` bottom. At ultra-wide the clamp lets the marker sit 40 units from the far edges, well outside a comfortable glance. | Clamp to a 16:9 safe box centred on the view (see 18.2). | hud.gd:966–979 | fixed |

## 4. Feed chips

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 4.1 | high | — (code) | **With 4 live events, the newest is dropped.** `feed` is newest-first (`push_front`), but the draw takes `live.slice(size-3)`, which is the 3 *oldest*. | `for e in live.slice(0, 3):` (newest on top), or reverse the list and draw newest at the bottom. | hud.gd:519, game.gd:1249 | fixed |
| 4.2 | high | 1080/n01 `[40,60,330,140]` | Online, the "PLAYER A" seat pill (`(82,72)`, 24 units tall) **overlaps the first feed chip** (y 76–100). | Drop the pill (the crew chip already shows you), or move the feed to `y = 104` when `net.active`, the same as the mode-chip rule. | hud.gd:865, 513 | fixed |
| 4.3 | medium | 1080/b01 `[30,105,420,230]` | A new chip appears at the top and all older chips jump down 32 units instantly (only the new chip eases in). | Glide each chip's y: `Ui.glide(["feed", e.time], target_y, 18.0)`. | hud.gd:519–530 | fixed |
| 4.4 | medium | 1080/b01 | "ALARM! A set off the alarm. Police on the way!" has an all-caps word and two exclamation marks. Other lines are plain. | Write "Alarm: A set off the alarm. Police are on the way." Keep the red dot as the cue. | level.gd:787, 860, 1087; game.gd:1243 | fixed |
| 4.5 | polish | 1080/b01 | Feed text is TEXT at 12 units with 22 units left and 12 right. The colour hfade is 120 units wide on every chip, so short chips are fully tinted and long ones only on the left. | Make the fade `minf(w*0.5, 90)`. Make the padding 12 left of the dot and 14 right. | hud.gd:524–529 | fixed |
| 4.6 | polish | — | Chips last 4 s with no way to see older events. During police, 3 lines can scroll out before you read them. | 5 s for DANGER lines, and the tablet lists the last 8 events. | hud.gd:517 | won't fix: an event log is a new feature; DANGER lines now stay 5 s |

## 5. Carry chip

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 5.1 | medium | 1080/b01 `[30,935,440,1005]` | "F Throw" is plain text, while the vote pill and controls bar use keycaps. | Use `Ui.key_hint(ci, p, key, "Throw", 12)`. | hud.gd:913–927 | fixed |
| 5.2 | medium | 1080/b01 | The item name is shown as "GOLD BAR": a 14-unit heading in all caps, which is not an eyebrow. | Use sentence case "Gold bar" in `Gfx.heading()` at 15, and put a 10-unit "CARRYING" eyebrow above it. | hud.gd:912 | fixed |
| 5.3 | medium | 1080/b01 | The chip doesn't show the value (`$500`). Together with HAUL $0 (1.3), the player never sees what they hold is worth. | Add "$500" right-aligned on the name line, GOLD, tabular. | hud.gd:916–927 | fixed |
| 5.4 | polish | t_*_3alarm_carry | The weight colour rule (`wt > 0.7` gold, else orange) shows a light diamond as gold and a gold bar as orange. The colour means "heavy", but it reads as the item's colour. | Use one accent (GOLD), and show the weight as a 3-pip meter. | hud.gd:911 | fixed |

## 6. Interaction prompt and hold bar

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 6.1 | high | 1080/h01 `[880,600,1060,650]` ×3 | The hold prompt puts the word "hold" **inside the keycap** ("E hold"). The cap is too wide for the 96-unit pill and pokes ~3 units below the pill's bottom edge. | Keep the keycap to the key only, and draw a hold glyph (a 6-unit ring arc) or the label "Hold" after it. Pill width = `key_w + 8 + icon 20 + 18`. | hud.gd:682, 693–699 | fixed |
| 6.2 | medium | 1080/e03 `[900,585,1020,645]` ×4 | The keycap sits ~2.5 units below the pill's centre (cap 88–228 vs pill 45–235 in the zoom). The icon is centred correctly. | Use `Ui.hint_baseline(pr.get_center().y)` for the keycap baseline, not `pr.y + 20`. | hud.gd:697 | fixed |
| 6.3 | medium | 1080/b01, e03 | By default the prompt is icon-only ("E ↓", "E ⠿"). The arrow for drop and the 9 dots for keypad are not obvious to a first-time player, so Guided labels should be on for loop 1. | Show the verb for the first 3 uses of each icon kind per save, then icon-only. Or turn on `guided_labels` by default in the first heist. | hud.gd:683–699 | fixed |
| 6.4 | medium | 1080/e03 | The prompt is fixed at the screen centre +30 units, so it **covers the bottom row of the keypad** it refers to. In third person (h02) it covers your own character. | Project `info.pos` to the screen and place the pill 24 units under the target's screen point, clamped to within 140 units of the centre. Or in third person, offset +60. | hud.gd:656–699 (`c` from 874) | fixed |
| 6.5 | medium | 1080/b11 `[900,600,1020,650]` | The prompt still draws under the ping wheel (it's in the slow layer, which ignores `ping_wheel`), and shows through the WAIT wedge. | Add `or game.ping_wheel` to the early return. | hud.gd:658 | fixed |
| 6.6 | medium | 1080/e01 | The loop-1 controls bar says "E Use (hold)" while the lockpick needs E *taps*. The bar stays up under the lockpick and keypad overlays. | Hide the controls bar while `lockpick != null or keypad_open or tablet_up or ping_wheel`. | hud.gd:876–882 | fixed |
| 6.7 | polish | 1080/e03 zoom | The pill's 1-px border at 0.1 alpha breaks into dashes on the rounded ends (stepping in the arc). | Use `Ui.box` with `anti_aliasing = true` and a border of 1.25 units, or draw the border with a style box (as the carry chip does). | hud.gd:689, 695 | fixed |
| 6.8 | polish | 1080/h01 | The hold bar is 5 units tall, 5 under the pill, GOOD green. It's a bar, not a ring, so it doesn't match the brief's hold rings or the lockpick and gadget meters (3 units). | Either a 2.5-unit ring round the keycap (radius 13) or a 3-unit bar. Pick one and use it for every hold. | hud.gd:703–710 | fixed |
| 6.9 | polish | dev_12_scale | The prompt "E ◉" floats over empty floor, 3 m in front of the scale it refers to (same cause as 6.4). | Same as 6.4. | hud.gd:874 | fixed |
| 6.10 | polish | — | The "1 / 2" co-op need pill uses `Gfx.rrect` and a pulsing gold border. The prompt above it uses `Ui.rrect`, a different corner rendering. | Use `Ui.rrect` for both, radius 12. | hud.gd:677 | fixed |

## 7. Lockpick overlay

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 7.1 | high | 1080/e01 `[640,690,1280,715]` | The footer reads "E / click In the sweet spot": a capital "In" after the key, and the keys are plain text. | Use `Ui.hint_row` with `[[pick, "Press in the sweet spot"], ["ESC", "Give up"]]`, plus a TEXT_DIM note "A miss drops a pin". | hud.gd:1056–1059 | fixed |
| 7.2 | medium | 1080/e01 `[640,618,1280,645]` | The blind badge is an all-caps sentence, "CRACKING BLIND · THE PICK GLOWS IN THE SWEET SPOT", in red at 10 units. It measured 4.08:1 (below AA for small text). | Make the eyebrow "CRACKING BLIND" a badge, followed by a sentence-case line "The pick glows in the sweet spot" (12, TEXT_DIM). Badge text at DANGER.lightened(0.25). | hud.gd:1049–1052 | fixed |
| 7.3 | medium | e01 vs e02 | Setting `blind=false` doesn't show the zone. The game recomputes `blind` from the spotter each frame, so the sighted state only appears with a real spotter, and the panel gives no hint *how* to get it. | Badge text when blind: "Cracking blind · A crewmate at the terminal shows the sweet spot". | hud.gd:1050–1052 | won't fix: blind is game logic (spotter rule), not drawing |
| 7.4 | polish | 1080/e01 | The pin row is offset `mid + 60` and vertically 30–76, while the title block is 32–60. The pins aren't optically centred in the space right of the title. | Centre the pins between `o.x + 200` and `o.x + 432`, and align their centre with the title's cap-height midpoint (y ≈ o.y + 47). | hud.gd:1020–1023 | fixed |
| 7.5 | polish | — | The shake is a pure sine at 80 rad/s × 6 units, so at 60 fps it aliases to a stutter. | Use a decaying random offset: `shake * 6 * Vector2(randf_range(-1,1), 0)` with `lp.shake` decaying at 8 per second. | hud.gd:1012 | fixed |

## 8. Keypad overlay

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 8.1 | medium | 1080/e04 `[770,660,1150,760]` | The bottom-right key is empty (C, 0, —), so the 3×4 grid looks broken. | Put a "⌫" key there and make C clear all, or centre 0 and move C to the left. | hud.gd:837–846 | fixed |
| 8.2 | medium | 1080/e04 `[790,380,1130,410]` | "WRONG CODES ●●" with grey dots doesn't say whether the dots are tries left or tries used. | "TRIES LEFT" with the dots filled for the tries remaining (GOOD), turning DANGER as they're used. | hud.gd:831–836 | fixed |
| 8.3 | medium | 1080/e04 | Three hint rows are stacked: the keypad footer, the loop-1 controls bar and the vote pill (y 820–1000). | See 6.6: hide the controls bar while the keypad is open. Hide the vote pill too. | hud.gd:876, 426 | fixed |
| 8.4 | polish | 1080/e04 | The last-typed key stays gold until the next one. After typing 4 digits and a wrong code, the gold key suggests a selection. | Fade the highlight over 0.35 s from the keystroke time. | hud.gd:842–845 | fixed |
| 8.5 | polish | 1080/e04 | The keys are light grey plates (0.95 → 0.78) on a dark UI. Next to everything else they are the brightest thing on screen and glare in dark themes. | Use 0.78 → 0.62 with dark-ink digits at 0.08, or dark keys with light digits to match the Ui keycap. | hud.gd:844 | fixed |
| 8.6 | polish | 1080/e04 | The footer says "BACKSPACE Clear" but the pad's own key says "C". | Label the key "CLR", or the hint "Backspace: delete". | hud.gd:837, 848 | fixed |

## 9. "I'm done" vote and online wait

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 9.1 | medium | 1080/a01 | "ENTER I'm done" appears twice in loop 1: on the vote pill and in the controls bar 40 units below it. | Drop "I'm done" from `control_keys()` (the pill is the affordance). | hud.gd:888–892 | fixed |
| 9.2 | high | 1080/n01 `[840,150,1100,200]` | Online, the "Waiting for the host..." pill (W/2, y=140) **covers the objective text** (y=134). | Put the wait pill under the top bar's right plate (`W-16-pw`, y=72), or move it to y=168. | hud.gd:450, 960 | fixed |
| 9.3 | medium | 1080/b09 | A cuffed player sees "0 of 1 done · ENTER I'm done", but cuffed players are not voters (`voters()` skips them unless all are cuffed). The pill offers an action that does nothing. | When the local actor is cuffed and not a voter: show "1 of 2 done" without the key, or "Your crew decides". | hud.gd:426–446, game.gd:1189 | fixed |
| 9.4 | polish | 1080/a01 | "0 of 2 done" is shown before anyone voted. It's noise for the first 30 s. | Show only the key hint until the first vote, then the count. | hud.gd:432 | fixed |
| 9.5 | polish | 1080/b08 | When both are done the pill only turns its border green. There's no "Ending loop…" moment. | When `vote_passed()`, fill the pill GOOD at 0.15 and show "Ending loop…". | hud.gd:442 | fixed |

## 10. Cuffed and spectate

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 10.1 | medium | 1080/b09 `[530,330,1390,440]` | The body line has the hint "ENTER  I'm done" glued onto it with three spaces, as plain text. The keys should be keycaps. Long bindings can overflow the 520-unit card. | Line 1: "A crewmate or an echo can free you". Line 2: `Ui.hint_row([[use, "Free (crewmate)"], [done, "I'm done"]])`. Card height 64 → 84. | hud.gd:866–873 | fixed |
| 10.2 | medium | 1080/b09 | The cuffed card sits at `c.y - 124`, over the middle of the view, and stays for the whole cuff. There's no spectate or free-look state and no indicator of who is coming to free you. | Shrink it after 2 s to a 36-unit strip at y=150. Show the nearest crewmate's distance ("B · 6 m"). | hud.gd:866–873 | fixed |
| 10.3 | polish | 1080/b09 | The world "HELP" label over a cuffed actor is ALL CAPS at 40 px, while "!" is 80 px. In first person you never see your own, but crewmates' are fine. | Keep it, but give it a red pill backing (outline 10 → 14) so it reads over bright floors. | heist3d.gd:2684–2688 | fixed |

## 11. Police and alarm

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 11.1 | medium | 1080/b01 `[0,70,1920,115]` | The police edge bars start at y=42 units, which is inside the top bar plates (10–60), so the red and blue strips tint the bottom of the plates. | Start them at y=64. | hud.gd:1003–1006 | fixed |
| 11.2 | medium | t_casino_3 | The red/blue strobe at 0.8 s lasts the whole police countdown. Colour-blind players see only a brightness pulse, and it's distracting for ~60 s. | Strobe for 3 s after the call, then hold a steady red at 0.05. Calm-FX already removes the strobe. | hud.gd:1001 | fixed |
| 11.3 | medium | t_*_3alarm | In alarm the 3D is bathed red, and DANGER UI (police dot, feed dot, urgent clock) loses contrast against it. The police dot in the top bar measured 2.67:1 in t_casino_3. The feed dot is fine at 4.7:1 because it sits on its chip. | Give the DANGER elements in the HUD a 1-unit light outline, or use `Gfx.DANGER.lightened(0.2)` while `level.alarm`. | hud.gd:337, 528 | fixed |
| 11.4 | polish | — | "BEING WATCHED" / "DETECTED" are 11-unit bold caps at the crosshair with no plate. | Put them on a pill (INK_1 0.6), and use sentence case "Being watched". | hud.gd:945 | fixed |

## 12. Ping wheel and world pings

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 12.1 | high | deuteranopia of b11 `[760,330,1160,790]` | Under deuteranopia, all three wedges (GOOD green, DANGER red, GOLD) become the same olive. Only the glyphs differ, and those are "v", "!" and "II". | Give each wedge a distinct lightness (Go 0.55, Danger 0.35, Wait 0.75 L*) and draw real icons (a down-chevron, a warning triangle, a pause bar) at 18 units. | hud.gd:787–801 | fixed |
| 12.2 | high | 1080/b12 `[0,0,760,200]` | The world ping labels ("WAIT  A") are fixed-size, no-depth billboards. They land on the HUD title (`[230,90,380,140]`), and one is **clipped off the top edge** (y=0). | Project in the HUD and clamp label y to ≥ 80 units (under the top bar). Or hide a ping's label when its screen point is within 72 units of the top. | heist3d.gd:2991–2992, 509–521 | partly fixed: labels hide within 4 m of the camera and read "Go here · Player A"; depth-sorted labels left as is |
| 12.3 | medium | 1080/b12 | The world says "GO  A" but the wheel says "GO HERE". "WAIT  A" has a double space. | Use one list `Actor.PING_NAMES`: "Go here", "Danger", "Wait", and the format `"%s · %s"`. | heist3d.gd:2991, hud.gd:787 | fixed |
| 12.4 | medium | 1080/b12 `[0,500,1300,1080]` | A ping within ~2 m sweeps its pulsing ring (scale up to 1.5×) under the camera, so a glowing white band crosses the lower third of the screen and covers the carry chip and timeline. The ping column passes through the centre top-bar plate. | Fade the ring and column when the ping is within 3 m of the camera: `alpha = smoothstep(1.5, 3.5, dist)`. | heist3d.gd:2961–2998 | fixed |
| 12.5 | medium | 1080/b11 `[820,740,1100,770]` | "Let go to ping · Centre cancels" is 11-unit, 0.7 alpha text with no plate. It measured 2.07:1 over the ping ring. | Put it on a pill INK_1 0.7, 12 units, TEXT 0.85. | hud.gd:804 | fixed |
| 12.6 | polish | 1080/b12 | The ping rings are visibly faceted (low-segment torus). | Raise the torus ring segments to 48. | heist3d.gd:2970 `Cute.torus(0.9, 1.0)` | fixed |
| 12.7 | polish | 1080/b11 | The labels are ALL CAPS ("GO HERE", "DANGER", "WAIT") at 12 units bold, short enough to be eyebrows but in a non-caps font. | Use `Gfx.caps()` at 11, or sentence case in bold. | hud.gd:801 | fixed |

## 13. Tablet (map, legend, echo labels)

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 13.1 | high | 1080/b10 `[100,950,1700,1080]` | **The timeline shows through under the tablet**: the "TIMELINE" label and bar poke out below the bezel, clipped mid-word. | Skip `_draw_timeline` when `tablet_up` (as the feed already does), or draw a full-screen 0.5 scrim *including* y > frame.end. | hud.gd:184, 550 | fixed |
| 13.2 | high | 1080/b10 legend `[290,975,900,1000]` vs map | The "Unscouted" legend dot is (0.30,0.32,0.40) slate, but unscouted area renders near-black (0.015). The swatch matches nothing on the map. | Use `Color(0.04,0.045,0.06)` with a 1-unit TEXT_DIM ring, or render unscouted as a slate hatch. | hud.gd:583 | fixed |
| 13.3 | medium | 1080/b10 | The legend is missing guards and their cones, cameras, exits, the crew and echo paths. "Your echoes' marks" is gold but echo markers are in seat colours. | Add the legend items: guard cone (DANGER), camera, exit (GOOD), "You" (seat colour), echo path (dashed). Wrap to a second row when wider than the frame. | hud.gd:583–586 | fixed |
| 13.4 | medium | 1080/b10 zoom `[290,180,900,620]` | The echo labels "A1" and "B1" and the "EXIT" caption on the map are ~6 units (~10 px at 1080p), and aliased. | Draw the labels in the HUD layer (projected from map coordinates) at 10 units bold with a 2-unit dark outline, not in the minimap viewport. | level.gd / fog.gd minimap labels (rebuild_paths names, heist3d.gd:3008) | won't fix: tablet map label size is part of the minimap renderer (gameplay agent) |
| 13.5 | medium | 1080/b10 `[1380,975,1630,1000]` | "Release TAB to put it away" is 0.45 alpha, measured 3.23:1. TAB is plain text. | Key hint `[TAB, "Put away"]` at 12, TEXT_DIM 0.9. | hud.gd:595–597 | fixed |
| 13.6 | medium | 1080/b10 `[380,130,900,150]` | The header "The Harbour Exchange · Scouted map (kept between loops)" is 0.55 alpha, measured 4.34:1, and repeats the job title already in the top bar. | Drop the job name. Show "Scouted map · Kept between loops" at TEXT_DIM 0.9. | hud.gd:560–561 | fixed |
| 13.7 | polish | 1080/b10 | Fog edges are hard stair-steps (tile-sized squares). | Soften with a 0.5-tile blur on the fog mask in the minimap shader, or a 1-tile alpha ramp. | fog.gd | won't fix: fog-edge blur is renderer work, out of UI scope |
| 13.8 | polish | — | The intel names mix case in source ("layout", "Guard routes", "cameras", "tip") before `to_upper`. That's harmless now, but it breaks if the upper-casing is removed. | Use sentence case "Layout", "Guard routes", "Cameras", "Tip". | hud.gd:589 | fixed |
| 13.9 | polish | 3440/b10 | At 21:9 the tablet is height-bound (frame ≈ 54 % of the width), leaving ~800 px of black on each side. | Let the area grow to 1.3× the 16:9 width if the map aspect allows. | hud.gd:544–546 | fixed |

## 14. Timeline

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 14.1 | medium | 1080/b01 `[150,1032,268,1058]` | The "TIMELINE" eyebrow over the bright marble floor measured **2.16:1**. The bottom fade is only 0.4. | Put the label inside the bar's backing plate, or raise the vfade to 0.55. | hud.gd:479–480 | fixed |
| 14.2 | medium | 1080/a01 | Each echo row gets `bar.h / rows` units, so with 12 echoes each row is 0.83 units: invisible. | Cap the rows at 4 (one per seat, the latest echo bright and older ones at 0.4), or grow the bar to 4 units per row up to 24. | hud.gd:486–498 | fixed |
| 14.3 | polish | — | The ticks every 5 s have no labels, and the bar doesn't say how long the loop is. | Label the start and end ("0:00" / "1:04") at 9 units under the ends. | hud.gd:483–485 | fixed |
| 14.4 | polish | 1080/d01 | During the briefing on loop 1 the timeline is an empty bar with a playhead at 0. | Hide it in the briefing until there's a recording, or show "No echoes yet" at 11 units. | hud.gd:476 | fixed |

## 15. Briefing (map overview, crew, intel, loadout, modes, echo edit)

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 15.1 | high | 1080/d01 `[60,130,760,180]`; 3440/d01 | **A long heist title overflows the card.** The size steps down to 20 and then stops, so the text runs ~35 units past the card's right edge. | Below 22, wrap to 2 lines (and move everything down 24), or ellipsize at `r.size.x - 56`. | hud.gd:1242–1246 | fixed |
| 15.2 | high | 1080/c01 `[80,835,660,880]` | With 4 players, the "Echoes 12" count chip wraps onto a second row and **overlaps the START LOOP button** by ~5 units (the chip is at end-103…-79, the button top at end-84). | Put the Echoes chip right-aligned on the "THIS LOOP'S CREW" eyebrow line (`r.end.x - 28 - chip_w`, y = eyebrow y - 12), so it never wraps. | hud.gd:1296–1300 | fixed |
| 15.3 | medium | 1080/c01 | With 3+ players every name is just "Player", repeated 4 times. | Show the letter only, or the online seat name. Offline: "Seat A". | hud.gd:1290 | fixed |
| 15.4 | medium | 1080/d01 | The goal "Get the $ LOOT out through an EXIT" has a stray `$`, all-caps words and "an EXIT". The modes version says "the green EXIT". | "Get the loot out through an exit" (with an exit glyph), from the level def. | level defs `goal` (levels.gd / levelgen.gd), hud.gd:1256 | fixed |
| 15.5 | medium | 1080/d01 `[700,180,1900,640]` | The map overview frames a huge flat fog plane with the one scouted room in the far corner. On loop 1 the overview is ~95 % empty hatch, and the MASTERY panel covers its top-right. | Frame the overhead on the scouted bounds plus a 3-tile margin. Use a `_briefing_xform` that fits the scouted AABB into the free area between x=440 and W-400. | game.gd:1852 `_overhead_xform`, 1863 `_briefing_xform` | won't fix: the overview camera framing lives in game.gd / heist3d (not draw code) |
| 15.6 | medium | 1080/c01 `[790,210,950,270]` | Echo stacks on the map show "A●B●3 C●B●3": labels drawn on top of each other where echoes stand together. | Use the same merge rule as the world tags (`TAG_MERGE`), so you get one label "A×3 B×3 C×3 D×3". | heist3d.gd:2721–2760 (path/briefing labels) | won't fix: echo stacks on the overview map are renderer work |
| 15.7 | medium | c04 / d02 | The rewind and out-of-loops overhead shows the **whole building unfogged**, while the briefing hides unscouted rooms. Either the fog leaks or the briefing hides too much. | Apply the fog to the rewind and failed-card overheads too. | heist3d.gd fog (`_fogables`), game.gd:1333 | won't fix: overview fog lives in heist3d (not draw code) |
| 15.8 | polish | 1080/d01 | The right panels (mastery, loadout) end at W-28, while the top bar's right plate ends at W-16: a 12-unit misalignment on the right edge. | Use one `EDGE := 20.0` for the top-bar plates and the briefing panels. | hud.gd:326, modes_hud.gd:65, gear_hud.gd:116 | fixed |
| 15.9 | polish | 1080/d01 | The best-stars row (5.5-unit stars at 0.3 alpha) top-right of the card is nearly invisible when the stars are empty. | Use 7-unit stars with a 1-unit TEXT_DIM outline for empty ones. | hud.gd:1240 | fixed |
| 15.10 | polish | 1080/m01 | In the modes panel, the "NEW EVERY DAY" eyebrow and "First clear pays a bonus" (12 bold, accent) share one line. Two emphases fight. | Move "First clear pays a bonus" under the title as 11-unit TEXT_DIM. | modes_hud.gd:107–110 | won't fix: left as is (low impact) |
| 15.11 | polish | 1080/m01 | The solo intel leaves a ~180-unit empty gap between the intel and the crew section. | Anchor the crew section after the intel (`y = max(y + 24, crew_top_min)`). | hud.gd:1264, 1282 | fixed |
| 15.12 | polish | — (code) | The echo-trim editor sits at `W/2 - 160`, 2 units right of the briefing card (card ends at 414). At 21:9 it floats far from the card. | `x = r_card.end.x + 16`. Width `min(600, W - x - 24)`. | gear_hud.gd:229 | fixed |
| 15.13 | polish | 1080/d01 | The loadout "HEAT" pips are 5 × 2-unit grey bars, unreadable at 0 heat. | Use 6×4-unit pips with a TEXT_DIM outline, and the number after them. | gear_hud.gd:98–104 | fixed |

## 16. Mode HUD badges (modes_hud.gd)

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 16.1 | medium | 1080/m02 `[30,120,800,160]` | The modifier glyphs are round letters ("L", "2", "$") with no tooltip or legend in play. | Show each modifier's name for the first 6 s of a loop (pill: icon + name), then shrink to the icon. | modes_hud.gd:31–33 | fixed |
| 16.2 | medium | 1080/m02 | The speedrun badge "RUN 0:03 / 5:44" uses proportional digits (1.4), so the badge width changes every second and its centre shifts. | Use tabular figures, and fix the badge width from "88:88 / 88:88". | modes_hud.gd:38–41 | fixed |
| 16.3 | polish | 1080/m02 | The mode chip row (y=80) sits 30 units under the title baseline (50) but only 24 above the feed (104), so the spacing is uneven. | y=78, and the feed at 106 (S4 + S2 rhythm). | modes_hud.gd:26, hud.gd:513 | fixed |

## 17. World-space labels (tags, signs, device screens)

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 17.1 | high | 1080/h01 `[760,0,1160,110]` | Guard bark lines ("Quiet night.") are no-depth, fixed-size billboards, so they **draw through the top bar** when a guard stands close. | Hide barks whose screen point is in the top 72 units, or render them in the HUD layer, clamped below the bar. | heist3d.gd:2495, 509–521 | partly fixed: guard barks hide within 2.2 m of the camera |
| 17.2 | medium | 1080/c02 `[900,320,1000,350]` | The echo tags ("B ×3") are 0.0011 fixed-size bold with outline 10. That's fine on dark walls, but the outline alpha is 0.8 × fade, so on beige (H3) the tag drops to ~3:1 as it fades. | Keep the outline alpha at 0.9 regardless of fade, and fade only the fill. | heist3d.gd:2755–2759 | fixed |
| 17.3 | medium | dev_6_tape_hack | The tape-hack screen's "58%" is gold text on a gold screen, ~1.5:1, ~8 px at 1600 wide. | Dark text (0.08) on the gold screen, pixel_size 0.0028 → 0.0036. | devices3d.gd:331 | fixed |
| 17.4 | polish | — | Label scales are inconsistent: pixel_size 0.0016 (signs) … 0.006 (wing signs). The same kind of sign reads at different sizes. | Three tiers: 0.0022 small, 0.0035 sign, 0.006 landmark. | heist3d.gd:1021, 1080, 3244–3595 | won't fix: 3D label scales are per-prop art choices |
| 17.5 | polish | 1080/a01 `[600,640,1300,720]` | Your own blue seat ring is visible at the bottom of the screen in first person, pulsing (it's the 2000-px frame-to-frame change in `[614,1004,1304,1079]`) behind the timeline. | Hide the local actor's floor ring in first person, or lower it under the near plane. | heist3d.gd (actor ring for `viewer`) | won't fix: own seat ring is a gameplay readability cue |
| 17.6 | polish | t_*_3alarm (diamond) | The carried gem in first person blooms into a white disc ~300 px wide that washes out the bottom-centre HUD. | Clamp the held item's emission to 1.5 in first person. | game.gd:2191 `_update_held_view` / gem material | won't fix: gem bloom is a material/post issue, not UI |

## 18. Global type, safe area, misc

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 18.1 | high | — | All UI fonts are **SystemFont** (Segoe UI Variable, Bahnschrift). On Steam Deck and Linux these don't exist, so the fallback is Roboto Condensed, Arial or Godot's default. Every measured width above changes and text overflows. | Bundle OFL fonts (for example Inter + Barlow Condensed) under `assets/fonts` and log them in ASSETS.md. Keep SystemFont only as a fallback. | gfx.gd:46–101 | fixed |
| 18.2 | medium | 3440/b01 | At 21:9, the corner HUD (title, feed, carry chip, vote, haul) sits at the far edges, ~1720 px from the centre. The timeline stays 960 units wide in the middle. | Add a "HUD width: 16:9 / full" setting, with 16:9 the default above 1.9 aspect. Corner elements anchor to a centred 16:9 box. | game.gd:1822 (`Hud.W`), hud.gd corner anchors | won't fix: a HUD-width setting is a new feature; corners stay in the safe area |
| 18.3 | medium | 1080/b01 | Key glyphs are inconsistent: keycaps in the vote pill, controls bar and keypad footer, but plain text in the carry chip, cuffed card, lockpick footer and tablet hint. | Route every key mention through `Ui.key_hint` / `hint_row`. | hud.gd:872, 913, 1058, 595 | fixed |
| 18.4 | medium | all | Caps rule breaches beyond eyebrows: objective labels, carry name, ping wheel labels, "BEING WATCHED", the blind badge sentence, "ALARM!" and the goal "$ LOOT … EXIT". | Sentence case for all of them (see each row). | see 3.3, 5.2, 7.2, 11.4, 12.7, 4.4, 15.4 | fixed |
| 18.5 | polish | 1080/c04 | During rewind the top bar keeps the stale POLICE 0:15 and TIME LEFT 1:04. | During REWIND, swap the right plate to a "REWINDING" eyebrow with the progress meter, or dim it to 0.4. | hud.gd:317–351 | fixed |
| 18.6 | polish | 1080/c04 | The rewind subtitle is fine (9.4:1), but the 1-px scanlines at 0.08 run under the text. | Skip scanlines within ±60 units of the centre band. | hud.gd:1191–1193 | fixed |
| 18.7 | polish | — | The "GO" banner's sub-line "%d live + %d echoes" is upper-cased into an eyebrow ("2 LIVE + 2 ECHOES"), so the "+" reads as an operator. | Write "2 live · 2 echoes". | hud.gd:1184–1185 | fixed |

## 19. Gadget HUD (gadget agent)

These are noted only. Another agent owns this area.

| # | Sev | Shot / crop | Flaw | Fix | Code | Status |
|---|---|---|---|---|---|---|
| 19.1 | medium | — (code) | The gadget slots sit at `H - 142`, stacked over the carry chip (H-88). With the carry chip *and* the controls bar up, the left column holds three plates within 100 units. | Gadget agent: put the gadgets in a row right of the carry chip at the same baseline, or hide them while the controls bar is up. | gear_hud.gd:295 | fixed |
| 19.2 | polish | — | The slot counter "×%d" is a 13-unit heading with proportional digits (1.4). | Gadget agent: tabular figures. | gear_hud.gd:314 | fixed |
| 19.3 | polish | — | The walk-away warning pill at `H - 96` is a 60-character sentence, centred across the controls bar zone. | Gadget agent: 2 lines, max 420 units wide. | gear_hud.gd:63–66 | fixed |

---

### Counts per element

| Element | high | medium | polish | total |
|---|---|---|---|---|
| 0 Split-screen | 1 | 1 | 0 | 2 |
| 1 Top bar | 3 | 6 | 6 | 15 |
| 2 Compass | 1 | 2 | 2 | 5 |
| 3 Objective | 2 | 3 | 1 | 6 |
| 4 Feed | 2 | 2 | 2 | 6 |
| 5 Carry chip | 0 | 3 | 1 | 4 |
| 6 Prompt / hold | 1 | 5 | 4 | 10 |
| 7 Lockpick | 1 | 2 | 2 | 5 |
| 8 Keypad | 0 | 3 | 3 | 6 |
| 9 Vote / wait | 1 | 2 | 2 | 5 |
| 10 Cuffed | 0 | 2 | 1 | 3 |
| 11 Police / alarm | 0 | 3 | 1 | 4 |
| 12 Ping wheel / pings | 2 | 3 | 2 | 7 |
| 13 Tablet | 2 | 4 | 3 | 9 |
| 14 Timeline | 0 | 2 | 2 | 4 |
| 15 Briefing | 2 | 5 | 6 | 13 |
| 16 Mode badges | 0 | 2 | 1 | 3 |
| 17 World labels | 1 | 2 | 3 | 6 |
| 18 Global | 1 | 3 | 3 | 7 |
| 19 Gadget HUD (gadget agent) | 0 | 1 | 2 | 3 |
| **Total** | **20** | **56** | **47** | **123** |
