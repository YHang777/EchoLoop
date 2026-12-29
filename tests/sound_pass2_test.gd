extends "res://tests/run_tests.gd"
## Sound pass 2 (docs/AUDIO.md "Sound pass 2"; tools/audio/sound_pass2.py, scripts/guard_voice.gd):
##  - files: every new event resolves to small real files; the listen proxy (RMS / peak of what
##    ships, decoded again by the generator) has no silent or clipping sound; the size budget;
##    the city bed is a loop and rides in the browser's heist music pack
##  - guard barks: the bark per state change, per guard type (and the fallback a new type gets),
##    each guard's own pitch, the rate limits (a crowd takes turns), "Hey!" on a spot and the
##    alarm, "Ha-ha!" over a cuffed crewmate, snores, chats, idle hums only near and spaced
##  - floors: guard boots / pup paws / no drone steps per floor; the crew's sneak / run / goo,
##    teammates' and echoes' steps on their floor, landings by floor
##  - ambience: theme -> one-shots (and the city's), spacing; captions for every bark
##  - loot: sparkle pitch by value, ka-ching when the "+$" lands and when the haul grows
##  - presentation only: a heist hashes the same with the director (barks and all) on and off
## Run:  godot --headless --path . -s res://tests/sound_pass2_test.gd -- --no-save

const MAX_FILE := 40 * 1024          # one one-shot (the far-off ambience ones are the longest)
const MAX_MAIN := 1600 * 1024        # everything new in the main pack
const MAX_BED := 400 * 1024          # the city bed (music pack)
const REPORT := "res://assets/audio/sound_pass2_report.json"

var sfx: Sfx


