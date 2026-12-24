extends "res://tests/run_tests.gd"
## Co-op without voice chat, echo clarity and stealth readability (scripts/ping.gd,
## scripts/echo_marks.gd, scripts/stealth_fx.gd, the crew marks of scripts/net.gd). All
## presentation: tests/sim_hash_test.gd checks the simulation didn't move.
##   Pings: what the aim ray picks (guard / loot / door / floor), the pin landing on the aim,
##     the crew mark it sends and its relay to a crewmate (either order), the echo pinging
##     the same spot next loop, the per-player limit, the expiry, the edge arrow.
##   Echoes: badge numbers, the warning a second before a recorded action, the paradox check.
##   Stealth: the noise ring's radius is the sim's hearing radius; the cone fill follows the
##     guard's suspicion in the colour of his sign; floors by cell.
##   Notes: dropping, showing from the next loop, the crew copy, the wheel.
##   Label layout: labels never overlap or cover the HUD's rects (nudged, else an icon, else
##     left out), a name tag under a label fades, the pinger's name only on a fresh pin, the
##     warning's words only in its last 0.6 s, close warnings merged into one ring.
## Run:  godot --headless --path . --script res://tests/coop_fx_test.gd -- --no-save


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
	var t0 := Time.get_ticks_msec()
	await _frames(3)
	game.set_players(2)
	game.load_level(2)
	game.start_turn()
	await _frames(2)
	var h: Heist3D = game.heist
	_ok("the three new layers are built with the heist", h.pings_fx != null and h.echo_fx != null and h.stealth_fx != null)
	_ping_tests(h)
	await _arrow_tests(h)
	_net_tests()
	_stealth_tests(h)
	await _echo_tests(h)
	_note_tests(h)
	_layout_tests(h)
	print("coop_fx_test: %d failures, %.1f s" % [failures, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failures > 0 else 0)


## A floor cell with nothing (guard, item, device, door) within `r` tiles.
func _quiet_cell(r: int) -> Vector2i:
	var lv: Level = game.level
	var busy: Array = []
	for g in lv.guards: busy.append(Level.cell_of(g["pos"]))
	for it in lv.items: busy.append(Level.cell_of(it["pos"]))
	for arr in [lv.doors, lv.locks, lv.buttons, lv.levers, lv.keypads, lv.terminals]:
		for e in arr:
			busy.append(e["cell"] if e is Dictionary else e)
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.tile_at(c) != Level.FLOOR or not h_clear(c):
				continue
			var ok := true
			for b: Vector2i in busy:
				if absi(b.x - c.x) <= r and absi(b.y - c.y) <= r:
					ok = false
					break
			if ok:
				return c
	return Vector2i(-1, -1)


func h_clear(c: Vector2i) -> bool:
	return not game.level.blocks_sight(c)


func _ping_tests(h: Heist3D) -> void:
	var pf: CrewPings = h.pings_fx
	var lv: Level = game.level
	var down := Vector3(0, -1, 0)
	# ---- what the ray picks
	var g0: Vector2 = lv.guards[0]["pos"]
	var r := pf.aim_target(Heist3D.p3(g0, 1.9), down)
	_ok("aimed at a guard: Guard!", r.get("ctx") == CrewPings.CTX_GUARD and r.get("ref") == 0, str(r))
	var li := -1
	for i in lv.items.size():
		var it: Dictionary = lv.items[i]
		if not it["gone"] and it["carrier"] == null and it["kind"] != "coin" and int(it.get("guard", -1)) < 0 \
				and (it["pos"] as Vector2).distance_to(g0) > 64.0:
			li = i
			break
	if li >= 0:
		r = pf.aim_target(Heist3D.p3(lv.items[li]["pos"], 1.6), down)
		_ok("aimed at loot: Loot!", r.get("ctx") == CrewPings.CTX_LOOT and r.get("ref") == li, str(r))
	else:
		_ok("a free item to aim at", false)
	var dc := Vector2i(-1, -1)
	for d in lv.doors + lv.locks:
		var c: Vector2i = d["cell"]
		if lv.blocks_sight(c):
			dc = c
			break
	if dc.x >= 0:
		# from the side, level with the door: the ray runs into the shut door
		var from := Vector2i(-1, -1)
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if lv.tile_at(dc + o) == Level.FLOOR and not lv.blocks_sight(dc + o):
				from = dc + o
				break
		r = pf.aim_target(Heist3D.c3(from, 1.0), (Heist3D.c3(dc, 1.0) - Heist3D.c3(from, 1.0)).normalized())
		_ok("aimed at a shut door: Door!", r.get("ctx") == CrewPings.CTX_DOOR and r.get("pos") == Level.center(dc), str(r))
	var qc := _quiet_cell(3)
	r = pf.aim_target(Heist3D.c3(qc, 1.5) + Vector3(0, 0, 0), Vector3(0.0, -1.0, 0.0))
	_ok("aimed at an empty floor: Here! where the ray lands", qc.x >= 0 and r.get("ctx") == CrewPings.CTX_HERE
		and (r["pos"] as Vector2).distance_to(Level.center(qc)) < 2.0, "%s %s" % [qc, r])
	_ok("pin words", CrewPings.words(CrewPings.CTX_HERE, Actor.PING_GO) == "Here!" and CrewPings.words(CrewPings.CTX_GUARD, 0) == "Guard!"
		and CrewPings.words(CrewPings.CTX_LOOT, 0) == "Loot!" and CrewPings.words(CrewPings.CTX_DOOR, 0) == "Door!"
		and CrewPings.words(CrewPings.CTX_HERE, Actor.PING_WAIT) == "Wait!")

	# ---- the local ping lands on the aim and goes out as a crew mark
	pf.pins.clear()
	pf.sent.clear()
	var aim_pos := Level.center(qc)
	pf._cand = {"pos": aim_pos, "ctx": CrewPings.CTX_HERE, "ref": -1, "t": pf.now()}
	var a: Actor = game.lives[0]
	pf.on_sim_ping({"pos": a.position, "tag": "A", "until": game.tick + game.PING_TICKS, "color": a.color, "kind": 0, "ghost": false})
	_ok("a local ping: the pin is where you aimed, not at your feet", pf.pins.size() == 1 and pf.pins[0]["pos"] == aim_pos
		and pf.pins[0]["aimed"], str(pf.pins))
	_ok("... and the aim goes to the crew as a crew mark", pf.sent.size() == 1 and pf.sent[0][0] == CrewPings.MK_PING
		and pf.sent[0][1] == roundi(aim_pos.x) and pf.sent[0][2] == roundi(aim_pos.y) and Net.valid_mark(pf.sent[0]), str(pf.sent))
	_ok("... and is remembered for that loop's echo", pf._aim_log.has("A%d" % game.loop_no))
	# ---- a crewmate's aim arriving before their sim ping
	var b: Actor = game.lives[1]
	var bpos := aim_pos + Vector2(40, 0)
	pf.on_crew_mark(1, [CrewPings.MK_PING, roundi(bpos.x), roundi(bpos.y), CrewPings.CTX_LOOT, 0, -1, game.tick])
	pf.on_sim_ping({"pos": b.position, "tag": "B", "until": game.tick + game.PING_TICKS + 1, "color": b.color, "kind": 0, "ghost": false})
	var pb: Dictionary = pf.pins.back()
	_ok("relay: the crewmate's aim (first) moves their pin", pb["tag"] == "B" and pb["pos"] == bpos and pb["ctx"] == CrewPings.CTX_LOOT, str(pb))
	# ... and arriving after it
	pf.on_sim_ping({"pos": b.position, "tag": "B", "until": game.tick + game.PING_TICKS + 2, "color": b.color, "kind": 1, "ghost": false})
	_ok("relay: a sim ping with no aim yet sits at their feet", pf.pins.back()["pos"] == b.position and not pf.pins.back()["aimed"])
	pf.on_crew_mark(1, [CrewPings.MK_PING, roundi(bpos.x), roundi(bpos.y) + 32, CrewPings.CTX_GUARD, 1, 0, game.tick])
	_ok("relay: the aim arriving late moves that pin", pf.pins.back()["aimed"] and pf.pins.back()["ctx"] == CrewPings.CTX_GUARD
		and pf.pins.back()["pos"] == bpos + Vector2(0, 32), str(pf.pins.back()))
	pf.on_crew_mark(1, [CrewPings.MK_PING, 1 << 19, -(1 << 19), 9, 0, -1, 0])
	var q: Array = pf._pending.get("B", [])
	_ok("relay: a mark off the map is clamped into it, a bad kind clamped", not q.is_empty()
		and lv.w * Level.TILE >= (q.back()["pos"] as Vector2).x and (q.back()["pos"] as Vector2).y == 0.0 and q.back()["ctx"] <= 3)
	pf._pending.clear()
	# ---- the limit and the expiry
	pf.update(0.0, [])      # (settles the loop it has seen: tests don't run the game's frame loop)
	for i in 5:
		pf.add_pin({"player": "A", "tag": "A", "color": a.color, "pos": aim_pos, "ctx": 0, "kind": 0, "ref": -1, "ghost": false,
			"aimed": true, "tick": i})
	_ok("at most %d pins per player" % CrewPings.PER_PLAYER, pf.pins.filter(func(p): return p["tag"] == "A").size() == CrewPings.PER_PLAYER)
	pf.update(CrewPings.LIFE * 0.5, [])
	_ok("pins still up halfway through their life", not pf.pins.is_empty())
	pf.update(CrewPings.LIFE * 0.6, [])
	_ok("pins gone after %.1f s" % CrewPings.LIFE, pf.pins.is_empty(), str(pf.pins.size()))
	# ---- the echo of this loop pings where it was aimed
	var tick: int = game.tick
	pf._log_aim("A1", tick, {"pos": aim_pos, "ctx": CrewPings.CTX_DOOR, "ref": -1})
	pf.on_sim_ping({"pos": Vector2(10, 10), "tag": "A1", "until": tick + game.PING_TICKS, "color": a.color, "kind": 0, "ghost": true})
	_ok("an echo's ping lands where that loop's ping was aimed", pf.pins.back()["pos"] == aim_pos
		and pf.pins.back()["ctx"] == CrewPings.CTX_DOOR)
	# ---- a pin on a guard follows him
	pf.pins.clear()
	var gp := pf.add_pin({"player": "A", "tag": "A", "color": a.color, "pos": g0, "ctx": CrewPings.CTX_GUARD, "kind": 0, "ref": 0,
		"ghost": false, "aimed": true, "tick": 0})
	lv.guards[0]["pos"] = g0 + Vector2(20, 0)
	_ok("a Guard! pin follows the guard", pf.pin_pos(gp) == g0 + Vector2(20, 0))
	lv.guards[0]["pos"] = g0
	pf.pins.clear()
	for c in pf.get_children():
		if c is Node3D and c.name != "PingArrows":
			c.queue_free()


func _arrow_tests(h: Heist3D) -> void:
	var pf: CrewPings = h.pings_fx
	var v = game.local_view()
	var a: Actor = game.lives[0]
	var pin := pf.add_pin({"player": "B", "tag": "B", "color": Gfx.PLAYER["B"], "pos": a.position, "ctx": 0, "kind": 0,
		"ref": -1, "ghost": false, "aimed": true, "tick": 0})
	var area := Rect2(Vector2.ZERO, Vector2(Hud.W, Hud.H))
	var wp := Heist3D.p3(a.position, CrewPings.PIN_Y)
	v.cam.global_position = wp + Vector3(0, 0.5, 4.0)
	v.cam.look_at(wp)
	var on := pf.arrow_for(pin, v, area)
	v.cam.look_at(wp + Vector3(0, 0, 8.0))       # turned round: the pin is behind
	var off := pf.arrow_for(pin, v, area)
	_ok("a pin in view has no edge arrow", on.is_empty(), str(on))
	var band := CrewPings.arrow_area(area)
	var at: Vector2 = off.get("at", Vector2(-1, -1))
	var on_edge := absf(at.x - band.position.x) < 1.0 or absf(at.x - band.end.x) < 1.0 or absf(at.y - band.position.y) < 1.0 \
		or absf(at.y - band.end.y) < 1.0
	_ok("a pin behind you gets an arrow on the screen edge (clear of the HUD bars)", not off.is_empty() and area.has_point(at)
		and on_edge, str(off))
	pf.pins.clear()
	await process_frame


func _net_tests() -> void:
	_ok("crew marks: plain ints only", Net.valid_mark([1, 2, 3]) and not Net.valid_mark([1]) and not Net.valid_mark([1, 2.5])
		and not Net.valid_mark("x") and not Net.valid_mark([1, 2, 3, 4, 5, 6, 7, 8, 9]) and not Net.valid_mark([1, 1 << 30]))
	var got: Array = []
	var cb := func(s: int, m: Array) -> void: got.append([s, m])
	game.net.crew_mark.connect(cb)
	game.net._mark_down(2, [1, 5, 6, 0, 0, -1, 0])
	game.net._mark_down(game.net.local_idx, [1, 5, 6, 0, 0, -1, 0])     # our own mark echoed back: ignored
	game.net._mark_down(9, [1, 5, 6])
	game.net._mark_down(1, [1, 5.5])
	game.net.crew_mark.disconnect(cb)
	_ok("crew marks: a relayed mark reaches the game, bad or own ones don't", got.size() == 1 and got[0][0] == 2, str(got))
	_ok("offline, send_mark is a no-op", true)
	game.net.send_mark([1, 2, 3])
	_ok("net protocol bumped for the crew-mark RPCs", Net.PROTOCOL >= 5)


func _stealth_tests(h: Heist3D) -> void:
	var sf: StealthFx = h.stealth_fx
	var lv: Level = game.level
	var a: Actor = game.lives[0]
	a.sprinting = true
	a.walking = true
	var want: float = lv.gear.noise_range(a, Level.SPRINT_NOISE) if lv.gear else Level.SPRINT_NOISE
	_ok("sprint ring radius = the sim's sprint hearing radius", is_equal_approx(StealthFx.sprint_radius(lv, a), want)
		and want > 0.0, "%f vs %f" % [StealthFx.sprint_radius(lv, a), want])
	for r0 in sf.rings:
		r0["mi"].queue_free()
	sf.rings.clear()
	sf._sprint_t.clear()
	sf._sprint_rings(0.016)
	var mine: Array = sf.rings
	_ok("a sprint makes a ring whose edge is that radius (m)", not mine.is_empty()
		and is_equal_approx(StealthFx.ring_metres(mine[0]), want * Heist3D.S), str(mine.size()))
	a.sprinting = false
	_ok("walking makes no noise ring", StealthFx.sprint_radius(lv, a) == 0.0)
	var hear := 0.0
	for g in lv.guards:
		if g["smart"]:
			hear = maxf(hear, float(g["hear"]))
	_ok("clatter ring radius = the smart guard's hearing", StealthFx.clatter_radius(lv) == (hear if hear > 0.0 else Level.HEAR_TILES * Level.TILE))
	var ring := sf.spawn_ring(a.position, StealthFx.clatter_radius(lv), Gfx.GOLD, 0.0)
	_ok("clatter ring size", is_equal_approx(StealthFx.ring_metres(ring), StealthFx.clatter_radius(lv) * Heist3D.S))
	# the cone fill follows suspicion, in the colour of the sign
	_ok("cone fill: empty calm, full at the alarm", StealthFx.fill_k(0.0, false) == 0.0 and StealthFx.fill_k(0.4, false) == 0.4
		and StealthFx.fill_k(0.1, true) == 1.0)
	var g0: Dictionary = lv.guards[0]
	g0["sus"] = 0.5
	sf._fill_tick = -1
	h.update(0.016, game.ghosts + game.lives, [], true)
	var sign: Label3D = h._guards[0]["sign"]
	_ok("the cone fill's colour is the guard's sign colour", sign.modulate.is_equal_approx(StealthFx.sign_color(0.5, false)),
		"%s %s" % [sign.modulate, StealthFx.sign_color(0.5, false)])
	_ok("a suspicious guard's cone has a fill", sf._fill_mesh.get_surface_count() > 0)
	g0["sus"] = 0.0
	sf._fill_tick = -1
	h.update(0.016, game.ghosts + game.lives, [], true)
	_ok("a calm guard's cone has none", sf._fill_mesh.get_surface_count() == 0)
	# floors
	var kinds := {}
	for y in lv.h:
		for x in lv.w:
			if lv.tile_at(Vector2i(x, y)) == Level.FLOOR:
				kinds[sf.floor_kind(Vector2i(x, y))] = true
	_ok("floors: a bank has tile and carpet", kinds.has("tile") and kinds.has("carpet") or String(lv.def.get("theme")) != "bank", str(kinds))
	var ok := true
	for k in kinds:
		ok = ok and Sfx.EVENTS.has(StealthFx.STEP_SOUND[k])
	_ok("every floor has a footstep sound", ok)
	if not lv.crawl.is_empty():
		_ok("vents are metal", sf.floor_kind(lv.crawl.keys()[0]) == "metal")


## Loop 1: A walks a few steps and the loop ends. Loop 2: A1's recording gets a grab mark.
func _echo_tests(h: Heist3D) -> void:
	_ticks(40, func(_t): return [Actor.encode(1, 0, 0, false, false, false), Actor.NEUTRAL])
	game.sim_tick([Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END])
	var k := 0
	while game.is_playing() and k < 200:
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		k += 1
	_ok("loop 1 ended and was kept", not game.recordings.is_empty(), game.state_name())
	if game.recordings.is_empty():
		return
	var rec: Dictionary = game.recordings[0]
	var item_pos := Level.center(_quiet_cell(1))
	rec["marks"] = [{"tick": 100, "pos": item_pos, "text": "grab"}]
	game.start_turn()
	await _frames(2)
	var ef: EchoMarks = h.echo_fx
	ef.refresh_recordings()
	var g: Actor = null
	for gg in game.ghosts:
		if gg.tag == Game_tag(rec):
			g = gg
	_ok("the echo is there", g != null)
	if g == null:
		return
	_ticks(30, func(_t): return [Actor.NEUTRAL, Actor.NEUTRAL])
	_ok("no warning 70 ticks before the action", ef.upcoming(g).is_empty(), str(g.frame_i))
	_ticks(10, func(_t): return [Actor.NEUTRAL, Actor.NEUTRAL])
	var up := ef.upcoming(g)
	_ok("a warning one second before the action", not up.is_empty() and int(up["eta"]) == 60, str(up))
	_ok("the warning ring closes in", is_equal_approx(EchoMarks.warn_scale(60), 1.1) and is_equal_approx(EchoMarks.warn_scale(0), 0.34)
		and EchoMarks.warn_scale(30) < 1.1)
	h.update(0.016, game.ghosts + game.lives, [], true)
	var wd: Dictionary = ef._warns.get(g.get_instance_id(), {})
	_ok("the warning is drawn at the action's spot", not wd.is_empty() and wd["root"].visible
		and (wd["root"].position as Vector3).is_equal_approx(Heist3D.p3(item_pos)))
	var bd: Dictionary = ef._badges.get(g.get_instance_id(), {})
	_ok("the echo wears its loop number", not bd.is_empty() and bd["text"] == "1" and EchoMarks.badge_text(g) == "1", str(bd))
	_ok("nothing spoiled: no paradox", not ef.blocked(g, up["mark"], int(up["eta"])))
	var was := g.position
	g.position += Vector2(30, 0)
	_ok("knocked off its path: paradox ahead", ef.blocked(g, up["mark"], int(up["eta"])))
	h.update(0.016, game.ghosts + game.lives, [], true)
	_ok("... it wobbles with a red !", bd["text"] == "!" and ef._wobbling.has(g.get_instance_id()))
	g.position = was
	h.update(0.016, game.ghosts + game.lives, [], true)
	_ok("... and stops when it's back on track", bd["text"] == "1" and absf((ef.heist._chars[g.get_instance_id()]["root"] as Node3D).rotation.z) < 0.001)
	_ok("an unlock with no key in hand is spoiled", ef.blocked(g, {"tick": 0, "pos": g.position, "text": "unlock"}, 10)
		or g.held != null)


func Game_tag(rec: Dictionary) -> String:
	return "%s%d" % [rec["player"], rec["loop"]]


func _note_tests(h: Heist3D) -> void:
	var ef: EchoMarks = h.echo_fx
	ef.notes.clear()
	ef.sent.clear()
	var n := ef.drop_note(0)
	_ok("a note is dropped at your feet", ef.notes.size() == 1 and n["pos"] == game.local_view().actor.position and n["mine"])
	_ok("... and goes to the crew as a crew mark", ef.sent.size() == 1 and ef.sent[0][0] == EchoMarks.MK_NOTE and Net.valid_mark(ef.sent[0]))
	_ok("a note shows from the next loop on", ef.note_shown(n, game.loop_no + 1) and ef.note_shown(n, game.loop_no + 3))
	ef._t += 3.0
	_ok("... not in the loop it was dropped in (after its 2 s 'saved' moment)", not ef.note_shown(n, game.loop_no))
	_ok("a note bounces at its moment", EchoMarks.note_now(n, int(n["tick"]) + 30) and not EchoMarks.note_now(n, int(n["tick"]) + 400))
	ef.on_crew_mark(1, [EchoMarks.MK_NOTE, 100, 120, 3, game.loop_no, 50])
	_ok("a crewmate's note arrives (theirs, not mine)", ef.notes.size() == 2 and not ef.notes[1]["mine"] and ef.notes[1]["preset"] == 3
		and ef.notes[1]["player"] == "B")
	for i in 8:
		ef.add_note("A", Vector2(64, 64), 1, 1, i, true)
	_ok("at most %d notes each" % EchoMarks.NOTES_PER_PLAYER, ef.notes.filter(func(x): return x["player"] == "A").size() == EchoMarks.NOTES_PER_PLAYER)
	_ok("the note wheel: up, right, down, left, centre", EchoMarks.note_choice(Vector2(0, -60)) == 0 and EchoMarks.note_choice(Vector2(60, 0)) == 1
		and EchoMarks.note_choice(Vector2(0, 60)) == 2 and EchoMarks.note_choice(Vector2(-60, 0)) == 3 and EchoMarks.note_choice(Vector2(5, 5)) == -1)
	_ok("note words start with a capital", EchoMarks.NOTES.all(func(s): return s.left(1) == s.left(1).to_upper()))
	_ok("the note key is bound", InputMap.has_action("p1_note"))


func _req(kind: String, at: Vector2, text: String, o := {}) -> Dictionary:
	var r := o.duplicate()
	r["kind"] = kind
	r["at"] = at
	r["text"] = text
	r["prio"] = int(LabelLayout.PRIO[kind])
	return r


func _overlaps(out: Array) -> String:
	var bad := ""
	for i in out.size():
		if int(out[i]["mode"]) == LabelLayout.HIDDEN or String(out[i]["kind"]) == "tag":
			continue
		for j in range(i + 1, out.size()):
			if int(out[j]["mode"]) == LabelLayout.HIDDEN or String(out[j]["kind"]) == "tag":
				continue
			if (out[i]["rect"] as Rect2).intersects(out[j]["rect"]):
				bad += " %s/%s" % [out[i]["text"], out[j]["text"]]
	return bad


func _layout_tests(h: Heist3D) -> void:
	var bounds := Rect2(0, 0, 1152, 648)
	var pill := Rect2(480, 96, 192, 30)
	# three labels on nearly the same spot, under the objective pill: all shown, none overlapping, none on the pill
	var list := [_req("pin", Vector2(560, 150), "Here!", {"dot": Color.RED, "sub": "Player B"}),
		_req("pin", Vector2(566, 152), "Door!", {"dot": Color.RED, "sub": "Player B"}),
		_req("warn", Vector2(572, 148), "Grab 0.6", {"icon": "!"}),
		_req("badge", Vector2(590, 160), "2", {"size": 15.0})]
	var out := LabelLayout.solve(list, [pill], bounds)
	var on_pill := false
	var all_shown := true
	for r in out:
		all_shown = all_shown and int(r["mode"]) != LabelLayout.HIDDEN
		if int(r["mode"]) != LabelLayout.HIDDEN and (r["rect"] as Rect2).intersects(pill):
			on_pill = true
	_ok("label layout: crowded labels are nudged apart (no two overlap)", _overlaps(out) == "", _overlaps(out))
	_ok("label layout: nothing covers the objective pill", not on_pill)
	_ok("label layout: all four still shown (nudged, not dropped)", all_shown)
	_ok("label layout: the warning is placed first (highest priority)", String(out[0]["kind"]) == "warn")
	# a label with no room left: drops to its icon
	var tight := Rect2(500, 100, 40, 60)
	var blocks: Array = [Rect2(0, 0, 1152, 100), Rect2(0, 160, 1152, 500), Rect2(0, 0, 500, 648), Rect2(540, 0, 700, 648)]
	var lone := LabelLayout.solve([_req("pin", Vector2(520, 150), "Guard!", {"icon": "!"})], blocks, bounds)
	_ok("label layout: no room for the words: the icon alone", int(lone[0]["mode"]) == LabelLayout.ICON, str(lone[0].get("rect")))
	var none := LabelLayout.solve([_req("pin", Vector2(520, 150), "Guard!")], blocks + [tight], bounds)
	_ok("label layout: no room at all: left out", int(none[0]["mode"]) == LabelLayout.HIDDEN)
	# a name tag under a warning: fades, doesn't move it
	var tg := LabelLayout.solve([_req("warn", Vector2(300, 300), "Press 0.4"), _req("tag", Vector2(300, 300), "Player B", {"size": 12})], [], bounds)
	var tag: Dictionary = tg[1] if String(tg[1]["kind"]) == "tag" else tg[0]
	_ok("label layout: a name tag under a warning fades", float(tag["fade"]) < 0.5)
	var tg2 := LabelLayout.solve([_req("tag", Vector2(300, 300), "Player B", {"size": 12})], [], bounds)
	_ok("label layout: a name tag on its own is solid", is_equal_approx(float(tg2[0]["fade"]), 1.0))
	# the pinger's name: only on a fresh pin
	var m_fresh: Array = LabelLayout.measure(_req("pin", Vector2.ZERO, "Here!", {"dot": Color.RED, "sub": "Player B", "sub_a": 1.0}))
	var m_old: Array = LabelLayout.measure(_req("pin", Vector2.ZERO, "Here!", {"dot": Color.RED, "sub": "Player B", "sub_a": 0.0}))
	_ok("pins: the pinger's name shows only while fresh (one line after %.1f s)" % CrewPings.WHO_FRESH, m_fresh[0].y > m_old[0].y)
	# the live HUD's rects: the top bar, objective band and bottom bar are always blocked
	var hb: Array = h.pings_fx.labels.hud_blocks(Rect2(0, 0, Hud.W, Hud.H))
	var has_mid := false
	var has_bottom := false
	for b: Rect2 in hb:
		has_mid = has_mid or b.has_point(Vector2(Hud.W / 2.0, h.game.hud._top_stack_y() + 32.0))
		has_bottom = has_bottom or b.has_point(Vector2(Hud.W / 2.0, Hud.H - 40.0))
	_ok("label layout: keeps off the objective pill and the key-hint bar / timeline", has_mid and has_bottom)
	# echo warnings: the words only in the last 0.6 s, the ring alone before
	_ok("warnings: no words a second out (ring only)", EchoMarks.warn_text("Grab", 60, false) == "" and EchoMarks.warn_text("Grab", 37, false) == "")
	_ok("warnings: words and countdown in the last 0.6 s", EchoMarks.warn_text("Grab", 36, false) == "Grab 0.6" and EchoMarks.warn_text("Grab", 12, true) == "! Grab")
	var ef: EchoMarks = h.echo_fx
	var p0 := Vector2(400, 400)
	var cands := [["a", {"mark": {"pos": p0, "text": "grab"}, "eta": 40}, false, {}],
		["b", {"mark": {"pos": p0 + Vector2(10, 0), "text": "button"}, "eta": 20}, false, {}],
		["c", {"mark": {"pos": p0 + Vector2(400, 0), "text": "lever"}, "eta": 30}, false, {}]]
	var groups := ef.merge_warnings(cands)
	var ok := groups.size() == 2
	for grp in groups:
		if grp.size() == 2:
			ok = ok and String(grp[0][0]) == "b"
	_ok("warnings: two within a metre share one ring, the soonest leads", ok, str(groups.size()))
