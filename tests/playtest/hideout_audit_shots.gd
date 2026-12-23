extends "res://tests/playtest/ui_shots.gd"
## Hideout / meta detail audit (docs/playtest/UI_AUDIT_HIDEOUT.md): every hideout tab in three
## profile states (new, mid, late), the jobs board, receipts (win / first clear + rank up / bust /
## walk away), toasts, and 3-frame jitter strips. Shots -> shots/ha_<state>_<screen>_<size>.png.
## Needs a GPU; never writes the save:
##   godot --path . --script res://tests/playtest/hideout_audit_shots.gd -- --no-save [WxH ...] [only=<prefix>]

var state := "mid"


func _h(name: String, frames := 16, settle := 1.2) -> void:
	var full := "%s_%s" % [state, name]
	if only != "" and not full.begins_with(only):
		return
	game.fx_turn_start = -10.0
	await _wait(frames)
	await create_timer(settle).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/ha_%s_%s.png" % [full, cur])
	print("shot ha_%s_%s" % [full, cur])


func _strip(name: String, n := 3) -> void:
	for k in n:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/ha_jit_%s_%d_%s.png" % [name, k, cur])


func _profile(s: String) -> void:
	state = s
	var prog = game.prog
	prog.persist = false
	prog.reset_state()
	var md: Modes = game.modes
	md.mastery = {}
	md.counters = {"dailies": 0, "weeklies": 0, "sprees": 0}
	md.spree = {}
	match s:
		"new":
			pass
		"mid":
			_wallet(prog)
			md.mastery = {"4": 1, "5": 3}
		"late":
			prog.crew_fund = 9_999_999
			prog.personal = 1_234_567
			prog.rep = Progression.MAX_REP
			prog.heat = 5
			prog.workshop = 3
			for it in Progression.CATALOG:
				match it["cat"]:
					"tool", "echo", "upgrade":
						prog.owned[it["id"]] = true
					"gadget", "consumable":
						prog.stock[it["id"]] = 99
					"perk":
						prog.perks[it["id"]] = true
			for it in Cosmetics.ITEMS:
				prog.wardrobe[it["id"]] = true
			for i in game.levels.size():
				prog.clears[str(i)] = 12
			for t in LevelGen.TIER_COUNT:
				prog.clears[str(LevelGen.JOB0 + t)] = 99
			prog.loadout["seats"][0] = {"tools": ["tension_wrench", "contact_mic"], "kit": [["smoke_charge", 3], ["door_wedge", 3], ["emp_puck", 3]]}
			prog.loadout["echo"] = "paradox_damper"
			prog.loadout["cell"] = true
			prog.history = []
			for i in 6:
				prog.history.append({"result": "won" if i % 3 else "busted", "level": "The Copperline Reserve Extended Night Vault", "net": 1_234_567 if i % 3 else 0, "heat": 5})
			for j in 8:
				md.mastery[str(j)] = 7
			md.counters = {"dailies": 30, "weeklies": 9, "sprees": 4}


func _tabs(sels: Dictionary) -> void:
	var h = game.prog.hideout
	for t in 9:
		h.open(t)
		var list: Array = sels.get(t, [0])
		for s in list:
			var n: int = maxi(h.entries(t).size(), 1)
			h.sel[t] = posmod(int(s), n)
			await _h("t%d_s%d" % [t, int(s)], 12, 0.9 if s != list[0] else 1.4)
	h.close()


func _receipts() -> void:
	var prog = game.prog
	if not won_payout.is_empty():
		prog.last_payout = won_payout.duplicate(true)
		prog.payout_ui.show_receipt()
		await _h("r_win", 40, 2.6 + prog.payout_ui.WIN_HOLD)     # (a win holds the win card first)
		prog.payout_ui._collapsed = not prog.payout_ui._collapsed     # the other view (TAB)
		await _h("r_win_tab", 8, 0.4)
		prog.payout_ui.visible = false
		var p: Dictionary = won_payout.duplicate(true)
		p["first"] = true
		p["rank_before"] = 2
		p["rep_before"] = 90
		p["heat_before"] = 3
		p["heat_after"] = 2
		prog.last_payout = p
		prog.payout_ui.show_receipt()
		await _h("r_win_first_rankup", 40, 2.6 + prog.payout_ui.WIN_HOLD)
		# jitter: count-up mid-flight
		prog.payout_ui.show_receipt()
		await create_timer(0.55 + prog.payout_ui.WIN_HOLD).timeout
		await _strip("receipt_countup")
		prog.payout_ui.visible = false
	prog.last_payout = {"result": "busted", "level": "3. The Night Shift", "level_index": 2, "loops": 3, "rep": 25,
		"rank_before": 4, "rep_before": 495, "heat_before": 2, "heat_after": 4,
		"lost": {"smoke_charge": 2, "door_wedge": 1, "extra_loop_cell": 1}, "crew": 2, "boss": true}
	prog.payout_ui.show_receipt()
	await _h("r_bust", 40, 2.4)
	prog.last_payout = {"result": "out", "level": "Copperline Reserve", "level_index": 0, "loops": 1, "rep": 0,
		"rank_before": 1, "rep_before": 0, "heat_before": 0, "heat_after": 0, "lost": {}, "crew": 1, "boss": true}
	prog.payout_ui.show_receipt()
	await _h("r_out", 40, 2.4)
	prog.payout_ui.visible = false


func _shots() -> void:
	_uarg()
	if sizes.size() == 2 and sizes[0] == Vector2i(1280, 720) and sizes[1] == Vector2i(1920, 1080):
		sizes = [Vector2i(1280, 720)]
	await _wait(5)
	game.show_paths = false
	game.deal_solves = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		game.set_players(1)
		game.load_level(0)
		game.state = game.State.TITLE
		var full: bool = sz == Vector2i(1280, 720)
		for s in (["new", "mid", "late"] if full else ["mid", "late"]):
			_profile(s)
			var sels := {0: [0, 1, 2], 2: [0, 3, 6, 9], 3: [0, 4, 8], 4: [0, 3], 5: [0, 5], 6: [0, 4], 7: [0, 99], 8: [0]} if full \
				else {0: [0, 1], 2: [0, 6]}
			await _tabs(sels)
			if full or s == "late":
				await _receipts()
		if full:
			state = "mid"
			_profile("mid")
			var h = game.prog.hideout
			h.open(2)
			h.toast("Bought Smoke Charge  (-$60)")
			await _h("toast_good", 6, 0.3)
			h.toast("Not enough in the Crew Fund", true)
			await _h("toast_bad", 6, 0.3)
			# jobs board: every mode card + a modifier focus + spree
			h.open(h.T_JOBS)
			var b = h.board
			for m in Modes.MODE_COUNT:
				b._focus(0, m)
				await _h("jobs_m%d" % m, 10, 0.8)
			b._focus(1, 1)
			await _h("jobs_modfocus", 10, 0.8)
			# jitter: tab open entrance
			h.open(0)
			await _strip("contracts_open")
			h.open(5)
			await create_timer(1.5).timeout
			await _strip("crew_idle")
			h.close()
	print("HA SHOTS DONE")
	quit()
