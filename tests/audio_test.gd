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
	_interactive()
	_split()
	_presentation_only()
	print("\naudio_test: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _buses() -> void:
	var want := {"Music": "Master", "SFX": "Master", "Ambience": "Master", "UI": "SFX", "World": "SFX", "Voice": "SFX",
		"Occ1": "World", "Occ2": "World", "Ghost": "SFX"}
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
	var sweep_ok := true
	for b in AudioBuses.SWEEP:
		var i := AudioServer.get_bus_index(b)
		var last := AudioServer.get_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1)
		sweep_ok = sweep_ok and last is AudioEffectLowPassFilter and not AudioServer.is_bus_effect_enabled(i,
			AudioServer.get_bus_effect_count(i) - 1)
	_ok("Music / World / Ambience end in a low-pass, off until swept", sweep_ok)
	var o1 := AudioServer.get_bus_index("Occ1")
	_ok("occlusion buses muffle (low-pass)", AudioServer.get_bus_effect(o1, 0) is AudioEffectLowPassFilter)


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
		var same := lens.size() == Sfx.STEMS.size()
		for l in lens:
			same = same and absf(float(l) - float(lens[0])) < 0.02
		_ok("%s: six stems of one length (calm, tension, chase, stalk, groove, lift)" % th, same, str(lens))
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