class FakeLevel:
	extends RefCounted
	var guards: Array = []
	var alarm := false


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(3)
	game.prog.persist = false
	game.persist_save = false
	sfx = Sfx.new()
	game.add_child(sfx)
	game.sfx = sfx
	print("== files and the listen proxy")
	_files()
	print("== guard voices: selection, sets, pitch")
	_selection()
	print("== guard voices: rate limits and moments")
	_limits()
	print("== floors and footsteps")
	await _floors()
	print("== ambience")
	_ambience()
	print("== captions")
	_captions()
	print("== loot and gadgets")
	await _loot()
	game.sfx = null
	sfx.queue_free()
	await _frames(1)
	print("== presentation only")
	_presentation()
	game.prog.reset_state()
	print("ALL SOUND PASS 2 TESTS PASSED" if failures == 0 else "%d SOUND PASS 2 TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _files_of(stem: String) -> Array:
	var base := "res://assets/audio/" + (stem if "/" in stem else "sfx/" + stem)
	var out: Array = [base + ".ogg"] if FileAccess.file_exists(base + ".ogg") else []
	for i in range(1, 9):
		if FileAccess.file_exists("%s_%d.ogg" % [base, i]):
			out.append("%s_%d.ogg" % [base, i])
	return out


func _files() -> void:
	var rep: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REPORT)) if FileAccess.file_exists(REPORT) else {}
	_ok("the generator's listen report exists", not rep.is_empty())
	var bad: Array = []
	var big: Array = []
	var quiet: Array = []
	var stale: Array = []
	var total := 0
	var nfiles := 0
	var lines: Array = []
	for ev in Sfx.PASS2_EVENTS:
		if not Sfx.EVENTS.has(ev) or sfx.streams_of(ev).is_empty():
			bad.append(ev)
			continue
		var files := _files_of(String(Sfx.EVENTS[ev][0]))
		if files.is_empty() or files.size() != sfx.streams_of(ev).size():
			bad.append(ev + " (files)")
		for f in files:
			var n := FileAccess.get_file_as_bytes(f).size()
			total += n
			nfiles += 1
			if n > MAX_FILE or n < 1500:
				big.append("%s %d B" % [f.get_file(), n])
			var key := String(f).trim_prefix("res://")
			var r: Dictionary = rep.get(key, {})
			if r.is_empty() or int(r["bytes"]) != n:
				stale.append(f.get_file())
				continue
			# the listen proxy: no silence, no clipping, a sensible level for its kind
			if float(r["peak_db"]) > -0.4 or float(r["peak_db"]) < -24.0 or float(r["rms_db"]) < -38.0 or float(r["len"]) < 0.1:
				quiet.append("%s peak %.1f RMS %.1f" % [f.get_file(), r["peak_db"], r["rms_db"]])
			if f.ends_with("_1.ogg") or not f.get_basename().right(2).begins_with("_"):
				lines.append("%s %.1fs pk%.0f rms%.0f" % [f.get_file().get_basename(), r["len"], r["peak_db"], r["rms_db"]])
	print("   " + ", ".join(PackedStringArray(lines)))
	_ok("every new event is in the mix table with its files (%d events, %d files)" % [Sfx.PASS2_EVENTS.size(), nfiles], bad.is_empty(), str(bad))
	_ok("each file is small and real (under %d KB)" % (MAX_FILE / 1024), big.is_empty(), str(big))
	_ok("the listen report matches the files (re-run tools/audio/sound_pass2.py)", stale.is_empty(), str(stale))
	_ok("no new sound is silent or clipping (peak -24..-0.4 dBFS, RMS above -38)", quiet.is_empty(), str(quiet))
	_ok("the main pack grows by %.0f KB (budget %d KB)" % [total / 1024.0, MAX_MAIN / 1024], total < MAX_MAIN)
	var bed := _files_of("amb/amb_city")
	var bed_n := FileAccess.get_file_as_bytes(bed[0]).size() if not bed.is_empty() else 0
	var r: Dictionary = rep.get("assets/audio/amb/amb_city.ogg", {})
	_ok("the city bed exists, loops, is levelled like the beds (%.0f KB)" % (bed_n / 1024.0), bed_n > 20000 and bed_n < MAX_BED
		and Sfx.is_loop("amb/amb_city") and not r.is_empty() and float(r["rms_db"]) > -30.0 and float(r["rms_db"]) < -18.0
		and float(r["len"]) > 15.0)
	var plug := FileAccess.get_file_as_string("res://addons/echo_web_export/export_plugin.gd")
	_ok("the city bed rides in the browser's heist music pack (the main pack stays small)", plug.contains("\"res://assets/audio/amb/amb_city\""))
	var buses_ok := true
	for ev in Sfx.PASS2_EVENTS:
		var b := String(Sfx.EVENTS[ev][1])
		var want := "Voice" if ev.begins_with("bark_") or ev.begins_with("dog_") or ev.begins_with("bot_") or ev.begins_with("owl_") \
			else ("Ambience" if ev.begins_with("amb1_") else "")
		if want != "" and b != want:
			buses_ok = false
		if not b in ["Voice", "World", "UI", "Ambience", "Ghost"]:
			buses_ok = false
	_ok("barks on the Voice bus, far-off sounds on Ambience (their Settings sliders)", buses_ok)
	var loud: Array = Sfx.PASS2_EVENTS.filter(func(ev): return float(Sfx.EVENTS[ev][2]) > (3.0 if ev.begins_with("amb1_") else -2.0))
	_ok("nothing louder than a guard's shout in the mix table", loud.is_empty(), str(loud))


