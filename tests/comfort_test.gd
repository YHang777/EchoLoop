extends "res://tests/run_tests.gd"
## Settings > Comfort (scripts/settings.gd, palette.gd, hold_toggle.gd): the colour-blind
## palettes reach every meaning-carrying colour, screen shake scales to nothing, sound
## captions come up for the sounds and events that matter, tap to toggle gives the
## simulation exactly the frames holding the key gives, and the settings round-trip
## through the file (old files too).
## Run:  godot --headless --path . -s res://tests/comfort_test.gd -- --no-save

var gs: GameSettings

## A spring lever ("hold the lever down") holding a door open: a held action to tap-toggle.
const LEVER_ROOM := {
	"name": "T. Lever room", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 20, "police_seconds": 20,
	"max_loops": 3, "par": 2, "par_solo": 3,
	"map": [
		"##########",
		"#1.q.....#",
		"#2...#D###",
		"#........#",
		"##########",
	],
	"legend": {"q": {"type": "lever", "ch": 7, "hold": true}, "D": {"type": "door", "ch": 7}},
}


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
	gs = GameSettings.inst()
	await _frames(3)
	_ok("--no-save: settings never touch the real settings file", not gs.persist)
	_schema_tests()
	_palette_tests()
	_shake_tests()
	_toggle_unit_tests()
	await _toggle_game_tests()
	await _caption_tests()
	_file_tests()
	gs.reset_all(false)
	Palette.apply(0)
	print("ALL COMFORT TESTS PASSED" if failures == 0 else "%d COMFORT TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- the tab

func _schema_tests() -> void:
	_ok("a COMFORT tab", gs.TABS[GameSettings.COMFORT_TAB] == "COMFORT")
	var ids: Array = gs.rows_in(GameSettings.COMFORT_TAB).map(func(r): return r["id"])
	for id in ["colorblind", "camera_shake", "shake_amount", "sound_captions", "use_mode", "sprint_mode", "tablet_mode"]:
		_ok("Comfort has %s" % id, id in ids, str(ids))
	_ok("four colour-blind modes", gs.options("colorblind")[0] == ["Off", "Deuteranopia", "Protanopia", "Tritanopia"])
	_ok("captions are off by default", gs.row("sound_captions")["default"] == false)
	_ok("hold actions default to Hold", gs.row("use_mode")["default"] == 0)
	for r in gs.schema:
		if String(r.get("label", "")) != "":
			_ok("label starts with a capital: %s" % r["label"], r["label"][0] == String(r["label"][0]).to_upper())
	for o in gs.options("use_mode")[0] + gs.options("colorblind")[0]:
		_ok("option starts with a capital: %s" % o, o[0] == String(o[0]).to_upper())


# ---------------------------------------------------------------- palettes

func _palette_tests() -> void:
	var keys := ["DANGER", "GOOD", "CONE_CALM", "CONE_ALERT", "WARN", "LASER", "LOOT", "INTERACT", "NOISE"]
	for m in Palette.MODES.size():
		gs.set_value("colorblind", m, false)
		var p: Dictionary = Palette.SETS[m]
		var live := {"DANGER": Gfx.DANGER, "GOOD": Gfx.GOOD, "CONE_CALM": Gfx.CONE_CALM, "CONE_ALERT": Gfx.CONE_ALERT,
			"WARN": Gfx.WARN, "LASER": Gfx.LASER, "LOOT": Art.LOOT, "INTERACT": Art.INTERACT, "NOISE": Gfx.NOISE}
		var bad: Array = keys.filter(func(k): return live[k] != p[k])
		_ok("mode %s reaches every shared colour" % Palette.MODES[m], bad.is_empty() and Gfx.PLAYER == p["PLAYER"]
			and Gfx.THREAT == p["THREAT"] and Palette.mode == m, str(bad))
		# what the HUD / 3D actually draw with: pings, the cone's alert end, noise rings, signs
		_ok("mode %s: ping danger accent follows" % Palette.MODES[m], CrewPings.accent(CrewPings.CTX_GUARD, 0, Color.WHITE) == p["DANGER"])
		_ok("mode %s: guard sign warms through WARN" % Palette.MODES[m], StealthFx.sign_color(1.0, true) == p["DANGER"])
		_ok("mode %s: threat ramp ends at alarm" % Palette.MODES[m], Art.threat(1.0, true) == p["THREAT"][2])
	# the modes differ where it matters: red / green pairs are gone in the red-green modes
	for m in [1, 2]:
		var p: Dictionary = Palette.SETS[m]
		_ok("%s: danger is not red" % Palette.MODES[m], p["DANGER"].g > 0.4, str(p["DANGER"]))
		_ok("%s: safe is blue, not green" % Palette.MODES[m], p["GOOD"].b > p["GOOD"].g, str(p["GOOD"]))
		_ok("%s: lasers stand apart from danger" % Palette.MODES[m], _dist(p["LASER"], p["DANGER"]) > 0.4)
	_ok("Deuteranopia and Protanopia are separate sets", Palette.SETS[1] != Palette.SETS[2])
	_ok("Off keeps the shipped colours", Palette.SETS[0]["DANGER"] == Color(0.94, 0.3, 0.3) and Palette.SETS[0]["LASER"] == Color(1.0, 0.08, 0.08))
	# a live heist's lasers recolour mid-heist
	game.set_players(1)
	game.load_level(0)
	gs.set_value("colorblind", 0, false)
	var lz: Array = game.heist.get("_lasers")
	if lz != null and not lz.is_empty():
		gs.set_value("colorblind", 1, false)
		game.heist.update(1.0 / 60.0, game.ghosts + game.lives, game.pings, true)
		var mat: ShaderMaterial = lz[0]["mat"]
		_ok("lasers recolour mid-heist", Color(mat.get_shader_parameter("col")).is_equal_approx(Palette.SETS[1]["LASER"]))
	gs.set_value("colorblind", 0, false)


func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


# ---------------------------------------------------------------- shake

func _shake_tests() -> void:
	gs.set_value("camera_shake", true, false)
	gs.set_value("shake_amount", 100.0, false)
	var big := 0.0
	for i in 40:
		big = maxf(big, gs.camera_shake(0.05).length())
	_ok("full shake moves the camera", big > 0.01 and gs.shake_scale() == 1.0)
	gs.set_value("shake_amount", 50.0, false)
	var half := 0.0
	for i in 40:
		half = maxf(half, gs.camera_shake(0.05).length())
	_ok("50%% shake is smaller (%.3f < %.3f)" % [half, big], half > 0.0 and half <= big * 0.5 * sqrt(3.0) + 0.001
		and absf(gs.shake_scale() - 0.5) < 0.001)
	gs.set_value("shake_amount", 0.0, false)
	var zero := true
	for i in 40:
		zero = zero and gs.camera_shake(0.05) == Vector3.ZERO
	_ok("shake strength 0 means no offset", zero and gs.shake_scale() == 0.0)
	gs.set_value("shake_amount", 100.0, false)
	gs.set_value("camera_shake", false, false)
	zero = true
	for i in 40:
		zero = zero and gs.camera_shake(0.05) == Vector3.ZERO
	_ok("shake off means no offset", zero)
	_ok("strength is locked while shake is off", gs.disabled_reason("shake_amount") != "")
	gs.set_value("camera_shake", true, false)
	_ok("the shake is over after its time", gs.camera_shake(0.5) == Vector3.ZERO)


# ---------------------------------------------------------------- tap to toggle

## [pressed, held] streams for a key pattern.
func _stream(toggle: bool, downs: Array, can_latch := true) -> Array:
	var h := HoldToggle.new()
	h.toggle = toggle
	var out: Array = []
	for d in downs:
		out.append(h.step(d, can_latch))
	return out


func _toggle_unit_tests() -> void:
	var F := false
	var T := true
	# hold the key for frames 2..9
	var hold := _stream(false, [F, F, T, T, T, T, T, T, T, T, F, F, F, F])
	# tap at 2 (3 frames) and again at 10 (2 frames)
	var taps := _stream(true, [F, F, T, T, T, F, F, F, F, F, T, T, F, F])
	_ok("tap-toggle gives the held stream", hold == taps, "%s\n%s" % [hold, taps])
	_ok("one press, then held", taps[2] == [true, true] and taps[3] == [false, true] and taps[9] == [false, true]
		and taps[10] == [false, false] and taps[11] == [false, false])
	# a tap that starts no held action (a door, a grab) is exactly a short hold
	var plain_hold := _stream(false, [F, T, T, F, F, F])
	var plain_tap := _stream(true, [F, T, T, F, F, F], false)
	_ok("a tap on a plain action is unchanged", plain_hold == plain_tap, "%s\n%s" % [plain_hold, plain_tap])
	# Hold mode ignores the latch entirely
	_ok("Hold mode: held only while down", _stream(false, [T, F, F]) == [[true, true], [false, false], [false, false]])
	# cancel (cuffed): lets go
	var h := HoldToggle.new()
	h.toggle = true
	h.step(true)
	h.step(false)
	_ok("latched after a tap", h.latched and h.step(false) == [false, true])
	h.step(false, true, true)
	_ok("cancel lets go", not h.latched and h.step(false) == [false, false])


## The real input path: game._local_frame() with the Use key driven, Hold vs Tap to toggle,
## next to a spring lever; the frames and the world hash after every tick must match.
func _lever_run(toggle: bool, downs: Array) -> Array:
	gs.set_value("use_mode", 1 if toggle else 0, false)
	gs.clear_toggles()
	var r: Dictionary = LEVER_ROOM.duplicate(true)
	game.levels.append(r)
	game.set_players(1)
	game.load_level(game.levels.size() - 1)
	game.levels.pop_back()
	game.start_turn()
	game.freeze_ticks = 0
	var me: Actor = game.lives[0]
	me.position = Level.center(V(2, 1))
	me.prev_position = me.position
	game.local_view().yaw = 0.0
	var out: Array = []
	for d in downs:
		await process_frame      # (then the key, then the frame: "just pressed" is this frame's)
		if d:
			Input.action_press("p1_use")
		else:
			Input.action_release("p1_use")
		var f: int = game._local_frame()
		game.sim_tick([f])
		out.append([f & (Actor.INTERACT | Actor.USE_HELD), game.world_hash(), game.level._door_at[V(6, 2)]["open"]])
	Input.action_release("p1_use")
	await process_frame
	return out


func _toggle_game_tests() -> void:
	var F := false
	var T := true
	var hold_keys := [F, F, T, T, T, T, T, T, T, T, T, T, F, F, F, F]
	var tap_keys := [F, F, T, T, F, F, F, F, F, F, F, F, T, T, F, F]
	var held: Array = await _lever_run(false, hold_keys)
	var tapped: Array = await _lever_run(true, tap_keys)
	var opened := held.any(func(x): return x[2])
	_ok("holding the spring lever opens its door", opened)
	_ok("tap to toggle: identical input frames and world hash every tick", held == tapped,
		"\n%s\n%s" % [held.map(func(x): return x[0]), tapped.map(func(x): return x[0])])
	_ok("the door closes again after the second tap", not tapped[-1][2])
	gs.set_value("use_mode", 0, false)


# ---------------------------------------------------------------- captions

func _caption_tests() -> void:
	var hud = game.hud
	gs.set_value("sound_captions", false, false)
	hud._caps.clear()
	hud.sound_caption("alarm")
	_ok("captions off: nothing", hud._caps.is_empty())
	gs.set_value("sound_captions", true, false)
	for name in ["huh", "guard_alert", "alarm", "steps", "door", "laser", "rewind", "grab"]:
		hud._caps.clear()
		hud.sound_caption(name, Vector2(100, 100))
		_ok("a caption for %s" % name, hud._caps.size() == 1 and String(hud._caps[0][0]) != "", str(hud._caps))
		if not hud._caps.is_empty():
			var t: String = hud._caps[0][0]
			_ok("caption starts with a capital: %s" % t, t[0] == t[0].to_upper())
	hud._caps.clear()
	hud.sound_caption("door")
	hud.sound_caption("door", Vector2(5, 5))
	_ok("the same sound refreshes, not stacks", hud._caps.size() == 1 and hud._caps[0][1] == Vector2(5, 5))
	# from the simulation's events and sounds
	hud._caps.clear()
	hud.caption_event("B got cuffed by a laser! Free them: [use] next to them")
	_ok("a laser catch is captioned", hud._caps.size() == 1 and hud._caps[0][3] == "laser")
	hud.caption_event("A was nearly spotted by the guard! They're coming to look.")
	_ok("a guard's \"!\" is captioned", hud._caps.any(func(c): return c[3] == "guard_alert"))
	hud.caption_event("A grabbed the painting")
	_ok("a pickup names the loot", hud._caps.any(func(c): return c[0] == "Picked up the painting"))
	# end to end: a real sim tick's sounds reach the captions (door, alarm)
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	hud._caps.clear()
	game.level.sounds.append(["door", Vector2(64, 64)])
	game.level.sounds.append(["alarm", Vector2(64, 64)])
	game.level.sounds.append(["huh", Vector2(64, 64)])
	game.sim_tick([Actor.NEUTRAL])
	var names: Array = hud._caps.map(func(c): return c[3])
	_ok("sim sounds become captions", "door" in names and "alarm" in names and "huh" in names, str(names))
	# footsteps: a guard walking close behind you
	hud._caps.clear()
	if not game.level.guards.is_empty():
		var me: Actor = game.lives[0]
		var g: Dictionary = game.level.guards[0]
		hud._steps_at = -10.0
		hud._guard_last.clear()
		g["pos"] = me.position + Vector2(-60, 0)
		hud._watch_steps()
		g["pos"] = me.position + Vector2(-40, 0)
		hud._steps_at = -10.0
		game.local_view().yaw = 0.0      # (facing +x: the guard is behind)
		hud._watch_steps()
		_ok("footsteps nearby are captioned", hud._caps.any(func(c): return c[3] == "steps"), str(hud._caps))
	# the rewind
	hud._caps.clear()
	hud.sound_caption("rewind")
	_ok("the rewind is captioned", hud._caps.size() == 1)
	gs.set_value("sound_captions", false, false)
	hud._caps.clear()
	await process_frame


# ---------------------------------------------------------------- file

func _file_tests() -> void:
	var path := OS.get_environment("TEMP").path_join("echoloop_comfort_test.cfg") if OS.get_environment("TEMP") != "" \
		else OS.get_cache_dir().path_join("echoloop_comfort_test.cfg")
	var a := GameSettings.new()
	a.path = path
	a._setup()
	a.persist = true
	a.values["colorblind"] = 2
	a.values["camera_shake"] = false
	a.values["shake_amount"] = 30.0
	a.values["sound_captions"] = true
	a.values["use_mode"] = 1
	a.save_file()
	var b := GameSettings.new()
	b.path = path
	b._setup()
	b.load_file()
	_ok("comfort settings round-trip", b.get_i("colorblind") == 2 and not b.get_b("camera_shake") and b.get_f("shake_amount") == 30.0
		and b.get_b("sound_captions") and b.get_i("use_mode") == 1,
		str([b.get_v("colorblind"), b.get_v("camera_shake"), b.get_v("shake_amount"), b.get_v("sound_captions"), b.get_v("use_mode")]))
	# an older settings.cfg: no comfort keys, the old palette numbering (2 = Tritanopia)
	var c := ConfigFile.new()
	c.set_value("settings", "colorblind", 2)
	c.set_value("settings", "fov", 95.0)
	c.save(path)
	var d := GameSettings.new()
	d.path = path
	d._setup()
	d.load_file()
	_ok("an old file's Tritanopia stays Tritanopia", d.get_i("colorblind") == 3, str(d.get_v("colorblind")))
	_ok("an old file gets the comfort defaults", d.get_b("camera_shake") and d.get_f("shake_amount") == 100.0
		and not d.get_b("sound_captions") and d.get_i("use_mode") == 0 and d.get_f("fov") == 95.0)
	c.set_value("settings", "colorblind", 1)
	c.save(path)
	var e := GameSettings.new()
	e.path = path
	e._setup()
	e.load_file()
	_ok("an old file's red-green set becomes Deuteranopia", e.get_i("colorblind") == 1)
	# junk values fall back
	c.set_value("settings", "colorblind", 9)
	c.set_value("settings", "shake_amount", 900.0)
	c.set_value("settings", "use_mode", "x")
	c.set_value("settings", "palette_v", 2)
	c.save(path)
	var f := GameSettings.new()
	f.path = path
	f._setup()
	f.load_file()
	_ok("junk comfort values fall back or clamp", f.get_i("colorblind") == 0 and f.get_f("shake_amount") == 100.0 and f.get_i("use_mode") == 0,
		str([f.get_v("colorblind"), f.get_v("shake_amount"), f.get_v("use_mode")]))
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	for s in [a, b, d, e, f]:
		s.free()
