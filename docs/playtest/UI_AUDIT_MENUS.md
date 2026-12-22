# UI detail audit: menus, online flow, settings, modals, curtain, intro end card

Scope: the intro end card, the title screen and its menu, Play online (`scripts/online_rooms.gd`), the Direct IP invite card and
How to play online guide (`scripts/online_help.gd`), the crew lobby and join-by-IP screen, the pause menu, every Settings page
(`scripts/settings_ui.gd`), key binding and remap, confirm dialogs, toasts and errors, the load curtain and the deal wait.
The hideout and the in-heist HUD are covered by other audits.

**How the shots were made.** `tests/playtest/menu_audit_shots.gd` shoots every state at 1920x1080 and the core screens at 1280x720,
2560x1440 and 3440x1440. That's 84 states at 1080p, 13 core screens at each other size, and keyboard and gamepad prompt variants.
`tests/playtest/menu_hover_probe.gd` checks the mouse hover hit-tests.
`shots/` is gitignored, so regenerate the shots before using the crop references:

```
godot --path . --script res://tests/playtest/menu_audit_shots.gd -- --no-save              # 1080p full + 3 sizes core
godot --path . --script res://tests/playtest/menu_audit_shots.gd -- --no-save 1920x1080    # one size only
godot --path . --script res://tests/playtest/menu_hover_probe.gd -- --no-save
```

Shot names: `shots/ma_<state>_<W>x<H>.png`. Crop boxes are `x,y,w,h` in screen pixels of the named shot.

**Design spaces.** The HUD layer (title, lobby, join-by-IP, pause, confirm) is drawn in a 1280x720 design, so it is scaled ×1.5 at 1080p.
Settings and Play online use a 1152x648 design, scaled ×1.667. Fixes below are in **design px** (the numbers in code) unless marked
"screen px". Contrast values were computed from the screenshot pixels: the 10th-percentile pixel of a crop is the background and the
99.5th-percentile pixel is the text.

Severity: **high** = visible to every player or wrong or broken; **medium** = clearly inconsistent or hurts legibility; **polish** = a
small craft detail.

---

