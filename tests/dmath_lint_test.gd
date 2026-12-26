extends SceneTree
## DMath (scripts/dmath.gd): accuracy against the engine's libm, exact-constant checks, a
## fixed digest of its outputs (the same on every platform: tests/xplay_hash.gd and the browser's
## ?selftest=hash print it too), speed, and a lint over the sim scripts: no raw platform trig
## on the sim path (lockstep cross-play needs bit-identical results, docs/WEB_ONLINE.md).
##   godot --headless --path . -s res://tests/dmath_lint_test.gd -- --no-save

## Sim scripts and the functions in them that are presentation only (drawing, sound, UI).
const SIM := {
	"res://scripts/level.gd": ["_draw", "_ray_len", "_draw_*", "draw_*", "_process", "_static_*", "_bake_*", "_paint_*"],
	"res://scripts/levelgen.gd": [],
	"res://scripts/levelgen_solver.gd": [],
	"res://scripts/levels.gd": [],
	"res://scripts/devices.gd": ["draw*", "_draw*"],
	"res://scripts/devices_gen.gd": [],
	"res://scripts/guards/guard_types.gd": [],
	"res://scripts/guards/guard_smarts.gd": [],
	"res://scripts/actor.gd": ["_draw", "_process", "_draw_*"],
	"res://scripts/gadgets.gd": [],
	"res://scripts/gear.gd": [],
	"res://scripts/extract_check.gd": [],
	"res://scripts/modes.gd": [],
	"res://scripts/progression.gd": [],
	"res://scripts/web_selftest.gd": [],
	"res://scripts/combos.gd": [],
}
const BANNED := "(?<![\\w.])(sin|cos|tan|asin|acos|atan|atan2|exp|log|pow|sinh|cosh|tanh|lerp_angle|angle_difference)\\(" \
	+ "|(?<!DMath)\\.(angle|angle_to|angle_to_point|rotated|slerp|from_angle|from_euler|looking_at)\\("

var fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print(("PASS  " if ok else "FAIL  ") + what)


func _initialize() -> void:
	_accuracy()
	_constants()
	print("dmath digest %d" % DMath.digest())
	_speed()
	_lint()
	print("dmath_lint_test: %d failures" % fails)
	quit(1 if fails else 0)


func _accuracy() -> void:
	var es := 0.0
	var ea := 0.0
	var ed := 0.0
	for i in 200001:
		var x := (i - 100000) * 0.00031415 * 7.0      # +-220 rad
		es = maxf(es, absf(DMath.sin(x) - sin(x)))
		es = maxf(es, absf(DMath.cos(x) - cos(x)))
		var u := DMath.from_angle(x)
		ed = maxf(ed, maxf(absf(u.x - cos(x)), absf(u.y - sin(x))))
		var y := sin(i * 0.731) * pow(10.0, (i % 9) - 4.0)
		var z := cos(i * 0.377) * pow(10.0, (i % 7) - 3.0)
		ea = maxf(ea, absf(DMath.atan2(y, z) - atan2(y, z)))
	print("max |error|: sin/cos %s, atan2 %s, from_angle (float32 components) %s" % [String.num_scientific(es), String.num_scientific(ea), String.num_scientific(ed)])
	_check(es < 1e-12, "sin / cos within 1e-12 of libm on +-220 rad")
	_check(ea < 1e-12, "atan2 within 1e-12 of libm over all octants and magnitudes")
	_check(ed < 1e-7, "from_angle matches (cos, sin) to float32 precision")
	_check(DMath.atan2(0.0, 0.0) == 0.0 and DMath.atan2(1.0, 0.0) == PI / 2.0 and DMath.atan2(0.0, -1.0) == PI
		and DMath.atan2(-1.0, 0.0) == -PI / 2.0, "atan2 axes are exact")
	_check(DMath.sin(0.0) == 0.0 and DMath.cos(0.0) == 1.0 and DMath.from_angle(0.0) == Vector2.RIGHT,
		"sin(0), cos(0), from_angle(0) exact")
	_check(DMath.from_angle(PI / 2.0).is_equal_approx(Vector2.DOWN) and DMath.from_angle(PI).is_equal_approx(Vector2.LEFT),
		"from_angle quadrants")
	var worst := 0.0
	for i in 2000:
		var a := (i - 1000) * 0.0123
		var b := (i * 7 % 1000 - 500) * 0.031
		worst = maxf(worst, absf(DMath.angle_difference(a, b) - angle_difference(a, b)))
	_check(worst < 1e-12, "angle_difference matches the engine (%s)" % String.num_scientific(worst))
	_check(DMath.rotated(Vector2(3, 4), 0.7).is_equal_approx(Vector2(3, 4).rotated(0.7)), "rotated")
	_check(DMath.angle(Vector2(1, 1)) == DMath.atan2(1.0, 1.0) and DMath.atan(2.0) == DMath.atan2(2.0, 1.0),
		"angle() and atan() use DMath.atan2 (an unqualified atan2() inside DMath would be the engine's)")
	_check(DMath.sin(INF) == 0.0 and DMath.cos(NAN) == 1.0 and DMath.atan2(NAN, 1.0) == 0.0, "nan / inf are safe")