func _selection() -> void:
	var k := GuardVoice
	_ok("state changes pick their bark", k.key_for(0, 1) == "sus" and k.key_for(0, 2) == "search" and k.key_for(1, 3) == "search"
		and k.key_for(2, 3) == "" and k.key_for(2, 4) == "giveup" and k.key_for(0, 5) == "talk" and k.key_for(2, 7) == "talk"
		and k.key_for(7, 8) == "search" and k.key_for(0, 9) == "gotcha" and k.key_for(4, 0) == "" and k.key_for(3, 3) == ""
		and k.key_for(0, 6) == "search")
	_ok("each type speaks with its own set", k.event_for("guard", "hey") == "bark_hey" and k.event_for("pup", "hey") == "dog_hey"
		and k.event_for("hound", "search") == "sniff" and k.event_for("drone", "sus") == "bot_sus" and k.event_for("watcher", "idle") == "owl_idle"
		and k.event_for("chief", "talk") == "bark_talk" and k.event_for("sleepy", "sleep") == "snore")
	_ok("a set's missing keys fall back to the guard's voice; \"\" stays quiet", k.event_for("watcher", "search") == "bark_search"
		and k.event_for("watcher", "gotcha") == "bark_gotcha" and k.event_for("drone", "sleep") == "" and k.event_for("pup", "talk") == "")
	_ok("a new guard type (not in the table yet) gets the night guard's voice", k.event_for("brand_new_type", "hey") == "bark_hey"
		and k.step_event("brand_new_type", "wood") == "gstep_wood" and k.words_for("brand_new_type", "hey") == "Guard: \"Hey!\"")
	var missing: Array = []
	for set in k.SETS:
		for key in k.SETS[set]:
			var ev := String(k.SETS[set][key])
			if ev != "" and not ev.ends_with("_") and not Sfx.EVENTS.has(ev):
				missing.append("%s.%s=%s" % [set, key, ev])
	for t in k.TYPES:
		if not k.SETS.has(String(k.TYPES[t][0])):
			missing.append("type " + t)
	for t in GuardTypes.TYPES:
		if not k.TYPES.has(t):
			missing.append("no voice for " + t)
	_ok("every set's events are in the mix table, every guard type has a voice", missing.is_empty(), str(missing))
	var ps: Array = []
	var same := true
	for gi in 6:
		ps.append(k.pitch_of(gi, "guard"))
		same = same and is_equal_approx(k.pitch_of(gi, "guard"), k.pitch_of(gi, "guard"))
	var spread := true
	for i in ps.size():
		spread = spread and float(ps[i]) >= 0.89 and float(ps[i]) <= 1.13
	var distinct := {}
	for p in ps:
		distinct[snappedf(p, 0.005)] = true
	print("   guard pitches: %s; pup %.2f, chief %.2f" % [str(ps.map(func(p): return snappedf(p, 0.01))), k.pitch_of(0, "pup"), k.pitch_of(0, "chief")])
	_ok("each guard has its own pitch, deterministic, in 0.9..1.12", same and spread and distinct.size() >= 5)
	_ok("a pup squeaks higher than the Radio Chief", k.pitch_of(0, "pup") > k.pitch_of(0, "guard") * 1.0 and k.pitch_of(3, "pup") > k.pitch_of(3, "chief"))


func _fake(n: int, type := "guard") -> FakeLevel:
	var lv := FakeLevel.new()
	for i in n:
		lv.guards.append({"pos": Vector2(64.0 + 40.0 * i, 64.0), "state": 0, "type": type, "sus": 0.0, "alert_t": 0})
	return lv


