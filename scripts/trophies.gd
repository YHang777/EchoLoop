class_name Trophies
extends RefCounted
## The hideout's trophy shelf: little mementos the crew earns by playing (first heist, every
## difficulty cleared, star goals, a no-alarm clear, Daily Jobs, records...). Most of them
## also unlock a hat in the wardrobe (cosmetics.gd items with a "trophy" key).
##
## Presentation and save only: nothing here is read by the simulation or folded into the
## world hash. A trophy is earned when its rule is met by the saved progress (Progression
## clears / star_goals / records, Modes counters), so an old save that never knew about
## trophies gets every one it has already earned the first time it loads. Once earned, the id
## is kept in [progression] "trophies" for good (a trimmed record board never takes it back).
##
## The shelf (hideout_set.gd _trophies) shows every slot: an earned trophy as a small
## procedural model, a locked one as a faint frosted outline of the same shape.

## id, name, how to earn it (also the wardrobe's unlock line), the model kind, its colour.
const LIST := [
	{"id": "first_score", "name": "First Score", "how": "Clear any heist", "kind": "egg_cup", "col": Color(1.0, 0.8, 0.32)},
	{"id": "graduate", "name": "Graduate", "how": "Clear all four training heists", "kind": "cup", "col": Color(0.95, 0.74, 0.3)},
	{"id": "casing", "name": "Casing Crew", "how": "Clear a Casing job", "kind": "gem", "col": Color(0.42, 0.8, 0.5)},
	{"id": "pro", "name": "Pro Crew", "how": "Clear a Pro job", "kind": "gem", "col": Color(0.38, 0.62, 0.95)},
	{"id": "mastermind", "name": "Mastermind", "how": "Clear a Mastermind job", "kind": "gem", "col": Color(0.98, 0.6, 0.25)},
	{"id": "legend", "name": "Legend", "how": "Clear a Legend job", "kind": "gem", "col": Color(0.95, 0.3, 0.35)},
	{"id": "first_star", "name": "Gold Star", "how": "Meet any star goal", "kind": "star", "col": Color(1.0, 0.82, 0.3)},
	{"id": "three_stars", "name": "Triple Star", "how": "Meet all three star goals on one heist", "kind": "stars3", "col": Color(1.0, 0.82, 0.3)},
	{"id": "star_jar", "name": "Star Jar", "how": "Collect 12 stars", "kind": "jar", "col": Color(1.0, 0.85, 0.4)},
	{"id": "silent", "name": "Silent Night", "how": "Clear a heist with no alarms", "kind": "moon", "col": Color(0.78, 0.84, 1.0)},
	{"id": "regulars", "name": "Regulars", "how": "Clear 10 heists", "kind": "bars", "col": Color(0.98, 0.76, 0.3)},
	{"id": "records", "name": "Record Keeper", "how": "Set times on 5 record boards", "kind": "watch", "col": Color(0.9, 0.92, 0.96)},
	{"id": "daily", "name": "Daily Grind", "how": "Clear a Daily Job", "kind": "calendar", "col": Color(0.95, 0.35, 0.32)},
	{"id": "spree", "name": "Spree Survivor", "how": "Finish a Crime Spree", "kind": "medal", "col": Color(0.66, 0.42, 0.9)},
	{"id": "in_sync", "name": "In Sync", "how": "Pull off 3 echo combos in one heist", "kind": "stars3", "col": Color(0.42, 1.0, 0.82)},
]
const IN_SYNC := 3

const TRAINING := 4                # hand-made heists 0..3 (LevelGen.JOB0)
const STAR_JAR := 12
const REGULARS := 10
const RECORD_BOARDS := 5


static func has(id: String) -> bool:
	return not info(id).is_empty()


static func info(id: String) -> Dictionary:
	for t in LIST:
		if t["id"] == id:
			return t
	return {}


static func ids() -> Array:
	return LIST.map(func(t): return t["id"])


## Trophies the free web demo can't reach (its Pro+ jobs and game modes are full-game only).
const FULL_GAME_ONLY := ["pro", "mastermind", "legend", "daily", "spree"]


## How to earn a trophy, as the shelf card and the wardrobe say it; in the demo the full-game
## ones say so ("Full game: Clear a Pro job").
static func how(id: String) -> String:
	var h := String(info(id).get("how", ""))
	if DemoMode.active() and id in FULL_GAME_ONLY:
		return DemoMode.LOCK_LINE + ": " + h
	return h


## The hat a trophy unlocks ({} if none).
static func hat_for(id: String) -> Dictionary:
	for it in Cosmetics.ITEMS:
		if it.get("trophy", "") == id:
			return it
	return {}


