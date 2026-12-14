extends "res://tests/run_tests.gd"
## Playtest scenarios (metrics + screenshots). Not part of the regular test suite.
## Run (GPU):      godot --path . --script res://tests/playtest/playtest.gd -- --no-save
## Run (metrics):  godot --headless --path . --script res://tests/playtest/playtest.gd -- noshots

const OUT := "res://tests/playtest/shots/"
var shots := true
var log_lines: Array = []


func _initialize() -> void:
	shots = not ("noshots" in OS.get_cmdline_user_args())
	game = load("res://scenes/main.tscn").instantiate()
	if shots:
		game.bot_driven = true
	else:
		game.test_mode = true
	root.add_child(game)
	_main.call_deferred()


func say(s: String) -> void:
	print(s)
	log_lines.append(s)


## Extra plan steps: {"wait": seconds}, {"end": 1}
func bot_frame(plan: Array, st: Dictionary, a: Actor) -> int:
	if st["step"] < plan.size():
		var s = plan[st["step"]]
		if s is Dictionary and s.has("wait"):
			if not st.has("w0"):
				st["w0"] = game.tick
			if game.tick - int(st["w0"]) >= int(float(s["wait"]) * 60):
				st.erase("w0")
				st["step"] += 1
			return Actor.NEUTRAL
		if s is Dictionary and s.has("end"):
			st["step"] += 1
			return Actor.NEUTRAL | Actor.END
	return super.bot_frame(plan, st, a)


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func snap(name: String) -> void:
	if not shots:
		return
	game.fx_turn_start = -10.0
	await _wait(40)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


func look(yaw: float, pitch := -0.1) -> void:
	game.local_view().yaw = yaw
	game.local_view().pitch = pitch


func begin(level_idx: int, n: int) -> void:
	game.set_players(n)
	game.load_level(level_idx)


func start() -> Array:
	game.start_turn()
	game.freeze_ticks = 0
	var sts: Array = []
	for i in game.lives.size():
		sts.append({"step": 0})
	return sts


## Play until all plans done (or the loop ends), or until a tick.
func run(plans: Array, sts: Array, until_tick := 1 << 30) -> void:
	var guard := 0
	while game.is_playing() and game.tick < until_tick and guard < 100000 and (until_tick < (1 << 30) or not _done(plans, sts)):
		guard += 1
		game.sim_tick(bot_inputs(plans, sts))


func finish_loop() -> void:
	if game.state_name() == "REWIND":
		game._show_briefing()


func status(tag: String) -> void:
	say("  [%s] state=%s tick=%d (%.1fs) msg=%s | last=%s | haul=%d police=%d" % [tag, game.state_name(), game.tick,
		game.tick / 60.0, game.message.replace("\n", " "), game.last_event, game.level.haul, game.level.police_ticks])