## The split constants must parse to the exact doubles they were chosen as (fdlibm's bit patterns).
func _constants() -> void:
	var b := PackedByteArray()
	b.resize(8)
	var want := {"_P1": 0x3FF921FB54400000, "_P2": 0x3DD0B4611A600000, "_P3": 0x3BA3198A2E037073}
	var have := {"_P1": DMath._P1, "_P2": DMath._P2, "_P3": DMath._P3}
	for k in want:
		b.encode_double(0, have[k])
		_check(b.decode_s64(0) == want[k], "%s has its exact bit pattern" % k)


func _speed() -> void:
	var n := 200000
	var acc := 0.0
	var t := Time.get_ticks_usec()
	for i in n:
		acc += sin(i * 0.001)
	var t_lib := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	for i in n:
		acc += DMath.sin(i * 0.001)
	var t_s := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	for i in n:
		acc += DMath.from_angle(i * 0.001).x
	var t_f := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	for i in n:
		acc += DMath.atan2(i * 0.001 - 50.0, 7.0)
	var t_a := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	for i in n:
		acc += atan2(i * 0.001 - 50.0, 7.0)
	var t_al := Time.get_ticks_usec() - t
	print("speed per call: libm sin %.0f ns, DMath.sin %.0f ns, DMath.from_angle %.0f ns, libm atan2 %.0f ns, DMath.atan2 %.0f ns (%f)"
		% [t_lib * 1000.0 / n, t_s * 1000.0 / n, t_f * 1000.0 / n, t_al * 1000.0 / n, t_a * 1000.0 / n, acc])


func _skip(fn: String, pats: Array) -> bool:
	for p in pats:
		if fn.match(p):
			return true
	return false


func _lint() -> void:
	var re := RegEx.create_from_string(BANNED)
	var hits := 0
	for path in SIM:
		var f := FileAccess.open(path, FileAccess.READ)
		_check(f != null, "lint: open " + path)
		if f == null:
			continue
		var fn := ""
		var n := 0
		while not f.eof_reached():
			var line := f.get_line()
			n += 1
			var code := line.split("#")[0] if not line.contains("\"#") else line   # strip comments (roughly)
			var st := code.strip_edges()
			if st.begins_with("func ") or st.begins_with("static func "):
				fn = st.trim_prefix("static ").trim_prefix("func ").get_slice("(", 0)
			if _skip(fn, SIM[path]):
				continue
			var m := re.search(code)
			if m:
				hits += 1
				print("  %s:%d (%s): %s" % [path.get_file(), n, fn, st])
	_check(hits == 0, "lint: no raw platform trig on the sim path (%d hits; use DMath, or mark a presentation-only function in SIM)" % hits)
