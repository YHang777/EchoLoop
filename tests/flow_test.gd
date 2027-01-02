extends "res://tests/run_tests.gd"
## The new-player and end-of-loop flow: the guided first heist (tutorial.gd), "Rewind replay"
## or "Start" between loops (loop_choice.gd), star goals, the fail recap and loot pop-ups
## (results.gd), and the save backup (save_io.gd).
## Run:  godot --headless --path . -s tests/flow_test.gd -- --no-save
## Never touches the real save: the game runs with persist off, and the backup test writes
## under the OS temp folder, never user://.

const GUIDE_L1 := [{"sneak": true}, {"go": Vector2i(6, 5)}, {"go": Vector2i(13, 8)}, {"use": 1}, {"go": Vector2i(15, 5)},
	{"use": 1}, {"go": Vector2i(18, 2)}, {"done": 1}]
const GUIDE_L2 := [{"sneak": true}, {"until_open": Vector2i(24, 5)}, {"go": Vector2i(22, 5)}, {"loot": 1}, {"crack": 1},
	{"use": 1}, {"go": Vector2i(23, 9)}]


func _run_all() -> void:
	await process_frame
	_ok("the game never writes the save in this test", not game.persist_save and not game.prog.persist)
	_guide_tests()
	_loop_choice_tests()
	_online_agreement_tests()
	_star_tests()
	_recap_and_pop_tests()
	_backup_tests()
	print("ALL FLOW TESTS PASSED" if failures == 0 else "%d FLOW TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


func _esc() -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ESCAPE
	e.keycode = KEY_ESCAPE
	e.pressed = true
	return e


# ---------------------------------------------------------------- the guide

func _lesson_test() -> void:
	var ui: RushUi = game.rush_ui
	game.rush_pick = ui.offer()[0]
	game.start_turn()
	game.freeze_ticks = 0
	for g in game.level.guards:
		g["sleep_t"] = 1 << 20
	var me: Actor = game.lives[0]
	var mark: Dictionary = game.objective(game.local_view())
	_ok("lesson: a marker shows the way to loot", mark.get("label", "") == "Loot", str(mark))
	ui._lesson_step(me)
	_ok("lesson: 1, find loot", ui.lesson == 0 and ui.lesson_text().begins_with("1 of 4"))
	var gem: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gem")[0]
	me.position = gem["pos"]
	for i in 3:
		game.sim_tick([Actor.NEUTRAL])
	ui._lesson_step(me)
	_ok("lesson: 2, to the van", ui.lesson == 1 and ui.lesson_text().begins_with("2 of 4"))
	me.position = Rush.nearest_exit(game.level, me.position)
	for i in 250:
		game.sim_tick([Actor.NEUTRAL])
	ui._lesson_step(me)
	_ok("lesson: 3, rewind", ui.lesson == 2 and "4 seconds" in ui.lesson_text(), ui.lesson_text())
	game.sim_tick([Actor.NEUTRAL | Actor.CRACK])
	ui._lesson_step(me)
	_ok("lesson: 4, guards", ui.lesson == 3, "rewinds %d" % me.rewinds)
	ui._lesson_at -= 10.0
	ui._lesson_step(me)
	ui._lesson_at -= 10.0
	ui._lesson_step(me)
	_ok("lesson: done and remembered", ui.lesson == -1 and game.prog.guide_state == 2)
	game.prog.guide_state = 0

func _guide_tests() -> void:
	var gd: Tutorial = game.guide
	var prog: Progression = game.prog
	prog.guide_state = 0
	# the first-launch question (forced: tests and bots never get it by themselves)
	game.state = game.State.TITLE
	gd._process(0.0)
	_ok("guide: no first-launch question in tests unless forced", not gd.asking)
	gd.forced_ask = true
	gd._process(0.0)
	_ok("guide: first launch asks Play the guide / Skip", gd.asking)
	gd._answer(false)
	_ok("guide: Skip is remembered (state 1)", prog.guide_state == 1 and not gd.active and game.state_name() == "TITLE")
	# the answering tap's trailing mouse events (Godot's copy, the browser's compatibility
	# click) never reach the title row under the button: a phone's Skip picked a locked card
	var sel0: int = game.menu_sel
	var rows: Array = game.hud._mhits.get("title", [])
	# (the F1 hint, online_help.gd, sits in a row by the same TITLE_Y / TITLE_RH; the heading's capitals start at 454)
	_ok("title: all the menu rows clear the job cards' heading", Hud.TITLE_Y + Hud.TITLE_ITEMS.size() * Hud.TITLE_RH <= 446.0)
	var at := Vector2(60, 100)
	for h in rows:
		if int(h[1]) != sel0:
			at = game.hud.get_global_transform_with_canvas() * (h[0] as Rect2).get_center()
			break
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = at
	mb.global_position = at
	game.get_viewport().push_input(mb)
	_ok("guide: the answering tap's trailing click stays on the question", game.menu_sel == sel0 and game.state_name() == "TITLE"
		and not game.settings_open and gd._swallow_until > Gfx.now(), "%d rows, sel %d -> %d" % [rows.size(), sel0, game.menu_sel])
	gd._swallow_until = -10.0
	gd._process(0.0)
	_ok("guide: asked once per session", not gd.asking)
	gd.forced_ask = false
	prog.guide_state = 0
	# the title's Guide row starts it
	game.state = game.State.TITLE
	game.menu_sel = 6
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ENTER
	e.keycode = KEY_ENTER
	e.pressed = true
	game._unhandled_input(e)
	_ok("guide: the title's Guide row starts the lesson in The Rush", game.rush_ui.lesson == 0 and game.level.rush and game.state_name() == "BRIEFING")
	_lesson_test()
	gd.start()      # (the loop heists' practice map)
	_ok("guide: the practice map loads", gd.active and gd.is_guide_level() and game.state_name() == "BRIEFING",
		String(game.level.def.get("name", "")))
	_ok("guide: its attempt is never settled or paid", prog.attempt.is_empty())
	_ok("guide: the briefing has a step", String(gd.beat().get("id", "")) == "move")
	_ok("guide: Onboarding.tutorial_beat hands over to it", Onboarding.tutorial_beat(game).get("id", "") == "move")
	# Esc opens the pause menu (Settings for a newcomer); its Skip the guide row asks, then skips
	game.start_turn()
	gd._input(_esc())
	_ok("guide: Esc leaves the guide alone (no question straight away)", game.confirm.is_empty())
	game._unhandled_input(_esc())
	var ids: Array = game.pause_items().map(func(it): return String(it[0]))
	_ok("guide: Esc opens the pause menu with Settings and Skip the guide", game.pause_open and "settings" in ids and "skip_guide" in ids, str(ids))
	game._pause_pick("skip_guide")
	_ok("guide: Skip the guide asks first", not game.confirm.is_empty() and String(game.confirm["yes"]) == "Skip the guide")
	var act: Callable = game.confirm.get("do", func() -> void: pass)
	game.confirm = {}
	act.call()
	_ok("guide: skipping goes to the title with the real first heist", not gd.active and game.state_name() == "TITLE"
		and not gd.is_guide_level() and prog.guide_state == 1)
	# play it through: every step comes up, in order, and it ends remembered as finished
	prog.guide_state = 0
	gd.start()
	var seen: Array = []
	var probe := func() -> void:
		var b: Dictionary = gd.beat()
		if not b.is_empty() and (seen.is_empty() or seen[-1] != b["id"]):
			seen.append(b["id"])
	game.start_turn()
	_ok("guide: loop 1 starts on Move", String(gd.beat().get("id", "")) == "move")
	_play_probe([GUIDE_L1], probe)
	_ok("guide: loop 1 (sneak, key, plate, done) ends in the briefing", game.state_name() == "BRIEFING" and game.loop_no == 2,
		"%s loop %d %s" % [game.state_name(), game.loop_no, game.message])
	_ok("guide: the echo step in the briefing", String(gd.beat().get("id", "")) == "echo")
	game.start_turn()
	_play_probe([GUIDE_L2], probe)
	_ok("guide: loop 2 (the echo holds the plate) wins", game.state_name() == "WON", "%s / %s" % [game.state_name(), game.message])
	var order := ["move", "sneak", "key", "plate", "echo", "vault"]
	var firsts: Array = []
	for id in seen:
		if not id in firsts:
			firsts.append(id)
	_ok("guide: all six steps, in order", firsts == order, str(seen))
	_ok("guide: finished and remembered (state 2), the card knows", prog.guide_state == 2 and gd.just_done and not gd.active)
	_ok("guide: no stars or clears from it", int(prog.clears.get("0", 0)) == 0 and not prog.star_goals.has("0"))
	gd.start()
	gd.skip()
	_ok("guide: skipping later never downgrades a finish", prog.guide_state == 2)
	# progression remembers (round trip through a ConfigFile, never the disk)
	var cfg := ConfigFile.new()
	prog.save_to(cfg)
	var p2 := Progression.new()
	p2.load_from(cfg)
	_ok("guide: the state survives a save round trip", p2.guide_state == 2)
	cfg.set_value(Progression.SECTION, "guide", 99)
	p2.load_from(cfg)
	_ok("guide: a hand-edited state is clamped", p2.guide_state == 2)
	p2.free()
	game.state = game.State.TITLE


# ---------------------------------------------------------------- between loops

func _end_loop_by_vote(steps := 90) -> void:
	for i in steps:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
	game.sim_tick([Actor.NEUTRAL | Actor.END])
	var n := 0
	while game.is_playing() and n < 5:
		game.sim_tick([Actor.NEUTRAL])
		n += 1


func _loop_choice_tests() -> void:
	var lc: LoopChoice = game.loop_choice
	lc.forced = true
	lc.auto = false
	game.set_players(1)
	game.load_level(0)
	_ok("choice: not on the first briefing", not lc.is_open())
	game.start_turn()
	_end_loop_by_vote()
	_ok("choice: the HUD keeps the Mastery card out from under the panel", game.loop_choice_up())
	_ok("choice: tips move down under the panel", lc.tip_push() > 0.0)
	_ok("choice: a loop ended by the vote opens it", game.state_name() == "BRIEFING" and lc.mode() == LoopChoice.CHOICE
		and is_equal_approx(float(lc.st["left"]), 3.0), "%s mode %d" % [game.state_name(), lc.mode()])
	_ok("choice: the last loop was tracked", (lc.last["bodies"] as Array).size() == 1 and (lc.last["bodies"][0]["path"] as PackedVector2Array).size() > 30)
	lc.update(1.0)
	lc.update(1.0)
	_ok("choice: still waiting after 2 s", game.state_name() == "BRIEFING")
	game.pause_open = true
	lc.update(5.0)
	_ok("choice: offline, the Esc menu holds the countdown", game.state_name() == "BRIEFING")
	game.pause_open = false
	lc.update(1.05)
	_ok("choice: nobody chose: the loop starts itself at 3 s", game.state_name() == "PLAYING" and game.loop_no == 2 and lc.stats["auto"] == 1
		and not lc.is_open())
	# Rewind replay
	_end_loop_by_vote()
	_ok("choice: open again after loop 2", lc.mode() == LoopChoice.CHOICE and game.loop_no == 3)
	var spawn: Vector2 = game.ghosts[0].position
	lc.choose_replay()
	_ok("choice: Rewind replay plays", lc.replaying() and game.replay_on())
	lc.update(1.5)
	var moved := false
	for a in game.ghosts:
		if a.position.distance_to(spawn) > 8.0:
			moved = true
	_ok("choice: the replay walks the bodies along their routes", moved)
	_ok("choice: the replay holds the countdown", game.state_name() == "BRIEFING")
	var n := 0
	while lc.replaying() and n < 2000:
		lc.update(0.1)
		n += 1
	_ok("choice: after the replay, the choice again with a fresh 3 s", lc.mode() == LoopChoice.CHOICE and is_equal_approx(float(lc.st["left"]), 3.0)
		and game.state_name() == "BRIEFING")
	_ok("choice: the bodies are back at the start", game.ghosts[0].position.distance_to(spawn) < 1.0)
	lc.choose_replay()
	lc.update(0.5)
	lc.choose_start()
	_ok("choice: Start skips the replay", game.state_name() == "PLAYING" and not lc.is_open() and game.loop_no == 3)
	# Backspace undo closes it
	_end_loop_by_vote()
	game.undo_turn()
	_ok("choice: undo closes it", not lc.is_open() and game.state_name() == "BRIEFING")
	# the sim simply waits: a heist played with the choice in between ends exactly as without
	var R1 := ref_plans(0, 2)
	var with_choice := _ref_hash(R1["loops"], true)
	var without := _ref_hash(R1["loops"], false)
	_ok("choice: the sim is the same with the choice between loops (%s)" % with_choice, with_choice == without and with_choice.begins_with("WON"),
		"%s vs %s" % [with_choice, without])
	lc.forced = false
	lc.auto = true


func _ref_hash(loops: Array, choice: bool) -> String:
	var lc: LoopChoice = game.loop_choice
	lc.forced = choice
	game.set_players(2)
	game.load_level(0)
	for i in loops.size():
		if i == 0 or not choice:
			game.start_turn()
		else:
			if lc.mode() != LoopChoice.CHOICE:
				return "no choice"
			lc.choose_replay()
			for k in 30:
				lc.update(0.5)
			lc.update(3.5)          # the replay ends, then the countdown starts the loop
			if game.state_name() != "PLAYING":
				return "not started"
		_play(loops[i])
		if game.state_name() != "BRIEFING":
			break
	return "%s %d %d" % [game.state_name(), game.world_hash(), game.tick]


## Host + two clients through a pretend relay (net.gd's request -> host -> every PC).
func _online_agreement_tests() -> void:
	_ok("online: clients may ask for the replay", "replay" in Net.CLIENT_CMDS and Net.PROTOCOL >= 5)
	var pcs: Array = []
	for i in 3:
		pcs.append({"mode": LoopChoice.CLOSED, "left": 3.0, "fired": false, "rt": 0.0, "ticks": 1, "speed": 1.0, "by": -1, "queued": false})
	var started: Array = [false, false, false]
	var relay := func(cmd: String, by: int) -> void:     # the host issues it to everyone
		for i in 3:
			LoopChoice.core_cmd(pcs[i], cmd, 3900, by)
			if cmd == "start":
				started[i] = true
	relay.call("open", -1)
	_ok("online: everyone sees the choice", pcs.all(func(s): return int(s["mode"]) == LoopChoice.CHOICE))
	# nobody chooses: only the host's clock starts it, for everyone together
	var t := 0.0
	while t < 3.2 and not started[0]:
		for i in 3:
			var r := LoopChoice.core_step(pcs[i], 0.05, i == 0)
			if r == "start":
				relay.call("start", -1)
		t += 0.05
	_ok("online: the countdown starts the loop for everyone at 3 s", started.all(func(x): return x) and t >= 2.9 and t <= 3.1, "t %.2f" % t)
	# a client picks Rewind replay: the whole crew watches it
	started.fill(false)
	relay.call("open", -1)
	for i in 3:
		LoopChoice.core_step(pcs[i], 1.0, i == 0)
	relay.call("replay", 2)
	_ok("online: any player's Rewind replay shows to the whole crew", pcs.all(func(s): return int(s["mode"]) == LoopChoice.REPLAY and int(s["by"]) == 2))
	for k in 20:
		for i in 3:
			if LoopChoice.core_step(pcs[i], 0.5, i == 0) == "start":
				relay.call("start", -1)
	_ok("online: no start during the replay; after it, the choice again", not started[0] and pcs.all(func(s): return int(s["mode"]) == LoopChoice.CHOICE))
	relay.call("replay", 1)
	relay.call("start", -1)     # a client skips the replay to Start
	_ok("online: any player can skip the replay to Start", started.all(func(x): return x) and pcs.all(func(s): return int(s["mode"]) == LoopChoice.CLOSED))
	relay.call("replay", 0)
	_ok("online: a late replay after the start is ignored", pcs.all(func(s): return int(s["mode"]) == LoopChoice.CLOSED))
	_ok("online: replay speed fits the loop in 4-10 s", LoopChoice.replay_speed(3900) * 10.0 * 60.0 >= 3900.0 - 1.0
		and LoopChoice.replay_speed(600) >= 1.0)


# ---------------------------------------------------------------- star goals

func _star_tests() -> void:
	game.set_players(1)
	game.load_level(0)
	var gl := Results.goals(game)
	_ok("stars: three goals for heist 1", gl.size() == 3, str(gl))
	_ok("stars: par, no alarms, the bonus loot", String(gl[0]["text"]).begins_with("Done in 3 loops") and gl[1]["text"] == "No alarms"
		and String(gl[2]["text"]) == "Grab the diamond and the gold bar", str(gl))
	for t in gl:
		var s := String(t["text"])
		_ok("stars: '%s' starts with a capital" % s, s.left(1) == s.left(1).to_upper())
	game.start_turn()
	game.level.haul = Modes.max_haul(game.level)
	game.level.alarm_src = {"cause": "theft", "pos": Vector2.ZERO, "tick": 10, "tag": "A"}
	_ok("stars: all three (par, only the loot's own alarm, bonus out)", Results.met_mask(game) == 7)
	game.level.alarm_src = {"cause": "camera", "pos": Vector2.ZERO, "tick": 10, "tag": "A"}
	_ok("stars: a camera alarm loses No alarms", Results.met_mask(game) == 5)
	game.level.haul = 0
	game.loop_no = 4
	_ok("stars: over par and no bonus: none", Results.met_mask(game) == 0)
	# dealt-style fallback: no bonus loot and no coins -> "Nobody seen"
	var R := ref_plans(0, 1)
	game.set_players(1)
	game.load_level(0)
	for i in R["loops"].size():
		game.start_turn()
		_play(R["loops"][i])
		if game.state_name() != "BRIEFING":
			break
	_ok("stars: a real solo win counts its goals", game.state_name() == "WON" and game.last_stars == Results.popcount(int(game.results.last["mask"]))
		and game.message.contains("(%d stars)" % game.last_stars), game.message)
	# saved in progression: goals add up across runs, the star count follows
	var p := Progression.new()
	var cfg := ConfigFile.new()
	var r1 := Results.record(p, cfg, 2, 1)
	var r2 := Results.record(p, cfg, 2, 4)
	_ok("stars: goals add up across runs", int(r2["union"]) == 5 and int(r2["best"]) == 2 and int(r2["new"]) == 4 and int(r1["new"]) == 1)
	_ok("stars: the [stars] count is written", int(cfg.get_value("stars", "2", 0)) == 2)
	var r3 := Results.record(p, cfg, 2, 1)
	_ok("stars: a repeat goal is not new", int(r3["new"]) == 0 and int(r3["union"]) == 5)
	p.save_to(cfg)
	var p2 := Progression.new()
	p2.load_from(cfg)
	_ok("stars: the goals survive a save round trip", int(p2.star_goals.get("2", 0)) == 5)
	cfg.set_value(Progression.SECTION, "star_goals", {"2": 99, "x": 3, "-1": 2})
	p2.load_from(cfg)
	_ok("stars: hand-edited goals are clamped", int(p2.star_goals.get("2", 0)) == 7 and p2.star_goals.size() == 1)
	p.free()
	p2.free()


# ---------------------------------------------------------------- recap and pop-ups

func _recap_and_pop_tests() -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	game.level.last_catch = {"cause": "guard", "by": "the guard", "tick": 42 * 60, "tag": "A"}
	_ok("recap: guard", Results.recap(game) == "Spotted by the guard at 0:42", Results.recap(game))
	game.level.last_catch = {"cause": "laser", "by": "a laser", "tick": 75 * 60, "tag": "A1"}
	_ok("recap: an echo's laser", Results.recap(game) == "Echo A1: tripped a laser at 1:15", Results.recap(game))
	game.level.last_catch = {"cause": "police", "by": "police", "tick": 66 * 60, "tag": "A", "alarm": "theft", "alarm_tick": 42 * 60}
	_ok("recap: the police after the loot alarm", Results.recap(game) == "Loot alarm at 0:42, police at 1:06", Results.recap(game))
	game.level.last_catch = {"cause": "police", "by": "police", "tick": 66 * 60, "tag": "A", "alarm": "guard", "alarm_tick": 42 * 60}
	_ok("recap: the police after a guard", Results.recap(game, {"by": "the Snoozer"}) == "Spotted by the Snoozer at 0:42, police at 1:06", Results.recap(game, {"by": "the Snoozer"}))
	_ok("recap: a camera's cuff doesn't lend its name to the guard alarm",
		Results.recap(game, {"cause": "camera", "by": "a camera"}) == "Spotted by a guard at 0:42, police at 1:06", Results.recap(game, {"cause": "camera", "by": "a camera"}))
	# the named guard is remembered from this loop's cuff (the police then overwrite last_catch)
	var police_catch: Dictionary = game.level.last_catch
	game.results._process(0.0)
	game.level.last_catch = {"cause": "guard", "by": "the Snoozer", "tick": 42 * 60, "tag": "A"}
	game.results._process(0.0)
	game.level.last_catch = police_catch
	game.results._process(0.0)
	_ok("recap: the guard's own name comes from this loop's cuff", Results.recap(game, game.results._cuff) == "Spotted by the Snoozer at 0:42, police at 1:06",
		Results.recap(game, game.results._cuff))
	var info := Onboarding.fail_info(game.level.last_catch)
	_ok("recap: fail_info still gives advice and a map spot", String(info["advice"]) != "" and info.has("pos"))
	game.level.last_catch = {}
	# loot pop-up: lifting a valuable floats its value
	var rs: Results = game.results
	rs._process(0.0)
	var gem: Dictionary = {}
	for it in game.level.items:
		if it["kind"] == "gem":
			gem = it
	gem["carrier"] = game.lives[0]
	rs._process(0.0)
	_ok("pop: lifting the diamond floats +$250", rs.pop_count() == 1 and String(rs._pops[0][1]) == "+$250", str(rs._pops))
	gem["carrier"] = null
	rs._process(0.0)
	gem["carrier"] = game.lives[0]
	rs._process(0.0)
	_ok("pop: once per item per loop", rs.pop_count() == 1)
	gem["carrier"] = null


# ---------------------------------------------------------------- save backup

func _backup_tests() -> void:
	var dir := OS.get_temp_dir().path_join("echoloop_flow_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var real := ProjectSettings.globalize_path("user://")
	_ok("backup: the test folder is not the real save folder", not dir.begins_with(real) and not dir.begins_with("user://"), dir)
	var path := dir.path_join("echo_loop_save.cfg")
	var c1 := ConfigFile.new()
	c1.set_value("progression", "crew_fund", 111)
	_ok("backup: first save", SaveIO.save_atomic(c1, path, true, SaveIO.SAVE_SECTIONS) == OK and not FileAccess.file_exists(path + ".bak"))
	c1.set_value("progression", "crew_fund", 222)
	SaveIO.save_atomic(c1, path, true, SaveIO.SAVE_SECTIONS)
	var bak := ConfigFile.new()
	bak.load(path + ".bak")
	_ok("backup: the previous save is kept as .bak", int(bak.get_value("progression", "crew_fund", 0)) == 111)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("[progression\ncrew_fund=".to_utf8_buffer() + PackedByteArray([0, 0, 7]))
	f.close()
	var back := ConfigFile.new()
	var msg := SaveIO.load_safe(back, path, true, SaveIO.SAVE_SECTIONS)
	_ok("backup: a corrupt save loads the backup", int(back.get_value("progression", "crew_fund", 0)) == 111 and msg.contains("backup was restored"), msg)
	var corrupt := Array(DirAccess.get_files_at(dir)).filter(func(n): return n.contains(".corrupt-"))
	_ok("backup: the damaged file is kept aside", corrupt.size() == 1, str(corrupt))
	var again := ConfigFile.new()
	_ok("backup: the restored file is the main save again", SaveIO.load_safe(again, path, true, SaveIO.SAVE_SECTIONS) == ""
		and int(again.get_value("progression", "crew_fund", 0)) == 111)
	# the settings file: same rotation, no signature
	var sp := dir.path_join("settings.cfg")
	var s1 := ConfigFile.new()
	s1.set_value("settings", "fov", 70.0)
	SaveIO.save_atomic(s1, sp, false)
	s1.set_value("settings", "fov", 90.0)
	SaveIO.save_atomic(s1, sp, false)
	var g := FileAccess.open(sp, FileAccess.WRITE)
	g.store_buffer(PackedByteArray([0, 0, 0, 0]))
	g.close()
	var sb := ConfigFile.new()
	var smsg := SaveIO.load_safe(sb, sp, true, ["settings", "input"], "settings file")
	_ok("backup: a corrupt settings file loads its backup", is_equal_approx(float(sb.get_value("settings", "fov", 0.0)), 70.0)
		and smsg.contains("settings file"), smsg)
	# no backup at all: a fresh start, said so
	var lone := dir.path_join("lone.cfg")
	var h := FileAccess.open(lone, FileAccess.WRITE)
	h.store_string("garbage")
	h.close()
	var lc := ConfigFile.new()
	_ok("backup: no backup: starts fresh and says so", SaveIO.load_safe(lc, lone, true, SaveIO.SAVE_SECTIONS).contains("Starting fresh"))
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	DirAccess.remove_absolute(dir)
	_ok("backup: the temp folder is cleaned up", not DirAccess.dir_exists_absolute(dir))
