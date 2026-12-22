# UI detail audit: hideout and meta screens

Scope: every hideout tab (Contracts, Intel, Armory, Workshop, Echo Lab, Crew, Wardrobe, Fence, Jobs), the hideout header, the lounge (Intel, Crew and Wardrobe drawing), the Armory seat picker, the Jobs board (`modes_ui.gd`), and the payout receipt (win, first clear with rank up, bust, walk away). Menus, settings and the in-heist HUD are audited separately.

**Shots.** Regenerate them with the following command (needs a GPU; the save is never written):

```
godot --path . --script res://tests/playtest/hideout_audit_shots.gd -- --no-save            # 1280x720: new / mid / late, all tabs, receipts, toasts, jitter strips
godot --path . --script res://tests/playtest/hideout_audit_shots.gd -- --no-save 1920x1080 3440x1440
```

Shots are saved as `shots/ha_<profile>_<screen>_<size>.png`. In the file names, `t<N>` is the tab index and `s<N>` is the selected entry. `r_*` files are receipts, `jit_*` files are three consecutive frames and `toast_*` files are toasts. The profiles are:

- **new:** $500, rank 1, Heat 0, nothing owned.
- **mid:** the `ui_shots._wallet` state. $2,840, rank 5, Heat 2.
- **late:** $9,999,999, Personal Cut $1,234,567, rep at the maximum (rank 50), Heat 5, every item, perk and look owned, 99 of each consumable, full mastery, six history rows with long names.

**Coordinates.** Crops are given as `x,y,w,h` in pixels of the named shot. Code numbers are in the hideout's virtual 1152×648 space, unless the note says otherwise. One virtual pixel is 1.11 px at 720p, 1.67 px at 1080p and 2.22 px at 1440p.

**Contrast.** Contrast ratios are WCAG 2.x, computed on the token colours (`Ui.INK_*`, `Gfx.TEXT*`) with the alpha applied. Text smaller than 18 px needs 4.5:1. Non-text UI needs 3:1.

Severity:
- **high:** a player notices it, or it misleads them.
- **medium:** it looks unfinished on a premium build.
- **polish:** a pixel or consistency detail.

---

## 1. Hideout header and tab bar (`hideout_ui.gd`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| H1 | high | ha_mid_t0_s2_1280x720 (940,28,190,50) | The rank chip text says `760 / 1000 rep`, which reads as 76%. The bar draws `(rep-lo)/(hi-lo)` = 20%. The text and the bar disagree. | Show the progress inside the current rank: `"%s / %s rep" % [sep(rep-lo), sep(hi-lo)]` (gives `60 / 300 rep`). Or keep the totals and fill the bar with `rep/hi`. The first matches the receipt footer. | `_chip_rank` l.459 |
| H2 | high | ha_late_t0_s1_1280x720 (940,28,190,50) | At the rank cap (50) the chip says `10000000 / 66250 rep`. The current value is larger than the target and has no thousands separators. | When `rk >= 50`, draw `MAX RANK` (eyebrow, GOLD) with a full bar. Format every rep number with a thousands-separator helper (`Progression.money` without the `$`; add `Progression.num()`). | `_chip_rank` l.452-460, `Progression.rank_of` cap 50 |
| H3 | medium | ha_late_t0_s1_1280x720 (1120,25,140,50) | The Heat chip has no hairline divider on its left. Crew Fund and Crew Rank both have one, so Rank and Heat run together. | In `_chip_heat`, add `draw_rect(Rect2(x - 20, 24, 1, 42), Color(1,1,1,0.08))` (the same divider the other chips use). | `_chip_heat` l.465 |
| H4 | medium | ha_new_t0_s0_1280x720 (1158,50,86,20) | At Heat 0 the five pips are `white 0.1` on INK_0, a contrast of 1.31:1. There is no number either, so the chip looks empty or broken. | Pip track to `Color(1,1,1,0.18)` (≥1.6:1, it is decoration). Add the value: a display `0` at 22 px left of the pips, as in the Heat panel, and move the pips 18 px right. | `_chip_heat`, `Ui.heat_pips` l.392 |
| H5 | polish | ha_mid_t0_s2_1280x720 (950,40,180,40) | The rank chip mixes fonts. The rank number is display at 26. The rep line is the body font at 12, baseline y=49, but the bar sits at y=58, so the text floats 9 px above the bar. Its x (bx=x+34) leaves a 6 px gap after a two-digit rank (`50`). | Baseline 51. Bar at y=56, height 4. Set `bx = x + Gfx.text_w(display, str(rk), 26) + 10` so the gap stays 10 px for one to three digits. | `_chip_rank` l.457-459 |
| H6 | polish | ha_late_t0_s1_1280x720 (800,40,110,36) | `$9,999,999` (display 26) is 8 px from the Crew Fund divider at 720p, while the other dividers are 20 px from their text. At the money cap `$999,999,999` the value runs into the divider. | Make `_chip` measure the value: `x = right - max(label_w, value_w)`, and keep 20 px on both sides of the divider. Above 7 digits, abbreviate to `$999.9M` (`Progression.money_short`). | `_chip` l.444, `Ui.stat` l.358 |
| H7 | polish | ha_new_t0_s0 vs ha_mid_t0_s0 (500,100,560,30) | The lock glyph on `ECHO LAB` adds about 16 px. Every tab to its right moves 11-12 px once the Lab unlocks, so the bar jumps between saves. | Reserve the glyph width for every tab that can lock (`w += 16` whether or not it is locked), or draw the lock as a 7 px superscript inside the label's own width. | `Ui.tabs` l.535-542 |
| H8 | polish | ha_mid_t0_s0_3440x1440 (0,0,3440,1440) | At 21:9 the hideout stays a centred 16:9 column with about 510 px of empty backdrop on each side. The header stats sit in the column, not at the window edge. | Let the header (title and wallet) and the footer use `Gfx.bleed()` width, so they anchor to the real edges with S6 margin. Keep the content column 16:9. | `_draw_header` l.429, `Gfx.keep_centered` |
| H9 | polish | ha_mid_t0_s0_1280x720 (36,108,24,24) | The `Q` and `E` keycap baselines are 3 px below the tab labels' baseline (cap centre at 118 vs label centre at 115). | Lift the keycaps by 3 virtual px in `Ui.tabs` (`y - 3`). | `Ui.tabs` |