func _limits() -> void:
	var v := GuardVoice.new()
	var lv := _fake(10)
	var lp := Vector2(100, 64)
	var t := 0.0
	v.tick(lv, t, lp, [])          # first look: states learnt, nothing said
	for g in lv.guards:
		g["state"] = 2               # ten guards start searching at once
	var out: Array = []
	var per_tick := 0
	for i in 15:                   # 1.5 s at 10 Hz
		t += 0.1
		var r := v.tick(lv, t, lp, [])
		per_tick = maxi(per_tick, r.size())
		out.append_array(r)
	_ok("ten guards searching at once take turns (%d barks in 1.5 s, at most %d a tick)" % [out.size(), per_tick],
		out.size() >= 1 and out.size() <= GuardVoice.WINDOW_MAX and per_tick == 1)
	# one guard: no second bark inside the gap, but a "!" cuts in
	var v2 := GuardVoice.new()
	var l2 := _fake(2)
	v2.tick(l2, 0.0, lp, [])
	l2.guards[0]["state"] = 2
	var a := v2.tick(l2, 0.5, lp, [])
	l2.guards[0]["state"] = 4
	var b := v2.tick(l2, 0.9, lp, [])
	l2.guards[0]["alert_t"] = 60
	var c := v2.tick(l2, 1.0, lp, [])
	_ok("search mutter, then no sigh inside the gap, then \"Hey!\" cuts in", a.size() == 1 and a[0][0] == "bark_search"
		and b.is_empty() and c.size() == 1 and c[0][0] == "bark_hey" and c[0][3] == "g_hey", "%s / %s / %s" % [a, b, c])
	var bark: Array = c[0]
	_ok("a bark comes from where the guard stands, in his pitch", bark[1] == l2.guards[0]["pos"]
		and is_equal_approx(float(bark[2]), GuardVoice.pitch_of(0, "guard")))
	# the alarm: the nearest guard shouts
	var v3 := GuardVoice.new()
	var l3 := _fake(3)
	v3.tick(l3, 0.0, lp, [])
	l3.alarm = true
	var d := v3.tick(l3, 0.1, Vector2(150, 64), [])
	_ok("the alarm: the nearest guard shouts \"Hey!\"", d.size() == 1 and d[0][0] == "bark_hey" and d[0][1] == l3.guards[2]["pos"], str(d))
	# a crewmate cuffed near a guard
	var v4 := GuardVoice.new()
	var l4 := _fake(2, "pup")
	var crew: Array = [Actor.new()]
	crew[0].position = l4.guards[1]["pos"] + Vector2(20, 0)
	v4.tick(l4, 0.0, lp, crew)
	crew[0].cuffed = true
	var e := v4.tick(l4, 0.1, lp, crew)
	_ok("a crewmate cuffed: the nearest guard (a pup: \"Yip yip!\") gloats", e.size() == 1 and e[0][0] == "dog_gotcha"
		and e[0][1] == l4.guards[1]["pos"] and String(e[0][4]).begins_with("Pup"), str(e))
	crew[0].free()
	# the nearest guard asleep (darted), EMP'd or a cat after a dot: the next one gloats, or nobody
	for out_kind in ["sleep_t", "emp_t", "pounce"]:
		var vb := GuardVoice.new()
		var lb := _fake(2)
		var cb: Array = [Actor.new()]
		cb[0].position = lb.guards[1]["pos"] + Vector2(20, 0)
		if out_kind == "pounce":
			lb.guards[1]["state"] = GuardTypes.G_POUNCE
		else:
			lb.guards[1][out_kind] = 300
		vb.tick(lb, 0.0, lp, cb)
		cb[0].cuffed = true
		var eb := vb.tick(lb, 0.1, lp, cb)
		_ok("a crewmate cuffed next to a guard that's %s: it doesn't say 'Ha-ha!'" % {"sleep_t": "asleep", "emp_t": "EMP'd", "pounce": "after a dot"}[out_kind],
			not eb.any(func(x): return x[5] == "gotcha" and x[1] == lb.guards[1]["pos"]), str(eb))
		cb[0].free()
	var v_out := GuardVoice.new()
	var l_out := _fake(2)
	l_out.guards[0]["emp_t"] = 300
	l_out.guards[1]["sleep_t"] = 300
	v_out.tick(l_out, 0.0, lp, [])
	l_out.alarm = true
	var quiet := v_out.tick(l_out, 0.1, lp, [])
	_ok("the alarm with every guard out of it: nobody shouts", not quiet.any(func(x): return x[5] == "hey"), str(quiet))
	# danger barks are never rate-limited: the window full, a "Hm?" still gets through
	var v_win := GuardVoice.new()
	var l_win := _fake(6)
	v_win.tick(l_win, 0.0, lp, [])
	for i in GuardVoice.WINDOW_MAX + 2:
		v_win._mark(i % 6, "idle", 0.1)
	_ok("a full window still lets \"Hm?\" and \"Hey!\" through (danger barks)", not v_win.allowed(1, "idle", 0.15)
		and v_win.allowed(1, "sus", 0.15) and v_win.allowed(1, "hey", 0.15) and not v_win.say(l_win, 2, "sus", 0.15).is_empty())
	# sleeping, talking, idle
	var v5 := GuardVoice.new()
	var l5 := _fake(3)
	l5.guards[0]["sleep_t"] = 600
	l5.guards[1]["state"] = 5
	v5.tick(l5, 0.0, lp, [])
	var snores := 0
	var talks := 0
	var idles: Array = []
	var tt := 0.0
	for i in 600:                # a minute
		tt += 0.1
		for r in v5.tick(l5, tt, lp, []):
			match String(r[5]):
				"sleep":
					snores += 1
				"talk":
					talks += 1
				"idle":
					idles.append(tt)
	var gaps_ok := true
	for i in range(1, idles.size()):
		gaps_ok = gaps_ok and idles[i] - idles[i - 1] >= GuardVoice.IDLE_GLOBAL - 0.01
	print("   a minute: %d snores, %d chat lines, %d idle hums" % [snores, talks, idles.size()])
	_ok("a darted guard snores now and then", snores >= 10 and snores <= 22)
	_ok("a guard chatting natters every few seconds", talks >= 12 and talks <= 30)
	_ok("idle hums: some, never two within %.0f s" % GuardVoice.IDLE_GLOBAL, idles.size() >= 1 and idles.size() <= 10 and gaps_ok)
	var v6 := GuardVoice.new()
	var l6 := _fake(1)
	v6.tick(l6, 0.0, Vector2(64 + 32 * 30, 64), [])
	var far := 0
	for i in 600:
		far += v6.tick(l6, 0.1 * i + 0.1, Vector2(64 + 32 * 30, 64), []).size()
	_ok("a guard far away (30 tiles) says nothing", far == 0)
	var v7 := GuardVoice.new()
	var l7 := _fake(1, "drone")
	v7.tick(l7, 0.0, lp, [])
	l7.guards[0]["sleep_t"] = 100
	var z := 0
	for i in 100:
		z += v7.tick(l7, 0.1 * i + 0.1, lp, []).size()
	_ok("a drone has no snore (its set says \"\")", z == 0)