func _main() -> void:
	await _wait(5)
	await lockpick_study()
	await s1_first_minute()
	await s2_solo_l1()
	await s3_duo_l1_gold()
	await s4_solo_l2()
	await s5_solo_l3()
	await s6_idle_stats()
	var f := FileAccess.open(OUT.replace("shots/", "") + "playtest_log.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	quit()


# ------------------------------------------------------------------ lockpick

## Simulated human: aims at the zone centre, timing error ~ N(0, sigma) seconds.
## Reports average crack time and misses.
func lockpick_study() -> void:
	say("== Lockpick study (human timing error model)")
	for sigma in [0.035, 0.06, 0.09]:
		var total_t := 0.0
		var total_miss := 0
		var worst := 0.0
		var N := 300
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for trial in N:
			var lp := Lockpick.new()
			var t := 0.4   # reaction to the UI appearing
			var bias := rng.randfn(0.0, sigma) * lp.speed
			var prev := lp.needle
			var guard := 0
			while not lp.done and guard < 60 * 120:
				guard += 1
				lp.update(1.0 / 60.0)
				t += 1.0 / 60.0
				var target := clampf(lp.zone + bias, 0.01, 0.99)
				var crossed := (prev - target) * (lp.needle - target) <= 0.0
				prev = lp.needle
				if crossed and t > 0.25:
					var before := lp.pin
					lp.press()
					if not lp.done and lp.pin < before + 1:
						total_miss += 1
					bias = rng.randfn(0.0, sigma) * lp.speed
					t += 0.12   # human re-arm
			total_t += t
			worst = maxf(worst, t)
		say("  sigma %.0f ms: avg crack %.1f s, worst %.1f s, avg misses %.1f" % [sigma * 1000, total_t / N, worst, float(total_miss) / N])
	for p in 4:
		var lp := Lockpick.new()
		lp.pin = p
		lp._new_pin()
		say("  pin %d: zone width %.2f, speed %.2f/s -> window %.0f ms per pass" % [p + 1, lp.width, lp.speed, lp.width / lp.speed * 1000])


# ------------------------------------------------------------------ scenarios

func s1_first_minute() -> void:
	say("== S1 first minute, solo, heist 1: a new player follows the LOOT marker")
	begin(0, 1)
	await snap("s1_briefing_solo")
	var sts := start()
	run([[]], sts, 20)
	look(0.0, -0.08)
	await snap("s1_spawn_fp_east")
	look(PI / 2, -0.08)
	await snap("s1_spawn_fp_south")
	# walk toward the safe; the vault door is shut
	var naive := [V(2, 9), V(18, 9)]
	run([naive], sts)
	run([[]], sts, game.tick + 10)
	look(-PI / 2, -0.05)
	await snap("s1_closed_vault_door")
	game.third_person = true
	await snap("s1_closed_vault_door_tp")
	game.third_person = false
	status("naive at vault door")
	run([[]], sts, 99999)
	status("loop over")
	finish_loop()


func s2_solo_l1() -> void:
	say("== S2 solo heist 1: plate, plate (ending loops early with Enter), rob with ~7s lockpick")
	begin(0, 1)
	var sts := start()
	run([[V(2, 13), {"end": 1}]], sts)
	say("  loop1 ended at %.1fs" % (game.recordings[-1]["frames"].size() / 60.0))
	finish_loop()
	sts = start()
	run([[V(2, 9), V(28, 9), V(28, 13), V(25, 13), {"end": 1}]], sts)
	say("  loop2 ended at %.1fs" % (game.recordings[-1]["frames"].size() / 60.0))
	finish_loop()
	await snap("s2_briefing_loop3_paths")
	sts = start()
	var rob := [V(2, 9), V(18, 9), V(18, 7)]
	run([rob], sts)
	look(-PI / 2, -0.05)
	await snap("s2_inside_open_doors")
	rob = [V(18, 5), V(19, 5), {"wait": 7.0}, {"crack": 1}, {"use": 1}]
	sts = [{"step": 0}]
	run([rob], sts)
	status("grabbed loot")
	rob = [V(18, 5), V(18, 9), V(28, 9), V(28, 12)]
	sts = [{"step": 0}]
	run([rob], sts)
	look(PI / 2, -0.1)
	game.third_person = true
	await snap("s2_running_with_bag_tp")
	game.third_person = false
	look(PI, -0.1)
	await snap("s2_ghost_on_plate_fp")
	sts = [{"step": 0}]
	run([[V(28, 13), V(19, 13)]], sts)
	status("end")
	if game.state_name() == "WON":
		await snap("s2_won")
	var pol: int = game.level.police_ticks
	say("  police left when escaping: %.1fs" % (pol / 60.0))


func s3_duo_l1_gold() -> void:
	say("== S3 duo heist 1: loop 2, A takes the bag, B (otherwise idle) tries the gold bar")
	begin(0, 2)
	var sts := start()
	run([[V(2, 13)], [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]], sts, 99999)
	finish_loop()
	sts = start()
	var a := [V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"wait": 6.0}, {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)]
	var b := [V(2, 10), V(18, 10), V(18, 5), V(16, 5), {"wait": 6.5}, {"use": 1}, V(18, 5), V(18, 10), V(28, 10), V(28, 13), V(19, 13)]
	run([a, b], sts)
	status("duo gold")
	say("  B held=%s pos=%s" % [str(game.lives[1].held.get("kind") if game.lives[1].held else null), str(game.lives[1].cell()) if game.is_playing() else "-"])
	# B grabs gold BEFORE A cracks? (gold is not in the safe?)
	begin(0, 2)
	sts = start()
	run([[V(2, 13)], [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]], sts, 99999)
	finish_loop()
	sts = start()
	b = [V(2, 10), V(18, 10), V(18, 5), V(16, 5), {"use": 1}, V(18, 5), V(18, 10), V(28, 10), V(28, 13), V(19, 13)]
	run([[], b], sts)
	status("B grabs gold immediately, A idle")


