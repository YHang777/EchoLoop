extends "res://tests/run_tests.gd"
## The sound pass for the newer features (tools/audio/feature_sfx.py, Sfx.FEATURE_EVENTS):
## every new sound resolves to a small file in the mix table, each feature's moment asks for
## its own sound (pings per context, echo notes, the warning ring, the ready mat's 3-2-1 and
## Go!, the results card's stars and record, loot pop-ups, the loop choice, the guide, the
## wardrobe, the trophy shelf and receipt, the title's peeking crew), sound captions cover the
## pings, the demo's trophy lines say "Full game", and the guide's step watcher never moves
## the simulation (a guide loop hashes the same with the audio director on and off).
## Run:  godot --headless --path . -s res://tests/sound_pass_test.gd -- --no-save

const MAX_BYTES := 24 * 1024       # one sound file (web download size)
const MAX_TOTAL := 400 * 1024      # all of them
const GUIDE_L1 := [{"sneak": true}, {"go": Vector2i(6, 5)}, {"go": Vector2i(13, 8)}, {"use": 1}, {"go": Vector2i(15, 5)},
	{"use": 1}, {"go": Vector2i(18, 2)}, {"done": 1}]

var sfx: Sfx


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
	print("== files")
	_files()
	print("== the echo-combo sting")
	_combo_sting()
	print("== hooks in the source")
	_hooks()
	print("== pings, notes, the warning ring")
	await _heist_bits()
	print("== the ready mat")
	_lobby()
	print("== the loop choice")
	_loop_choice()
	print("== results, wardrobe, peek")
	_results_wardrobe_peek()
	print("== demo lines")
	_demo()
	game.sfx = null
	sfx.queue_free()
	print("== the guide watcher never touches the sim")
	_guide_hash()
	game.prog.reset_state()
	Cosmetics.seat_outfits = {}
	print("ALL SOUND PASS TESTS PASSED" if failures == 0 else "%d SOUND PASS TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


## Fires since `n0` (a copy of sfx.fired) for `ev`.
func _new(ev: String, n0: Dictionary) -> int:
	return int(sfx.fired.get(ev, 0)) - int(n0.get(ev, 0))


## Lets the cooldowns pass (Sfx's own clock only moves in _process).
func _later(s := 2.5) -> void:
	sfx._t += s


func _files() -> void:
	var total := 0
	var bad: Array = []
	var big: Array = []
	var loud: Array = []
	var table: Array = []
	for ev in Sfx.FEATURE_EVENTS:
		if not Sfx.EVENTS.has(ev) or sfx.streams_of(ev).is_empty():
			bad.append(ev)
			continue
		var e: Array = Sfx.EVENTS[ev]
		if not String(e[1]) in ["UI", "World"] or float(e[2]) > -5.0:
			loud.append(ev)
		var base := "res://assets/audio/sfx/" + String(e[0])
		var files: Array = [base + ".ogg"] if FileAccess.file_exists(base + ".ogg") else []
		for i in range(1, 9):
			if FileAccess.file_exists("%s_%d.ogg" % [base, i]):
				files.append("%s_%d.ogg" % [base, i])
		var bytes := 0
		for f in files:
			var n := FileAccess.get_file_as_bytes(f).size()
			bytes += n
			if n > MAX_BYTES or n < 1000:
				big.append("%s %d B" % [f.get_file(), n])
		total += bytes
		table.append("%s %.1f KB x%d" % [ev, bytes / 1024.0, files.size()])
	print("   " + ", ".join(PackedStringArray(table)))
	_ok("every new sound is in the mix table and has a stream (%d sounds)" % Sfx.FEATURE_EVENTS.size(), bad.is_empty(), str(bad))
	_ok("each file is small (under %d KB) and real" % (MAX_BYTES / 1024), big.is_empty(), str(big))
	_ok("all of them together are small: %.1f KB" % (total / 1024.0), total < MAX_TOTAL)
	_ok("on the Interface / World buses (Settings sliders), never louder than a stinger", loud.is_empty(), str(loud))
	_ok("the approved files are untouched by the generator", not "code_bad" in Sfx.FEATURE_EVENTS and not "intro" in Sfx.FEATURE_EVENTS)
	_ok("the peek's boop is the quietest thing in the table", float(Sfx.EVENTS["peek_boop"][2]) <= -20.0)


## The echo-combo sting (Sfx._combo_sting): made in code, a short one-shot (never a loop,
## ends on silence), levelled like the feature sounds, on the Interface bus, and the game
## plays it (not the results card's star) when a combo lands.
func _combo_sting() -> void:
	var t0 := Time.get_ticks_usec()
	var tmp := Sfx.new()
	var st: Array = tmp._synth_event("combo_sting")
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	tmp.free()
	var w: AudioStreamWAV = st[0] if not st.is_empty() else null
	_ok("the combo sting exists and is in the mix table", w != null and Sfx.EVENTS.has("combo_sting")
		and not sfx.streams_of("combo_sting").is_empty())
	if w == null:
		return
	var n := w.data.size() / 2
	var peak := 0
	var sum := 0.0
	for i in n:
		var v := absi(w.data.decode_s16(i * 2))
		peak = maxi(peak, v)
		sum += float(v) * v
	var rms_db := linear_to_db(sqrt(sum / n) / 32000.0)
	var tail := 0
	for i in range(n - 40, n):
		tail = maxi(tail, absi(w.data.decode_s16(i * 2)))
	print("   combo sting %.2f s, peak %.2f, RMS %.1f dBFS, built in %.1f ms" % [w.get_length(), peak / 32000.0, rms_db, ms])
	_ok("the combo sting is a one-shot, 0.6-0.9 s, ending on silence", w.loop_mode == AudioStreamWAV.LOOP_DISABLED
		and w.get_length() >= 0.6 and w.get_length() <= 0.9 and tail < 200 and not Sfx.is_loop(String(Sfx.EVENTS["combo_sting"][0])))
	_ok("the combo sting sits at the feature sounds' level (no clipping, on the Interface bus)", peak < 30000 and peak > 8000
		and rms_db > -30.0 and rms_db < -14.0 and String(Sfx.EVENTS["combo_sting"][1]) == "UI" and float(Sfx.EVENTS["combo_sting"][2]) <= -5.0)
	var src := FileAccess.get_file_as_string("res://scripts/game.gd")
	_ok("a combo plays its own sting (not the results card's star)", src.contains("_play(\"combo_sting\")")
		and not src.contains("_play(\"star_hi\""))


## Each feature script asks for its sound (cheap guard against a hook going missing in a merge).
func _hooks() -> void:
	var want := {
		"res://scripts/ping.gd": ["Sfx.PING_CTX"], "res://scripts/echo_marks.gd": ["\"note_drop\"", "\"note_bounce\"", "\"echo_warn\""],
		"res://scripts/lobby_ready.gd": ["\"ready_step\"", "\"ready_on\"", "\"count_beep\"", "\"ready_go\""],
		"res://scripts/results.gd": ["Sfx.star_pop(", "\"record_new\"", "\"loot_tick\""],
		"res://scripts/loop_choice.gd": ["\"rewind_whoosh\"", "\"start_swish\"", "\"choice_tick\""],
		"res://scripts/tutorial.gd": ["\"guide_skip\""], "res://scripts/sfx.gd": ["play(\"guide_step\")"],
		"res://scripts/menu_peek.gd": ["\"peek_boop\""], "res://scripts/hideout_world.gd": ["\"trophy_card\""],
		"res://scripts/payout_ui.gd": ["\"trophy_new\""], "res://scripts/hideout_lounge.gd": ["\"hat_on\"", "\"wear_on\""],
	}
	var missing: Array = []
	for p in want:
		var src := FileAccess.get_file_as_string(p)
		for s in want[p]:
			if not src.contains(s):
				missing.append("%s: %s" % [p.get_file(), s])
	_ok("every feature asks for its own sound", missing.is_empty(), str(missing))
	var used := {}
	for p in want:
		var src := FileAccess.get_file_as_string(p)
		for ev in Sfx.FEATURE_EVENTS:
			if src.contains("\"%s\"" % ev):
				used[ev] = true
	for ev in Sfx.PING_CTX + Sfx.STAR_POPS:
		used[ev] = true
	var unused := Sfx.FEATURE_EVENTS.filter(func(ev): return not used.has(ev))
	_ok("no new sound is left unused", unused.is_empty(), str(unused))
	_ok("stars rise 1-2-3 whichever goals were met", Sfx.star_pop(0b111, 0) == "star_lo" and Sfx.star_pop(0b111, 1) == "star_mid"
		and Sfx.star_pop(0b111, 2) == "star_hi" and Sfx.star_pop(0b100, 2) == "star_lo" and Sfx.star_pop(0b101, 2) == "star_mid")


func _heist_bits() -> void:
	game.set_players(2)
	game.load_level(2)
	game.start_turn()
	await _frames(2)
	var h: Heist3D = game.heist
	var gs := GameSettings.inst()
	var caps0: bool = gs.get_b("sound_captions")
	gs.set_value("sound_captions", true, false)
	var a: Actor = game.lives[0]
	var words := ["Here", "Guard", "Loot", "Door"]
	for ctx in 4:
		_later()
		var n0: Dictionary = sfx.fired.duplicate()
		game.hud._caps.clear()
		h.pings_fx.add_pin({"player": "B", "tag": "B", "color": Gfx.PLAYER["B"], "pos": a.position, "ctx": ctx, "kind": 0,
			"ref": -1, "ghost": false, "aimed": true, "tick": game.tick})
		var ev: String = Sfx.PING_CTX[ctx]
		var cap: bool = game.hud._caps.any(func(c): return c[3] == ev and String(c[0]).contains(words[ctx]))
		_ok("a %s ping plays its own motif and shows its caption" % words[ctx], _new(ev, n0) == 1 and cap, str(game.hud._caps))
	_later()
	var n1: Dictionary = sfx.fired.duplicate()
	game.hud._caps.clear()
	h.pings_fx.add_pin({"player": "A", "tag": "A1", "color": Gfx.PLAYER["A"], "pos": a.position, "ctx": 1, "kind": 0,
		"ref": -1, "ghost": true, "aimed": true, "tick": game.tick})
	_ok("an echo's ping still sounds (quieter) but adds no caption", _new("ping_guard", n1) == 1 and game.hud._caps.is_empty())
	gs.set_value("sound_captions", caps0, false)
	# echo notes
	var ef: EchoMarks = h.echo_fx
	ef.notes.clear()
	_later()
	var n2: Dictionary = sfx.fired.duplicate()
	var note := ef.drop_note(0)
	_ok("dropping an echo note plays its flutter", _new("note_drop", n2) == 1 and not note.is_empty())
	# its moment, next loop: the bounce plays once
	note["loop"] = game.loop_no - 1
	note["tick"] = game.tick
	_later()
	var n3: Dictionary = sfx.fired.duplicate()
	ef._update_notes()
	_later()
	ef._update_notes()
	_ok("a note's moment plays its boing once a loop", _new("note_bounce", n3) == 1, str(_new("note_bounce", n3)))
	ef.notes.clear()


func _lobby() -> void:
	var lr = game.hideout_world.lobby
	var n0: Dictionary = sfx.fired.duplicate()
	lr._beat = -1
	for left in [3.0, 2.0, 1.0]:
		_later()
		lr.cd_left = left - 0.01
		lr._beats()
	_later()
	lr.cd_left = 0.0
	lr._beats()
	_ok("the 3-2-1 beeps three times, then Go!", _new("count_beep", n0) == 3 and _new("ready_go", n0) == 1,
		"%d beeps, %d go" % [_new("count_beep", n0), _new("ready_go", n0)])
	lr.cd_left = -1.0
	lr._beat = -1


func _end_loop_by_vote(steps := 90) -> void:
	for i in steps:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
	game.sim_tick([Actor.NEUTRAL | Actor.END])
	var n := 0
	while game.is_playing() and n < 5:
		game.sim_tick([Actor.NEUTRAL])
		n += 1


func _loop_choice() -> void:
	var lc: LoopChoice = game.loop_choice
	lc.forced = true
	lc.auto = false
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	_end_loop_by_vote()
	_ok("the choice is up after a loop", lc.mode() == LoopChoice.CHOICE and game.state_name() == "BRIEFING")
	var n0: Dictionary = sfx.fired.duplicate()
	for i in 32:
		_later(0.1)
		lc.update(0.1)
	_ok("the 3 s auto-start ticks softly at 2 and 1, then starts", _new("choice_tick", n0) == 2 and game.state_name() == "PLAYING",
		"%d ticks, %s" % [_new("choice_tick", n0), game.state_name()])
	_end_loop_by_vote()
	_later()
	var n1: Dictionary = sfx.fired.duplicate()
	lc._pick("replay")
	_ok("Rewind replay plays its whoosh", _new("rewind_whoosh", n1) == 1 and lc.replaying())
	_later()
	lc._pick("start")
	_ok("Start plays its own swish (and starts)", _new("start_swish", n1) == 1 and game.state_name() == "PLAYING")
	lc.forced = false
	lc.auto = true


func _results_wardrobe_peek() -> void:
	# a valuable lifted: its "+$" pop-up glints
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	var rs: Results = game.results
	var lv: Level = game.level
	var idx := -1
	for i in lv.items.size():
		var it: Dictionary = lv.items[i]
		if it["kind"] != "coin" and int(Level.ITEMS.get(it["kind"], {}).get("value", 0)) > 0 and it["carrier"] == null:
			idx = i
			break
	if idx >= 0:
		rs._process(0.0)
		_later()
		var n0: Dictionary = sfx.fired.duplicate()
		lv.items[idx]["carrier"] = game.lives[0]       # (display test only: put straight back)
		rs._process(0.0)
		lv.items[idx]["carrier"] = null
		_ok("a loot pop-up plays its glint", _new("loot_tick", n0) == 1 and rs.pop_count() >= 1)
	else:
		_ok("a loot pop-up plays its glint (no valuable on this map)", false)
	# the wardrobe: a hat pops on, anything else swishes
	var prog: Progression = game.prog
	var ui = prog.hideout
	prog.trophies["first_score"] = true
	_later()
	var n1: Dictionary = sfx.fired.duplicate()
	ui.lounge.activate({"kind": "look", "id": "hat_party"})
	_ok("putting on a hat plays its pop", _new("hat_on", n1) == 1 and prog.is_equipped("hat_party"))
	var other := ""
	for it in Cosmetics.ITEMS:
		if it["slot"] != "hat" and int(it["price"]) == 0 and not it.has("trophy") and not prog.is_equipped(it["id"]):
			other = it["id"]
			break
	if other != "":
		_later()
		ui.lounge.activate({"kind": "look", "id": other})
		_ok("wearing anything else plays the soft swish", _new("wear_on", n1) == 1, other)
	# the title's peek: one tiny boop as the mitten waves
	var pk := MenuPeek.new()
	pk.game = game
	pk.auto = false
	game.add_child(pk)
	game.state = game.State.TITLE
	_later()
	var n2: Dictionary = sfx.fired.duplicate()
	pk._on = true
	pk._t = 0.0
	for i in 60:
		pk._process(0.05)
	var free: bool = pk._title_free()
	_ok("the peeking crew boops once when it waves (if the title is free)", _new("peek_boop", n2) == (1 if free else 0),
		"free %s, %d" % [free, _new("peek_boop", n2)])
	pk.queue_free()


func _demo() -> void:
	var was := DemoMode.forced
	DemoMode.forced = 1
	_ok("demo: a full-game trophy says so", Trophies.how("pro").begins_with(DemoMode.LOCK_LINE) and Trophies.how("daily").begins_with(DemoMode.LOCK_LINE))
	_ok("demo: a reachable one doesn't", Trophies.how("casing") == "Clear a Casing job")
	_ok("demo: the title's Jobs & hideout row names no full-game board", not Hud.title_sub(1).to_lower().contains("daily")
		and Hud.title_sub(1).left(1) == Hud.title_sub(1).left(1).to_upper())
	DemoMode.forced = 0
	_ok("full game: no lock words", Trophies.how("pro") == "Clear a Pro job" and Hud.title_sub(1) == Hud.TITLE_ITEMS[1][1])
	DemoMode.forced = was


## The guide's first loop with the audio director on (its step watcher reading beat() 10
## times a second) and off: the same world hash every tick; and the chime came.
func _guide_hash() -> void:
	var a := _guide_run(false)
	var b := _guide_run(true)
	_ok("a guide loop hashes the same with the audio on and off (%d ticks)" % a[0].size(), a[0] == b[0] and a[0].size() > 100)
	_ok("the guide chimes as its steps are done (%d)" % b[1], b[1] >= 3)


func _guide_run(with_audio: bool) -> Array:
	var s: Sfx = null
	if with_audio:
		s = Sfx.new()
		game.add_child(s)
		game.sfx = s
	var gd: Tutorial = game.guide
	game.prog.guide_state = 0
	gd.start()
	game.start_turn()
	var out: Array = []
	var probe := func() -> void:
		if s != null:
			s._process(1.0 / 60.0)
		out.append(game.world_hash())
	_play_probe([GUIDE_L1], probe)
	var chimes := int(s.fired.get("guide_step", 0)) if s != null else 0
	gd.skip(false)
	if s != null:
		game.sfx = null
		s.queue_free()
	return [out, chimes]