func _floors() -> void:
	var g := GuardVoice
	_ok("guard boots by floor", g.step_event("guard", "carpet") == "gstep_carpet" and g.step_event("guard", "tile") == "gstep_marble"
		and g.step_event("chief", "metal") == "gstep_metal" and g.step_event("sleepy", "wood") == "gstep_wood"
		and g.step_event("guard", "concrete") == "gstep_concrete")
	_ok("pups pad on paws, drones make no steps", g.step_event("pup", "tile") == "step_paw" and g.step_event("hound", "carpet") == "step_paw"
		and g.step_event("drone", "wood") == "")
	var floors_ok := true
	for f in StealthFx.STEP_SOUND:
		floors_ok = floors_ok and Sfx.EVENTS.has(Sfx.crew_step(f)) and Sfx.EVENTS.has(g.step_event("guard", f))
		floors_ok = floors_ok and Sfx.EVENTS[Sfx.crew_step(f)][0] == StealthFx.STEP_SOUND[f]
	_ok("every floor has crew (teammate) and guard steps", floors_ok)
	_ok("landings by floor", Sfx.land_for("carpet") == "land_soft" and Sfx.land_for("metal") == "land_metal"
		and Sfx.land_for("tile") == "land_hard" and Sfx.land_for("wood") == "land_hard")
	# in a heist: the director steps guards on their floor (by type)
	game.set_players(2)
	game.load_level(1)
	game.start_turn()
	game.views[0].active = true
	await _frames(3)
	sfx._update_listener()
	var lv = game.level
	if lv.guards.is_empty():
		_ok("level 2 has a guard", false)
		return
	var gd: Dictionary = lv.guards[0]
	var p0: Vector2 = gd["pos"]
	var me: Actor = game.lives[0]
	var f0 := sfx._floor_at(p0)
	var want := g.step_event(GuardTypes.type_of(gd), f0)
	var fx = game.heist.stealth_fx
	_ok("the floor under a guard comes from the level (%s)" % f0, fx == null or f0 == fx.floor_kind(Level.cell_of(p0)))
	sfx._lpos = p0 + Vector2(40, 0)
	sfx._lhas = true
	var n0 := int(sfx.fired.get(want, 0))
	sfx._gpos.clear()
	for i in 6:        # (the guard's position as the director sees it; restored after)
		gd["pos"] = p0 + Vector2(6.0 * (i + 1), 0.0)
		sfx._t += 0.06
		sfx._update_steps()
	gd["pos"] = p0
	sfx._gpos.clear()
	_ok("a walking guard's boots fire on his floor (%s)" % want, int(sfx.fired.get(want, 0)) > n0)
	# the local crew: sneak / run / goo layers on the step
	sfx._t += 1.0
	var c0: Dictionary = sfx.fired.duplicate()
	me.vel = Vector2(0.4, 0.0)       # ~1.5 m/s: sneaking
	me.sprinting = false
	sfx.play("step")
	_ok("a sneaking step adds the tiptoe", int(sfx.fired.get("step_tiptoe", 0)) > int(c0.get("step_tiptoe", 0)))
	sfx._t += 1.0
	var c1: Dictionary = sfx.fired.duplicate()
	me.vel = Vector2(1.7, 0.0)
	me.sprinting = true
	sfx.play("step", 4.0, 1.08)
	_ok("a sprinting step adds the pitter-patter", int(sfx.fired.get("step_run", 0)) > int(c1.get("step_run", 0))
		and int(sfx.fired.get("step_tiptoe", 0)) == int(c1.get("step_tiptoe", 0)))
	me.sprinting = false
	me.vel = Vector2.ZERO
	sfx._t += 1.0
	var c2: Dictionary = sfx.fired.duplicate()
	lv.gear.fx.append({"k": "goo", "pos": me.position, "t0": lv.tick, "until": lv.tick + 100})
	sfx.play("step")
	lv.gear.fx.pop_back()
	_ok("a step in sticky goo squelches", int(sfx.fired.get("step_goo", 0)) > int(c2.get("step_goo", 0)))
	# teammates and echoes walk on their own floor
	var src := FileAccess.get_file_as_string("res://scripts/sfx.gd")
	_ok("teammates' and echoes' steps follow their floor", src.contains("crew_step(_floor_at(l.position))") and src.contains("_echo_floor = _floor_at(a.position)"))
	# a landing after a climb
	sfx._t += 1.0
	var c3: Dictionary = sfx.fired.duplicate()
	sfx._crew_t = -9.0
	sfx._climb_was[0] = true
	me.climb = 0
	sfx._update_interact(0.05)
	var land := Sfx.land_for(sfx._floor_at(me.position))
	_ok("coming down from a climb lands by the floor (%s)" % land, int(sfx.fired.get(land, 0)) > int(c3.get(land, 0)))