## 0. Cross-cutting (design system)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| X1 | high | ma_t0_title (100,330,700,380) vs ma_o0_menu (590,230,300,70) vs ma_p0_pause | Header case is mixed across screens. The title menu, PAUSED, CREW LOBBY, JOIN A FRIEND and confirm titles are ALL CAPS display type. Play online, Host a room, Join with code, Direct IP and How to play online are sentence case in the same display font. Both styles appear one click apart. | Pick one. The UI-text rule says sentence case, with ALL CAPS only for small eyebrows, so switch every `Ui.display` title and title-menu label to sentence case. If the brand wants caps, keep caps only for the wordmark and the 64 px+ display size. | hud.gd `_draw_pause` L255, `_draw_confirm` L284, `_draw_lobby` L1071/1095, `_draw_lobby_seats` L1114, `TITLE_ITEMS` L32; settings_ui.gd `_draw_revert` L923; game.gd `ask_confirm` callers L1667/1676/1695 |
| X2 | medium | ma_t0_title (100,1010,500,50) vs ma_o0_menu (700,1010,520,50) | The two design spaces give different keycap and footer sizes. At 1080p a footer keycap is 32 px tall on the title, pause and lobby, and 35 px in Settings and Play online. Body text is 21 px vs 21.7 px, and eyebrows are 16.5 px vs 18.3 px. | Draw the HUD modals and the settings or online menus with one design height. Either keep_centered the HUD at 648, or scale `Ui.footer` keycaps by `720/648` in the HUD so a keycap is 35 screen px everywhere. | hud.gd (W,H = 1280x720), settings_ui.gd L10, online_rooms.gd L15 |
| X3 | medium | ma_t0_title (100,750,300,40), ma_s0_graphics (50,155,760,45) | Keycaps placed beside a label sit low. The "A / D" cap after CHOOSE THE JOB has its centre 5 screen px below the eyebrow's centre. The Q and E tab caps sit 4–5 screen px below the tab labels. The H cap on the Hideout chip sits 4 px below HIDEOUT. | `Ui.keycap` puts its top at `baseline - size*0.92 - 1`, which centres it on the cap height of its own size. When the neighbour is larger, centre it on the neighbour instead: `Ui.tabs` should pass `y - 3` for the 11 px cap beside the 15 px tab label, the title should use `cy - 12 - 2`, and gear_hud should use `y 27 → 24`. Better: add `Ui.keycap_centered(ci, centre_y, ...)`. | ui.gd `keycap` L446, `tabs` L526; hud.gd `_draw_title` L1500; gear_hud.gd `_draw_title_chip` L78 |
| X4 | medium | ma_p0_pause (560,560,800,40), ma_o2_host_ready (520,880,880,40) | Many modals show a "lip": a second dark slab 8–12 screen px tall under every `Ui.panel` and `Ui.card`. The shadow is offset down with too little blur, so it reads as a double bottom edge, not a soft shadow. | In `Ui.panel` and `Ui.card`, change the shadow offset from (0, 6) to (0, 4), raise the blur by at least 1.5× and cut the alpha by about 30 %. | ui.gd `panel`, `card`, `shadow` |
| X5 | medium | ma_o1_menu_locked_toast (560,920,800,70), ma_o2b_host_copied (600,880,700,80) | The toast is centred `12` design px below the panel's bottom edge with a half-height of 19, so it overlaps the panel border by 7 px (12 screen px). | In online_rooms, use `panel_rect().end.y + 19 + Ui.S3` (= +31). | online_rooms.gd `_draw` L394 |
| X6 | high | ma_s9c_toast_bad (1100,740,560,60) | Toasts in Settings are drawn *under* the list. The binding keycap "2" shows through the toast text, which reads "Pick up. S2apped". | Draw the toast from an overlay child added after the list, or from `_draw` of a top `CanvasItem` (z_index 10). Also move it out of the list: centre it at `(W/2, 592 - 24)` so it sits above the footer rule. | settings_ui.gd `_draw_footer` L913 |
| X7 | medium | — | The ellipsis glyph is mixed. "Connecting to Epic…" and "Joining room K7Q-M2X…" use `…`, but "CASING THE JOINT...", "PRESS..." and "BUTTON..." use ASCII dots, and the deal wait animates 1–3 ASCII dots. | Use `…` everywhere. For animated dots see W2. | load_curtain.gd L50/L86/L124; settings_ui.gd L690 |
| X8 | medium | ma_t0_title (470,900,600,40) vs ma_s2_controls_end | The multiply sign is mixed: "×1.0" on the job cards, but "1.00x", "1.0x", "1600x900", "1920x1080" and "Smoke Charge x2" elsewhere. | Use `×` for multipliers and resolutions: `"%.2f×"`, `"%d×%d"`. | settings.gd L241/L244/L338/L344/L379/L631; settings_ui.gd L809/L810/L818/L819; progression walk_away_note |
| X9 | high | ma_t0_title, ma_p0_pause, ma_c0_confirm, ma_l0_lobby_host, ma_g0_help | There is no mouse support on the title menu, job cards, pause menu, confirm dialog, crew lobby or online guide. Only Settings and Play online handle `InputEventMouseMotion` / `MouseButton`. Steam PC players will click on these screens first. | Copy the `_hits` pattern from online_rooms.gd (L263) into hud.gd: record each row's Rect2 in `_draw_title`, `_draw_pause`, `_draw_confirm` and `_draw_lobby_seats`. Hover sets `menu_sel` / `pause_sel`, and a click activates. In the confirm dialog, make the footer keycaps clickable buttons. | hud.gd, game.gd `_pause_input` L1636, `_confirm_input` L1703 |
| X10 | polish | ma_hover_settings, ma_hover_online | Hover and keyboard focus are the same state. Hovering moves focus, with no separate hover tint and no pointer-cursor change. | Keep focus on hover (that's fine), but set `mouse_default_cursor_shape = CURSOR_POINTING_HAND` while a hit rect is under the cursor. | settings_ui.gd L176, online_rooms.gd L267 |
| X11 | medium | ma_l0b_lobby_host_pad, ma_s2_controls_pad, ma_t7_title_pad | Gamepad glyphs mix two systems. Face buttons are round coloured icons (A, B, X, Y), but the D-pad, bumpers, sticks and View/Menu are text keycaps ("D-PAD ↑↓", "RB", "L-STICK", "VIEW"). The ↑↓ arrows come from a fallback font and are narrower than ←→. | Add drawn glyphs for the D-pad (a cross with the active arm lit), LB/RB/LT/RT (rounded rectangles with the letters), the sticks (a ring) and View/Menu, all through `Ui.pad_button`. Until then, draw the arrows as vectors (`Ui.chevron`) and not as text. | ui.gd `keycap` / `pad_button` L423–L462; settings.gd `code_label` |
| X12 | polish | ma_o0_menu (590,205,200,25), ma_s0_graphics (50,40,200,25) | The eyebrow "ECHO LOOP" above "Play online" and "SETTINGS" is the brand name, which adds no information. | Use the section: "ONLINE" on the Play online menu (Host, Join and Direct then keep "PLAY ONLINE") and "MENU" or "OPTIONS" in Settings. Or drop the eyebrow and move the title up 12 px. | online_rooms.gd `_draw` L378; settings_ui.gd `_draw_header` L466 |

## 1. Intro end card and skip hint (`scripts/cinematic.gd`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| I1 | high | ma_i1_end_card (480,440,960,160) vs ma_t0_title (100,80,520,120) | The end-card wordmark uses `Gfx.heading()`, a wide rounded sans. The title screen's wordmark uses `Gfx.display()`, a condensed caps face. The brand changes typeface between the last frame of the film and the first frame of the menu. | Use `Gfx.display()` at 120 px (same 0.86 width ratio as the title's 86 px) and keep the cyan echo copies. | cinematic.gd `_draw_title` L2352 |
| I2 | medium | ma_i1_end_card (840,640,240,36) | "S E C O N D    R U N" is tracked with literal spaces. The gaps are uneven: a 1-space gap between letters and a 4-space gap between words. The bold font is also used, where other eyebrows use the caps face. The meaning of "Second run" is unclear, since it isn't explained anywhere. | Use `Ui.eyebrow` (`Gfx.caps()`, 14 px) with the text "SECOND RUN". Better, use a tagline that pays off the film, like "EVERY LOOP, ONE MORE OF YOU", or drop it. | cinematic.gd L2363 |
| I3 | polish | ma_i1_end_card (0,0,1920,140) | The letterbox bars (#020305) are still visible as bands against the end card's #030407 fill. | On the title shot, fade the bars to the card colour, or draw the card fill under the bars at the same colour. | cinematic.gd `_draw_ui` L2187 |
| I4 | polish | ma_i1_end_card (700,600,520,12) | The amber rule is 300 design px under a wordmark about 600 px wide. It's centred, but sits 52 px below the centre, so it's 18 px from the cap baseline. | Set the rule to `0.5 × wordmark width`, at `c.y + 46`. | cinematic.gd L2360 |
| I5 | medium | ma_i0_intro_skip (1300,930,620,150) | The skip hint only appears after a key is pressed. First-time viewers can't see that the film is skippable. The hint is plain bold text, "HOLD  ESC  TO SKIP", with double spaces and no keycap. | Show the hint at 60 % alpha for the first 3 s. Draw it with `Ui.key_hint(…, "ESC", "Hold to skip")`, and with the pad's B glyph when a pad is connected. | cinematic.gd `_draw_skip` L2366–L2378 |

## 2. Title screen (`hud.gd _draw_title`, `gear_hud.gd _draw_title_chip`, `online_help.gd _draw_title_hint`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| T1 | high | ma_t3_title (60,490,1000,70), ma_t2_title | On Play online and Direct IP, the "F1 Guide" hint is drawn at x = 506, past the row's 440 px highlight, which ends at 490. It floats over the bright 3D map. On Direct IP the 270 px description almost touches it: 24 screen px gap. | Move the hint inside the row, right-aligned at `row.end.x - 12 - key_hint_w`, and clip the description to `row.size.x - 168 - hint_w - 16`. | online_help.gd `_draw_title_hint` L441–L444; hud.gd L1495 |
| T2 | medium | ma_t0_title (350,335,470,40) | The selected row's description runs from x 168 to 438 (design) over the 3D map. The left hfade is `min(W*0.62, 820)` wide but most opaque only near x = 0, so the map's bright checker shows behind the text. (The measured 8.4:1 contrast comes from a dark spot; over a white tile it drops below 3:1.) | Raise the hfade alpha at x = 500 design: draw a second `Ui.hfade(Rect2(0,0,560,H), INK_0 0.6)`, or put a 0.55-alpha INK_1 plate behind the selected row (`Ui.row_select` with a fill). | hud.gd `_draw_title` L1461 |
| T3 | medium | ma_t0_title (100,330,300,380) | The title menu labels are ALL CAPS 17 px heading type ("JOBS & HIDEOUT"). The sentence-case rule allows caps only for small eyebrows. See X1. | "Solo", "Jobs & hideout", "Play online", "Direct IP", "Settings", "Story", "Quit", at 18 px. | hud.gd `TITLE_ITEMS` L32 |
| T4 | medium | ma_t0_title (1360,30,540,140) | The Hideout chip has a 22 design px right and top margin, while the page's left margin is L = 64 and the wordmark baseline is at 116. The chip hugs the corner and doesn't align with anything. | Set `r = Rect2(W - 64 - 308, 40, 308, 74)`: the same 64 px margin as the left, with the top aligned to the wordmark cap height. On ultrawide, use the 16:9 safe column. | gear_hud.gd `_draw_title_chip` L73 |
| T5 | high | ma_t10_quit_confirm (1360,30,540,140) | The Hideout chip is drawn on a layer above the modal scrim, so it stays full brightness over the Quit confirm (and over Play online and Settings opening). | Skip `_draw_title_chip` while `game.confirm` is non-empty or `game.settings_open` is set, or draw it under the scrim. | gear_hud.gd `_draw_title_chip` caller |
| T6 | medium | ma_t0_title (1730,118,100,22) | The empty heat pips measure 1.27:1 against the chip. The HEAT value is unreadable at 0. | Draw empty pips with a 1 px `LINE_HI` outline (rgba 255,255,255,0.16) on `INK_3`, aiming for at least 3:1 for UI graphics. | ui.gd `heat_pips` |
| T7 | medium | ma_t0_title (475,905,70,30) | The empty stars on the job cards measure 1.42:1, so they read as smudges. | Draw empty stars as 1.2 px outlines at TEXT_DIM 0.45 (about 3:1). | ui.gd `stars` |
| T8 | polish | ma_t0_title (100,790,700,170) | The selected card is lifted 7 screen px, so its eyebrow, title and meta row sit off the shared baselines of the four other cards. Its eyebrow is at 823 vs 830. The lift is fine, but the unselected cards also drop 1 px of their title size because the selected card adds a border. | Keep the lift and animate it (it glides already). Make sure `Ui.card` returns the same inner rect for selected and unselected (border inset 1 px both). | hud.gd `_job_card` L1432 |
| T9 | polish | ma_t0_title (1490,800,330,150) | The locked Legend card dims the title to 0.55 but leaves the tier emblem at 0.15 white and the card body at full. The meta "Crew Rank 6" is 11 px, while the other cards' meta is 12 px, with a baseline of 80 vs 79. | Use 12 px and baseline 79 for the lock row. Draw the lock at `x+5, y+75` like the stars. Write it "Crew rank 6" (sentence case). | hud.gd `_job_card` L1446–L1448 |
| T10 | polish | ma_t0_title (100,800,330,150) | The training card's eyebrow reads "TRAINING · HEIST 1" while the other cards read "EASY", "NORMAL"… The tag has two parts and its emblem slot is empty, so the card looks unbalanced. | "TRAINING" as the eyebrow, with "Heist 1 of 3" in the meta row next to the stars, or a small "1" badge in the emblem slot. | hud.gd `_job_card` L1435 |
| T11 | medium | ma_t8_title_msg (880,1040,380,40) | `title_msg` ("You left the online game.") is a red DANGER badge in tracked ALL CAPS with a trailing period, floating at x = W/2+120 on the footer line. It's aligned with nothing, and red is wrong for a neutral notice. | Show it as `Ui.toast` (TEXT_DIM or GOLD icon, sentence case, no period), centred at `(W/2, 622 - 40)`, fading after 4 s. | hud.gd `_draw_title` L1514 |
| T12 | polish | ma_t0_title (190,210,660,35) | The tagline "A co-op heist where every loop, your past selves join the crew" has a dangling comma, so the grammar is off. | "A co-op heist where, every loop, your past selves join the crew", or "A co-op heist where your past selves join the crew". | hud.gd `_draw_title` L1478 |
| T13 | polish | ma_t0_title (100,1010,500,50) | The footer verb "ENTER Go" is vague. | "ENTER Play" (or "Start"). | hud.gd L1510 |
| T14 | polish | ma_t1_title, ma_t3_title | The descriptions overlap in meaning. Play online is "Host or join a crew with a room code" and Direct IP is "LAN and advanced: host or join by IP address". Inside Play online, Direct IP appears again, as "Direct IP (advanced)". | Keep Direct IP in one place only: either remove it from the title menu (it's one level down) or remove it from the Play online page. | hud.gd `TITLE_ITEMS` L33; online_rooms.gd `_items` L100 |
| T15 | polish | ma_t7_title_pad (90,1005,700,60) | On a pad the footer shows "D-PAD ↑↓ Menu" and "D-PAD ←→ Job". The arrow pair ↑↓ renders narrower than ←→, so the two keycaps differ in width by 6 px. | See X11. | settings.gd `menu_glyph` |
| T16 | polish | ma_t0_title_3440x1440 | On 21:9 the menu, job row and footer stay in the left 16:9 column while the Hideout chip moves to the far right edge, 1160 px away from everything else. | Anchor the chip to the 16:9 safe column (`(W - DESIGN.x)/2 + DESIGN.x - 64 - 308`), or keep it far right but match the 64 px margin. | gear_hud.gd L73 |

## 3. Confirm dialogs (`hud.gd _draw_confirm`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| C1 | high | ma_c1_confirm_long (575,380,770,340) | The panel has a fixed height of 200. A three-line body (online leave with walk-away note) runs to y 597, within 4 screen px of the footer rule at 614. | Size the panel to its content: `h = 96 + body_h + 20 + 48`, with `body_h = font.get_multiline_string_size(body, …, 400, 13).y`, keeping `r.y = H/2 - h/2`. | hud.gd `_draw_confirm` L281–L287 |
| C2 | medium | ma_c0_confirm (575,370,770,340) | A one-line body leaves 100 screen px of empty panel between the text and the footer. | Use the same content-sized height (C1). Minimum h = 172. | hud.gd L281 |
| C3 | polish | ma_c0_confirm (790,640,340,50) | The destructive key ("ENTER Leave", "Quit", "Restart") looks the same as Cancel. | Tint the ENTER keycap border DANGER at 0.6 and the caption DANGER.lightened(0.2). Add `Ui.footer(..., danger_idx := 0)`. | hud.gd L287; ui.gd `footer` L507 |
| C4 | polish | ma_c1_confirm_long (620,560,700,60) | "Smoke Charge x2" uses x, not ×. The line break before "Walk away" is hard-coded ("\n"), so the body has two paragraphs with no paragraph spacing. | Use ×. Use a 6 px paragraph gap, or put the note in TEXT_DIM 0.8 as a second paragraph. | game.gd `_pause_pick` L1673–L1676; progression `walk_away_note` |
| C5 | polish | ma_c0_confirm (620,410,300,30) | Every confirm has the eyebrow "ARE YOU SURE?", so it repeats the question in the title. | Use the context as the eyebrow: "LEAVE HEIST", "QUIT GAME" or "RESTART". | hud.gd L283 |

## 4. Play online (`scripts/online_rooms.gd`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| O1 | high | ma_o1_menu_locked_toast (560,920,800,70) | Activating a locked room card shows the refusal "Room codes need Epic Online Services in this build. Use Direct IP." as a GOOD toast: green border and a check mark. | Let `_flash(s, col)` take a colour and use GOLD (warning) or DANGER for refusals, GOOD only for "Invite copied". | online_rooms.gd `_activate` L118, `_draw` L394 |
| O2 | medium | ma_o0_menu (590,410,740,290) | Locked cards still take full focus (gold ring and glow), so focus lands on something that can't be used. | Skip disabled items in W/S navigation, or draw focus on a disabled card at 40 % ring alpha with no glow. | online_rooms.gd `_draw_items` L429 |
| O3 | polish | ma_o0_menu (630,440,220,35) | The disabled card title measures 3.12:1 and its description 3.30:1. WCAG exempts disabled controls, but the reason is only in the gold note above. | Leave the contrast, but add the reason inside the card: replace the description with "Needs Epic Online Services" at TEXT_DIM 0.8. | online_rooms.gd `_items` L98 |
| O4 | medium | ma_o0_menu (630,740,700,80) | The Direct IP card says "advanced" twice: "Direct IP (advanced)" and "...open port 24680 (advanced)". | Title "Direct IP"; detail "Same network (LAN), or by IP address with port 24680 open". | online_rooms.gd `_items` L100 |
| O5 | polish | ma_o0_menu (630,440,300,40) | The card titles use the heading font in mixed case, and its built-in tracking (about +1.5 px) reads loose for lowercase letters ("Join with code"). | Use `Gfx.bold()` 20 px for mixed-case card titles, or set the heading face's spacing to 0 for sizes ≥ 18. | online_rooms.gd `_draw_items` L436 |
| O6 | medium | ma_o2a_host_busy (520,150,880,820) | The connecting state shows a spinner and one line in a 476-tall panel, yet the footer still offers "W / S Select" and "ENTER Choose" with nothing to select. There's no visible Cancel. | When busy: footer `[["ESC","Cancel"]]`, and put "Cancel" under the spinner. Shrink the panel to `PANEL_H_JOIN` for this state. | online_rooms.gd `_draw_footer` L506, `_draw_host` L447 |
| O7 | polish | ma_o2a_host_busy (800,620,320,50) | The status line "Connecting to Epic…" is in condensed display type (T_H2); every other status line uses the body font. | Use `Gfx.bold()` 16 px, centred, in TEXT. | online_rooms.gd `_draw_host` L453 |
| O8 | medium | ma_o2c_host_error (590,330,740,60) | The error wraps to a widow ("again." alone on line 2). The red error line is 13 px across the full 440 px measure. | Shorter copy: "Couldn't reach Epic Online Services. Check your connection and try again." Or wrap at 400 px and balance the lines. Add a DANGER ✕ icon before it, like the toast. | eos_transport error strings; online_rooms.gd `_draw_host` L449 |
| O9 | polish | ma_o2c_host_error (590,390,740,500) | The error page has a "Back" button that duplicates ESC, and a 476-tall panel holding two 52 px buttons. | Drop "Back" (ESC is in the footer) and shrink the panel to 352 tall. | online_rooms.gd `_items` L106 |
| O10 | polish | ma_o2_host_ready (590,800,740,140) | "Copy invite" has a navigation chevron (›) but does an in-place action. | Use a copy icon (two offset rounded squares) instead of the chevron on action rows. | online_rooms.gd `_draw_items` L441 |
| O11 | polish | ma_o2_host_ready (590,690,740,40) | "Room ready · waiting for friends" uses a mid-dot with single spaces, while every other mid-dot in the UI uses double spaces ("Seat B  ·  Waiting…"). | Use `"  ·  "` consistently, or `Ui.dot_sep`. | online_rooms.gd `_draw_host` L461 |
| O12 | medium | ma_o3_join_empty (520,400,880,620) | The join page panel is 352 tall and the footer stays at y 592, so a 190 screen px gap opens between the panel and the footer. On the other pages the gap is 85 px. | Anchor the footer to `panel_rect().end.y + 36`, or keep all pages at 476 tall and centre the content. | online_rooms.gd `_draw_footer` L518, `panel_rect` L399 |
| O13 | polish | ma_o4_join_part (590,330,740,170) | The help text is left-aligned while the code slots and the error or success line under them are centred and left-aligned respectively. That mixes three alignments in one column. | Centre the help text and the status line under the slots, or left-align the slot row to PAD. | online_rooms.gd `_draw_join` L466–L497 |
| O14 | medium | ma_o5_join_full (590,520,740,40), ma_o5b_join_full_pad | "Press ENTER to join room K7Q-M2X." puts the key name in plain text ("Press A to join…" on a pad), while every other screen uses keycaps. | Draw `Ui.key_hint(…, "ENTER", "Join room K7Q-M2X")` centred under the slots. | online_rooms.gd `_draw_join` L497 |
| O15 | medium | ma_o6_join_error (590,520,740,60) | The error wraps to a widow ("leaves."). The slots don't change colour on error. | Shorter copy: "No room with that code. Rooms close when the host leaves." Give the slots a DANGER border at 0.5 while `error != ""`. | online_rooms.gd `_draw_join` L494 |
| O16 | medium | ma_o7_join_busy (520,900,880,80) | While joining, the footer still offers Paste, Delete and Join. | When busy: `[["ESC","Cancel"]]`. | online_rooms.gd `_draw_footer` L509 |
| O17 | polish | ma_o5_join_full (590,420,740,90) | When the code is complete the caret moves past slot 6, so no slot has focus and the row looks inert. | Keep the focus ring on slot 6 at 50 % when full, or ring the whole row in GOOD at 0.5. | online_rooms.gd `_draw_join` L478 |
| O18 | medium | ma_o8_direct (590,330,740,130) | The Direct IP page has a 4-line paragraph that ends "Press F1 in the lobby for the guide." On a pad that's the wrong key, and the guide is one level away. | Two lines: "Same network (LAN) works straight away. Over the internet the host's UDP port 24680 must be open." Add a third card, "How to play online", that opens the guide here. | online_rooms.gd `_draw` L388 |

## 5. Join by IP and "Joining…" (`hud.gd _draw_lobby`, `online_help.gd _draw_join_extras`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| J1 | high | ma_l5_join_ip_error (0,0,1920,1080) vs ma_o4_join_part | Join by IP and Join with code are two code-entry screens with different systems. One is ALL CAPS "JOIN A FRIEND" with the eyebrow "ONLINE", a see-through panel over the level, footer inside the panel and extra hints outside. The other is a sentence-case title with the eyebrow "PLAY ONLINE", an opaque grid backdrop and the footer at the screen bottom. | Move the IP box into online_rooms.gd as Page.DIRECT_JOIN, using `_draw_join`'s layout: one wide slot box, the same footer, `Ui.backdrop`. | hud.gd `_draw_lobby` L1069–L1091 |
| J2 | medium | ma_l4_join_ip_pad (480,1020,960,80) vs ma_o5b_join_full_pad | The pad bindings differ between the two code boxes. Paste is RB on the IP box and Y on the room-code box, and Y opens the guide on the IP box. | Use one mapping for both: Y = Paste, X = Delete, D-pad = edit, and Back/View = Guide. | online_help.gd `_draw_join_extras` L447; hud.gd L1088 |
| J3 | medium | ma_l5_join_ip_error (740,860,560,90) | The keycap label "Ctrl+V" is mixed case here and "CTRL+V" in Play online. | Use "CTRL+V" everywhere: keycap labels are caps. | online_help.gd `_draw_join_extras` |
| J4 | medium | ma_l5_join_ip_error (515,455,890,100) | On an error the input box keeps its gold focus ring. Only the text under it turns red. | While `lobby_msg != ""`, draw the ring in DANGER and shake the box 4 px for 0.2 s. | hud.gd L1079 |
| J5 | medium | ma_l5_join_ip_error (460,240,1000,600) | The lobby panel is translucent: the level's checker floor shows through it, and the scrim leaves the map visible around it. Play online uses an opaque backdrop. | Use `Ui.backdrop` (as online_rooms does) or a scrim alpha of 0.96 for every lobby state. Make the panel fill opaque `INK_1`. | hud.gd `_draw_lobby` L1063–L1068 |
| J6 | polish | ma_l5_join_ip_error (540,470,200,60) | The IP address is in condensed display type at 26 px, so "192.168.1.20" crowds its dots. | Use `Gfx.bold()` 24 px with tabular figures, or the mono font if one exists. Apply this to the invite card too. | hud.gd L1081; online_help.gd L489/L505 |
| J7 | polish | ma_l5_join_ip_error (460,560,1000,190) | The panel is a fixed 356 tall, which leaves 150 screen px of empty space under one error line. | Height = 220 + message lines. The help line and the Ctrl+V/F1 hints move inside the panel above the footer. | hud.gd L1065 |
| J8 | polish | ma_l7_joining | "JOINING" gets animated ASCII dots appended to `lobby_msg`, so the line's width changes every 0.5 s (the text is left-aligned, so only the end moves). The three-dot spinner differs from the arc spinner in Play online. | Use `…` (static) and the arc spinner from `online_rooms._draw_spinner`. Make it `Ui.spinner`. | hud.gd L1093–L1101 |

## 6. Crew lobby and invite card (`hud.gd _draw_lobby_seats`, `online_help.gd _draw_invite_card`, `modes_hud.gd draw_lobby_mode`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| L1 | medium | ma_h0_invite (600,860,260,50) | The mode pill "MODE: CONTRACT" floats 30 px below the lobby panel. It's centred under the lobby panel only, not the panel-plus-card group, and has a colon in tracked caps. | Put the mode inside the panel as an eyebrow line above the job picker ("CONTRACT  ·  TRAINING"), or as a badge right-aligned on the header row at `r.end.x - 36, r.y + 64`. | modes_hud.gd `draw_lobby_mode` L183; hud.gd L1157 |
| L2 | medium | ma_l2_lobby_msg (560,760,800,70) | `lobby_msg` ("Everyone has to be ready first.") is drawn at hy+17, 3 screen px above the footer rule. It also sits between the job picker and the footer, unrelated to either. | Show it as a toast above the panel bottom (`Ui.toast` at `r.end.y - 70`), or move the job line up 12 px and give the message 16 px of air. | hud.gd `_draw_lobby_seats` L1155 |
| L3 | medium | ma_l1_lobby_client (440,770,600,50) | The client footer says "ENTER Ready" even when the seat is already READY. | Caption `"Not ready" if net.seat_ready[net.local_idx] else "Ready"`. | hud.gd L1159 |
| L4 | polish | ma_l0_lobby_host (270,410,920,60) | `nm + "  (you)"` puts two spaces before "(you)". The badge gap is computed from the bold text width with a hard 12 px. | Use one space, with "(you)" in TEXT_DIM, and keep the 12 px gap to the HOST badge. | hud.gd L1137 |
| L5 | polish | ma_l0_lobby_host (270,480,920,200) | Open-seat letter chips (B, C, D) are fully coloured outlines, so they compete with the occupied seats. "Open seat" is 4.15:1 (AA needs 4.5 at 13 px). | Draw open chips at 35 % alpha and the "Open seat" text at TEXT_DIM 0.85 (about 4.8:1). | hud.gd L1131–L1134 |
| L6 | polish | ma_l0_lobby_host | Names are clipped to 240 px with no ellipsis, so a long name would be cut mid-glyph and run under the HOST badge. | Truncate with `…` using `Gfx.fit_text(name, 220)` and place the badge after the fitted width. | hud.gd L1138 |
| L7 | polish | ma_l0_lobby_host (1000,450,190,200) | Ping is colour-only (green, gold, red) at 12 px, and 181 ms red on INK is about 4:1. | Add a small 3-bar signal icon before the number, and use DANGER.lightened(0.2) for legibility. | hud.gd L1148–L1150 |
| L8 | polish | ma_h0_invite (556,695,350,40) | The job line "TRAINING · 1. HOLD THE DOORS" keeps the "1." from the level name, while the title cards show "HOLD THE DOORS". | Strip the "N. " prefix as `_level_title()` does. | hud.gd `_choice_text` L1415 |
| L9 | polish | ma_h0_invite (280,770,890,50) | The five-item host footer spans 874 of 1000 screen px and touches the panel's 40 px inner padding. "ESC Close" is ambiguous: it closes the room. | Drop "H Job board" from the footer when the job board is in the picker row, and rename "Close" to "Leave". | hud.gd L1158 |
| L10 | medium | ma_h0_invite (1226,240,30,600) | A vertical strip of the level shows between the lobby panel and the invite card, because the scrim is translucent. | See J5 (opaque backdrop). | hud.gd L1063 |
| L11 | polish | ma_h0_invite (1290,290,250,30) | The invite card's eyebrow and top accent are cyan (GHOST_TINT), while every other menu eyebrow is gold. | Gold, matching the lobby. If cyan is meant to say "network", use it only on the status dots. | online_help.gd L480/L531 |
| L12 | medium | ma_h1_invite_hidden (1290,610,200,50) | A hidden public IP shows "Hidden" in big grey display type, so it looks like a broken value. | Draw `••••••••••` (bold 20 px) with a small "Hidden for streaming" caption at TEXT_DIM 12 px. | online_help.gd `_draw_invite_card` L504 |
| L13 | polish | ma_h0_invite (1290,450,380,280) | The captions don't match: "C Copy invite" vs "I Copy" and "P Hide". The keys are arbitrary, and on a pad Copy and Hide are RB and LB. | "Copy invite" for both rows (the section heading says which one), with keys C and Shift+C. On a pad: X and Y. | online_help.gd L490/L507/L508 |
| L14 | polish | ma_h2_invite_cgnat (1290,540,380,110) | The error status ("Your provider blocks direct hosting") is DANGER red in the same 12 px as the green and gold states. The red-on-INK pair measures about 4.3:1. | Use DANGER.lightened(0.15) for 12 px status text. | online_help.gd `status_text` L455 |

## 7. How to play online (`online_help.gd _draw_help`, `_draw_art`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| G1 | high | ma_g0_help (720,550,920,280) | Step 1 says "The host picks **Host online**" and step 3 says "Friends pick **Join online**". Those labels don't exist: the menu says Host by IP and Join by IP (under Play online › Direct IP). | "The host picks Play online › Direct IP › Host by IP." / "Friends pick Join by IP, paste or type the address and press ENTER." | online_help.gd L548–L550 |
| G2 | medium | ma_g0_help (780,590,300,40), (780,710,200,40) | Widows: "192.168.1.20." and "out." are each alone on a line. | Rephrase to fit: "…shows a Same Wi-Fi address (like 192.168.1.20)." / "The host copies the invite (C) and sends it." Or narrow the measure to 820 px so the lines balance. | online_help.gd L548–L549 |
| G3 | polish | ma_g0_help (850,480,700,30) | Diagram captions sit on different baselines: "Host" and "Friend" at y 497, "One home network" at 490. | Put all three on `r.end.y - 14`, or the laptop labels at `cy + 26` and the network caption at `cy + 26` too. | online_help.gd L624–L627 |
| G4 | polish | ma_g1_help (720,250,960,130) | The "Port 24680 open" caption sits under the left router, not centred between the router and the globe. | Centre it at `(router.x + globe.x) / 2`. | online_help.gd `_draw_art` "internet" |
| G5 | polish | ma_g3_help (720,250,960,130) | In the Virtual LAN art, only one laptop has a label ("Host"), the top laptop overlaps the dashed ellipse, and the caption is off-centre. | Label all three (Host, Friend, Friend), move the top laptop down 10 px inside the ellipse, and centre the caption. | online_help.gd `_draw_art` "vlan" L651–L660 |
| G6 | medium | ma_g1_help, ma_g4_help | The step text has inline key letters ("press I", "Press P", "presses C") swapped by string replace. On a pad they become "press RB", which isn't a keycap. Quoted statuses (Ready, Needs port forwarding) are unstyled. | Draw inline keys as mini keycaps (a `Ui.rich_line` that handles `[key:I]`). Style statuses as small badges in their colour. | online_help.gd `_draw_help` L600–L601 |
| G7 | polish | ma_g0_help (270,140,400,30) | The eyebrow "DIRECT IP · LAN / ADVANCED" says "advanced" twice in one breath and doesn't match the page it came from ("PLAY ONLINE"). | "PLAY ONLINE  ·  DIRECT IP". | online_help.gd L577 |
| G8 | polish | ma_g4_help (720,250,960,130) | In the Troubleshooting art, the small laptop and large shield are unbalanced: the shield is 2× the laptop's height and the group sits left of centre. | Shield height = laptop height × 1.2, with the pair centred on the panel. | online_help.gd `_draw_art` "trouble" |

## 8. Pause menu (`hud.gd _draw_pause`, `game.gd pause_items`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| P1 | high | ma_p3_pause_online_client (640,240,620,80) | The online badge "THE LOOP KEEPS RUNNING ONLINE" overlaps the "PAUSED" title. Its left edge cuts into the D: the badge is right-aligned in a 380 px panel, and its width (about 236) plus PAUSED (about 120) exceeds the space. | Move the badge onto its own line under the title (`r.y + 84`, left at x+28) and push the rows down 24 px (panel h +24). Or shorten it to "LIVE ONLINE". | hud.gd `_draw_pause` L256–L258 |
| P2 | medium | ma_p0_pause (640,280,560,110) | The "GO" turn banner and its gold rules show through the pause panel, as a ghost "GO" behind RESUME. | Skip `_draw_go_banner` while `pause_open` or a confirm is up, or end the banner on pause. | hud.gd `_draw_fast` L212 |
| P3 | medium | ma_p3_pause_online_client (640,560,620,60) | A disabled row (Restart loop, host only) looks the same as an enabled row when selected: bright text at 5.9:1 and a full highlight. Its note "host only" is lowercase, at 4.05:1. | When the row is selected and disabled, keep the label at TEXT_DIM 0.5, draw a lock icon, and put a sentence-case note at TEXT_DIM 0.9: "Host only", "Leaves the online crew". | hud.gd L265–L271; game.gd `pause_items` L1614–L1616 |
| P4 | medium | ma_p0_pause (640,330,560,240) | The pause rows are ALL CAPS 16 px heading type, while the Settings rows they lead to are sentence case. See X1. | "Resume", "Settings", "Restart loop", "Leave to title". | hud.gd L267 |
| P5 | polish | ma_p0_pause (640,240,620,80) | The eyebrow is the level title ("HOLD THE DOORS"), but there's no loop number or time, which a pause screen normally shows. | Eyebrow "HOLD THE DOORS  ·  LOOP 2". | hud.gd L254 |
| P6 | polish | ma_p2_pause_pad (640,700,560,60) | The pad footer shows "D-PAD ↑↓ Select", with the narrow arrows from X11. | See X11. | — |

## 9. Settings (`scripts/settings_ui.gd`, rows in `scripts/settings.gd`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| S1 | high | ma_s9b_bind_listen (1100,1680,800,60) → in the 1080p shot (1120,840,560,40) | While listening, the "PRESS A KEY OR MOUSE BUTTON" badge is drawn over the bottom list row at `LIST.end.y - 24` and covers that row's keycap. | Draw the prompt in the side panel (it's the focused row's detail), or replace the footer hint row with it, at `(W/2, 592 - 18)`. | settings_ui.gd `_draw_footer` L899–L901 |
| S2 | high | ma_s2_controls_pad (480,1000,960,60) | The pad footer has a "D-PAD" keycap with no caption. | `["D-PAD", "Select"]`. Also hide "X Clear" on rows that aren't bindings (keyboard already does this). | settings_ui.gd `_draw_footer` L903 |
| S3 | medium | ma_s1_audio (1300,430,560,180) | The audio side panel's bus meters say "Master, Music, SFX, UI, Voice" for the rows "Master volume, Music, Sound effects, Interface, Voices". At rest SFX, UI and Voice show empty bars, which look broken. | Use the row names. Draw each bar's set volume as a thin track, with the live level as an overlay. | settings_ui.gd `_side_buses` L879–L890 |
| S4 | medium | ma_s1_audio (1300,330,560,40) | The Master volume description is "Everything.", which reads like placeholder text. | "Scales every sound in the game: music, effects, interface and voices." | settings.gd L216 |
| S5 | medium | ma_s0_graphics (1300,365,560,110) | The Display mode description has confusing grammar: "Windowed, a borderless window that covers the monitor, or exclusive fullscreen (…)". | "Windowed; Borderless (covers the monitor, quick to alt-tab); or Fullscreen (exclusive: lowest latency, slower to alt-tab)." | settings.gd L173 |
| S6 | polish | ma_s0_graphics (1300,550,560,30) | "1920x1080  @ 180 Hz" has a double space and uses x. | `"%d×%d @ %d Hz"`. | settings_ui.gd L810 |
| S7 | medium | ma_s2_controls_mid (1240,500,280,140) | Sensitivity formats don't match: "Mouse sensitivity 1.00x" vs "Look sensitivity 1.0x". | Both `"%.2f×"`. | settings.gd L241/L244 |
| S8 | medium | ma_s3_gameplay_end (1300,250,560,40) | The side title upper-cases the label, so "UPnP" becomes "UPNP". | Keep acronyms: put the upper-case title in the schema (`"title": "OPEN PORT AUTOMATICALLY (UPnP)"`), or don't upper-case side titles (see X1). | settings_ui.gd `_draw_side` L729–L733 |
| S9 | medium | ma_s2_controls (1075,300,90,25) | The gamepad column's fixed "L-STICK" binds are 2.24:1 and look disabled, but they are real bindings. | Draw fixed binds at TEXT_DIM 0.8 (about 5:1) with a small lock, and the "—" empty slots at 0.45 (they're 1.41:1 now). | settings_ui.gd `_draw_binds` L665–L705 |
| S10 | medium | ma_s9e_revert (560,560,800,180) | The revert dialog puts the keys inside the button labels as text ("KEEP · ENTER", "REVERT · ESC"). Every other dialog uses footer keycaps. | Button labels "Keep" and "Revert", with `Ui.keycap` inside each button on the right (ENTER or A, ESC or B). Or use the standard confirm footer. | settings_ui.gd `_draw_revert` L935–L938 |
| S11 | polish | ma_s9e_revert (560,560,800,180) | The revert panel's 12 px body is at y 104, leaving 30 px above the buttons but 46 px under the title. | Body at y 96 and buttons at `r.end.y - 64`. Keep the 24 px rhythm. | settings_ui.gd L928/L931 |
| S12 | medium | ma_s1_audio, ma_s0_graphics (990,1015,140,35) | The keyboard footer "ENTER Next" is vague on choice rows. | "Cycle" (or "Next option"). | settings_ui.gd L905 |
| S13 | polish | ma_s0_graphics (1300,510,560,110) | The Window row shows 1920x1080 while the Resolution row shows 1600x900. The row doesn't follow a window resized outside the menu. | Refresh the Resolution choice from `DisplayServer.window_get_size()` in `open()`. | settings.gd L344; settings_ui.gd `open` L61 |
| S14 | polish | ma_s2_controls_1280x720 (490,165,320,20) | The KEY, ALTERNATE and GAMEPAD column headers sit on opaque INK chips that cut the section rule, and the chips are a slightly different tone from the panel gradient, so they read as boxes. | Stop the rule at the first header (`CTRL_X - 8`) and drop the chips. | settings_ui.gd `_draw_section` L547–L557 |
| S15 | polish | ma_s2_controls (880,300,300,30) | The arrow keycaps (↑ ↓ ← →) render at about 60 % of the letter keycaps' optical size, from a fallback font. | Draw arrows as vectors inside the keycap: a triangle 7 px wide. | settings.gd `code_label`; ui.gd `keycap` |
| S16 | polish | ma_s3_gameplay_mid (1300,660,560,70) | In the palette preview the "Crew D" chip touches the side panel's inner edge (0 px gap). "Vision cone  calm → alert" has a double space. The DANGER and SAFE pills aren't aligned to the gradient's ends. | Chip width `(w - 3*6)/4`. Use "Vision cone: calm → alert". Put DANGER left-aligned at x and SAFE right-aligned at x+w. | settings_ui.gd `_side_palette` L839–L856 |
| S17 | polish | ma_s0_graphics_end (940,345,580,30) | Brightness shows "100%" with the knob at the middle of the track, so 100 % reads as half. | Show the offset ("0", "+10 %") or label the mid point "Default". | settings.gd brightness row |
| S18 | polish | ma_s0_graphics_mid (1300,280,560,180) | The preset table's ULTRA column cell "+ SSR" is jargon next to plain words, and the abbreviation "Med" is used where there's room for "Medium". | "Probes + SSR", and "Medium". | settings_ui.gd `_side_preset` L776–L800 |
| S19 | polish | ma_s0_graphics (55,40,200,90) | See X12 ("ECHO LOOP" eyebrow). The 44 FPS readout is GOLD display type at 26 px, the most prominent element on the page. | FPS readout in TEXT at 20 px. Keep gold for the focus and accent. | settings_ui.gd `_draw_header` L481–L483 |
| S20 | polish | ma_s0_graphics (640,620,60,25) | On a disabled row (Upscaler) the lock icon sits 26 px left of the control box, not inside it, and nothing says why until the row is focused. | Put the lock inside the box at `box.position.x + 14`, and the reason in the value ("Bilinear · needs scale < 100 %"). | settings_ui.gd `_draw_row` L580–L590 |
| S21 | polish | ma_s2_controls (1300,330,560,80) | The binding help says "ENTER or click a slot… BACKSPACE clears a slot." On a pad it should name A and X. | Use `settings.menu_glyph("ENTER")` / ("BACKSPACE") in the string, as the footer does. | settings.gd bind row desc |
| S22 | polish | ma_s9_bind_focus (960,180,240,40) | The bind-slot listen text is "PRESS..." (ASCII) at 12 px bold, cramped in a 96 px chip. | "Press…" in 12 px, or just a pulsing gold caret. | settings_ui.gd L690 |

## 10. Load curtain and deal wait (`scripts/load_curtain.gd`)

| # | Sev | Shot (crop) | Flaw | Fix | Code |
|---|---|---|---|---|---|
| W1 | medium | ma_w0_curtain_wait (700,520,520,50), ma_w2_curtain_cover | The cover says "CASING THE JOINT..." (ALL CAPS, ASCII dots) and the deal wait says "Casing the building for a Hard job" (sentence case). That's two phrasings and two cases for one idea, seconds apart. | One phrase in sentence case: cover "Casing the joint…" and wait "Casing the building for a Hard job…". | load_curtain.gd L50/L86; game.gd L457 |
| W2 | medium | ma_w1_curtain_frames0..2 (700,520,520,50) | The animated dots are appended to a *centred* Label, so the whole line shifts 3 screen px left and right as the dots go 1 → 3 (the left edge measured 712 → 709 → 709). | Keep the text static with `…`. If the dots must animate, draw them in a fixed-width box right of the centred text, or pad with transparent dots (`"…"` + `[color=#0000]`). | load_curtain.gd `_process` L124 |
| W3 | medium | ma_w0_curtain_wait (740,600,440,30) | The cancel hint is a plain Label, "Esc  Cancel (the fence keeps working on it)": no keycap, a double space, and no gamepad variant. | Draw it with `Ui.key_hint(…, "ESC", "Cancel")` (pad: B), with the parenthesis as a second line at TEXT_DIM 0.7: "The fence keeps working on it". | load_curtain.gd L54–L61 |
| W4 | polish | ma_w0_curtain_wait (700,440,520,200) | The curtain's labels use the theme's default font and sizes (18 and 13 screen px at any resolution), not the Ui type scale, and don't scale with the window. At 3440x1440 they're tiny. | Draw the card in `_draw` with `Gfx.heading()` at T_H2 × the UI scale (`Gfx.ui_scale()`), or apply `Gfx.keep_centered` to a 1152x648 child. | load_curtain.gd `_ready` L46–L75 |
| W5 | polish | ma_w0_curtain_wait (900,440,120,60) | The three-dot spinner differs from the arc spinner in Play online, and its dots are 5.5, 4.3 and 3.1 px: the same "working" state in two styles. | Use one `Ui.spinner(ci, c, r)`, with the arc style at 18 px. | load_curtain.gd `_draw_spin` L159 |
| W6 | polish | ma_w0_curtain_wait | The wait card is just text on a 0.9 scrim, with no panel, while every other modal sits on `Ui.panel`. | A 420x150 `Ui.panel` (gold accent) holding the spinner, title and cancel hint. | load_curtain.gd |

---

## Counts

| Screen | High | Medium | Polish | Total |
|---|---|---|---|---|
| Cross-cutting | 3 | 7 | 2 | 12 |
| Intro end card | 1 | 2 | 2 | 5 |
| Title | 2 | 6 | 8 | 16 |
| Confirm dialogs | 1 | 1 | 3 | 5 |
| Play online | 1 | 9 | 8 | 18 |
| Join by IP / joining | 1 | 4 | 3 | 8 |
| Crew lobby / invite card | 0 | 5 | 9 | 14 |
| How to play online | 1 | 2 | 5 | 8 |
| Pause | 1 | 3 | 2 | 6 |
| Settings | 2 | 8 | 12 | 22 |
| Load curtain / deal wait | 0 | 3 | 3 | 6 |
| **Total** | **13** | **50** | **57** | **120** |

## The ten most visible flaws

1. **P1:** The online pause badge overlaps the "PAUSED" title.
2. **X6:** Settings toasts are drawn under the list, so keycaps show through the toast text ("S2apped").
3. **S1:** The "Press a key" prompt covers the bottom binding row while rebinding.
4. **X1 / T3 / P4:** ALL CAPS and sentence-case headers are mixed across screens one click apart.
5. **I1:** The intro end card's wordmark uses a different typeface from the title screen's.
6. **T5:** The Hideout chip stays fully lit above the Quit confirm scrim.
7. **C1:** Long confirm bodies run into the footer (the panel has a fixed height of 200).
8. **O1:** Refusal messages use a green success toast with a check mark.
9. **G1:** The online guide names menu items that don't exist ("Host online", "Join online").
10. **X9:** The title, pause, confirm, lobby and guide screens have no mouse support at all.