static func _clears(prog, job: int) -> int:
	return int(prog.clears.get(str(job), 0))


static func _total_stars(prog) -> int:
	var n := 0
	for k in prog.star_goals:
		n += Results.popcount(int(prog.star_goals[k]))
	return n


## Whether the saved progress meets a trophy's rule. `modes` (optional): the Modes node
## (Daily Jobs, Crime Sprees); without it those two are never met here.
static func met(id: String, prog, modes = null) -> bool:
	match id:
		"first_score":
			for k in prog.clears:
				if int(prog.clears[k]) > 0:
					return true
			return false
		"graduate":
			for i in TRAINING:
				if _clears(prog, i) <= 0:
					return false
			return true
		"casing", "pro", "mastermind", "legend":
			var t: int = ["casing", "pro", "mastermind", "legend"].find(id)
			return _clears(prog, LevelGen.JOB0 + t) > 0
		"first_star":
			return _total_stars(prog) >= 1
		"three_stars":
			for k in prog.star_goals:
				if int(prog.star_goals[k]) & 7 == 7:
					return true
			return false
		"star_jar":
			return _total_stars(prog) >= STAR_JAR
		"silent":
			for k in prog.star_goals:
				if int(prog.star_goals[k]) & 2:
					return true
			return false
		"regulars":
			var n := 0
			for k in prog.clears:
				n += int(prog.clears[k])
			return n >= REGULARS
		"records":
			return prog.records.size() >= RECORD_BOARDS
		"daily":
			return modes != null and int(modes.counters.get("dailies", 0)) >= 1
		"spree":
			return modes != null and int(modes.counters.get("sprees", 0)) >= 1
		"in_sync":
			return int(prog.get("combo_best") if prog.get("combo_best") != null else 0) >= IN_SYNC
	return false


## How far along a counted trophy is ("" for yes / no ones), e.g. "7 / 12".
static func progress_text(id: String, prog) -> String:
	match id:
		"graduate":
			var n := 0
			for i in TRAINING:
				n += 1 if _clears(prog, i) > 0 else 0
			return "%d / %d" % [n, TRAINING]
		"star_jar":
			return "%d / %d" % [mini(_total_stars(prog), STAR_JAR), STAR_JAR]
		"regulars":
			var n := 0
			for k in prog.clears:
				n += int(prog.clears[k])
			return "%d / %d" % [mini(n, REGULARS), REGULARS]
		"records":
			return "%d / %d" % [mini(prog.records.size(), RECORD_BOARDS), RECORD_BOARDS]
		"in_sync":
			var b: int = int(prog.get("combo_best") if prog.get("combo_best") != null else 0)
			return "%d / %d" % [mini(b, IN_SYNC), IN_SYNC]
	return ""


# ---------------------------------------------------------------- the little models