func _ambience() -> void:
	var all_ok := true
	for th in ["museum", "bank", "casino", "docks"]:
		var shots := Sfx.amb_shots(th)
		var own: Array = Sfx.AMB_SHOTS[th]
		all_ok = all_ok and shots.size() == own.size() + Sfx.CITY_SHOTS.size()
		for ev in shots:
			all_ok = all_ok and Sfx.EVENTS.has(ev) and not sfx.streams_of(ev).is_empty()
	_ok("each theme has its own far-off sounds plus the city's", all_ok and Sfx.AMB_SHOTS["docks"].has("amb1_horn")
		and Sfx.AMB_SHOTS["bank"].has("amb1_phone") and Sfx.AMB_SHOTS["casino"].has("amb1_slots") and Sfx.AMB_SHOTS["museum"].has("amb1_chime"))
	_ok("an unknown theme falls back to the bank's", Sfx.amb_shots("brand_new_style") == Sfx.amb_shots("bank"))
	# spacing: in a heist, far-off sounds come every AMB_EVERY seconds or so
	sfx._amb_next = sfx._t
	sfx._lhas = true
	var n := 0
	var c0 := 0
	for ev in Sfx.PASS2_EVENTS:
		if ev.begins_with("amb1_"):
			c0 += int(sfx.fired.get(ev, 0))
	for i in 1200:       # two minutes at 10 Hz
		sfx._t += 0.1
		sfx._update_outside(0.1, Sfx.S_PLAYING)
	for ev in Sfx.PASS2_EVENTS:
		if ev.begins_with("amb1_"):
			n += int(sfx.fired.get(ev, 0))
	n -= c0
	print("   %d far-off sounds in two minutes" % n)
	_ok("far-off one-shots are spaced out (%d in 2 min)" % n, n >= 4 and n <= 14)
	_ok("the city bed plays in a heist (placed at the way out)", sfx._city.stream != null and sfx._city.playing)
	_ok("the bank's lobby gets the hush bed", FileAccess.get_file_as_string("res://scripts/sfx.gd").contains("\"bank\": \"amb/amb_room_hush\""))


