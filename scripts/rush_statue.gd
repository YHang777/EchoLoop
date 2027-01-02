class_name RushStatue
extends RefCounted
## The second heist (docs/TAKE_IT_BACK.md): the museum at night. The Golden Raccoon stands in the great
## hall, worth half of what the thieves need. A gate closes the hall: somebody cranks it up. Then
## everyone who holds Use at the statue pulls it along: alone it scrapes over the floor at a crawl (and
## the guards hear it), two carry it at a walk. Whoever is caught, shoved or rewinds lets go of it.
## Simulation rules (deterministic); the looks are at the bottom.

const CRANK := 840             # ticks of cranking for one raccoon; two are twice as quick
const GRIP := 1.45 * 32.0      # px from which you get hold of it
const LOSE := 2.0 * 32.0       # ...and from here it slips out of your hands
const ROPE := [0.0, 27.0, 14.0]      # px it trails behind the middle of one, two or more who hold it
const PUSH := 19.0             # px: walk into it alone and you push it
const PACE := [1.0, 0.42, 0.85]      # how fast you walk with it, alone and with others
const NOISE := [0, 540, 900]   # ticks on the move between two times a guard comes to look
const HEAT := 6                # alarm points for taking it off its plinth

const GALLERY := {
	"name": "The Golden Raccoon",
	"about": "The golden statue is worth half the job. Crank up the gate of the great hall, then hold E at the statue: two carry it, alone you drag it, and guards hear that.",
	"opens": {1: "the great hall"}, "goals": [6000, 10000, 13000, 15000],
	"rush": true, "heist": true, "target": 6000, "goal": "Carry $6,000 to the van",
	"hint": "Look around first. Nobody is counting the minutes.",
	"loop_seconds": 7200, "max_loops": 1, "par": 1, "par_solo": 1, "theme": "museum", "jail": [11, 12], "hold": 480, "heat": 20, "tries": 5, "cell": 120, "head_start": 900, "pocket": 6, "stun": 480,
	"pvp_goals": [3000, 4000, 5500, 7000],
	"statue": [18, 12], "drill": [29, 12], "vault_room": [15, 9, 14, 7], "fuse": [41, 22],
	"bins": [[1, 8], [1, 16], [13, 9], [13, 15], [30, 9], [32, 16], [42, 7], [42, 18], [9, 4], [21, 1], [31, 4], [9, 20], [21, 23], [42, 20]],
	"hides": [[2, 2], [19, 1], [30, 2], [35, 10], [2, 22], [19, 20], [37, 20]],
	"map": [
		"############################################",
		"#....J....#..G......#.J.........#..$....J..#",
		"#...##....#.....##..#...........#......##..#",
		"#...##..J.#.....##..#..G...J....#..G...##..#",
		"#.........#.J.......#...........#.......$..#",
		"#####.##########.##########.#########L######",
		"#.........................................J#",
		"#.................J........................#",
		"#.............################...###########",
		"#.............#J...........J.#...#...J.....#",
		"#.............#....#....#....#......##...G.#",
		"X..1..........#..........G...#...#..##.....#",
		"X..2..........#.........G.$..v...###########",
		"X..3..........#..........G...#...#.....$...#",
		"X..4..........#....#....#....#...L..##...G.#",
		"#.............#J...........J.#...#..J......#",
		"#.............################...###########",
		"#.......................J..................#",
		"#.J........................................#",
		"#####.##########.##########L##########.#####",
		"#.........#.........#...........#..........#",
		"#..##...J.#..G..##..#..$......G.#...##...J.#",
		"#..##.....#.....##..#......G.$..#...##..G..#",
		"#......G..#..J......#.J.........#..........#",
		"############################################"],
	"legend": {"v": {"type": "door", "ch": 1}},
	"weak": [],
	"guards": [
		{"path": [[14, 6], [41, 6]], "speed": 1.7, "range": 5.5, "fov": 90, "offset": 10},
		{"path": [[41, 18], [8, 18]], "speed": 1.7, "range": 5.5, "fov": 90},
		{"path": [[31, 17], [8, 17], [8, 7], [31, 7]], "speed": 1.7, "range": 5.0, "fov": 90},
		{"path": [[13, 3], [14, 3]], "speed": 1.3, "range": 5.0, "fov": 90},
		{"path": [[14, 17], [41, 17]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 3},
		{"path": [[9, 7], [28, 7]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 5}],
	"cameras": [],
}


static func on(lv: Level) -> bool:
	return lv != null and lv.def.has("statue")


static func reset(lv: Level) -> void:
	if not on(lv):
		lv.rush_statue = {}
		return
	var at := Level.center(Vector2i(lv.def["statue"][0], lv.def["statue"][1]))
	lv.rush_statue = {"pos": at, "start": at, "by": [], "moved": false, "gone": false, "run": 0}


## What it brings: half of what the thieves need.
static func worth(lv: Level) -> int:
	return int(lv.def["target"]) / 2


static func open(lv: Level) -> bool:
	return lv.latched.has(1)


static func _free_hands(a: Actor) -> bool:
	return not a.cop and a.held == null and not a.jailed and a.down == 0 and a.ice == 0 and a.grab_t == 0 and a.bin < 0


static func near(lv: Level, a: Actor) -> bool:
	return on(lv) and not lv.rush_statue["gone"] and _free_hands(a) and a.position.distance_to(lv.rush_statue["pos"]) < GRIP \
		and lv._reach(a.position, lv.rush_statue["pos"])


## Does `a` have hold of it?
static func holds(lv: Level, a: Actor) -> bool:
	return on(lv) and lv._actors.find(a) in lv.rush_statue["by"]


static func speed(a: Actor) -> float:
	if a.level == null or not holds(a.level, a):
		return 1.0
	return PACE[mini(2, a.level.rush_statue["by"].size())]


static func step(lv: Level, actors: Array) -> void:
	if not on(lv):
		return
	_gate(lv, actors)
	var q: Dictionary = lv.rush_statue
	if q["gone"]:
		return
	var had: Array = q["by"]
	var by: Array = []
	for i in actors.size():
		var a: Actor = actors[i]
		if _free_hands(a) and a.use_held and a.position.distance_to(q["pos"]) < (LOSE if i in had else GRIP) \
				and (i in had or lv._reach(a.position, q["pos"])):
			by.append(i)
	q["by"] = by
	if by.size() > had.size() and by.size() > 1:
		lv.sounds.append(["grab", q["pos"]])
	elif had.size() > 0 and by.is_empty() and q["moved"]:
		lv.sounds.append(["drop", q["pos"]])
	if by.is_empty():
		return
	var mid := Vector2.ZERO
	for i in by:
		mid += actors[i].position
	mid /= by.size()
	var to: Vector2 = mid - q["pos"]
	var d := to.length()
	var go := Vector2.ZERO
	if d > ROPE[mini(2, by.size())]:
		go = to / d * (d - ROPE[mini(2, by.size())])
	elif by.size() == 1 and d < PUSH and d > 0.5:
		go = -to / d * (PUSH - d)
	go = go.limit_length(4.0)
	if go.length() < 0.05:
		return
	var was: Vector2 = q["pos"]
	for step_ in [Vector2(go.x, 0), Vector2(0, go.y)]:
		if not lv.blocks_box(q["pos"] + step_):
			q["pos"] += step_
	if (q["pos"] as Vector2).is_equal_approx(was):
		return
	if not q["moved"] and (q["pos"] as Vector2).distance_to(q["start"]) > 6.0:
		q["moved"] = true
		lv.events.append("The statue is off its plinth!")
		Rush.alarm(lv, q["pos"])
		Rush._heat(lv, HEAT)
		RushHeist.lights_out(lv)
	q["run"] += 1
	if by.size() == 1 and int(q["run"]) % 24 == 0:
		lv.sounds.append(["rattle", q["pos"]])
	if lv.rush_dark == 0 and int(q["run"]) % int(NOISE[mini(2, by.size())]) == 0:
		RushHeist._call_guard(lv, q["pos"])
	if Rush.near_van(lv, q["pos"]):
		_home(lv, actors, by)


static func _home(lv: Level, actors: Array, by: Array) -> void:
	lv.rush_statue["gone"] = true
	lv.rush_statue["by"] = []
	var sum := worth(lv)
	lv.haul += sum
	for i in by:
		lv.rush_by[actors[i].tag] = int(lv.rush_by.get(actors[i].tag, 0)) + sum / by.size()
	lv.events.append("%s put the statue in the van: %s" % [" and ".join(by.map(func(i): return actors[i].tag)), RushUi.money(sum)])
	lv.sounds.append(["coin", lv.rush_statue["pos"]])


## The gate of the great hall: everyone who holds Use at it cranks.
static func _gate(lv: Level, actors: Array) -> void:
	if open(lv):
		return
	var q: Dictionary = lv.rush_drill
	var was := int(q["t"])
	for a in actors:
		if _free_hands(a) and a.use_held and RushHeist.at_drill(lv, a):
			q["t"] += 1
	q["on"] = int(q["t"]) > was
	if not q["on"]:
		return
	if int(q["t"]) / 40 != was / 40:
		lv.sounds.append(["rattle", RushHeist.drill_at(lv)])
	if int(q["t"]) / 420 != was / 420:
		RushHeist._call_guard(lv, RushHeist.drill_at(lv) + Vector2(2 * Level.TILE, 0))
	if int(q["t"]) >= CRANK:
		q["on"] = false
		lv.latched[1] = true
		lv.events.append("The great hall is open!")
		lv.sounds.append(["clunk", RushHeist.drill_at(lv)])


static func hash_into(lv: Level, parts: Array) -> void:
	if not on(lv):
		return
	var q: Dictionary = lv.rush_statue
	parts.append(int((q["pos"] as Vector2).x * 8.0) * 4096 + int((q["pos"] as Vector2).y * 8.0))
	parts.append(int(q["gone"]) * 3 + int(q["moved"]) * 5 + int(q["run"]) * 7)
	for i in q["by"]:
		parts.append(i + 101)


# ---------------------------------------------------------------- looks

static func note(lv: Level) -> String:
	if not open(lv):
		var k := 100 * int(lv.rush_drill["t"]) / CRANK
		return "Cranking the gate: %d%%" % k if lv.rush_drill["on"] else "The gate is at %d%%" % k if k > 0 else "Find the gate of the great hall"
	var q: Dictionary = lv.rush_statue
	if q["gone"]:
		return "The statue is in the van. Fill it up"
	match (q["by"] as Array).size():
		0: return "The statue stands in the great hall" if not q["moved"] else "The statue is waiting for you"
		1: return "Dragging the statue: loud and slow" if lv._actors.filter(func(a): return not a.cop).size() == 1 else "A second raccoon makes it twice as quick"
	return "Carry the statue to the van"


## [text, how far], or [].
static func prompt(lv: Level, me: Actor) -> Array:
	if me.cop or not _free_hands(me):
		return []
	if not open(lv):
		return ["Crank the gate up (hold)", float(lv.rush_drill["t"]) / CRANK] if RushHeist.at_drill(lv, me) else []
	if near(lv, me) and not holds(lv, me):
		return ["Take hold of the statue (hold)" if lv.rush_statue["by"].is_empty() else "Help carry the statue (hold)", 0.0]
	return []


static func world(ui, lv: Level, fx: Node3D) -> void:
	if not on(lv):
		return
	var n: Node3D = fx.get_node_or_null("statue")
	if n == null:
		n = _model()
		n.position = Heist3D.p3(lv.rush_statue["pos"], 0.0)
		fx.add_child(n)
		var pl := _plinth()
		pl.position = Heist3D.p3(lv.rush_statue["start"], 0.0)
		fx.add_child(pl)
	_wheel_turns(lv, fx)
	var q: Dictionary = lv.rush_statue
	n.visible = not q["gone"]
	var two: bool = q["by"].size() > 1
	var up := 0.34 if not q["moved"] else 0.2 if two else 0.0
	var to := Heist3D.p3(q["pos"], up)
	var dt: float = ui.get_process_delta_time()
	var went := Vector2(to.x - n.position.x, to.z - n.position.z).length()
	n.position = n.position.lerp(to, 1.0 - exp(-18.0 * dt)) if n.position.distance_to(to) < 2.0 else to
	# it leans against whoever drags it, and rocks when two carry it
	var lean := Vector2.ZERO
	if not q["by"].is_empty() and went > 0.002:
		var mid := Vector2.ZERO
		for i in q["by"]:
			mid += ui.game.lives[i].position if i < ui.game.lives.size() else q["pos"]
		lean = (mid / q["by"].size() - q["pos"]).limit_length(1.0) * (0.13 if not two else 0.03)
	var rock := sin(Gfx.now() * 9.0) * 0.05 if two and went > 0.002 and not Gfx.calm_fx else 0.0
	n.rotation.x = lerpf(n.rotation.x, lean.y + rock * 0.5, 1.0 - exp(-10.0 * dt))
	n.rotation.z = lerpf(n.rotation.z, -lean.x + rock, 1.0 - exp(-10.0 * dt))


## A raccoon of the crew, in solid gold and half as big again.
static func _model() -> Node3D:
	var n := Node3D.new()
	n.name = "statue"
	var gold: StandardMaterial3D = Cute.pbr(Color(1.0, 0.78, 0.27), 0.25, 0.8).duplicate()
	gold.emission_enabled = true      # (it has to shine in a dark hall, without a lamp of its own)
	gold.emission = Color(0.5, 0.33, 0.06)
	gold.emission_energy_multiplier = 0.4
	var deep := Cute.pbr(Color(0.36, 0.2, 0.04), 0.3, 0.7)
	var body: Node3D = Cute.thief(Color(1.0, 0.72, 0.2), false)["root"]
	if body.get_parent() != null:
		body.get_parent().remove_child(body)
	body.scale = Vector3.ONE * 1.35
	body.position.y = 0.16
	body.rotation.y = -PI / 2      # (facing the gate)
	n.add_child(body)
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var size: Vector3 = m.mesh.get_aabb().size
		if size.x > 1.5 or (m.mesh is ArrayMesh and size.is_equal_approx(Vector3(0.16, 0.16, 0.12)) or size.snapped(Vector3.ONE * 0.01) == Vector3(0.16, 0.16, 0.12)):
			m.visible = false      # (the crew's arms are bent by a shader: it gets its own)
		m.material_override = deep if m.mesh is SphereMesh and (size.x < 0.1 or absf(size.x - 0.12) < 0.005) else gold      # (pupils and nose)
	_arm(body, gold, [Vector3(0.4, 0.56, 0.05), Vector3(0.66, 0.74, 0.1), Vector3(0.62, 1.06, 0.14)])
	_arm(body, gold, [Vector3(-0.4, 0.56, 0.05), Vector3(-0.68, 0.46, 0.1), Vector3(-0.46, 0.33, 0.26)])
	var gem := Cute._mi(PropParts.jewel(), _gem_mat(), body, Vector3(0.62, 1.16, 0.14))
	gem.scale = Vector3.ONE * 0.9
	gem.name = "gem"
	for l in body.find_children("*", "Label3D", true, false) + body.find_children("*", "Light3D", true, false):
		l.visible = false
	Cute._mi(Cute.cyl(0.5, 0.16, 0.56), deep, n, Vector3(0, 0.08, 0))
	return n


static func _gem_mat() -> StandardMaterial3D:
	var m: StandardMaterial3D = Cute.pbr(Color(0.5, 0.92, 1.0), 0.12, 0.1).duplicate()
	m.emission_enabled = true
	m.emission = Color(0.2, 0.75, 0.95)
	m.emission_energy_multiplier = 0.9
	return m


## Shoulder, elbow, paw.
static func _arm(body: Node3D, mat: Material, p: Array) -> void:
	for i in 2:
		var d: Vector3 = p[i + 1] - p[i]
		var m := Cute._mi(Cute.capsule(0.07, d.length() + 0.14), mat, body, (p[i] + p[i + 1]) / 2.0)
		m.quaternion = Quaternion(Vector3.UP, d.normalized())
	Cute._mi(Cute.csphere(0.115), mat, body, p[2])


static func _plinth() -> Node3D:
	var n := Node3D.new()
	n.name = "plinth"
	var stone := Cute.pbr(Color(0.86, 0.84, 0.8), 0.5)
	Cute._mi(Cute.cyl(0.72, 0.16, 0.78), stone, n, Vector3(0, 0.08, 0))
	Cute._mi(Cute.cyl(0.62, 0.18, 0.64), stone, n, Vector3(0, 0.25, 0))
	return n


const LAMPS := 8

## The crank beside the gate: a wheel that turns with the work, and a lamp for every eighth of it.
static func _wheel_turns(lv: Level, fx: Node3D) -> void:
	var n: Node3D = fx.get_node_or_null("crank")
	if n == null:
		n = _crank()
		n.position = Heist3D.p3(RushHeist.drill_at(lv) + Vector2(Level.TILE * 0.5 + 2.0, Level.TILE * 1.1), 0.0)
		fx.add_child(n)
	var k := clampf(float(lv.rush_drill["t"]) / CRANK, 0.0, 1.0)
	var w: Node3D = n.get_node("wheel")
	w.rotation.x = lerp_angle(w.rotation.x, k * TAU * 5.0, 0.25)
	for i in LAMPS:
		var on_ := k * LAMPS >= i + 1 or open(lv)
		((n.get_node("lamp%d" % i) as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(0.35, 1.0, 0.5) if on_ \
			else Color(1.0, 0.75, 0.25) if i == int(k * LAMPS) and int(Gfx.now() * 2.5) % 2 == 0 else Color(0.2, 0.17, 0.12)


## On the wall, its face to +x.
static func _crank() -> Node3D:
	var n := Node3D.new()
	n.name = "crank"
	var iron := Cute.pbr(Color(0.2, 0.21, 0.25), 0.45, 0.6)
	var brass := Cute.pbr(Color(0.95, 0.68, 0.24), 0.3, 0.75)
	var red := Cute.pbr(Color(0.85, 0.2, 0.16), 0.45, 0.1)
	Cute._mi(Cute.box(Vector3(0.12, 1.25, 0.95)), iron, n, Vector3(0.05, 1.3, 0))
	Cute._mi(Cute.box(Vector3(0.05, 1.33, 1.03)), brass, n, Vector3(0.02, 1.3, 0))
	var w := Node3D.new()
	w.name = "wheel"
	w.position = Vector3(0.24, 1.2, 0)
	n.add_child(w)
	Cute._mi(Cute.torus(0.29, 0.37), red, w, Vector3.ZERO, Vector3.ONE, Vector3(0, 0, PI / 2))
	for a in 3:
		Cute._mi(Cute.box(Vector3(0.045, 0.62, 0.05)), red, w, Vector3.ZERO, Vector3.ONE, Vector3(a * PI / 3.0, 0, 0))
	Cute._mi(Cute.cyl(0.075, 0.3), brass, w, Vector3(-0.06, 0, 0), Vector3.ONE, Vector3(0, 0, PI / 2))
	Cute._mi(Cute.cyl(0.035, 0.16), brass, w, Vector3(0.09, 0.32, 0), Vector3.ONE, Vector3(0, 0, PI / 2))
	for i in LAMPS:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var l := Cute._mi(Cute.sphere(0.035), m, n, Vector3(0.12, 1.82, (i - (LAMPS - 1) / 2.0) * -0.105))
		l.name = "lamp%d" % i
	return n
