extends SceneTree
## The way into the vault (VaultEntry): on every hand-made heist and a spread of dealt jobs the
## vault's door is found, something known opens it, the lines are plain, the goal chip and marker
## never give away what nobody has seen, and doing what it says opens the door.
## Run: godot --headless --path . --script res://tests/vault_entry_test.gd -- --no-save

var fails := 0
var game


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _initialize() -> void:
	_run()


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	var kinds := {}
	for n in 4:
		for crew in [1, 2, 3, 4]:
			game.set_players(crew)
			game.load_level(n)
			game.start_turn()
			_check("H%d crew %d" % [n + 1, crew], kinds)
	for t in LevelGen.TIER_COUNT:
		for sd in range(1, 13):
			var crew := 1 + sd % 4
			game.set_players(crew)
			game.run_cmd("level", (LevelGen.JOB0 + t) | (sd << 8))
			game.start_turn()
			_check("tier %d seed %d crew %d" % [t, sd, crew], kinds)
			ok(VaultEntry.cell(game.level) == game.level.def["gen"]["vault_door"], "tier %d seed %d: another door" % [t, sd])
	_beam()
	_code()
	_switches()
	# co-op: a free player is asked for their own vote (the HUD once took everybody for a spectator)
	ok(game.voters().has(game.players.find(Gfx.SEATS[game.net.local_idx])), "the local player has no vote")
	print("locks met: ", kinds)
	for k in ["plate", "wheel", "dualkey", "cryptex"]:
		ok(kinds.has(k), "no %s vault in the sample" % k)
	print("ALL VAULT ENTRY TESTS PASSED" if fails == 0 else "%d VAULT ENTRY TEST(S) FAILED" % fails)
	quit(1 if fails else 0)


## Training heist 1: standing in the light beam is called out, beside it the beam connects.
func _beam() -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	var lv: Level = game.level
	var a: Actor = game.lives[0]
	var m: Vector2i = lv.dev.mirrors.filter(func(x): return not x["fixed"])[0]["cell"]
	for row in [[Vector2i(1, 0), "You're", false], [Vector2i(0, 1), "You're", false], [Vector2i(0, -1), "The beam", true]]:
		a.position = Level.center(m + row[0])
		a.use_held = true
		lv.dev.update([a])
		var note := VaultEntry.beam_note(lv, a)
		ok(not note.is_empty() and String(note[0]).begins_with(row[1]) and note[1] == row[2], "beam note %s: %s" % [row[0], note])
	# the door card on an ordinary shut door, and the way there round a corner
	var air := Onboarding.T_AIRLOCK
	a.position = Level.center(air + Vector2i(0, 1))
	var st := VaultEntry.door_ahead(lv, game.fog, a, -PI / 2)
	ok(not st.is_empty() and not st["vault"], "no card at the airlock")
	var w := VaultEntry.way(lv, game.fog, a.cell(), Onboarding.T_PLATE)
	ok(w != Onboarding.T_PLATE and lv.tile_at(w) != Level.WALL, "the plate is behind a wall, yet pointed at: %s" % w)
	ok(VaultEntry.way(lv, game.fog, a.cell(), air + Vector2i(3, 1)) == air + Vector2i(3, 1), "in plain sight, yet led round")


## A door behind a keypad, once seen: the goal asks for the code halves, counts them as they are
## read, shows the known digits, then sends you to the keypad. Markers sit on the wall's face.
func _code() -> void:
	for sd in range(1, 60):
		game.set_players(1)
		game.run_cmd("level", (LevelGen.JOB0 + 1) | (sd << 8))
		game.start_turn()
		var lv: Level = game.level
		if lv.keypads.is_empty() or lv.infos.size() < 2 or not Onboarding.tutorial_beat(game).is_empty():
			continue
		var kp: Dictionary = lv.keypads[0]
		var door := VaultEntry.NONE
		for d in lv.doors:
			if kp["ch"] in d["chs"]:
				door = d["cell"]
		if door == VaultEntry.NONE or VaultEntry.cell(lv) == door:
			continue
		game.fog.seen.fill(1)
		game.fog.version += 1
		if VaultEntry.gate(lv, game.fog, game.lives[0].cell()) != door:
			continue
		var v: PlayerView = game.local_view()
		var obj: Dictionary = game.objective(v)
		ok(String(obj.get("chip", "")).begins_with("Open the door:  Find the code") and String(obj["chip"]).contains("0 of 2"), "code, nothing read: %s" % obj)
		game.fog.read[lv.infos[0]["cell"]] = true
		obj = game.objective(v)
		ok(String(obj["chip"]).contains("1 of 2") and String(obj["chip"]).contains("–"), "code, one half read: %s" % obj["chip"])
		game.fog.read[lv.infos[1]["cell"]] = true
		obj = game.objective(v)
		ok(String(obj["chip"]).contains("on the keypad") and not String(obj["chip"]).contains("–"), "code, both read: %s" % obj["chip"])
		var f := VaultEntry.face(lv, kp["cell"], v.actor.position)
		ok(not lv.mounted.has(kp["cell"]) or absf(f.distance_to(Level.center(kp["cell"])) - Level.TILE * 0.5) < 0.1, "the keypad's marker is inside the wall")
		print("code door: seed ", sd)
		return
	ok(false, "no job with a code door in front of the vault")