func _captions() -> void:
	var miss: Array = []
	for key in GuardVoice.CAP_KEY:
		if not Hud.SOUND_CAPS.has(GuardVoice.CAP_KEY[key]):
			miss.append(key)
	var caps_ok := true
	for set in GuardVoice.WORDS:
		for key in GuardVoice.WORDS[set]:
			var w := String(GuardVoice.WORDS[set][key])
			caps_ok = caps_ok and w.length() > 2 and w[0] == w[0].to_upper() and not GuardVoice.CAP_KEY.get(key, "").is_empty()
	_ok("every bark has a sound caption key", miss.is_empty(), str(miss))
	_ok("caption words start with a capital", caps_ok)
	_ok("\"Hey!\" and \"Ha-ha!\" are drawn as trouble", Hud.CAP_BAD.has("g_hey") and Hud.CAP_BAD.has("g_gotcha"))
	# a real bark puts its caption up
	var gs := GameSettings.inst()
	var was: bool = gs.get_b("sound_captions")
	gs.set_value("sound_captions", true, false)
	game.hud._caps.clear()
	var lv = game.level
	if not lv.guards.is_empty():
		sfx._t += 5.0
		sfx.voice.reset()
		sfx.play_at("huh", lv.guards[0]["pos"])
		var t := GuardTypes.type_of(lv.guards[0])
		var cap: bool = game.hud._caps.any(func(c): return c[3] == "huh" and String(c[0]) == GuardVoice.words_for(t, "sus"))
		_ok("the sim's \"huh\" plays in the guard's own voice with its caption", cap and int(sfx.fired.get(GuardVoice.event_for(t, "sus"), 0)) > 0,
			str(game.hud._caps))
	gs.set_value("sound_captions", was, false)