## 2. Contracts tab (difficulty cards, training card, detail panel, Heat panel)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| C1 | high | ha_late_t0_s1_1280x720 (690,595,120,40) | The record shows three empty grey stars next to `×99` on a tier cleared 99 times. It reads as "zero stars". | For dealt jobs, show the best star count over the tier's clears, or replace the stars with `Cleared ×99` in TEXT. Never show empty stars next to a non-zero count. | `_contract_detail` l.704-708 |
| C2 | high | ha_mid_t0_s2_1280x720 (553,170,180,20) vs (583,620,50,16) | The card chip says `×1.6`, but the detail's PAYOUT says `×1.9` (the Heat multiplier is folded in without saying so). | Detail: `×1.6 · Heat ×1.2` (two parts), or keep `×1.9` and add the sub-label `with Heat`. Make the card chip match the detail. | `_contract_detail` l.695-697, `_difficulty_card` l.770 |
| C3 | medium | every difficulty card (62,340,250,30) | Take ranges use a hyphen-minus: `$1,200 - $2,970`. The crew field also uses one: `2-3 players`. | Use an en dash with thin spaces: `"%s – %s"` (U+2013). Apply the same to `crew_hint` (`2–3`), to `1-4 players` (l.693) and to the spree copy `2-3 sealed contracts`. | `_difficulty_card` l.791, `_contract_detail` l.693, `modes_ui.gd` l.398 |
| C4 | medium | ha_mid_t0_s2_1280x720 (36,155,226,230) | The training card has no top-right chip, while the four difficulty cards all have a `×N.N` chip. Its labels say `EST. TAKE`, but the others say `TAKE`. `Built by hand` is filler. | Add `Ui.badge(r.end.x-44, y-4, "×%.1f" % contract_mult(i), GOOD, 10)`. Rename the label to `TAKE`. Replace the filler line with the heist's teaching focus (`lv.hint` first clause) or `Par %d loops`. | `_training_card` l.799-819 |
| C5 | medium | ha_mid_t0_s2_1280x720 (60,452,390,4) | The hairline under the detail-panel eyebrow ends at the blueprint's right edge (x≈445 of 826), so it looks cut off. | Draw it across the panel, `r.size.x - 48`, or drop it. The other panels have no rule under the eyebrow. | `_panel` / `_contract_detail` (rule drawn with the blueprint frame) |
| C6 | medium | ha_mid_t0_s2_1280x720 (36,425,190,22) | `Dealt contract · A proper job` is internal jargon. Players don't know "dealt". | `New layout every time · A proper job`. Or drop the left half, since the `SEALED` card already says it. | `_contract_detail` l.592 |
| C7 | medium | ha_mid_t0_s2_1280x720 (705,555,40,26) | The `+6` overflow chip hides six features, and you can't open or preview them. | Make the chip the last focusable item. Otherwise, at minimum, show the count with a word, `+6 more`, and list the rest in a tooltip line under the chips (12 px, TEXT_DIM). | `_contract_detail` l.677-686 |
| C8 | medium | ha_mid_t0_s0_1280x720 (844,410,400,240) | The Heat panel has about 46 px of dead band between the `Next:` line and the rule (y≈528-556 at 720p). The BRINGING row then sits low (4 px above the panel's inner bottom padding). | Move `ky` from `y+58` to `y+46`, and raise the icons to `ky+50`. That gives an equal 24 px from the rule to the eyebrow and from the icons to the bottom. | `_draw_status` l.838-842 |
| C9 | medium | ha_new_t0_s0_1280x720 (872,610,200,20) | Empty kit text is `TEXT_DIM 0.7` on INK_1, a contrast of 4.35:1, below AA at 12 px. | Raise the alpha to 0.85 (5.3:1). | `_draw_status` l.859 |
| C10 | medium | ha_new_t0_s0_1280x720 (870,510,200,20) | At Heat 0 the line says `Next: Police arrive 2 s sooner`, a penalty shown as the "next" step on a clean slate. It's unclear that it happens *if* Heat rises. | `If Heat rises: police arrive 2 s sooner`. At Heat 5: `Maximum Heat: lockdown`. | `_draw_status` l.835 |
| C11 | polish | ha_late_t0_s1_1280x720 (870,605,320,32) | BRINGING truncates silently when there are more icons than fit (`if ix > r.end.x - 60: break`). There's no `+N`. Tools have no count, but gadgets show `×4`, so the row rhythm is uneven (34 vs 56 px steps). | Reserve 36 px for a `+N` chip when truncating. Give tools a fixed 56 px step too (empty count slot), or group the row: tools, gadgets, echo, with 12 px dividers. | `_draw_status` l.860-868 |
| C12 | polish | ha_late_t0_s1_1280x720 (1165,575,55,15) | `+1 LOOP` is bold 11 GOLD text. The equivalents elsewhere are badges (`INTEL ×2`, `FIRST CLEAR`). | Use `Ui.badge(..., "+1 LOOP", GOLD, 10)` for consistency. | `_draw_status` l.868 |
| C13 | polish | ha_mid_t0_s0_1280x720 (62,454,270,175) | Blueprint legend swatches are 8×8 squares at `tr.end.y-18`. The text baseline is at `-10`, so the swatch sits 1 px high of the x-height centre. The legend is 10 px from the frame's left and 10 px from its bottom, tighter than the 12 px inner padding used elsewhere. | Swatch y to `tr.end.y - 17`. Legend x to `tr.position.x + 14`, baseline `tr.end.y - 12`. | `_contract_detail` l.626-630 |
| C14 | polish | ha_mid_t0_s2_1280x720 (155,525,85,30) | The `SEALED` stamp overlaps the faint room boxes, and the box outlines run through its border. | Clear the rooms behind the stamp: draw the stamp's backing with `grow(6)` at INK alpha 0.92, before the stamp border. | `_contract_detail` l.640-645 |
| C15 | polish | all cards (553,320,200,60) | The big money uses display numerals, which are proportional. In a row of cards the `$` positions differ by 1-3 px, and the range text shrinks per card (`fs` loop), so the cards can end up with different sizes. | Compute one `fs` for all cards (the minimum over the row) so the take figures share a size. Use tabular figures (`OpenType tnum` on the display font via `FontVariation.opentype_features`). | `_difficulty_card` l.792-795 |
| C16 | polish | ha_mid_t0_s2_1280x720 (527,151,227,230) | The focused card lifts 4 px. Its eyebrow and title move with it, but the neighbours' baselines don't, so the row looks misaligned in stills. That's acceptable, but the lifted card's glow is clipped at the tab bar's bottom hairline (y=135). | Clip nothing: draw the tab hairline before the cards, or reduce the glow spread to 10 px. | `card()` l.1269, `Ui.tabs` |

## 3. Intel tab (`hideout_lounge.gd: draw_intel / _draw_schematic`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| I1 | high | ha_late_t1_s0_1920x1080 (980,235,885,740) | For a dealt (sealed) contract, the "On the tablet" panel is completely empty except the chips. It looks broken. | Draw the same `SEALED` placeholder as the Contracts detail (rooms and stamp), plus `Intel you buy shows on the tablet at the briefing`. | `draw_intel` / `_draw_schematic` (no dealt branch) |
| I2 | high | ha_mid_t1_s0_1280x720 (665,240,570,308) | Unscouted training: a 120 px map stub sits at the top-left of a 570×308 black box. `UNSCOUTED` is DIM×0.25 on near-black, a contrast of 1.48:1. | Centre the schematic in the box (`o = r.get_center() - map_size/2`). Draw `UNSCOUTED` at alpha 0.55 (≥3:1, display size). Hatch the fog area at 6% white instead of solid black. | `_draw_schematic` l.271-312 |
| I3 | medium | ha_mid_t1_s0_1280x720 (480,226,90,18) | `0 / 4 BOUGHT` counts Insider Tip, which can't be bought on this job (`NO SECRETS ON THIS JOB`). | The denominator should count only buyable entries for the contract. | `draw_intel` l.192 |
| I4 | medium | ha_mid_t1_s0_1280x720 (55,225,20,30) and (595,225,20,30) | The contract switcher uses ASCII `<` and `>` (bold 16). The same pattern appears in the Armory value rows and on the Jobs buttons. | Use a chevron glyph (`Ui.chevron(ci, c, dir, 6, col)`, 1.5 px stroke) or `‹ ›`. Use the same helper everywhere (see A6, J5). | `draw_intel` l.189-190 |
| I5 | medium | ha_mid_t1_s0_1280x720 (89,210,240,20) | `FOR TRAINING HEIST 3 · MUSEUM` is set in a body font in ALL CAPS at 13 px, which is not an eyebrow style. | Use `Ui.eyebrow(...)` (spaced caps, 11 px), or sentence case: `Training heist 3 · Museum`. | `draw_intel` |
| I6 | medium | ha_mid_t1_s0_1280x720 (40,290,590,320) | Four intel rows at an 82 px pitch with 36 px icons. Two thirds of each row is air, while the description of each intel isn't shown. | Pitch 64 px, and add a 12 px TEXT_DIM description line under each name (`it.desc`). Or keep the pitch and use the space for that line. | `draw_intel` |
| I7 | polish | ha_mid_t1_s0_1280x720 (480,560,130,16) | `NO SECRETS ON THIS JOB` is in ALL CAPS at 10 px, while the prices are 15 px headings. | Sentence case, 12 px, TEXT_DIM: `No secrets on this job`. | `draw_intel` l.~220 |
| I8 | polish | ha_mid_t1_s0_1280x720 (55,622,220,16) | `(hold TAB)` is hard-coded, which is wrong for pads and remapped keys. | `menu_glyph("TAB")`, the same as the T glyph in the Lab. | `draw_intel` |
| I9 | polish | ha_mid_t1_s0_1280x720 (672,600,265,26) | The `LAYOUT GUARDS CAMERAS TIP` legend chips in their off state are DIM 0.6 on INK_2 (3.45:1). | Off-state text alpha to 0.8 (5.2:1). Add a 1 px LINE_HI outline so the chip still reads. | `draw_intel` |

## 4. Armory (supply grid, loadout, seat picker)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| A1 | high | ha_late_t2_s9_1280x720 (52,200,635,435) | Owning Mk II gives the card a gold "marked" border, and focus is also a gold border. With every Mk II owned, the focused card (Cardboard Box) is only distinguishable by its glow. | Draw the Mk II mark as a `MK II` corner badge (GOLD, 8 px) or a 2 px gold top edge, not a full border. Keep the full gold ring for focus only. | `_draw_armory` l.893 (`card(..., mk2)`), `card()` l.1269 |
| A2 | high | ha_late_t2_s9_1280x720 (740,314,175,14) | The kit capacity reads `KIT 15 / 5` with five gold pips: an over-cap state shown as normal. (The late profile forces it, but saves or sync could reach it too.) | When `used > cap`: label in DANGER, pips all DANGER, and the toast/footer says `Over the kit limit: drop a charge`. Clamp in `Progression.kit_used` validation. | `_draw_armory` l.928-933 |
| A3 | medium | ha_mid_t2_s0_1280x720 (735,205,490,320) | The loadout rows have an uneven vertical rhythm. Row tops at 720p: 205, 242, 279, (kit bar 316), 340, 377, 414, (rule 447), 458, 494. Steps are 37/37/37/24/37/37/44/36. The kit bar is wedged in. | Give the kit bar a full 33-unit row. Put an 8-unit gap above the ECHO rule and 8 below (same as the kit bar). With 8 rows plus the bar at 33, this still fits above `dtop`. | `_draw_armory` l.926-938 |
| A4 | medium | ha_mid_t2_s0_1280x720 (1135,340,80,180) | The right edges don't line up: charge dots end at `row.end.x-80+3*16` (1188 at 720p), but the Extra Loop Cell toggle ends at `row.end.x-22` (1211). | Anchor both to `row.end.x - 22`. Dots: `pc = Vector2(row.end.x - 22 - 6 - (2-k)*16, cy)`. | `_draw_armory` l.977-979, l.989 |
| A5 | medium | ha_mid_t2_s0_1280x720 (735,535,500,108) | The detail box is cramped. The body is 11 px and the COUNTER and MK II lines are 10 px (below `T_SMALL` 12). The last line's baseline is 9 px above the box bottom, and the box is 8 px above the panel bottom. `COUNTER` text is DANGER×0.85 lerped to DIM, a contrast of about 3.9:1. | Body to 12 px. COUNTER and MK II to 11 px, with baselines at `dr.size.y-28` and `-12`. Box bottom inset 12. COUNTER colour `Color(1.0,0.52,0.5)` (≥5:1 on INK_1). Or give the detail box more height by tightening A3. | `_draw_armory` l.1022-1034 |
| A6 | medium | ha_mid_t2_s0_1280x720 (820,240,10,20) | The focused row's arrows are ASCII `<` `>` (bold 13). The left one at `vx-16` sits 4 px from the icon tile. | Use the chevron helper (see I4). Left arrow at `vx - 20`. | `_value_row` l.1053-1055 |
| A7 | medium | ha_mid_t2_s0_1280x720 (740,495,320,24) | The Extra Loop Cell row is labelled `CREW`, and its value reads `Extra Loop Cell: Leave it` / `Bring it`. That's awkward, and the label is wrong (it's a single crew-wide consumable). | Label `CELL`. Value `Extra Loop Cell`, with the toggle saying it (the state goes in a TEXT_DIM sub: `Adds one loop · 1 in stock`). | `_draw_armory` l.913, l.985-987 |
| A8 | medium | ha_mid_t2_s0_1280x720 (820,410,30,30) | An empty kit slot is a blank 28 px box with `Empty slot` beside it, with no affordance. | Draw a `+` (1.5 px, DIM) in the empty tile. Change the text to `Empty · A / D to pick` when focused. | `_value_row` l.1048-1049 |
| A9 | polish | ha_mid_t2_s0_1280x720 (52,200,650,435) | Card names wrap at 12 px when `text_w > cr.size.x-62`. Smoke Charge, Door Wedge, Speed Skates, Cardboard Box and Extra Loop Cell wrap. Decoy Egg doesn't, so title baselines differ by 13 px across a row (y 224 vs 237). | Always reserve two lines and top-align the name at y+26, or shrink the icon disc to 32 px (nw +4) so most names fit one line. | `_draw_armory` l.896-899 |
| A10 | polish | ha_mid_t2_s0_1280x720 (390,382,60,16) | The locked reason `Rank 6` is DIM 0.8 at 11 px and the lock glyph is DIM 0.6. The Workshop's locked cards show no reason at all (W2). | Keep this, but make the glyph alpha 0.8 so it matches the text. Use the same treatment in the Workshop and the Lab. | `_draw_armory` l.901-903 |
| A11 | polish | ha_mid_t2_s0_1280x720 (735,165,500,25) | The SUPPLY panel has a subtitle, but LOADOUT has none (unless it's mid-heist), so the headers look unbalanced. | LOADOUT sub: `Player %s · tools are the crew's`. | `_draw_armory` l.906 |
| A12 | polish | ha_mid_t2_s0_1280x720 (1140,545,80,14) | `Kit points ■■` is 10 px with 7 px squares that aren't explained. Kit points are also the units of `KIT 3 / 4`, but the two use different pip shapes (10×6 bars vs 7×7 squares). | Use the same 10×6 bar pip in both places, and the label `Uses 2 kit points`. | `_draw_armory` l.1017-1021 |
| A13 | polish | ha_mid_t2_s0_1280x720 (820,205,40,30) | Seat picker: solo shows one chip and the `PLAYER` row is focusable, which does nothing in solo. Online, `You` is 11 px at `vx+4`, touching the last chip's focus ring (ring grow 3 → 1 px gap). | In solo, skip the seat row in navigation, or dim it (`PLAYER A · solo`). Put `You` at `vx + 10`. | `_draw_armory` l.956-967, `_armory_nav` |
| A14 | polish | ha_mid_t2_s0_1280x720 (60,265,40,20) | The stock badge `×3` sits at 26 px from the left while the price is 14 px from the right edge, an asymmetric inset. | Badge centre x to `14 + badge_w/2`. | `_draw_armory` l.906 (`Vector2(26, ...)`) |

## 5. Workshop and Echo Lab (`_draw_grid_shop`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| W1 | high | ha_mid_t4_s3_1280x720 (36,230,1208,295) | The Echo Lab has three echo cards of 390×290 px, each holding a 60 px icon, a name and a price, so about 80% of the card is empty. The Lab's 5-column `_cols` doesn't match the 3-card layout. | Cap the card height at 180 and width at 300, and centre the row. Use the freed band for the selected echo's long description and a `Slot it` button. Or lay out 3 cards with 2 `Coming soon` silhouettes so the shelf reads as five. | `_draw_grid_shop` l.1107-1108, `_cols` l.152 |
| W2 | high | ha_new_t3_s4_1280x720 (560,236,160,90) etc. | Locked Workshop cards show only a 6 px lock and a 45%-alpha name (TEXT 0.45 on INK_2, 4.09:1, below AA at 11 px). There's no reason on the card. The Armory shows `Rank 6` on the card. | Name alpha to 0.6. Add the reason line (`Tier II`) in DIM 0.8 at 10 px where the price goes, the same as the Armory. | `_draw_grid_shop` l.1124-1133 |
| W3 | high | ha_mid_t4_s3_1280x720 (628,676,60,22) | The footer shows an `ENTER` keycap with an empty label when the selected echo is owned (`_enter_label` returns `""`). | Return `Slot it` / `Unslot` for owned echoes (if slotting happens here), or hide the ENTER hint entirely when the label is empty. | `_enter_label` l.499-501, `Ui.footer` |
| W4 | medium | ha_new_t3_s4_1280x720 (980,585,130,16) | The detail says `Needs Workshop tier I` when the player already has tier I. | Only show `Needs …` when unmet. When met, show `Workshop tier I`, or nothing. | `_draw_grid_shop` l.1162-1168 |
| W5 | medium | ha_mid_t3_s0_1280x720 (56,186,30,24) | The Workshop tier is shown as a lone heading `I`, which reads as a cursor or bar. | `Tier 1 of 3` in the heading, or Roman numerals with the word: `TIER I`. Pips stay. | `_draw_grid_shop` l.1066 |
| W6 | medium | ha_mid_t3_s0_1280x720 (735,236,160,90) | Mk II upgrade cards are labelled just `Smoke Charge`. Only a 6 px chevron in the icon says Mk II, so it's easy to read as "buy a Smoke Charge" here. | Add a `MK II` badge (8 px GOLD) under the icon, or name `Smoke Charge II`. The name trim at l.1127 is the cause. | `_draw_grid_shop` l.1127 |
| W7 | medium | ha_new_t4_s0_1280x720 (36,230,1208,420) | The locked Lab overlay is only about 85% opaque. Text underneath shows through (`ECHO LAB (CREW RANK 5)`, `ECHO TRIM`), and the focused card's cyan glow bleeds out of the scrim at the left. | Overlay at INK_0 0.94. Skip drawing the cards and detail entirely when `lab_locked` (draw the silhouettes only). | `_draw_grid_shop` (lab_locked overlay) |
| W8 | medium | ha_new_t3_s4_1280x720 (980,175,252,36) | `UPGRADE TO TIER II $2,000` isn't visibly focusable (no state in s0-s8), and when unaffordable the price is DANGER×0.85 (3.96:1, below AA). | Give the upgrade a focus ring via `card()` with its own entry index. The unaffordable colour should be `Gfx.DANGER` at full alpha (5.09:1) everywhere (`_status` l.552). | `_draw_grid_shop` l.1078-1082, `_status` l.552 |
| W9 | polish | ha_mid_t4_s3_1280x720 (120,604,780,16) | The echo descriptions contain a double space (`loop.  Used in the briefing (T).`). The key glyph goes in parentheses mid-sentence. | Single space, with the key as a keycap: `Used in the briefing:` + `Ui.keycap("T")`. | `_draw_grid_shop` l.1153-1154 |
| W10 | polish | ha_mid_t4_s3_1280x720 (36,156,1208,62) | Echo slot strip: `EMPTY` is a heading at 18 in DIM 0.7, and the blurb starts at x=333 (not aligned to any column below). | Blurb x = first card's x + 24 (aligned to the card text column), or right after the value + S6. `EMPTY` to sentence case `Nothing slotted` (matches the Armory). | `_draw_grid_shop` l.1089-1096 |
| W11 | polish | ha_mid_t3_s0_1280x720 (36,236,1208,305) | The Workshop grid uses a 14-unit gap, while every other grid uses `Ui.S4` (16). The last row leaves an empty 7th cell. | Gap to `Ui.S4`. Centre the last row, or fill the cell with a `More at Tier III` ghost card. | `_draw_grid_shop` l.1100 |
| W12 | polish | ha_mid_t3_s0_1280x720 (60,296,110,12) | Compact card names drop to 9 px when they don't fit at 11 (`Tension Wrench Set`, `Police Scanner`), so sizes are mixed within a row. | Allow two lines at 11 px (`draw_multiline_string`, max 2) and never go below 11. | `_draw_grid_shop` l.1128-1129 |

## 6. Crew tab (perks, `hideout_lounge.gd: draw_crew`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| P1 | high | ha_late_t5_s0_1920x1080 (80,280,180,50) | With two-digit points, `39 / 50` runs into `Free` (fixed `sx + 74`), giving `50Free`. | Place `Free` at `sx + text_w(heading, "%d / %d", 24) + 8`. | `draw_crew` l.370-371 |
| P2 | high | ha_mid_t5_s0_1280x720 (56,190,220,30) | `5 / 5 Free` with five empty pips reads as "all used". The pips are drawn `GOLD if i < spent`, so the pips show *spent* while the number shows *free*. The two disagree. | Show one quantity: `5 free · 0 / 5 spent`, with the pips filled for spent. Or number = spent: `0 / 5 spent`. | `draw_crew` l.370-373 |
| P3 | high | ha_late_t5_s0_1920x1080 (280,295,280,25) | The pips are capped at `mini(pts, 12)`, so at 50 points the 12 pips show 11 spent, which is false. Also, only four perks are on sale, so `39` points can never be spent. That's the dead currency of an endgame player. | Above 12 points, draw a bar (`Ui.meter`) instead of pips. Cap the displayed points at the total cost of the perks on sale, or show `All perks unlocked` when every perk is on. | `draw_crew` l.372-373, `Progression.perk_points` |
| P4 | medium | ha_mid_t5_s0_1280x720 (36,243,1208,380) | Perk cards are 178 px tall for a two-line description. The bottom 40-50% of each card is empty. | Card height to `minf(128, …)`, then use the spare band for a third row once more perks go on sale, or vertically centre the content in the card (`oy`). | `draw_crew` l.388 |
| P5 | medium | ha_mid_t5_s0_1280x720 (36,420,1208,24) | The gaps are uneven: the column gap is 18 px at 720p and the row gap 24 px. Strip to grid is 16. | One gap everywhere (`Ui.S4`): the row offset is `ch + gap`, so the 24 comes from the lifted focus card's shadow. Check `card()` lift; use `gy + (i/2)*(ch+gap)` with `gap = S4` (it is) and remove the extra 4 px lift on the focused perk card, or apply the lift as transform only. | `draw_crew` l.385-392, `card()` |
| P6 | medium | ha_mid_t5_s0_1280x720 (155,525,450,20) | Descriptions use an ASCII arrow (`55% -> 68% speed`). | `55% → 68%` (U+2192). Catalog `desc` strings. | `progression.gd` CATALOG `packmule` |
| P7 | medium | ha_mid_t5_s0_1280x720 (565,270,45,20) | The off toggle track is white 0.12 on INK_2, 1.40:1 (below the 3:1 non-text minimum). The knob is DIM. | Track off: `Color(1,1,1,0.22)` plus a 1 px `LINE_HI` outline (≥3:1 against the card). | `_switch` l.162 |
| P8 | polish | ha_mid_t5_s0_1280x720 (155,298,80,14) | Point cost pips are GOLD 0.35 (unowned) at 8×8, and `1 POINT` is 10 px in ALL CAPS body font (not an eyebrow). | `Ui.eyebrow("1 POINT", 10)`. Unowned pips GOLD 0.55. | `draw_crew` l.410-414 |
| P9 | polish | ha_mid_t5_s0_1280x720 (1078,170,150,44) | RESPEC is a two-line button (`RESPEC` / `Free`) at 12/12, with the sub-line 3 px from the bottom edge. When nothing is spent it's dimmed, but it's still focusable and the footer still says `Respec (free)`. | Single line, `Respec · free`, centred. Skip it in navigation when `spent == 0`. | `draw_crew` l.377-382, `_enter_label` l.507 |
| P10 | polish | ha_mid_t5_s0_1280x720 (410,182,360,18) | The strip blurb is at `sx + 320`, a magic number. It isn't centred and doesn't align with the card text column (x+108). | Align it to the second card column (`32 + cw + gap + 108`), or centre it between the points block and RESPEC. | `draw_crew` l.374 |

## 7. Wardrobe (`hideout_lounge.gd: draw_wardrobe`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| D1 | medium | ha_mid_t6_s0_1280x720 (36,560,450,100) and (500,560,745,92) | The lounge preview panel's bottom is at y=592 virtual, but every other panel ends at `BOTTOM` = 586, so it hangs 6 px (7 px at 720p) below the detail box beside it. | `PREVIEW := Rect2(32, 140, 404, 446)`. Shift the outfit strip `by` with it (it's relative, so this is automatic). | `hideout_lounge.gd` l.13 |
| D2 | medium | ha_mid_t6_s0_1280x720 (565,350,100,20) | Long look names shrink (`Beanie: Midnight` at 10-11 px while the neighbours are 13), so text sizes are mixed in the grid. | Never shrink below 12. Wrap to two lines (`draw_multiline_string`, width `cw-68`, 2 lines, top at y+30), or put the colour after the name as a sub-line (`Beanie` / `Midnight`). | `draw_wardrobe` l.526-529 |
| D3 | medium | ha_mid_t6_s0_1280x720 (40,575,440,80) | The outfit strip's `OUTFIT` is body font at 9 px, not an eyebrow, and the slot labels are 8 px. That's below any readable size (8 virtual = 8.9 px at 720p). | `Ui.eyebrow("OUTFIT")` at 10. Slot labels 10 px, DIM 0.9. Increase `by` spacing to 90. | `draw_wardrobe` l.471-484 |
| D4 | medium | ha_mid_t6_s0_1280x720 (502,205,175,100) | With focus on the category row, the first card still has a gold border (the "worn" mark), which reads as focus. | Worn: `WEARING` pill only (already there). Drop the `marked` border, or make it GOOD at 0.5 alpha. Reserve full gold for focus. | `draw_wardrobe` l.523 (`card(..., worn)`) |
| D5 | medium | ha_mid_t6_s0_1280x720 (502,205,740,340) | Card statuses use three styles: the `WEARING` pill, `OWNED` (bold 12 GOOD) and prices or `EARN IT` (heading 15). | One baseline and one size for all states (heading 13), with `WEARING` as the only pill. `EARN IT` should say what earns it (`6 mastery stars`, from `cosmetic_reason`). | `draw_wardrobe` l.532-545 |
| D6 | polish | ha_mid_t6_s0_1280x720 (385,170,85,20) | `A Player A` shows the seat letter twice. | Chip only, with `Your look` beside it. Online: `Player A (you)`. | `draw_wardrobe` l.456-460 |
| D7 | polish | ha_mid_t6_s0_1280x720 (502,158,490,40) | Category chips: the current one is a gold fill and the focused one has a gold outline at 1.5 px. With both on HATS, the focus ring is invisible on the fill. | Focus ring outside the fill: `r.grow(3)`, 2 px, GOLD_HI. | `draw_wardrobe` l.494-497 |
| D8 | polish | ha_mid_t6_s0_1280x720 (1160,168,85,16) | `1 / 11 OWNED` is body font in ALL CAPS. Its baseline (TOP+30) is 2 px below the chip labels' centre. | `Ui.eyebrow("1 / 11 OWNED")` with baseline at TOP+29. | `draw_wardrobe` l.506-508 |
| D9 | polish | ha_mid_t6_s0_1280x720 (500,570,745,82) | The category detail is instructional jargon: `A / D picks a category, S goes to the looks.` | `Browse hats. Your crew sees your look online.` The keys already sit in the footer. | `draw_wardrobe` l.574-578 |
| D10 | polish | ha_mid_t6_s0_1280x720 (140,440,240,80) | The pedestal ring is saturated yellow, and its glow is brighter than the GOLD accent. It competes with the focus colour. | Ring alpha 0.6 and glow 0.35, or tint it with the player colour. | `_ensure_preview` / pedestal material |

## 8. Fence

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| F1 | high | ha_late_t7_s0_1280x720 (36,200,606,450) | The sell list draws every owned item at a 34 px pitch with no clip or scroll. A late save has about 30 sellables: they run past the panel (11 visible) and there's no scroll hint. Focus can move to invisible rows. | Virtualise: `first = clamp(sel - visible + 2, 0, n - visible)`, draw rows from `first`, and draw fade masks with `▲ N more` / `▼ N more` (11 px DIM) at the top and bottom. Clip to the panel. | `_draw_fence` l.1201-1218 |
| F2 | high | ha_new_t7_s99_1280x720 (574,676,160,22) | At Heat 0 the footer says `Pay the Cleaner` and the card offers it, but there is nothing to pay. | When `heat == 0`, the footer label is `—`/hidden, and the card says `Nothing to clean`. Pressing it should toast instead of offering a payment. | `_enter_label` l.515, `_draw_fence` l.1240-1245 |
| F3 | medium | ha_late_t7_s0_1280x720 (680,240,190,22) vs header (1160,52,80,14) vs contracts (920,465,105,8) | Heat is drawn three ways: 35×18 blocks here, 12×12 squares in the header and 16×6 dashes in the Contracts panel. | One `Ui.heat_pips` style (12×6, r 2), with only the scale varying. | `_draw_fence` l.~1235, `_chip_heat`, `_draw_status` |
| F4 | medium | ha_late_t7_s0_1280x720 (1172,215,50,16) | `HEAT -1` uses a hyphen-minus. | `HEAT −1` (U+2212). Also on the receipt (`%+d` → replace `-` with `−`). | `_draw_fence` l.1240, `payout_ui.gd` l.322 |
| F5 | medium | ha_late_t7_s0_1280x720 (680,430,560,190) | Recent job names have no truncation. `The Copperline Reserve Extended Night Vault` ends 30 px from the amount, and a longer one will overlap it. The 5 heat pips per row have no label. | Clip the name to `amount_x - 16` with an ellipsis (`Gfx.ellipsize`). Replace the pips with a `Heat 5` text tag, or add a column eyebrow `HEAT`. | `_draw_fence` recent-jobs loop |
| F6 | medium | ha_new_t7_s99_1280x720 (40,200,600,450) | The empty states disagree: `Nothing to sell yet.` is centred in a 450 px void, while `No jobs yet. Pick a contract.` is top-left. | Both should be centred with an icon (32 px, DIM 0.5) and a one-line call to action: `Buy kit in the Armory. The fence takes it back at 50%.` | `_draw_fence` l.1199-1200 |
| F7 | polish | ha_late_t7_s0_1280x720 (320,215,80,16) | `×99 in stock` sits at a fixed x+250, in 11 px body. Owned tools say `Owned` in the same column but in a different tone. | 12 px, right-aligned to `amount_x - 24` so the two text columns balance. | `_draw_fence` l.1211-1212 |
| F8 | polish | ha_late_t7_s0_1280x720 (680,300,560,70) | The Cleaner card has about 50 px of dead band under the `Payout ×1.5 …` line. At Heat 0 the `Some crews keep it high on purpose` copy is irrelevant. | Card height fitted to the content (bottom = last line + 24). At Heat 0, drop the second line. | `_draw_fence` cleaner block |
| F9 | polish | ha_late_t7_s0_1280x720 (580,215,45,20) | Sell values (`+$30`) are proportional display figures, so the `$` jiggles by 1-2 px between rows even though the text is right-aligned. | Tabular figures for money columns (see C15). | `_draw_fence` |

## 9. Jobs board (`modes_ui.gd`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| J1 | high | ha_mid_jobs_m0_1280x720 (55,410,790,140) | The modifier icons are single letters in circles (`L 1 Q G 2 S $ ?`). `Q` and `S` look exactly like the keycaps for tab switching and moving, and the set looks placeholder. | Draw vector glyphs per modifier (bulb-off, 1, muted-speech, glass, two-shields, stopwatch, bag, ghost) through `ItemIcons` or a `ModIcons.draw()`. Keep the disc. | `draw_mod_icon` l.284-288, `Modes.MUTATORS[*].icon` |
| J2 | medium | ha_mid_jobs_m0_1280x720 (690,425,120,22) | Mod names shrink to fit (`GLASS CANNON` and `DOUBLE PATROLS` at 9-10 px, the rest at 13), so sizes are mixed in the grid. | Never below 12. Wrap to two lines and move `+N% payout` to a corner badge. Or widen the tiles: the side column is 318 px for a two-line blurb, so take 60 px from it. | `_mod_tile` l.270-273, `_draw_contract` l.296 |
| J3 | medium | ha_mid_jobs_m0_1280x720 (890,580,170,30) | `PAYOUT BONUS +0%`: the eyebrow baseline is `end.y-30` but the value is display 26 at `end.y-22`, so they sit on different baselines with a 4 px gap. | Value at `x + eyebrow_w + 12`, with baselines aligned (`end.y - 26` for both, value display 22). | `_draw_contract` l.319-320 |
| J4 | medium | ha_mid_jobs_m0_1280x720 (500,520,130,20) | Inactive mod `+N% payout` is GOLD 0.5 on INK_2, 3.52:1, below AA at 12 px. | GOLD 0.7 (≈5.6:1). | `_mod_tile` l.276 |
| J5 | medium | ha_mid_jobs_m1_1280x720 (427,594,166,40), ha_mid_jobs_modfocus (982,585,242,42) | The button labels use an ASCII chevron (`PLAY  >`, `START A SPREE  >`, `PICK A DIFFICULTY  >`, `PLAY THE JOB  >`). | The chevron helper from I4, drawn 8 px right of the text. | `modes_ui.gd` l.324, 359, 414, 499 |
| J6 | medium | ha_mid_jobs_m1_1280x720 (645,405,520,20) | The Best Runs column headers are unevenly spaced (`[0,26,120,190,250,340,420]` gives gaps of 94/70/60/90/80), so `LOOPS LOOT` crowd together. The header row also shows even when there are no runs. | Even columns: `# 0, SCORE 28, TIME 128, LOOPS 218, LOOT 298, STEALTH 388, CREW 478` (right-align the numeric columns). Hide the header row in the empty state. | `_draw_daily` l.366-371 |
| J7 | medium | ha_mid_jobs_m1_1280x720 (975,312,110,18) | `Sprees finished: 0` is drawn in the spree accent (red), so a neutral stat reads as an error. | The stats sub-line in TEXT_DIM 0.9. Use the accent only for live states (`Spree Heat 2`). | `_mode_card` l.262 |
| J8 | medium | ha_mid_jobs_modfocus_1280x720 (60,410,800,20) | The body text has `THE BIG SCORE` in caps, while the card says `Big Score`. | `the Big Score` everywhere in body copy. Keep the caps only for the stage header (l.429). | `_draw_spree` l.397 |
| J9 | polish | ha_mid_jobs_m1_1280x720 (55,470,24,24) | Daily detail: the modifier disc `Q` appears next to `NO TALKING +10%`, the same letter-glyph problem as J1. | See J1. | `_draw_daily` |
| J10 | polish | ha_mid_jobs_m0_1280x720 (890,420,330,60) | The side copy is jargon-heavy: `Pick the difficulty in CONTRACTS (or on the title / lobby).` | `Modifiers apply to any contract. Pick its difficulty next.` | `_draw_contract` l.315 |
| J11 | polish | ha_mid_jobs_m1_1280x720 (55,550,220,14) | `First clear today: +$600 and +120 rep.` is 11 px GOOD. It's the most motivating line, but the smallest. | 13 px bold GOOD, with an 8 px gap above. | `_draw_daily` |
| J12 | polish | ha_mid_jobs_m1_1280x720 (36,560,575,40) | The left detail has dead space between the share code (y≈550) and the PLAY button (y≈595), and the button isn't aligned to the right panel's rows. | Anchor the content to the top and the button to the bottom-right with S5 insets. Put the record (best score / rank) in the free band. | `_draw_daily` |
| J13 | polish | ha_mid_jobs_m1_1280x720 (165,380,110,14) | The date shows as `2026-12-22 (UTC)`, an ISO format with a parenthetical. | `Tue 22 Dec · resets in 5 h` (the reset countdown is more useful). | `_draw_daily` |

## 10. Payout receipt (`payout_ui.gd`)

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| R1 | high | ha_mid_r_win_first_rankup_1280x720 (655,605,300,30) | When Heat changed, the `FIRST CLEAR +100 REP` badge (y+74) overlaps the Personal Cut nudge line (`r.end.y-60`). The text collides. | Move the badge into the REP column under the rank bar (`x0, y + 78`). Or add 20 to `FOOT` when `first` and move the nudge to `r.end.y - 50`. | `_draw_footer` l.341-343, `_draw` l.98, `FOOT` l.68 |
| R2 | high | ha_mid_r_bust_1280x720 (0,0,1280,720) | The scrim is light enough that the title screen (`ECHO LOOP`, the menu and the job cards) reads clearly around the receipt, which is distracting. The menu items look selectable. | `Ui.scrim` alpha to 0.82 for the receipt, plus a 6 px blur (`BackBufferCopy` and a blur shader) if it's cheap. | `_draw` l.77 |
| R3 | high | ha_jit_receipt_countup_{0,1,2}_1280x720 (560,75,160,65) | The big count-up number is centred proportional text. Its left edge moves 574→576→575 and right 704→706→704 between three consecutive frames: a visible 1-2 px wobble. | Tabular figures (`tnum`) for `Ui.display_c` money, or anchor on the final width: compute `w_final = text_w(money(net))` once and draw left-aligned at `cx - w_final/2`. | `_draw_won` l.148 |
| R4 | medium | ha_mid_r_win_first_rankup_1280x720 (318,24,644,672) | At 720p the receipt is 671 px tall, leaving 24 px top and bottom margins, which feels jammed against the window. | Clamp the height to `H - 2*S6` (≤584) and tighten the row pitch from 20 to 19 when `_end + FOOT > 584`. Or drop the stars row into the header line. | `_draw` l.81 |
| R5 | medium | ha_new_r_out_1280x720 (450,120,380,30), ha_mid_r_bust (480,95,320,30) | The header line (`WALKED AWAY · …`) sits 8-12 px above the stamp, and the stamp's glow covers it. `BUSTED` also appears twice (header and stamp). | Lost receipts: drop the result word from the header (`THE NIGHT SHIFT · 3 LOOPS`). Header y to `r.position.y + 28`, stamp to `+80`. | `_draw` l.88-90, `_draw_lost` l.237 |
| R6 | medium | ha_mid_r_bust_1280x720 (358,255,565,80) | KIT LOST lists each item but there's no total. | Add a bold `Total` row after the rule: `-$470`. | `_draw_lost` after l.270 |
| R7 | medium | ha_new_r_out_1280x720 (358,360,560,70) | A walk-away with nothing used still says `Only the gadgets your final timeline used are gone.` | When `lost` is empty: `Nothing was used, so nothing is gone.` | `_draw_lost` l.283-285 |
| R8 | medium | ha_mid_r_win_first_rankup_1280x720 (705,525,30,24) | Heat delta `-1` uses a hyphen-minus (`%+d`). | Replace `-` with `−` (U+2212) in `dtxt`. The same for money: `-$250` → `−$250` in `_row` amounts. | `_draw_footer` l.321, `_draw_won` l.209 |
| R9 | medium | ha_mid_r_win_first_rankup_1280x720 (658,575,170,18) | After Heat drops, the line shows the new level's penalty (`Cameras sweep 20% faster`) in the same tone as a warning, with no level named. | `Heat 2: cameras sweep 20% faster`, in TEXT_DIM, and GOOD when it dropped. | `_draw_footer` l.326-327 |
| R10 | polish | ha_mid_r_win_first_rankup_1280x720 (405,212,180,18) | The multiplier shows `×1.00 contract` with two decimals. Everywhere else uses one (`×1.6`). | `"×%.1f contract"`. | `_draw_won` l.170 |
| R11 | polish | ha_mid_r_win_first_rankup_1280x720 (520,485,250,22) | The stars and the `Escaped in loop 2 · par 2` text are positioned from `cx` with magic offsets (`cx-92`, `cx-30`), so the group isn't centred when the text length changes. | Measure the text: `gw = 3*20 + 12 + text_w`, start at `cx - gw/2`. | `_draw_won` l.228-231 |
| R12 | polish | ha_mid_r_bust_1280x720 (358,535,250,30) | Rank-bar caps: `Ui.meter` with rounded caps is drawn twice (gold, then grey on top for `f0`). The grey "before" segment's right cap is rounded, so a notch shows at the join. | Draw the `before` segment square-ended on the right (`Ui.meter(..., caps=false)`), or draw the gain as a separate rect starting at `f0`. | `_draw_footer` l.311-312 |
| R13 | polish | ha_mid_r_win_first_rankup_1280x720 (358,560,160,16) | `RANK UP!  CREW RANK 3` is bold 12, the same size as the plain `CREW RANK 3`. The rank-up moment has no emphasis beyond colour. | When up: a `Ui.badge("RANK UP", GOLD)` plus display 18 `Crew Rank 3`, and a 0.3 s scale pop on reveal. | `_draw_footer` l.307-308 |
| R14 | polish | ha_new_r_out_1280x720 (590,550,100,16) | `Personal Cut $0` appears alone (no looks affordable), so it reads as unexplained. | Hide the line when `looks == 0 and cut_each == 0`. Otherwise `Your cut: $615`. | `_draw` l.98-101 |
| R15 | polish | ha_mid_r_win_first_rankup_1280x720 (358,460,200,16) | `CREW FUND 70%` and `+$1,225`: the value sits at baseline y+27 and the eyebrow at y+26 (1 px off). The right group repeats this. | Use the same baseline (y+27) for the eyebrow and value. | `_draw_won` l.216-223 |
| R16 | polish | ha_mid_r_win_first_rankup_1280x720 (508,655,270,26) | The keys row ends with lowercase `"close"` passed in (it's capitalised at draw). The source is mixed case (`"To the hideout"`, `"close"`). | Pass sentence case in the source: `"Close"`. Do the same for the hideout footer `["tabs","move","settings","back"]` and the `_enter_label` returns `buy/upgrade/change/select/browse/worn`. Then nothing depends on the helper's capitalisation. | `_draw` l.105, `_draw_footer` (hideout) l.483, `_enter_label` |

## 11. Toasts and confirmations

| # | Sev | Shot (crop) | Flaw | Exact fix | Code |
|---|---|---|---|---|---|
| T1 | medium | ha_mid_toast_good_1280x720 (440,620,400,40) | Toast text is `Bought Smoke Charge  (-$60)`, with a double space and a hyphen minus. | `Bought Smoke Charge · −$60`. Draw the amount in DANGER and the name in TEXT. | `_activate` (toast strings) l.274-357 |
| T2 | medium | ha_mid_toast_bad_1280x720 (440,620,400,40) | The toast (y=574) sits in the 6 px gap between the content (`BOTTOM` 586) and the footer, overlapping the bottom row of cards in Armory, Fence and Crew. | Anchor it above the footer at `BOTTOM - 6` with a solid INK_1 backing and a 12 px shadow, or draw it over the footer area (y=618) and fade the footer while it shows. | `_draw_footer` l.488 |
| T3 | polish | (code) | There are no confirmation dialogs for big spends (Workshop tier $8,000, Cleaner, Respec). One ENTER spends it at once. | For spends ≥ 25% of the fund, or ≥ $2,000, route through `game.ask_confirm(title, body, "BUY", cb)` (already used for leaving a heist). | `_activate` `tier` / `cleaner` branches |

---

## Counts

| Screen | High | Medium | Polish | Total |
|---|---|---|---|---|
| Header and tabs | 2 | 2 | 5 | 9 |
| Contracts | 2 | 8 | 6 | 16 |
| Intel | 2 | 4 | 3 | 9 |
| Armory and seat picker | 2 | 6 | 6 | 14 |
| Workshop and Echo Lab | 3 | 5 | 4 | 12 |
| Crew | 3 | 4 | 3 | 10 |
| Wardrobe | 0 | 5 | 5 | 10 |
| Fence | 2 | 4 | 3 | 9 |
| Jobs board | 1 | 7 | 5 | 13 |
| Receipt | 3 | 6 | 7 | 16 |
| Toasts and confirmations | 0 | 2 | 1 | 3 |
| **Total** | **20** | **53** | **48** | **121** |

## Shared fixes (one change, many items)

1. **Numerals:** a `Progression.num()` thousands helper (H2, H1), en dash for ranges (C3), U+2212 minus (F4, R8, T1), and tabular figures on the display and heading fonts via a `FontVariation` with `tnum` (C15, F9, R3).
2. **Chevrons:** a `Ui.chevron()` helper to replace the ASCII `<` `>` (I4, A6, J5).
3. **Focus vs marked:** `card(marked=true)` should never use the focus colour (A1, D4). Use a corner badge or a top edge.
4. **Minimum text size:** 11 virtual px for any text and 12 for body (A5, D3, J2, W12, P8). Replace the shrink-to-fit loops with two-line wrapping (A9, D2, J2, W12).
5. **AA alphas:** TEXT_DIM ≥ 0.8, TEXT ≥ 0.6, GOLD ≥ 0.7 and DANGER at full alpha for text on INK_1 and INK_2 (C9, W2, W8, J4, I9). Non-text tracks need ≥ 0.22 white (H4, P7).
6. **One Heat-pip style** (F3).
7. **Lists longer than their panel:** virtualise and add `▲/▼ N more` (F1). The Wardrobe grid needs the same once categories pass 12 looks.
