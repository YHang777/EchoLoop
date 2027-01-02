extends "res://tests/run_tests.gd"
## The free browser demo (scripts/demo_mode.gd, docs/WEB_DEMO.md), with the `demo` feature
## simulated (DemoMode.forced): gating, the "Get the full game" CTA, no online entry points,
## content limited to training + Casing, the pinned Casing jobs still proving, settings rows
## hidden on the web, and the save round trip.
## Run:  godot --headless --path . --script res://tests/demo_test.gd -- --no-save

const SAVE_TEST := "user://demo_test_save.cfg"


func _initialize() -> void:
	DemoMode.forced = 1
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	game._unhandled_input(e)


func _run() -> void:
	await _frames(2)
	var prog = game.prog
	_ok("demo mode is on (simulated feature tag)", DemoMode.active())
	_ok("the save never touches disk (--no-save)", not prog.persist)
	# the web page switches Godot's area-light shader code off to cut ~9 s of shader compiling
	# (packaging/web/shell.html): an AreaLight3D anywhere in the game would then light nothing
	var area_users := []
	for dir in ["res://scripts/", "res://scenes/"]:
		for f in DirAccess.get_files_at(dir):
			if (f.ends_with(".gd") or f.ends_with(".tscn")) and FileAccess.get_file_as_string(dir + f).contains("AreaLight3D"):
				area_users.append(f)
	_ok("no area lights (the web page compiles them out): %s" % [area_users], area_users.is_empty())

	# ---- gating: Casing only, whatever the Crew Rank
	prog.rep = Progression.MAX_REP
	_ok("Casing is open", prog.tier_unlocked(0))
	_ok("Pro / Mastermind / Legend locked even at max rank", not prog.tier_unlocked(1) and not prog.tier_unlocked(2) and not prog.tier_unlocked(3))
	_ok("the Daily / Weekly / Spree boards are full-game only", game.modes.start(Modes.DAILY) == DemoMode.MODES_MSG
		and game.modes.start(Modes.SPREE) == DemoMode.MODES_MSG)
	prog.rep = 0

	# ---- title: no online entry points on the desktop demo, locked tiers point at the full game
	game.state = game.State.TITLE
	_ok("online rows hidden", DemoMode.title_hidden(2) and DemoMode.title_hidden(3))
	_ok("the browser keeps Play online (WebRTC rooms), not Direct IP / Quit", not DemoMode.title_hidden(2, true)
		and DemoMode.title_hidden(3, true) and DemoMode.title_hidden(7, true) and not DemoMode.title_hidden(6, true))
	_ok("menu skips the online rows", DemoMode.title_step(1, 1, game.TITLE_ITEMS) == 4 and DemoMode.title_step(4, -1, game.TITLE_ITEMS) == 1)
	game.menu_sel = 1
	_key(KEY_S)
	_ok("S from Jobs & Hideout lands on Settings", game.menu_sel == 4, str(game.menu_sel))
	_key(KEY_W)
	_ok("W goes back past the online rows", game.menu_sel == 1, str(game.menu_sel))
	game.menu_sel = 2
	_key(KEY_ENTER)
	_ok("a hidden online row does nothing", not game.online_ui.visible and not game.net.active and game.state == game.State.TITLE)
	game.menu_sel = 0
	var choices: Array = game.job_choices()
	game.hud.title_sel = choices.find(LevelGen.JOB0 + 1)
	_key(KEY_ENTER)
	_ok("starting a Pro job says it's in the full game", game.title_msg == DemoMode.LOCKED_MSG and game.state == game.State.TITLE, game.title_msg)
	_ok("the lobby line says Full game", "full game" in game.hud._choice_text(LevelGen.JOB0 + 2).to_lower())

	# ---- pinned Casing jobs: no solver in the browser, and they still prove here
	var e: Dictionary = game.predeal.take(0, 1, 0)
	_ok("a Casing deal comes from the pinned list", not e.is_empty() and int(e["full"]) in DemoMode.PINNED)
	_ok("other tiers get no pinned job", DemoMode.pinned(1, 1).is_empty() and DemoMode.pinned(2, 2).is_empty())
	var e2: Dictionary = game.predeal.take(0, 3, 0)
	_ok("an online crew of 3 gets a Casing job pinned for 3 (no solver in the browser)", not e2.is_empty() and int(e2["full"]) in DemoMode.PINNED_CREW[3])
	var bad: Array = []
	for crew in [1, 2, 3, 4]:
		for full in DemoMode.pinned_list(crew):
			if LevelGen.landmark_for(0, full & LevelGen.SEED_MASK) >= 0:
				bad.append(full)
				continue
			var r: Array = LevelGen.deal_ex(0, crew, full & LevelGen.SEED_MASK, true, 8, 0, 15)
			if int(r[0]) != full or not bool(r[1]):
				bad.append([crew, full])
	_ok("every pinned Casing job still proves to the same seed (else: tools/demo_seeds.gd)", bad.is_empty(), str(bad))

	# ---- CTA: one store URL, in the game and in the page
	var url := DemoMode.store_url()
	_ok("STORE_URL is an https link", url.begins_with("https://"))
	var shell := FileAccess.get_file_as_string("res://packaging/web/shell.html")
	_ok("the HTML shell links the same store page", shell.contains('window.STORE_URL = "%s"' % DemoMode.STORE_URL))
	_ok("until a store page exists: the repo page, labelled for updates (no dead store link)",
		DemoMode.STORE_URL == "https://github.com/YHang777/TakeItBack" and shell.contains('window.CTA_LABEL = "%s"' % DemoMode.CTA_LABEL)
		and not shell.contains("0000000"))
	_ok("the HTML shell has the click-to-start splash and the WebGL 2 check", shell.contains('id="start"') and shell.contains("webgl2"))
	var end = null
	for c in game.get_children():
		if c.get_script() != null and String(c.get_script().resource_path).ends_with("demo_end.gd"):
			end = c
	_ok("the demo-end screen is in the game", end != null)
	_ok("not shown before the content is done", end != null and not end.is_open())
	for i in game.levels.size():
		prog.clears[str(i)] = 1
	prog.clears[str(LevelGen.JOB0)] = DemoMode.CASING_JOBS
	_ok("training + %d Casing wins finish the demo" % DemoMode.CASING_JOBS, DemoMode.finished(prog))
	game.state = game.State.WON
	await _frames(3)
	_ok("the demo-end screen opens after the last win", end != null and end.is_open())
	_ok("and remembers it was shown (in the save)", end != null and end.seen())
	if end != null:
		await _frames(2)       # (drawn on the next frame)
		_ok("it has the Get the full game button", end._buy.size.x > 0)
		var esc := InputEventKey.new()
		esc.physical_keycode = KEY_ESCAPE
		esc.pressed = true
		end._input(esc)
		_ok("ESC keeps playing", not end.is_open())
		await _frames(2)
		_ok("it doesn't come back", not end.is_open())

	# ---- no secrets in any web export: the EOS credentials never ship
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	var filters := Array(presets.split("\n")).filter(func(l: String) -> bool: return l.begins_with("exclude_filter="))
	_ok("every export preset excludes eos_credentials*.cfg", not filters.is_empty()
		and filters.all(func(l: String) -> bool: return l.contains("eos_credentials*.cfg")), str(filters.size()))
	var pck := "res://build/web_demo/index.pck"
	if FileAccess.file_exists(pck):
		var needles := ["eos_credentials"]
		var c: Dictionary = RoomCode.credentials()
		needles.append("xyza" + (String(c["client_id"]).substr(4, 4) if String(c.get("client_id", "")).begins_with("xyza") else ""))
		if String(c.get("client_secret", "")) != "":
			needles.append(String(c["client_secret"]))
		var found := _scan(pck, needles)
		_ok("the exported web pck has no credentials file, client id or secret", found.is_empty(), str(found.size()))
	else:
		print("  (no web export at %s: pck scan skipped; export the Web Demo preset first)" % pck)

	# ---- settings: browser rows hidden, audio / controls / quality kept
	var gs := GameSettings.inst()
	var hidden: Array = ["display_mode", "monitor", "resolution", "vsync", "upscaler", "output_device", "upnp"].filter(
		func(id: String) -> bool: return gs.visible_row(gs.row(id)))
	_ok("display / vsync / upscaler / device / UPnP rows hidden", hidden.is_empty(), str(hidden))
	var kept: Array = ["preset", "shadows", "fov", "vol_master", "vol_music", "mouse_sens", "pad_sens", "hud_scale"].filter(
		func(id: String) -> bool: return not gs.visible_row(gs.row(id)))
	_ok("quality preset, audio, controls, accessibility kept", kept.is_empty(), str(kept))

	# ---- save: the same atomic path the browser uses (user:// is IndexedDB there)
	var cfg := ConfigFile.new()
	prog.save_to(cfg)
	cfg.set_value(Progression.SECTION, DemoEnd_KEY(), true)
	var err := SaveIO.save_atomic(cfg, SAVE_TEST, true, SaveIO.SAVE_SECTIONS)
	var back := ConfigFile.new()
	var msg := SaveIO.load_safe(back, SAVE_TEST, true, SaveIO.SAVE_SECTIONS)
	var p2 := Progression.new()
	p2.load_from(back)
	_ok("progress saves and loads back", err == OK and msg == "" and int(p2.clears.get(str(LevelGen.JOB0), 0)) == DemoMode.CASING_JOBS,
		"err %d msg '%s'" % [err, msg])
	_ok("the demo-end flag survives the round trip", bool(back.get_value(Progression.SECTION, DemoEnd_KEY(), false)))
	p2.free()
	for f in [SAVE_TEST, SAVE_TEST + ".bak", SAVE_TEST + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

	# ---- off again: the full game is untouched
	DemoMode.forced = 0
	prog.rep = Progression.MAX_REP
	for i in 4:
		prog.clears[str(i)] = 1     # (design pass 2: Mastermind / Legend also wait for training)
	_ok("without the demo tag every tier opens by rank", prog.tier_unlocked(1) and prog.tier_unlocked(3))
	_ok("without the demo tag the online rows show", not DemoMode.title_hidden(2) and not DemoMode.title_hidden(3))
	_ok("without the demo tag no pinned jobs", DemoMode.pinned(0, 1).is_empty())
	prog.rep = 0
	DemoMode.forced = -1
	print("ALL DEMO TESTS PASSED" if failures == 0 else "%d DEMO TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


## Which of the needles appear in the file's bytes (read in overlapping 4 MB chunks).
func _scan(path: String, needles: Array) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	var hexes := needles.map(func(n: String) -> String: return n.to_utf8_buffer().hex_encode())
	var found: Array = []
	var tail := ""
	while f.get_position() < f.get_length():
		var chunk := tail + f.get_buffer(4 << 20).hex_encode()
		for i in hexes.size():
			if not found.has(needles[i]) and chunk.contains(hexes[i]):
				found.append(needles[i])
		tail = chunk.right(256)
	return found


func DemoEnd_KEY() -> String:
	return "demo_end_seen"
