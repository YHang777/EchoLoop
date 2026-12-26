extends "res://tests/playtest/phone_shots.gd"
## The end of a heist on phones and tablets: the win card (3 stars, "New record!"), the Daily
## Job's win card with its run strip, the caught card, both payout receipts, the heist tablet's
## legend and the hideout's contract card scrolled to its map legend. The save is never written.
## Needs a GPU:
##   godot --path . --script res://tests/playtest/results_shots.gd -- --no-save --touch --web-dpr=2 <tag> [WxH ...]
## Sizes are window px at 2x (default: the eight phone / tablet screens below).
## -> shots/ui_<tag>_<screen>_<size>.png

const PHONE_SIZES := [Vector2i(1688, 780), Vector2i(1334, 750), Vector2i(1600, 720), Vector2i(1792, 828),
	Vector2i(2400, 1080), Vector2i(2048, 1334), Vector2i(2048, 1536), Vector2i(2388, 1668)]


func _shots() -> void:
	sizes = PHONE_SIZES.duplicate()
	tag = "phone"
	_uarg()
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		await _ends()
	print("RESULTS SHOTS DONE")
	quit()


func _ends() -> void:
	var prog = game.prog
	_wallet(prog)
	# ---- the win card: three goals met (two new), a new best time
	game.set_players(2)
	game.load_level(0)
	game.modes.code = 0
	game.modes.last_run = {}
	if game.results != null:
		game.results.last = {"mask": 7, "union": 7, "new": 6, "stars": 3, "best": 3, "goals": Results.goals(game)}
	var pay: Dictionary = won_payout.duplicate(true)
	pay["records"] = {"ticks": true}
	pay["had_record"] = true
	pay["time"] = 3725
	pay["best"] = 3725
	prog.last_payout = pay
	game.state = game.State.WON
	game.fx_card_at = Gfx.now() - 1.2
	await _u("40_won_record", 30)
	# ---- the Daily Job's win: the run strip over the card (a phone), the job board key
	game.modes.code = Modes.encode(Modes.DAILY, 0, 0, 0, 0, 20000)
	game.modes.last_run = {"mode": Modes.DAILY, "mods": 0, "loops": 3, "par": 3, "ticks": 3725, "loot": 1418,
		"stealth": "A", "challenges": 5, "crew": 2, "day": 20000, "won": true, "speed_ok": true, "speed_target": 4000,
		"score": 12840, "stars": 3, "haul": 1400}
	game.fx_card_at = Gfx.now() - 1.2
	await _u("41_won_daily", 30)
	game.modes.code = 0
	game.modes.last_run = {}
	# ---- caught by a guard: the recap line, the advice, the map pin
	game.state = game.State.FAILED
	game.spotted_actor = game.lives[0]
	game.spotted_by = "the guard"
	game.fail_info = {"pos": game.lives[0].position, "advice": "Stay out of its sight line, or move while it looks away. A guard who heard a noise walks over to look."}
	game.fx_card_at = Gfx.now() - 1.2
	await _u("42_caught", 30)
	# ---- the receipts
	game.state = game.State.TITLE
	game.spotted_actor = null
	game.fail_info = {}
	game.fx_card_at = Gfx.now() - 30.0     # (the win receipt waits for the card's moment)
	prog.last_payout = won_payout
	prog.payout_ui.show_receipt()
	await _u("43_win_receipt", 60)
	prog.payout_ui.visible = false
	prog.last_payout = {"result": "busted", "level": "3. The Night Shift", "level_index": 2, "loops": 3, "rep": 25,
		"rank_before": 4, "rep_before": 495, "heat_before": 2, "heat_after": 4,
		"lost": {"smoke_charge": 2, "door_wedge": 1}, "crew": 2, "boss": true}
	prog.payout_ui.show_receipt()
	await _u("44_bust_receipt", 60)
	prog.payout_ui.visible = false
	# ---- the heist tablet and its legend
	_hud_scene()
	game.tablet_up = true
	await _u("45_tablet")
	game.tablet_up = false
	# ---- the hideout's contract card, scrolled to the bottom (the map and its legend)
	game.state = game.State.TITLE
	prog.hideout.open(0)
	prog.hideout.sel[0] = 0
	await _wait(3)
	prog.hideout.scroll = 100000.0
	await _u("46_contracts_bottom", 20)
	prog.hideout.close()