func s4_solo_l2() -> void:
	say("== S4 solo heist 2 (3 loops)")
	begin(1, 1)
	var sts := start()
	run([[V(13, 2), {"use": 1}, V(13, 6), {"throw": V(0, 1)}, V(27, 6), {"until": 10.0}, {"use": 1}, {"end": 1}]], sts)
	say("  loop1 ended %.1fs  last=%s" % [game.recordings[-1]["frames"].size() / 60.0, game.last_event])
	finish_loop()
	sts = start()
	run([[V(2, 6), {"until": 10.05}, V(2, 10), V(10, 10), V(10, 14), {"end": 1}]], sts)
	say("  loop2 ended %.1fs  last=%s" % [game.recordings[-1]["frames"].size() / 60.0, game.last_event])
	finish_loop()
	await snap("s4_briefing_l2_loop3")
	sts = start()
	run([[V(2, 6)]], sts)
	look(PI / 2, -0.2)
	await snap("s4_waiting_at_gap_door")
	var rob := [{"until": 10.05}, V(2, 10), V(13, 10), V(13, 12), {"use": 1}, V(13, 11), V(24, 11),
		{"use": 1}, V(24, 13), V(24, 14), V(27, 14), {"wait": 7.0}, {"crack": 1}, {"use": 1}, V(24, 14), V(24, 11), V(3, 11), V(3, 14)]
	sts = [{"step": 0}]
	run([rob], sts, int(15.0 * 60))
	look(0.0, -0.1)
	await snap("s4_l2_mid")
	run([rob], sts)
	status("solo L2")


func s5_solo_l3() -> void:
	say("== S5 solo heist 3 (3 loops)")
	begin(2, 1)
	var sts := start()
	run([[V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13), {"end": 1}]], sts)
	status("loop1")
	finish_loop()
	sts = start()
	run([[V(2, 8), V(11, 8), V(11, 13), V(26, 13), {"end": 1}]], sts)
	status("loop2")
	finish_loop()
	await snap("s5_briefing_l3_loop3")
	sts = start()
	var rob := [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"wait": 7.0}, {"crack": 1}, {"use": 1}, V(24, 7),
		V(19, 7), {"until": 25.0}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]
	run([rob], sts, int(9.0 * 60))
	look(0.0, -0.05)
	await snap("s5_l3_guard_ahead")
	run([rob], sts)
	status("solo L3 with 7s lockpick")
	if game.state_name() == "FAILED":
		await snap("s5_l3_failed")
	# a new player: walks straight east along row 8 in loop 1
	begin(2, 1)
	sts = start()
	run([[V(2, 8), V(28, 8)]], sts)
	status("L3 naive walk east")
	if game.state_name() == "FAILED":
		await snap("s5_l3_naive_caught")


## How much of each loop does each body spend standing still? (bored-holder metric)
func s6_idle_stats() -> void:
	say("== S6 idle time per recording (reference duo solutions, no early end)")
	var cases := [
		[0, [[[V(2, 13)], [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]]]],
		[2, [[[V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)], [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]]]],
	]
	game.test_mode = true
	for c in cases:
		begin(c[0], 2)
		var sts := start()
		run(c[1][0], sts, 99999)
		for i in game.recordings.size():
			var fr: PackedInt32Array = game.recordings[i]["frames"]
			var still := 0
			for x in fr:
				if (x & ~(Actor.END)) == Actor.NEUTRAL or (x & 0x3FF) == 0 and false:
					still += 1
			var path: PackedVector2Array = game.recordings[i]["path"]
			var moved := 0
			for k in range(1, path.size()):
				if path[k] != path[k - 1]:
					moved += 1
			say("  level %d rec %d: %d ticks, moving %.1fs, still %.1fs" % [c[0] + 1, i, fr.size(), moved / 60.0, (fr.size() - moved) / 60.0])
	game.test_mode = false


func _done(plans: Array, sts: Array) -> bool:
	for i in sts.size():
		var plan: Array = plans[i] if i < plans.size() else []
		if sts[i]["step"] < plan.size():
			return false
	return true
