extends "res://tests/run_tests.gd"
## Audio: every sound the game can ask for resolves to a real stream, the bus layout is right,
## loops are flagged as loops (and one-shots aren't), heist stems line up for beat-synced
## layering, the voice pool caps a pile-up, and the sim hashes the same with audio on or off.
## Run:  godot --headless --path . -s res://tests/audio_test.gd -- --no-save


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_audio.call_deferred()


func _audio() -> void:
	_buses()
	_events()
	_loops()
	_pool()
	_director()
	_presentation_only()
	print("\naudio_test: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _buses() -> void:
	var want := {"Music": "Master", "SFX": "Master", "Ambience": "Master", "UI": "SFX", "World": "SFX", "Voice": "SFX"}
	for b in want:
		var i := AudioServer.get_bus_index(b)
		_ok("bus %s exists and sends to %s" % [b, want[b]], i > 0 and AudioServer.get_bus_send(i) == want[b],
			"(index %d, send %s)" % [i, AudioServer.get_bus_send(i) if i >= 0 else "-"])
	var fx: Array = []
	for k in AudioServer.get_bus_effect_count(0):
		fx.append(AudioServer.get_bus_effect(0, k).get_class())
	_ok("Master: glue compressor then a limiter", fx == ["AudioEffectCompressor", "AudioEffectHardLimiter"], str(fx))
	var w := AudioServer.get_bus_index("World")
	_ok("World bus carries the room reverb", AudioServer.get_bus_effect_count(w) > 0
		and AudioServer.get_bus_effect(w, 0) is AudioEffectReverb)


## Scans the scripts for every sound name the sim, the gadgets, the guards and the game play,
## so a new sound without a mapping fails here rather than going silent.
func _events() -> void:
	var sfx := Sfx.new()
	game.add_child(sfx)
	var names := {}
	var re := RegEx.create_from_string("sounds\\.append\\(\\[\"([a-z_0-9]+)\"")
	var re_say := RegEx.create_from_string("_say\\(level, a, \"[^\"]*\", \"([a-z_0-9]+)\"\\)")
	var re_play := RegEx.create_from_string("[^_]_play(?:_ui)?\\(\"([a-z_0-9]+)\"")
	for path in ["res://scripts/level.gd", "res://scripts/devices.gd", "res://scripts/gadgets.gd",
			"res://scripts/guards/guard_types.gd", "res://scripts/game.gd", "res://scripts/progression.gd",
			"res://scripts/hideout_ui.gd", "res://scripts/hideout_lounge.gd", "res://scripts/payout_ui.gd",
			"res://scripts/settings_ui.gd", "res://scripts/online_help.gd", "res://scripts/online_rooms.gd",
			"res://scripts/modes_ui.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for r in [re, re_say, re_play]:
			for m in r.search_all(src):
				names[m.get_string(1)] = path.get_file()
	for n in ["lever", "button", "drop", "unlock", "rattle"]:      # the menus' generic names
		names[n] = "UI alias"
	var missing: Array = []
	for n in names:
		var ev: String = Sfx.UI_ALIAS[n] if names[n] == "UI alias" else n
		if ev == "step":
			for th in Sfx.SURFACE:
				if sfx._load(Sfx.SURFACE[th]).is_empty():
					missing.append("step/" + th)
			continue
		if not Sfx.EVENTS.has(ev) or sfx.streams_of(ev).is_empty():
			missing.append("%s (%s)" % [n, names[n]])
	_ok("every sound the game plays is mapped to a stream (%d names found)" % names.size(), missing.is_empty(), str(missing))
	var empty: Array = []
	var nfiles := 0
	for ev in Sfx.EVENTS:
		var ss := sfx.streams_of(ev)
		nfiles += ss.size()
		if ss.is_empty():
			empty.append(ev)
	for l in Sfx.LAYERS:
		for x in Sfx.LAYERS[l]:
			if not Sfx.EVENTS.has(x[0]):
				empty.append("layer " + x[0])
	_ok("every event in the table resolves (%d events, %d variations)" % [Sfx.EVENTS.size(), nfiles], empty.is_empty(), str(empty))
	var thin: Array = []
	for ev in ["step_wood", "step_marble", "step_carpet", "step_concrete", "step_metal", "step_guard", "grab", "drop",
			"door", "huh", "chat", "crew_yay", "crew_hey", "ui_move"]:
		if sfx.streams_of(ev).size() < 3:
			thin.append(ev)
	_ok("repeated sounds have 3+ variations", thin.is_empty(), str(thin))
	sfx.queue_free()


func _loops() -> void:
	var bad: Array = []
	var n := 0
	for d in ["res://assets/audio/music", "res://assets/audio/amb", "res://assets/audio/sfx"]:
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".ogg"):
				continue
			var file: String = d.get_file() + "/" + f.get_basename()
			var s := ResourceLoader.load(d + "/" + f, "", ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamOggVorbis
			n += 1
			if s == null or s.loop != Sfx.is_loop(file):
				bad.append(file)
	_ok("loops are imported as loops, one-shots aren't (%d files)" % n, bad.is_empty(), str(bad))
	var sfx := Sfx.new()
	game.add_child(sfx)
	for th in Sfx.THEMES:
		var sync := sfx._cue_stream("heist_" + th) as AudioStreamSynchronized
		var lens: Array = []
		if sync != null:
			for i in sync.stream_count:
				lens.append(snappedf(sync.get_sync_stream(i).get_length(), 0.01))
		_ok("%s: three stems of one length (beat-synced layers)" % th, lens.size() == 3 and absf(lens[0] - lens[1]) < 0.02
			and absf(lens[0] - lens[2]) < 0.02, str(lens))
	sfx.queue_free()


## 4 players + 12 echoes all dropping something on the same frame: capped, never a pile-up.
func _pool() -> void:
	var sfx := Sfx.new()
	game.add_child(sfx)
	sfx._lhas = true
	sfx._lpos = Vector2(100, 100)
	for i in 60:
		sfx._t += 0.2
		sfx.play_at("drop", Vector2(100 + i, 100))
		sfx.play_at("door", Vector2(140, 100 + i))
		sfx.play_at("step_guard", Vector2(120, 100))
	var drops := sfx._pool.filter(func(v): return v["ev"] == "drop" and v["p"].playing).size()
	var busy := sfx._pool.filter(func(v): return v["p"].playing).size()
	_ok("voice cap per event (drop <= %d)" % Sfx.EVENTS["drop"][4], drops <= Sfx.EVENTS["drop"][4], "(%d)" % drops)
	_ok("the pool never grows past %d voices" % Sfx.POOL, busy <= Sfx.POOL and sfx._pool.size() == Sfx.POOL, "(%d)" % busy)
	var far := sfx._pool.filter(func(v): return v["p"].playing and v["ev"] == "huh").size()
	sfx.play_at("huh", Vector2(100 + 32 * 40, 100))
	_ok("out-of-earshot sounds are skipped", sfx._pool.filter(func(v): return v["p"].playing and v["ev"] == "huh").size() == far)
	sfx.queue_free()


## The score and the beds follow the game: title, hideout lounge, briefing, the heist's calm
## layer, then the chase layer and the siren once the police are called.
func _director() -> void:
	var sfx := Sfx.new()
	game.add_child(sfx)
	game.sfx = sfx
	game.set_players(1)
	game.load_level(0)
	var th := String(game.level.def.get("theme", "bank"))
	var run := func(frames: int) -> void:
		for i in frames:
			sfx._process(1.0 / 60.0)
	game.state = game.State.TITLE
	run.call(5)
	_ok("title screen: the title theme", sfx._cue == "title", sfx._cue)
	game.prog.hideout.visible = true
	run.call(5)
	_ok("hideout: the lounge theme and the hideout bed", sfx._cue == "lounge" and sfx._amb_name.ends_with("hideout"),
		"%s / %s" % [sfx._cue, sfx._amb_name])
	game.prog.hideout.visible = false
	game.state = game.State.BRIEFING
	run.call(5)
	_ok("briefing: the briefing bed", sfx._cue == "briefing", sfx._cue)
	game.start_turn()
	game.state = game.State.PLAYING
	run.call(5)
	_ok("heist: %s stems, calm layer, %s ambience" % [th, th], sfx._cue == "heist_" + th and sfx._intensity == 0
		and sfx._amb_name.ends_with(th), "%s %d %s" % [sfx._cue, sfx._intensity, sfx._amb_name])
	game.level.police_ticks = 600
	run.call(240)
	_ok("police called: chase layer and the far siren", sfx._intensity == 2 and sfx._siren_far.playing,
		"(%d, siren %s)" % [sfx._intensity, sfx._siren_far.playing])
	game.level.police_ticks = -1
	game.state = game.State.TITLE
	game.sfx = null
	sfx.queue_free()


## Plays H1 (duo) and H2 through the real game twice, without and with the audio director
## listening (and its per-frame update run every tick): the per-tick world_hash must match.
func _presentation_only() -> void:
	var a := _hash_run(false)
	var b := _hash_run(true)
	_ok("sim hash identical with audio off and on (%d ticks)" % a.size(), a == b and a.size() > 100,
		"(off %d, on %d ticks)" % [a.size(), b.size()])


func _hash_run(with_audio: bool) -> Array:
	var sfx: Sfx = null
	if with_audio:
		sfx = Sfx.new()
		game.add_child(sfx)
		game.sfx = sfx
	var out: Array = []
	for h in [0, 1]:
		game.set_players(2)
		game.load_level(h)
		for plans in ref_plans(h, 2)["loops"]:
			game.start_turn()
			var sts: Array = []
			for i in game.lives.size():
				sts.append({"step": 0})
			var g := 0
			while game.is_playing() and g < 20000:
				g += 1
				game.sim_tick(bot_inputs(plans, sts))
				if sfx:
					sfx._process(1.0 / 60.0)
				out.append(game.world_hash())
	if sfx:
		game.sfx = null
		sfx.queue_free()
	return out