## The interactive layer reads the right signals and reacts: the nearest guard brings in the
## drums, loot in hand the groove, the last 10 s a clock on the beat, a faded suspicion the
## near-miss sting, the police a chase on a bar / beat line; echoes sound as ghosts, walls muffle,
## the pause menu and the rewind bend the score; the settings switch it off.
func _interactive() -> void:
	var sfx := Sfx.new()
	game.add_child(sfx)
	game.sfx = sfx
	game.set_players(1)
	game.load_level(1)
	game.start_turn()
	game.state = game.State.PLAYING
	game.views[0].active = true      # (headless: no layout pass sets the local view)
	var run := func(frames: int) -> void:
		for i in frames:
			sfx._process(1.0 / 60.0)
	run.call(10)
	var me: Actor = game.lives[0]
	_ok("the listener is the local player", sfx._lhas and sfx._lpos == me.position, str(sfx._lpos))
	var g: Dictionary = game.level.guards[0]
	var gpos0: Vector2 = g["pos"]
	g["pos"] = me.position + Vector2(48, 0)
	run.call(45)
	_ok("a guard two tiles away: near signal and the stalk stem", float(sfx.sig["near"]) > 0.5 and sfx._layer_to[3] > 0.5,
		"near %.2f, stalk %.2f" % [sfx.sig["near"], sfx._layer_to[3]])
	# near miss: suspicion rises, then fades without a catch (a guard within earshot)
	g["pos"] = me.position + Vector2(32 * 6, 0)
	for v in [0.1, 0.35, 0.5, 0.3, 0.1, 0.0]:
		g["sus"] = v
		run.call(7)
	g["pos"] = gpos0
	_ok("a faded suspicion plays the near-miss sting", int(sfx.fired.get("near_miss", 0)) == 1, str(sfx.fired.get("near_miss", 0)))
	# loot in hand: the groove
	var loot = null
	for it in game.level.items:
		if it["kind"] == "loot":
			loot = it
	if loot != null:
		me.held = loot
		loot["carrier"] = me
		run.call(45)
		_ok("carrying the money bag: carry signal, groove stem, heavy steps", float(sfx.sig["carry"]) == 1.0
			and sfx._layer_to[4] > 0.9 and sfx._heavy, "carry %s groove %.2f" % [sfx.sig["carry"], sfx._layer_to[4]])
		_ok("lifting the money bag plays the vault payoff", int(sfx.fired.get("vault", 0)) >= 1)
		me.held = null
		loot["carrier"] = null
	# the last 10 s: a clock on the beat
	var t0: int = game.tick
	game.tick = game.loop_ticks - 8 * 60
	sfx.fired.erase("clock_tick")
	sfx.fired.erase("clock_tock")
	run.call(240)
	var ticks := int(sfx.fired.get("clock_tick", 0)) + int(sfx.fired.get("clock_tock", 0))
	_ok("the last 10 s tick on the beat (%d ticks in 4 s)" % ticks, ticks >= 3, str(ticks))
	game.tick = t0
	# police: the chase section, logged against the bar grid
	sfx.transitions.clear()
	game.level.police_ticks = 900
	run.call(200)
	_ok("police: a chase section change is logged", sfx._intensity == 2 and not sfx.transitions.is_empty(),
		str(sfx.transitions))
	_ok("the siren comes from the exit", sfx._exit_pos != Vector2.ZERO)
	game.level.police_ticks = -1
	# ghosts: a sound where an echo stands (and nobody live) plays on the Ghost bus
	var ghost := Actor.new()
	ghost.position = me.position + Vector2(64, 0)
	game.ghosts.append(ghost)
	sfx.play_at("door", ghost.position)
	var gv: Array = sfx._pool.filter(func(v): return v["p"].playing and v["ev"] == "door")
	_ok("an echo's door plays as a ghost", not gv.is_empty() and gv[-1]["p"].bus == "Ghost",
		str(gv.map(func(v): return v["p"].bus)))
	sfx.ghosts_on = false
	sfx._sig_t = 1e9      # (hold the setting read off for this check)
	var n0 := int(sfx.fired.get("step_echo", 0))
	sfx.play_at("step_echo", ghost.position)
	_ok("Echo ghost sounds off: no echo footsteps", int(sfx.fired.get("step_echo", 0)) == n0)
	sfx.ghosts_on = true
	sfx._sig_t = 0.0
	game.ghosts.erase(ghost)
	ghost.free()
	# occlusion: through walls on the grid
	var wcell := Vector2i(-1, -1)
	var mc := me.cell()
	for x in range(1, 12):
		if game.level.tile_at(mc + Vector2i(x, 0)) == Level.WALL:
			wcell = mc + Vector2i(x, 0)
			break
	if wcell.x >= 0:
		var behind := Level.center(wcell + Vector2i(2, 0))
		_ok("a wall between: occlusion counts it (cached grid line)", sfx.world.walls(Level.cell_of(behind), mc) >= 1)
		sfx.play_at("drop", behind)
		var dv: Array = sfx._pool.filter(func(v): return v["p"].playing and v["ev"] == "drop")
		_ok("a sound behind a wall is muffled (Occ bus)", not dv.is_empty() and String(dv[-1]["p"].bus).begins_with("Occ"),
			str(dv.map(func(v): return v["p"].bus)))
	# pause: the score drops behind a low-pass
	game.pause_open = true
	run.call(60)
	var mi := AudioServer.get_bus_index("Music")
	_ok("pause menu: the music goes behind a low-pass", AudioServer.is_bus_effect_enabled(mi, AudioServer.get_bus_effect_count(mi) - 1)
		and sfx._cuts["Music"] < 1500.0, "%.0f Hz" % sfx._cuts["Music"])
	game.pause_open = false
	run.call(90)
	_ok("unpaused: the low-pass opens and switches off", sfx._cuts["Music"] > 19000.0
		and not AudioServer.is_bus_effect_enabled(mi, AudioServer.get_bus_effect_count(mi) - 1), "%.0f Hz" % sfx._cuts["Music"])
	# dynamic music off: the three plain layers only
	GameSettings.inst().set_value("dyn_music", false, false)
	game.level.guards[0]["pos"] = me.position + Vector2(48, 0)
	run.call(30)
	var sfx_extra: float = sfx._layer_to[3] + sfx._layer_to[4] + sfx._layer_to[5]
	_ok("Dynamic music off: no stalk / groove / lift", sfx_extra == 0.0, str(sfx._layer_to))
	game.level.guards[0]["pos"] = gpos0
	GameSettings.inst().set_value("dyn_music", true, false)
	# the rewind: a tape dip
	game.state = game.State.REWIND
	run.call(50)
	var dipped := false
	for sl in sfx._slots:
		dipped = dipped or (sl["p"].playing and sl["p"].pitch_scale < 0.9)
	_ok("the rewind dips the music like a slowing tape", dipped)
	game.state = game.State.TITLE
	run.call(5)
	game.views[0].active = false
	game.sfx = null
	sfx.queue_free()
	var gs := GameSettings.inst()
	_ok("Settings: Dynamic music and Echo ghost sounds toggles (on by default)", gs.row("dyn_music").get("type") == "toggle"
		and gs.row("echo_ghosts").get("type") == "toggle" and gs.row("dyn_music").get("default", true) == true)