## Appends a trophy's model to `m` standing on `pos` (its base at pos.y), about 0.2 m tall.
## `ghost`: the locked slot's faint frosted outline of the same shape.
static func build(m: PropMesh, id: String, pos: Vector3, ghost := false, scale := 1.0) -> void:
	var t := info(id)
	if t.is_empty():
		return
	var c: Color = t["col"]
	var faint := Color(0.7, 0.76, 0.9, 0.08)
	var S := func(slot: String) -> String: return "frost" if ghost else slot
	var C := func(col: Color) -> Color: return faint if ghost else col
	var wood := Color(0.3, 0.18, 0.1)
	var cream := Color(0.97, 0.95, 0.9)
	m.push_at(pos, Vector3(0, PI, 0), Vector3.ONE * scale)
	match String(t["kind"]):
		"egg_cup":
			m.col = C.call(Color(0.97, 0.95, 0.9))
			m.lathe(S.call("gloss"), [Vector2(0.045, 0.0), Vector2(0.045, 0.012), Vector2(0.018, 0.03), Vector2(0.02, 0.05),
				Vector2(0.05, 0.075), Vector2(0.052, 0.1), Vector2(0.046, 0.102)], Vector3.ZERO, 16, 50.0)
			m.col = C.call(c)
			m.sphere(S.call("gilt"), 0.045, Vector3(0, 0.135, 0), 16, 9, Color(-1, 0, 0), Vector3(1, 1.3, 1))
			m.col = C.call(Color(0.86, 0.3, 0.3))
			m.torus(S.call("matte"), 0.05, 0.006, Vector3(0, 0.088, 0), 16, 5)
		"cup":
			m.col = C.call(wood)
			m.box(S.call("wood"), Vector3(0.09, 0.035, 0.09), Vector3(0, 0.0175, 0), 0.006)
			m.col = C.call(c)
			m.lathe(S.call("gilt"), [Vector2(0.03, 0.035), Vector2(0.012, 0.05), Vector2(0.01, 0.085), Vector2(0.02, 0.1),
				Vector2(0.05, 0.12), Vector2(0.058, 0.175), Vector2(0.052, 0.176)], Vector3.ZERO, 18, 50.0)
			for sx in [-1.0, 1.0]:
				m.torus(S.call("gilt"), 0.022, 0.006, Vector3(0.058 * sx, 0.145, 0), 12, 5, Vector3(PI / 2.0, 0, 0))
		"gem":
			# a round plinth in the tier colour, a faceted gem on top, a gold rim
			var tier: int = ["casing", "pro", "mastermind", "legend"].find(id)
			m.col = C.call(Color(0.16, 0.14, 0.16))
			m.cyl(S.call("gloss"), 0.048, 0.05, Vector3(0, 0.025, 0), 16, Vector3.ZERO, 0.042, Color(-1, 0, 0), 0.008)
			m.col = C.call(Color(0.95, 0.75, 0.32))
			m.torus(S.call("gilt"), 0.046, 0.005, Vector3(0, 0.048, 0), 16, 5)
			var g := 0.036 + 0.006 * tier
			m.col = C.call(c)
			m.lathe(S.call("gloss"), [Vector2(0.0, 0.05), Vector2(g, 0.05 + g * 0.9), Vector2(g * 0.62, 0.05 + g * 1.5),
				Vector2(0.0, 0.05 + g * 1.55)], Vector3.ZERO, 6 + tier * 2, 5.0)
		"star":
			m.col = C.call(wood)
			m.cyl(S.call("wood"), 0.04, 0.025, Vector3(0, 0.0125, 0), 14, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.006)
			m.col = C.call(Color(0.6, 0.6, 0.64))
			m.tube(S.call("metal"), Vector3(0, 0.025, 0), Vector3(0, 0.07, 0), 0.005, 6)
			m.col = C.call(c)
			m.extrude(S.call("gilt"), _star_pts(0.065, 0.028), 0.022, Vector3(0, 0.125, 0))
		"stars3":
			m.col = C.call(wood)
			m.box(S.call("wood"), Vector3(0.14, 0.025, 0.06), Vector3(0, 0.0125, 0), 0.006)
			m.col = C.call(c)
			for k in 3:
				var x := (k - 1) * 0.05
				var h := 0.075 if k == 1 else 0.06
				m.extrude(S.call("gilt"), _star_pts(0.03 if k != 1 else 0.038, 0.013 if k != 1 else 0.016), 0.014,
					Vector3(x, 0.025 + h, 0), Vector3(0, 0, (1 - k) * 0.25))
				m.col = C.call(Color(0.6, 0.6, 0.64))
				m.tube(S.call("metal"), Vector3(x, 0.025, 0), Vector3(x, 0.025 + h - 0.02, 0), 0.003, 5)
				m.col = C.call(c)
		"jar":
			m.col = C.call(Color(0.75, 0.86, 0.95, 0.35))
			m.lathe(S.call("glass"), [Vector2(0.04, 0.0), Vector2(0.048, 0.02), Vector2(0.048, 0.12), Vector2(0.034, 0.14),
				Vector2(0.034, 0.15)], Vector3.ZERO, 16, 50.0)
			m.col = C.call(Color(0.86, 0.36, 0.36))
			m.cyl(S.call("matte"), 0.038, 0.022, Vector3(0, 0.158, 0), 16)
			m.col = C.call(c)
			if not ghost:
				for k in 7:
					var a := k * 2.4
					var p := Vector3(cos(a) * 0.022, 0.025 + k * 0.014, sin(a) * 0.022)
					m.extrude("gilt", _star_pts(0.016, 0.007), 0.008, p, Vector3(k * 0.7, a, 0.3))
		"moon":
			m.col = C.call(Color(0.16, 0.18, 0.3))
			m.cyl(S.call("gloss"), 0.045, 0.025, Vector3(0, 0.0125, 0), 16, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.006)
			m.col = C.call(c)
			m.extrude(S.call("gloss"), _moon_pts(0.06), 0.022, Vector3(0, 0.095, 0), Vector3(0, 0, -0.35))
			m.col = C.call(Color(1.0, 0.9, 0.5))
			m.extrude(S.call("gilt"), _star_pts(0.014, 0.006), 0.008, Vector3(0.035, 0.14, 0))
		"bars":
			m.col = C.call(c)
			for p in [Vector3(-0.03, 0.0125, 0), Vector3(0.03, 0.0125, 0), Vector3(0, 0.0375, 0)]:
				m.box(S.call("gilt"), Vector3(0.056, 0.024, 0.032), p, 0.006)
			m.col = C.call(cream)
			m.box(S.call("matte"), Vector3(0.05, 0.03, 0.002), Vector3(0, 0.03, 0.032), 0.0, Vector3(-0.3, 0, 0))
		"watch":
			m.col = C.call(Color(0.86, 0.3, 0.3))
			m.cyl(S.call("gloss"), 0.055, 0.03, Vector3(0, 0.07, 0), 20, Vector3(PI / 2.0, 0, 0), -1.0, Color(-1, 0, 0), 0.008)
			m.col = C.call(c)
			m.cyl(S.call("matte"), 0.045, 0.004, Vector3(0, 0.07, 0.016), 20, Vector3(PI / 2.0, 0, 0))
			m.col = C.call(Color(0.95, 0.75, 0.32))
			m.cyl(S.call("gilt"), 0.01, 0.018, Vector3(0, 0.133, 0), 8)
			m.torus(S.call("gilt"), 0.012, 0.003, Vector3(0, 0.148, 0), 10, 4, Vector3(PI / 2.0, 0, 0))
			m.col = C.call(Color(0.1, 0.1, 0.12))
			m.box(S.call("matte"), Vector3(0.004, 0.03, 0.002), Vector3(0, 0.082, 0.019), 0.0)
			m.box(S.call("matte"), Vector3(0.022, 0.004, 0.002), Vector3(0.009, 0.07, 0.019), 0.0)
			m.col = C.call(Color(0.86, 0.3, 0.3))
			for sx in [-1.0, 1.0]:
				m.cyl(S.call("gloss"), 0.012, 0.025, Vector3(0.03 * sx, 0.012, 0), 10)
		"calendar":
			m.col = C.call(cream)
			m.box(S.call("matte"), Vector3(0.1, 0.11, 0.035), Vector3(0, 0.055, 0), 0.008, Vector3(-0.18, 0, 0))
			m.col = C.call(c)
			m.box(S.call("gloss"), Vector3(0.104, 0.035, 0.04), Vector3(0, 0.11, 0.01), 0.008, Vector3(-0.18, 0, 0))
			m.col = C.call(Color(0.2, 0.2, 0.24))
			m.box(S.call("matte"), Vector3(0.04, 0.04, 0.004), Vector3(0, 0.05, 0.02), 0.0, Vector3(-0.18, 0, 0))
			m.col = C.call(Color(0.75, 0.75, 0.78))
			for sx in [-1.0, 1.0]:
				m.torus(S.call("metal"), 0.008, 0.002, Vector3(0.028 * sx, 0.13, 0.012), 8, 4, Vector3(0, 0, PI / 2.0))
		"medal":
			m.col = C.call(wood)
			m.box(S.call("wood"), Vector3(0.09, 0.02, 0.05), Vector3(0, 0.01, 0), 0.005)
			m.col = C.call(c)
			for sx in [-1.0, 1.0]:
				m.box(S.call("fabric"), Vector3(0.022, 0.075, 0.004), Vector3(0.014 * sx, 0.12, -0.004), 0.0, Vector3(0, 0, -0.32 * sx))
			m.col = C.call(Color(0.95, 0.75, 0.32))
			m.cyl(S.call("gilt"), 0.04, 0.008, Vector3(0, 0.07, 0), 18, Vector3(PI / 2.0, 0, 0), -1.0, Color(-1, 0, 0), 0.002)
			m.col = C.call(c)
			m.extrude(S.call("gloss"), _star_pts(0.018, 0.008), 0.004, Vector3(0, 0.07, 0.005))
			m.col = C.call(Color(0.6, 0.6, 0.64))
			m.tube(S.call("metal"), Vector3(0, 0.02, -0.012), Vector3(0, 0.05, -0.012), 0.003, 5)
	m.pop()


static func _star_pts(ro: float, ri: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		var a := PI / 2.0 + TAU * k / 10.0
		var r := ro if k % 2 == 0 else ri
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts


static func _moon_pts(r: float) -> PackedVector2Array:
	# a fat crescent: a disc minus a slightly smaller disc pushed up and to the right
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		outer.append(Vector2(cos(a), sin(a)) * r)
		inner.append(Vector2(cos(a) * 0.8 + 0.42, sin(a) * 0.8 + 0.18) * r)
	var cut := Geometry2D.clip_polygons(outer, inner)
	return cut[0] if not cut.is_empty() else outer