## Switches: the goal names the next one that counts, never the one just used; an echo on its way
## to a plate is announced with its time; a wrong press says so.
func _switches() -> void:
	var met := {}
	for sd in range(1, 80):
		if met.size() == 2:
			break
		game.set_players(1)
		game.run_cmd("level", LevelGen.JOB0 | (sd << 8))
		game.start_turn()
		var lv: Level = game.level
		for d in lv.doors:
			var ls := VaultEntry.locks(lv, d["cell"])
			if ls.is_empty() or met.has(ls[0]["kind"]):
				continue
			if ls[0]["kind"] == "shuttle":
				met["shuttle"] = true
				ok((ls[0]["left"] as Array).size() == 2, "two fresh buttons")
				var first: Vector2i = ls[0]["left"][0]
				for i in lv.buttons.size():
					if lv.buttons[i]["cell"] == first:
						lv.shuttle_last[lv.buttons[i]["shuttle"]] = i
				ls = VaultEntry.locks(lv, d["cell"])
				ok((ls[0]["left"] as Array).size() == 1 and not ls[0]["left"].has(first), "the used button is still offered")
			elif ls[0]["kind"] == "relay":
				met["relay"] = true
				var ch: int = lv.dev.relays[0]["ch"]
				ok(ls[0]["name"] == "Switch 1" and (ls[0]["left"] as Array).size() == 1, "relay: switch 1 first")
				lv.dev.chains[ch]["stage"] = 1
				lv.dev.chains[ch]["last"] = lv.tick
				ls = VaultEntry.locks(lv, d["cell"])
				ok(ls[0]["name"] == "Switch 2" and int(ls[0]["left_s"]) > 0 and int(ls[0]["on"]) == 1, "relay: then switch 2, with its time: %s" % ls[0])
	ok(met.size() == 2, "no job with both kinds of switches: %s" % met)
	var lv2: Level = game.level
	var path := PackedVector2Array()
	for i in 120:
		path.append(Level.center(Vector2i(5, 5)) if i >= 60 else Level.center(Vector2i(9, 5)))
	ok(VaultEntry.echo_eta(lv2, [{"path": path}], Vector2i(5, 5)) == ceili((60 - lv2.tick) / 60.0), "the echo's arrival")
	ok(VaultEntry.echo_eta(lv2, [{"path": path}], Vector2i(9, 5)) == -1, "an echo that walks on holds nothing")
	ok(VaultEntry.echo_eta(lv2, [], Vector2i(7, 7)) == -1 and VaultEntry.echo_eta(lv2, [{"path": PackedVector2Array([Level.center(Vector2i(7, 7))])}], Vector2i(7, 7)) >= 0,
		"a plate looked at before the echo existed: its countdown comes once it does")
	_help()
	_bars()


## Timed doors push open from the inside, never from the buttons' side.
func _bars() -> void:
	var n := 0
	for sd in range(1, 60):
		if n >= 4:
			break
		game.run_cmd("level", LevelGen.JOB0 | (sd << 8))
		game.start_turn()
		var lv: Level = game.level
		for d in lv.doors:
			if not lv.buttons.any(func(b): return b["ch"] in d["chs"] and int(b["shuttle"]) != 0):
				continue
			n += 1
			var a: Actor = game.lives[0]
			var sides := []
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if lv.tile_at(d["cell"] + off) == Level.FLOOR:
					a.position = Level.center(d["cell"] + off)
					sides.append(lv.push_bar(a) >= 0)
			ok(sides.count(true) == 1 and sides.count(false) == 1, "one side pushes, the other doesn't: %s seed %d" % [sides, sd])
			for off in [Vector2i(1, 0), Vector2i(-1, 0)]:
				a.position = Level.center(d["cell"] + off)
				if lv.push_bar(a) >= 0:
					ok(lv.interact(a) == "push", "it opens with the use key")
					lv.step(game.lives)
					ok(d["open"], "and it is open")
	ok(n >= 4, "timed doors found: %d" % n)