## Plays H1 (duo) and H2 through the real game twice, without and with the audio director
## listening (and its per-frame update run every tick): the per-tick world_hash must match.
## The phone's split stems (Sfx.split_stems, docs/WEB_DEMO.md): all six stems, but only the
## audible ones on a playing player; a stem joins in step with the calm stem and stops once silent.
func _split() -> void:
	var sfx := Sfx.new()
	sfx.split_stems = true
	game.add_child(sfx)
	game.sfx = sfx
	game.set_players(1)
	game.load_level(1)
	game.start_turn()
	game.state = game.State.PLAYING
	game.views[0].active = true
	var run := func(frames: int) -> void:
		for i in frames:
			sfx._process(1.0 / 60.0)
	run.call(30)
	var slot: Dictionary = {}
	for sl in sfx._slots:
		if String(sl["cue"]).begins_with("heist_") and sl["p"].playing:
			slot = sl
	var ok: bool = not slot.is_empty() and slot["p"].stream is AudioStreamOggVorbis and slot["stems"].size() == 5
	var lens: Array = []
	if ok:
		lens.append(snappedf(slot["p"].stream.get_length(), 0.01))
		for sp in slot["stems"]:
			ok = ok and sp.stream != null
			lens.append(snappedf(sp.stream.get_length(), 0.01) if sp.stream != null else -1.0)
	_ok("split stems: the calm stem on the slot's player, the other five on its stem players", ok, str(lens))
	if not ok:
		sfx.queue_free()
		return
	_ok("split stems: a calm heist decodes the calm stem alone", sfx.stems_playing() == 0, str(sfx.stems_playing()))
	var me: Actor = game.lives[0]
	var g: Dictionary = game.level.guards[0]
	var gpos0: Vector2 = g["pos"]
	g["pos"] = me.position + Vector2(48, 0)
	var n0 := sfx.stems_started
	var stalk: AudioStreamPlayer = slot["stems"][2]
	var p: AudioStreamPlayer = slot["p"]
	for i in 120:
		run.call(1)
		if stalk.playing:
			break
	var started: bool = sfx.stems_started > n0 and stalk.playing
	var d: float = absf(stalk.get_playback_position() - p.get_playback_position()) if started else 99.0
	_ok("split stems: a guard close by starts the stalk stem in step with the calm one", started and d < 0.004,
		"started %s, %.3f s apart" % [started, d])
	run.call(60)
	var want_db: float = p.volume_db - linear_to_db(maxf(float(sfx._layers[0]), 0.0001)) + linear_to_db(maxf(float(sfx._layers[3]), 0.0001))
	_ok("split stems: the stalk player's gain is the stem's layer gain on the slot's level", stalk.playing
		and absf(stalk.volume_db - want_db) < 0.1, "%.2f vs %.2f dB" % [stalk.volume_db, want_db])
	g["pos"] = gpos0
	game.level.police_ticks = 900
	run.call(200)
	var chase: AudioStreamPlayer = slot["stems"][1]
	_ok("split stems: the police call starts the chase stem", sfx._intensity == 2 and chase.playing, str(sfx.stems_playing()))
	# the peak: a chase with the loot by the exit wants five stems; four decode (the groove bows out)
	sfx._sig_t = 1e9      # (hold the signals for this check)
	sfx.sig["carry"] = 1.0
	sfx.sig["escape"] = 1.0
	run.call(240)
	var playing: Array = slot["stems"].map(func(sp): return sp.playing)
	_ok("split stems: at most %d decode at once (a chase with the loot by the exit: the groove bows out)" % Sfx.STEM_MAX,
		sfx.stems_playing() == Sfx.STEM_MAX - 1 and playing[0] and playing[1] and playing[4] and not playing[3], str(playing))
	sfx._sig_t = 0.0
	game.level.police_ticks = -1
	for gg in game.level.guards:
		gg["sus"] = 0.0
	sfx.sig["section"] = 0
	sfx.tension = 0.0
	sfx._intensity = 0
	var n_hot := sfx.stems_playing()
	run.call(60 * 25)
	var stalk_rest := not stalk.playing
	_ok("split stems: silent stems stop (%d playing when hot, %d after 25 s calm)" % [n_hot, sfx.stems_playing()],
		stalk_rest and sfx.stems_playing() < n_hot, "%d -> %d, stalk %s" % [n_hot, sfx.stems_playing(), stalk.playing])
	# a phone's ring of unplayed audio (Sfx.ring_s): the clock ticks on the heard beat, not the mixer's
	sfx.ring_s = 0.4
	var t0: int = game.tick
	game.tick = game.loop_ticks - 8 * 60
	sfx.fired.erase("clock_tick")
	sfx.fired.erase("clock_tock")
	var heard_ok := true
	var nt := 0
	for i in 240:
		run.call(1)
		var n := int(sfx.fired.get("clock_tick", 0)) + int(sfx.fired.get("clock_tock", 0))
		if n > nt:
			nt = n
			var beat := 60.0 / sfx._bpm()
			var heard := fposmod(sfx._music_pos(p) - sfx.ring_s, p.stream.get_length())
			heard_ok = heard_ok and fmod(heard, beat) < 0.05
	_ok("split stems: with a 0.4 s ring the clock ticks on the heard beat (%d ticks in 4 s)" % nt, nt >= 3 and heard_ok)
	game.tick = t0
	sfx.ring_s = 0.0
	game.state = game.State.REWIND
	run.call(120)
	_ok("split stems: the rewind stops every stem player", sfx.stems_playing() == 0 and not p.playing,
		"%d stems, calm %s" % [sfx.stems_playing(), p.playing])
	game.state = game.State.TITLE
	run.call(5)
	game.views[0].active = false
	game.sfx = null
	sfx.queue_free()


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
