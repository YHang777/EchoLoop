extends "res://tests/playtest/playtest.gd"
## Screenshots of the new-player and end-of-loop flow: the first-launch guide question, the
## guide's steps and its Skip pill, the loop choice with its countdown, Rewind replay, the loot
## pop-up, the fail recap and the results card with stars. Needs a GPU; never writes the save:
##   godot --path . --resolution 1152x648 --script res://tests/playtest/flow_shots.gd -- --no-save
##   godot --path . --resolution 1688x780 --script res://tests/playtest/flow_shots.gd -- --no-save --touch tag=phone
## Writes tests/playtest/shots/flow_<tag>_*.png.

const FlowT := preload("res://tests/flow_test.gd")
var tag := "pc"
var only := ""


func shot(name: String, settle := 40) -> void:
	await _wait(settle)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + "flow_%s_%s.png" % [tag, name])
	print("shot ", name)


func _secs(d: float) -> void:
	var t0 := Gfx.now()
	while Gfx.now() - t0 < d:
		await process_frame


func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		if a.begins_with("only="):
			only = a.substr(5)
	await _wait(10)
	game.prog.persist = false
	game.beat_forced = true
	game.loop_choice.forced = true
	if only == "":
		await _guide_part()
	await _rest()
	quit()


func _guide_part() -> void:
	var gd: Tutorial = game.guide
	var lc: LoopChoice = game.loop_choice
	var n := 3
	# ---- first launch: Play the guide / Skip
	game.prog.guide_state = 0
	game.state = game.State.TITLE
	gd.forced_ask = true
	await _wait(5)
	await shot("01_ask")
	gd._answer(true)
	await shot("02_guide_briefing")
	# ---- the guide's steps (a new snap each time the step changes)
	var sts := start()
	var plans := [FlowT.GUIDE_L1]
	var last := ""
	var guard := 0
	while game.is_playing() and guard < 20000:
		guard += 1
		game.sim_tick(bot_inputs(plans, sts))
		var b: Dictionary = gd.beat()
		var id := String(b.get("id", ""))
		if id != "" and id != last and game.tick > 20:
			last = id
			for k in 25:       # a few steps on, so the player is facing somewhere sensible
				if game.is_playing():
					game.sim_tick(bot_inputs(plans, sts))
			await shot("%02d_step_%s" % [n, id])
			n += 1
	if game.state_name() == "REWIND":
		game._show_briefing()
	await shot("%02d_choice_guide" % n)
	n += 1
	lc.choose_replay()
	await _wait(70)
	await shot("%02d_replay" % n, 1)
	n += 1
	lc.choose_start()
	game.freeze_ticks = 0
	sts = [{"step": 0}]
	plans = [FlowT.GUIDE_L2]
	var popped := false
	guard = 0
	while game.is_playing() and guard < 20000:
		guard += 1
		game.sim_tick(bot_inputs(plans, sts))
		game.results._process(0.0)
		if not popped and game.results.pop_count() > 0:
			popped = true
			await shot("%02d_loot_pop" % n, 8)
			n += 1
	await _wait(30)
	game._skip_crew_beat()
	await _secs(2.5)
	await shot("%02d_guide_complete" % n)
	n += 1
	gd.just_done = false


func _rest() -> void:
	var lc: LoopChoice = game.loop_choice
	var n := 11
	var sts: Array
	# ---- a real heist: the loop choice with its countdown
	if game.prog.payout_ui != null:
		game.prog.payout_ui.visible = false
	begin(0, 1)
	sts = start()
	for i in 300:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false, true) if i < 200 else Actor.encode(0, 1, 0, false, false, false)])
	game.sim_tick([Actor.NEUTRAL | Actor.END])
	game.sim_tick([Actor.NEUTRAL])
	if game.state_name() == "REWIND":
		game._show_briefing()
	while game.curtain != null and game.curtain.is_up():
		await process_frame
	await _secs(0.5)
	lc.auto = false
	lc.st["left"] = 2.4
	await shot("%02d_choice_countdown" % n)
	n += 1
	lc.auto = true
	lc.choose_start()
	# ---- results with stars (solo heist 1, the reference plan)
	var R := ref_plans(0, 1)
	begin(0, 1)
	lc.forced = false
	for i in R["loops"].size():
		start()
		_play(R["loops"][i])
		if game.state_name() == "REWIND":
			game._show_briefing()
		if game.state_name() != "BRIEFING":
			break
	lc.forced = true
	print("results run: ", game.message)
	await _wait(20)
	game._skip_crew_beat()
	if game.prog.payout_ui != null:
		game.prog.payout_ui.visible = false
	var pay: Dictionary = game.prog.last_payout
	if not pay.is_empty():      # show the record moment (a second run, faster than the first)
		pay["records"] = {"ticks": true}
		pay["had_record"] = true
	await _secs(3.5)
	await shot("%02d_results_stars" % n)
	n += 1
	# ---- busted: the recap line and the map pin
	if game.prog.payout_ui != null:
		game.prog.payout_ui.visible = false
	begin(1, 1)
	sts = start()
	for i in 240:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
	var a: Actor = game.lives[0]
	var gp: Vector2 = game.level.guards[0]["pos"] if not game.level.guards.is_empty() else a.position
	game.level.alarm_src = {"cause": "guard", "pos": gp, "tick": 42 * 60, "tag": "A"}
	game.level.last_catch = {"cause": "police", "by": "police", "pos": gp, "at": gp, "tick": 66 * 60, "tag": "A",
		"alarm": "guard", "alarm_tick": 42 * 60}
	await _wait(2)      # (results.gd notices the new level first, then keeps this loop's cuff)
	game.results._cuff = {"cause": "guard", "by": "the Snoozer"}
	game.tick = 66 * 60
	game._fail({"actor": null, "by": "police"})
	await _wait(20)
	game._skip_crew_beat()
	if game.prog.payout_ui != null:
		game.prog.payout_ui.visible = false
	print("fail: ", game.state_name(), " card ", game.fx_card_at, " spotted ", game.fx_spotted_at, " now ", Gfx.now(), " beat ", game.crew_beat_on())
	await _secs(2.0)
	await shot("%02d_fail_recap" % n)
	print("fail after: ", game.state_name(), " card ", game.fx_card_at, " now ", Gfx.now())