## The echoes' own plans: a key or switch an echo is about to work is never the goal.
func _help() -> void:
	var met := {}
	for sd in range(1, 80):
		if met.size() == 2:
			break
		game.run_cmd("level", LevelGen.JOB0 + ((sd % 3) << 4) | (sd << 8))
		game.start_turn()
		var lv: Level = game.level
		for d in lv.doors:
			var st := VaultEntry.status(lv, d["cell"])
			if st.is_empty() or not st["next"]["kind"] in ["relay", "dualkey"] or met.has(st["next"]["kind"]):
				continue
			var kind: String = st["next"]["kind"]
			met[kind] = true
			var one: Vector2i = st["next"]["left"][0]
			var rec := {"path": PackedVector2Array(), "marks": [{"tick": lv.tick + 600, "pos": Level.center(one), "text": "key turn" if kind == "dualkey" else "relay"}]}
			ok(VaultEntry.help(lv, [], st).is_empty(), kind + ": no echoes, no help")
			var h := VaultEntry.help(lv, [rec], st)
			ok(not h.is_empty() and h["secs"] == 10 and not h["wait"] and not one in h["free"] and h["free"].size() >= 1, "%s: the other one is the goal: %s" % [kind, h])
			if kind == "relay":
				var two := VaultEntry.relay_cell(lv, lv.dev.relays[0]["ch"], 2)
				var h2 := VaultEntry.help(lv, [{"path": PackedVector2Array(), "marks": [{"tick": lv.tick + 600, "pos": Level.center(two), "text": "relay"}]}], st)
				ok(not h2.is_empty() and h2["free"] == [one], "the echo does switch 2: switch 1 is ours: %s" % h2)
			rec["marks"][0]["tick"] = lv.tick - 1
			ok(VaultEntry.help(lv, [rec], st).is_empty(), kind + ": a press in the past counts no more")
			ok(VaultEntry.bearing(lv, game.fog, game.lives[0].position, st["next"]["left"]) != "", kind + ": a way to look")
	ok(met.size() == 2, "no relay or key job found: %s" % met)


func _check(tag: String, kinds: Dictionary) -> void:
	var lv: Level = game.level
	var c := VaultEntry.cell(lv)
	if c == VaultEntry.NONE:
		ok(false, tag + ": no vault door")
		return
	var st := VaultEntry.status(lv)
	ok(not st.is_empty(), tag + ": nothing opens it")
	if st.is_empty():
		return
	for e in VaultEntry.locks(lv):
		kinds[e["kind"]] = int(kinds.get(e["kind"], 0)) + 1
		ok(e["kind"] != "switch", tag + ": an unnamed switch")
		ok(not (e["left"] as Array).is_empty() and int(e["need"]) > 0, tag + ": nowhere to go for " + String(e["kind"]))
		var line := VaultEntry.rule(e)
		ok(Gfx.text_w(Gfx.bold(), "Open the vault:  " + line + "  ·  0 of 4", 12) < 460.0, tag + ": a long line: " + line)
	ok(int(st["on"]) < int(st["need"]), tag + ": shut, yet all done")
	# nothing seen: no hint of it; the door seen: what to do, but no marker on an unseen switch
	var v: PlayerView = game.local_view()
	var fog = game.fog
	if fog == null or not Onboarding.tutorial_beat(game).is_empty():
		return
	var keep: PackedByteArray = fog.seen.duplicate()
	fog.seen.fill(0)
	fog.version += 1
	ok(String(game.objective(v).get("label", "")) == "Find the vault", tag + ": told before the vault was seen")
	fog.seen[c.y * fog.w + c.x] = 1
	fog.version += 1
	var left: Array = st["next"]["left"]
	var obj: Dictionary = game.objective(v)
	ok(obj.has("chip") and not obj.has("pos"), tag + ": a marker on something nobody has seen")
	for l in left:
		fog.seen[l.y * fog.w + l.x] = 1
		fog.version += 1
	obj = game.objective(v)
	ok(obj.has("pos") or left.all(func(l): return fog.hidden(l)), tag + ": seen, yet no marker")
	fog.seen = keep
	fog.version += 1
	# do what it says: the door counts as open and the goal moves on
	if lv._door_at.has(c):
		for ch in lv._door_at[c]["chs"]:
			lv.channels[ch] = true
		var done := VaultEntry.status(lv)
		ok(int(done["on"]) == int(done["need"]), tag + ": all channels on, lamps still red")
		lv._door_at[c]["open"] = true
		ok(VaultEntry.status(lv).is_empty() and not game.objective(v).has("chip"), tag + ": open, yet still asked for")