func _loot() -> void:
	_ok("the sparkle rises with the value", Sfx.value_pitch(250) < Sfx.value_pitch(400) and Sfx.value_pitch(400) < Sfx.value_pitch(1000)
		and Sfx.value_pitch(1000) <= 1.35 and Sfx.value_pitch(10) >= 0.8 and absf(Sfx.value_pitch(250) - 1.0) < 0.05)
	var me: Actor = game.lives[0]
	var lv = game.level
	sfx._t += 2.0
	var c0: Dictionary = sfx.fired.duplicate()
	sfx._crew_t = -9.0
	sfx._held_was[0] = ""
	var held = me.held
	me.held = {"kind": "gold"}
	sfx._update_interact(0.05)
	me.held = held
	sfx._held_was[0] = String(held["kind"]) if held != null else ""
	_ok("lifting a gold bar sparkles", int(sfx.fired.get("loot_sparkle", 0)) > int(c0.get("loot_sparkle", 0)))
	for i in 12:
		sfx._t += 0.1
		sfx._process(0.0)
	_ok("... and the register rings as its \"+$\" lands", int(sfx.fired.get("kaching", 0)) > int(c0.get("kaching", 0)))
	sfx._t += 2.0
	var c1: Dictionary = sfx.fired.duplicate()
	sfx._voice_t = -9.0
	sfx._haul_was = lv.haul
	lv.haul += 400
	sfx._update_voices()
	lv.haul -= 400
	sfx._haul_was = lv.haul
	_ok("loot out of the building: ka-ching", int(sfx.fired.get("kaching", 0)) > int(c1.get("kaching", 0)))
	# gadgets: a smoke cloud, a decoy, a sticky cam, a wedge (read off the sim, never written)
	sfx._t += 2.0
	sfx._voice_t = -9.0
	sfx._update_voices()           # (the watcher has seen this tick)
	var c2: Dictionary = sfx.fired.duplicate()
	var t0: int = lv.tick + 1
	lv.gear.clouds.append({"pos": me.position, "until": t0 + 100, "r": 64.0, "t0": t0})
	lv.gear.fx.append({"k": "decoy", "pos": me.position, "t0": t0, "until": t0 + 100})
	lv.gear.fx.append({"k": "cam", "pos": me.position, "t0": t0, "until": t0 + 100})
	var di := -1
	for i in lv.doors.size():
		if not lv.doors[i].get("wedged", false):
			di = i
			break
	if di >= 0:
		lv.doors[di]["wedged"] = true
	sfx._voice_t = -9.0
	sfx._update_voices()
	lv.gear.clouds.pop_back()
	lv.gear.fx.pop_back()
	lv.gear.fx.pop_back()
	if di >= 0:
		lv.doors[di]["wedged"] = false
	for i in 6:
		sfx._t += 0.1
		sfx._process(0.0)
	var got: Array = []
	for ev in ["smoke_hiss", "decoy_land", "cam_stick"] + (["wedge"] if di >= 0 else []):
		if int(sfx.fired.get(ev, 0)) <= int(c2.get(ev, 0)):
			got.append(ev)
	_ok("gadgets sound off when they land (smoke hiss, decoy bonk, cam thwop, wedge)", got.is_empty(), "missing " + str(got))
	var src := FileAccess.get_file_as_string("res://scripts/sfx.gd")
	_ok("the echoes step back in with a whoosh", src.contains("\"echo_whoosh\", game.ghosts[i].position"))


func _presentation() -> void:
	var a := _hash_run(false)
	var b := _hash_run(true)
	_ok("sim hash identical with the barks, steps and ambience on and off (%d ticks)" % a[0].size(), a[0] == b[0] and a[0].size() > 100)
	print("   barks in the run: %s" % str(b[1]))


func _hash_run(with_audio: bool) -> Array:
	var s: Sfx = null
	if with_audio:
		s = Sfx.new()
		game.add_child(s)
		game.sfx = s
	var out: Array = []
	for h in [1, 2]:
		game.set_players(2)
		game.load_level(h)
		for plans in ref_plans(h, 2)["loops"]:
			game.start_turn()
			game.views[0].active = true
			var sts: Array = []
			for i in game.lives.size():
				sts.append({"step": 0})
			var g := 0
			while game.is_playing() and g < 20000:
				g += 1
				game.sim_tick(bot_inputs(plans, sts))
				if s:
					s._process(1.0 / 60.0)
				out.append(game.world_hash())
	var said: Dictionary = s.voice.said.duplicate() if s else {}
	if s:
		game.sfx = null
		s.queue_free()
	return [out, said]
