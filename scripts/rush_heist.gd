class_name RushHeist
extends RefCounted
## A heist without loops (docs/TAKE_IT_BACK.md, step 3): the Rush's rules (the rewind, the cell, the
## rising alarm, guard players) in a building twice the size, without powers and without plates.
## Three keys lie in open rooms, somewhere else every time, and open any of three locked rooms. The vault
## takes a drill: set it up, keep it running, and keep the guards off it, because they hear it.
## It is over when the loot goal is in the van, or when everybody is in the cell at once.
## Simulation rules (deterministic); the looks are at the bottom.

const SET_UP := 60             # ticks of holding Use to set the drill up, or to get it going again
const DRILL := [1200, 1500, 1800]      # ticks of drilling, for one, two, three or more thieves
const NOISE := 660             # ticks between two times a guard comes to look
const NEAR := 1.9 * 32.0
const KEYS := 3
const BIN_R := 13.5            # px: this close to its middle you would stand in the bin
const BIN_NEAR := 1.5 * 32.0
const BAG := 2000              # $ in each of the vault's money bags
const DARK := 1080             # ticks the lights stay out once the big loot is free (18 s)
const DIM := 0.45              # how far guards see in the dark
const JAMS := 1                # times the drill gets stuck on the way

const BANK := {
	"name": "First National",
	"about": "The vault holds the big money: bags of $2,000. You carry the drill. It takes up to 30 s, and guards hear it. Keys from the open rooms open the locked ones.",
	"opens": {1: "the vault"}, "goals": [6000, 10000, 13000, 15000],
	"rush": true, "heist": true, "target": 6000, "goal": "Carry $6,000 to the van",
	"hint": "Look around first. Nobody is counting the minutes.",
	"loop_seconds": 7200, "max_loops": 1, "par": 1, "par_solo": 1, "theme": "bank", "jail": [14, 13], "hold": 480, "heat": 20, "tries": 5, "cell": 120, "head_start": 900, "pocket": 6, "stun": 480,
	"pvp_goals": [3000, 4000, 5500, 7000],
	"vault": [32, 13], "vault_room": [33, 11, 10, 5], "fuse": [40, 23], "drill": [32, 13],
	"bins": [[1, 8], [1, 18], [9, 6], [19, 1], [21, 6], [20, 9], [31, 10], [31, 16], [20, 17], [9, 20], [19, 20], [42, 20], [42, 9]],
	"hides": [[2, 2], [18, 2], [28, 5], [18, 12], [2, 22], [18, 22], [41, 22]],
	"map": [
		"############################################",
		"#.......J.#.........#.J.....J.#..........$.#",
		"#....G....#....G....#.........#.J.G...$....#",
		"#...................#.........#......#..#..#",
		"#...##....#..###.........G....#......#.....#",
		"#.J.......#.J.....J.#.##......#......#...G.#",
		"#.........#.........#.........#............#",
		"####..########..########..##########L#######",
		"#...................J......................#",
		"#..........................................#",
		"#....####.#####..#######L#####..############",
		"X..1......##........#........#..#...G.J..G$#",
		"X..2......##.J..#...#.G....J.#..#.J.....$..#",
		"X..3...#..##....#...#...###..#..v..$.G.G..$#",
		"X..4......##....#...#.J..G.J.#..#.J.....$..#",
		"#.........##......J.#........#..#...G.J..G.#",
		"#....####.#####..#############..############",
		"#.....................................J....#",
		"#..........................................#",
		"####..########..#########L#########..#######",
		"#.J.......#.J.......#.......J.#..........J.#",
		"#.........#.........#...#.....#..$..###....#",
		"#...##.......##.G...#.G..$..G.#.......G....#",
		"#.......J.#.........#.........#.J..........#",
		"############################################"],
	"legend": {"v": {"type": "door", "ch": 1}},
	"weak": [],
	"guards": [
		{"path": [[12, 8], [41, 8]], "speed": 1.7, "range": 5.5, "fov": 90, "offset": 10},
		{"path": [[41, 18], [8, 18]], "speed": 1.7, "range": 5.5, "fov": 90},
		{"path": [[30, 9], [30, 17]], "speed": 1.4, "range": 5.0, "fov": 90},
		{"path": [[22, 3], [28, 3]], "speed": 1.3, "range": 5.0, "fov": 90},
		{"path": [[31, 17], [41, 17]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 3},
		{"path": [[11, 9], [28, 9]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 5}],
	"cameras": [],
}


static func on(lv: Level) -> bool:
	return lv != null and lv.def.get("heist", false)


## The keys, in other rooms every time (the seed says where).
static func deal(d: Dictionary, sd: int, crew: int) -> void:
	if crew < 3:      # (one or two: a guard fewer)
		d["guards"].remove_at(3)
	var at: Array = (d["hides"] as Array).duplicate()
	at.sort_custom(func(a, b): return Level.h3(sd, "key%d" % (a[0] * 100 + a[1]), 3) < Level.h3(sd, "key%d" % (b[0] * 100 + b[1]), 3))
	for c in at.slice(0, KEYS):
		var row: String = d["map"][c[1]]
		d["map"][c[1]] = row.substr(0, c[0]) + "K" + row.substr(c[0] + 1)


static func reset(lv: Level) -> void:
	if on(lv):
		for it in lv.items:
			if it["kind"] == "loot" and in_vault(lv, Level.cell_of(it["start"])):
				it["worth"] = BAG
				it["locked"] = false      # (the door was the work)
	for b in (lv.def.get("bins", []) if on(lv) else []):
		lv.bin_cells[Vector2i(b[0], b[1])] = true
	lv.rush_drill = {"t": 0, "on": false, "set": 0, "jams": 0, "jam": false} if on(lv) else {}
	RushStatue.reset(lv)


# --- the bins: a raccoon fits into every one of them

static func bin_at(lv: Level, i: int) -> Vector2:
	return Level.center(Vector2i(lv.def["bins"][i][0], lv.def["bins"][i][1]))


## Nobody stands in a bin: players are pushed beside it (also whoever just climbed out, or was pulled out).
static func push_out(lv: Level, actors: Array) -> void:
	for a in actors:
		if a.bin >= 0 or a.jailed or a.climb > 0 or not lv.bin_cells.has(Level.cell_of(a.position)):
			continue
		var c := Level.cell_of(a.position)
		var r: Vector2 = a.position - Level.center(c)
		if r.length() >= BIN_R:
			continue
		if r.length() < 2.0:      # (right in it: to the open side)
			r = Vector2.ZERO
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not lv.blocks_box(Level.center(c + d)):
					r += Vector2(d)
			if r.length() < 0.5:
				r = a.facing
		var to: Vector2 = Level.center(c) + r.normalized() * BIN_R - a.position
		a._move_axis(Vector2(to.x, 0), false)
		a._move_axis(Vector2(0, to.y), false)


## A computer guard's step from `at`: round a bin, not through it (unless he is on his way into that very spot).
static func round_bin(lv: Level, at: Vector2, d: Vector2, goal: Vector2) -> Vector2:
	var n := at + d
	var c := Level.cell_of(n)
	if not lv.bin_cells.has(c) or goal.distance_to(Level.center(c)) < BIN_R + 7.0:
		return n
	var b := Level.center(c)
	if n.distance_to(b) >= BIN_R or at.distance_to(b) < BIN_R - 2.0:
		return n
	var r := (at - b).normalized()
	var t := Vector2(-r.y, r.x)
	if t.dot(d) < 0.0:
		t = -t
	return b + (r * BIN_R + t * d.length()).normalized() * BIN_R


static func bin_near(lv: Level, a: Actor) -> int:
	var best := -1
	var d := BIN_NEAR
	for i in (lv.def.get("bins", []) as Array).size():
		var k := a.position.distance_to(bin_at(lv, i))
		if k < d and lv._reach(a.position, bin_at(lv, i)):
			d = k
			best = i
	return best


## Use at a bin: a thief with free hands climbs in (and out again), a guard looks inside.
static func use_bin(lv: Level, a: Actor) -> String:
	if a.bin >= 0:
		a.bin = -1
		lv.sounds.append(["clunk", a.position])
		return "bin"
	if RushStatue.near(lv, a):
		return "hold"      # (at the statue, Use is for the statue)
	var i := bin_near(lv, a)
	if i < 0 or a.held != null or a.jailed or a.down > 0 or a.grab_t > 0 or a.ice > 0:
		return ""
	var inside: Array = lv._actors.filter(func(o): return o.bin == i)
	if a.cop:
		lv.sounds.append(["rattle", bin_at(lv, i)])
		if inside.is_empty():
			lv.events.append("%s looked into an empty bin" % a.tag)
			return "bin"
		var t: Actor = inside[0]
		t.bin = -1
		if t.safe > 0 or RushPvp.overstayed(a):
			return "bin"
		t.grab_t = Rush.GRAB
		t.grab_by = -1
		t.grab_cop = lv._actors.find(a)
		a.ice = RushPvp.HOLD
		lv.events.append("%s found %s in a bin!" % [a.tag, t.tag])
		lv.sounds.append(["crew_eep", t.position])
		return "bin"
	if not inside.is_empty() or lv._item_near(a) != null:
		return ""
	a.bin = i
	a.position = bin_at(lv, i)
	a.prev_position = a.position
	a.vel = Vector2.ZERO
	a.walking = false
	a.sprinting = false
	a.drill_t = 0
	var me: int = lv._actors.find(a)      # (a guard on your heels saw where you went)
	a.bin_seen = lv.guards.any(func(g): return int(g["hunt"]) == me and int(g["sleep_t"]) == 0 and lv._clear_line(g["pos"], a.position))
	lv.sounds.append(["clunk", a.position])
	return "bin"


static func in_vault(lv: Level, c: Vector2i) -> bool:
	if RushStatue.on(lv):
		return false      # (no bags: the statue is the big one)
	var r: Array = lv.def["vault_room"]
	return Rect2i(r[0], r[1], r[2], r[3]).has_point(c)


static func drill_at(lv: Level) -> Vector2:
	return Level.center(Vector2i(lv.def["drill"][0], lv.def["drill"][1]))


static func vault_open(lv: Level) -> bool:
	return lv.latched.has(1)


## May `a` work on the drill from where they stand? (From outside: nobody is in the vault before it opens.)
static func at_drill(lv: Level, a: Actor) -> bool:
	return not a.jailed and a.down == 0 and a.ice == 0 and a.grab_t == 0 and a.position.distance_to(drill_at(lv)) < NEAR


static func _thieves(lv: Level) -> int:
	return lv._actors.filter(func(a): return not a.cop).size()


static func drill_time(lv: Level) -> int:
	return DRILL[clampi(_thieves(lv), 1, 3) - 1]


## The moment the big loot is free: the lights go out, guards see less than half as far, and everyone who
## isn't after somebody runs to the fuse box at the far end of the building. Now or never.
static func lights_out(lv: Level) -> void:
	lv.rush_dark = DARK
	lv.events.append("The lights are out! Now run")
	lv.sounds.append(["windup", drill_at(lv)])
	var at := Level.center(Vector2i(lv.def["fuse"][0], lv.def["fuse"][1]))
	for g in lv.guards:
		if int(g["sleep_t"]) > 0 or int(g["hunt"]) >= 0:
			continue
		if g["state"] == Level.G_PATROL:
			g["home"] = g["pos"]
		g["lure"] = DARK
		g["target"] = at
		g["state"] = Level.G_INVESTIGATE


static func step(lv: Level, actors: Array) -> void:
	if on(lv) and lv.rush_dark > 0:
		lv.rush_dark -= 1
		if lv.rush_dark == 0:
			lv.events.append("The lights are back on")
			lv.sounds.append(["clunk", drill_at(lv)])
	if RushStatue.on(lv):
		RushStatue.step(lv, actors)
		return
	if not on(lv) or vault_open(lv):
		return
	var q: Dictionary = lv.rush_drill
	var at := drill_at(lv)
	if q["on"]:
		q["t"] += 1
		if int(q["t"]) % 40 == 0:
			lv.sounds.append(["rattle", at])
		if int(q["t"]) >= drill_time(lv):
			q["on"] = false
			lv.latched[1] = true
			lv.events.append("The vault is open!")
			lv.sounds.append(["clunk", at])
			Rush.alarm(lv, at)
			lights_out(lv)
			return
		if int(q["t"]) % NOISE == 0:
			_call_guard(lv, at)
		if int(q["t"]) >= drill_time(lv) * (int(q["jams"]) + 1) / (JAMS + 1) and int(q["jams"]) < JAMS and _thieves(lv) > 1:      # (alone it just runs)
			q["jams"] += 1
			q["jam"] = true
			q["on"] = false
			lv.events.append("The drill is stuck")
			lv.sounds.append(["clunk", at])
			return
		for a in actors:      # a guard player at the drill holds Use, a computer guard only has to get there
			if a.cop and a.use_held and at_drill(lv, a):
				_stop(lv, a.tag)
				return
		for g in lv.guards:
			if int(g["sleep_t"]) == 0 and (g["pos"] as Vector2).distance_to(at) < 1.6 * Level.TILE and int(g["hunt"]) < 0:
				g["lure"] = 0
				_stop(lv, "The guard")
				return
		return
	if actors.any(func(a): return not a.cop and a.use_held and a.held == null and at_drill(lv, a)):
		q["set"] += 1
		if int(q["set"]) >= SET_UP:
			lv.events.append("The drill is running" if int(q["t"]) == 0 else "The drill is running again")
			lv.sounds.append(["windup", at])
			q["on"] = true
			q["set"] = 0
			q["jam"] = false
	else:
		q["set"] = maxi(0, int(q["set"]) - 1)


static func _stop(lv: Level, who: String) -> void:
	lv.rush_drill["on"] = false
	lv.rush_drill["set"] = 0
	lv.events.append("%s switched the drill off" % who)
	lv.sounds.append(["unlock", drill_at(lv)])


## The nearest guard with nothing better to do comes to see what the noise is.
static func _call_guard(lv: Level, at: Vector2) -> void:
	var best = null
	var d := INF
	for g in lv.guards:
		if int(g["sleep_t"]) == 0 and int(g["hunt"]) < 0 and int(g.get("lure", 0)) == 0 and (g["pos"] as Vector2).distance_to(at) < d:
			d = (g["pos"] as Vector2).distance_to(at)
			best = g
	if best == null:
		return
	if best["state"] == Level.G_PATROL:
		best["home"] = best["pos"]
	best["lure"] = 900
	best["target"] = at - Vector2(Level.TILE, 0)
	best["state"] = Level.G_INVESTIGATE
	lv.sounds.append(["huh", best["pos"]])


static func hash_into(lv: Level, parts: Array) -> void:
	RushStatue.hash_into(lv, parts)
	for a in lv._actors:
		parts.append(a.bin * 3 + int(a.bin_seen))
	if not lv.rush_drill.is_empty():
		parts.append(int(lv.rush_drill["t"]) * 3 + int(lv.rush_drill["set"]) * 5 + int(lv.rush_drill["on"]) * 7 + int(lv.rush_drill["jams"]) * 11)


# ---------------------------------------------------------------- looks

## The line under the goal: what the vault needs. "" when there is nothing to say.
static func note(lv: Level) -> String:
	if RushStatue.on(lv):
		return RushStatue.note(lv)
	if not on(lv) or vault_open(lv):
		return ""
	var q: Dictionary = lv.rush_drill
	var k := int(100.0 * int(q["t"]) / drill_time(lv))
	if q["on"]:
		return "Drilling the vault: %d%%" % k
	if q["jam"]:
		return "The drill is stuck at %d%%" % k
	return "The drill is off at %d%%" % k if int(q["t"]) > 0 else ""


## At a door that is still shut: [title, line], or [] (guards know, and the drill speaks for itself).
static func door_card(lv: Level, me: Actor, vault: bool) -> Array:
	if me.cop or not prompt(lv, me).is_empty():
		return []
	if vault:
		if RushStatue.on(lv):
			return ["The great hall", "Hands full: put that down to crank the gate up"] if me.held != null else []
		return [] if lv.rush_drill["on"] else ["The vault", "You carry the drill: step up and hold " + GameSettings.inst().hint("p1_use")]
	if me.held != null and me.held["kind"] == "key":
		return []
	return ["Locked room", "Any key opens it. They lie in the open rooms"]


## The prompt at the drill: [text, how far], or [].
static func prompt(lv: Level, me: Actor) -> Array:
	if RushStatue.on(lv):
		return RushStatue.prompt(lv, me)
	if not on(lv) or vault_open(lv) or not at_drill(lv, me):
		return []
	var q: Dictionary = lv.rush_drill
	if me.cop:
		return ["Switch the drill off", 0.0] if q["on"] else []
	if q["on"]:
		return []
	if me.held != null:
		return []      # (note() says it)
	return ["Set up the drill (hold)" if int(q["t"]) == 0 else "Get the drill going (hold)", float(q["set"]) / SET_UP]


static func world(ui, fx: Node3D) -> void:
	var lv: Level = ui.game.level
	if not on(lv):
		return
	_bins(ui, lv, fx)
	if RushStatue.on(lv):
		RushStatue.world(ui, lv, fx)
		return
	var n: Node3D = fx.get_node_or_null("drill")
	if n == null:
		n = _model()
		fx.add_child(n)
	var q: Dictionary = lv.rush_drill
	n.visible = not vault_open(lv) and (q["on"] or int(q["t"]) > 0 or int(q["set"]) > 0)
	if not n.visible:
		return
	var shake := Vector3(0, sin(Gfx.now() * 47.0), cos(Gfx.now() * 39.0)) * 0.008 if q["on"] and not Gfx.calm_fx else Vector3.ZERO
	n.position = Heist3D.p3(drill_at(lv) - Vector2(Level.TILE * 0.62, 0), 0.0) + shake
	n.get_node("bit").rotation.x = Gfx.now() * 30.0 if q["on"] else 0.0
	var lamp: MeshInstance3D = n.get_node("lamp")
	(lamp.material_override as StandardMaterial3D).albedo_color = Color(0.3, 1.0, 0.45) if q["on"] else Color(1.0, 0.25, 0.15) if int(Gfx.now() * 2.0) % 2 == 0 else Color(0.35, 0.08, 0.06)
	(n.get_node("bar") as Node3D).scale.z = maxf(0.02, float(q["t"]) / drill_time(lv))


static func _bins(ui, lv: Level, fx: Node3D) -> void:
	var me: Actor = ui.game.local_view().actor
	var all: Node3D = fx.get_node_or_null("bins")
	if all == null:
		all = Node3D.new()
		all.name = "bins"
		fx.add_child(all)
		for i in (lv.def.get("bins", []) as Array).size():
			all.add_child(_bin(i))
			(all.get_child(i) as Node3D).position = Heist3D.p3(bin_at(lv, i), 0.0)
			(all.get_child(i) as Node3D).rotation.y = i * 1.9
	for i in all.get_child_count():
		var full: bool = lv._actors.any(func(a): return a.bin == i)
		var b: Node3D = all.get_child(i)
		if bool(b.get_meta("full", false)) != full:
			b.set_meta("full", full)
			b.set_meta("at", Gfx.now())
		var k := clampf(1.0 - (Gfx.now() - float(b.get_meta("at", -9.0))) / 0.5, 0.0, 1.0)      # (the lid flaps when somebody climbs in or out)
		var lid: Node3D = b.get_node("lid")
		lid.rotation.x = sin(k * PI) * 0.9 + (0.12 if full else 0.0)
		b.visible = ui.game.third_person or me == null or me.bin != i      # (from inside you look out under the lid)
		b.scale = Vector3(1.0 + 0.08 * sin(k * 12.0) * k, 1.0 - 0.1 * sin(k * 12.0) * k, 1.0 + 0.08 * sin(k * 12.0) * k)
		var tail: Node3D = b.get_node("tail")
		tail.visible = full
		if full:      # (the tail never quite fits: a guard with good eyes finds you)
			tail.rotation.z = -0.9 + sin(Gfx.now() * 2.3 + i) * 0.12


static func _bin(i: int) -> Node3D:
	var n := Node3D.new()
	var tin := Cute.pbr(Color(0.44, 0.5, 0.5), 0.45, 0.55)
	var dark := Cute.pbr(Color(0.24, 0.28, 0.29), 0.5, 0.5)
	Cute._mi(Cute.cyl(0.44, 0.92, 0.36), tin, n, Vector3(0, 0.46, 0))
	for y in [0.14, 0.5, 0.84]:
		Cute._mi(Cute.cyl(0.455 - (0.84 - y) * 0.09, 0.035), dark, n, Vector3(0, y, 0))
	for s in [-1.0, 1.0]:
		Cute._mi(Cute.box(Vector3(0.05, 0.05, 0.2)), dark, n, Vector3(0.46 * s, 0.68, 0))
	var lid := Node3D.new()
	lid.name = "lid"
	lid.position = Vector3(0, 0.93, 0.44)
	n.add_child(lid)
	Cute._mi(Cute.cyl(0.4, 0.07, 0.48), tin, lid, Vector3(0, 0.03, -0.44))
	Cute._mi(Cute.cyl(0.2, 0.05, 0.36), tin, lid, Vector3(0, 0.08, -0.44))
	Cute._mi(Cute.box(Vector3(0.2, 0.05, 0.05)), dark, lid, Vector3(0, 0.14, -0.44))
	var tail := Node3D.new()
	tail.name = "tail"
	tail.position = Vector3(0.36, 0.9, 0)
	n.add_child(tail)
	for k in 6:      # (rings, thinner to the end)
		Cute._mi(Cute.csphere(0.1 - absf(k - 2.0) * 0.012), Cute.pbr(Color(0.66, 0.63, 0.62) if k % 2 == 0 else Color(0.16, 0.14, 0.15), 0.9, 0.0), tail, Vector3(0.02 * k * k * 0.2, 0.09 * k, 0), Vector3(1, 0.8, 1))
	return n


## On a tripod, pointing at the vault door (+x).
static func _model() -> Node3D:
	var n := Node3D.new()
	n.name = "drill"
	var body := Cute.pbr(Color(0.95, 0.68, 0.14), 0.4, 0.2)
	var steel := Cute.pbr(Color(0.6, 0.63, 0.68), 0.3, 0.8)
	var dark := Cute.pbr(Color(0.12, 0.12, 0.15), 0.6, 0.2)
	Cute._mi(Cute.box(Vector3(0.5, 0.3, 0.3)), body, n, Vector3(-0.1, 1.0, 0))
	Cute._mi(Cute.box(Vector3(0.16, 0.36, 0.34)), dark, n, Vector3(-0.3, 1.0, 0))
	for a in [0.5, PI - 0.5, -PI / 2.0]:
		var leg := Cute._mi(Cute.cyl(0.025, 1.0), steel, n, Vector3(cos(a) * 0.2 - 0.1, 0.45, sin(a) * 0.2))
		leg.rotation = Vector3(sin(a) * -0.35, 0, cos(a) * 0.35)
	var bit := Node3D.new()
	bit.name = "bit"
	bit.position = Vector3(0.15, 1.0, 0)
	n.add_child(bit)
	var rod := Cute._mi(Cute.cyl(0.035, 0.6), steel, bit, Vector3(0.3, 0, 0))
	rod.rotation.z = PI / 2.0
	for i in 4:      # (a thread, so you can see it turn)
		Cute._mi(Cute.box(Vector3(0.05, 0.1, 0.02)), steel, bit, Vector3(0.12 + i * 0.13, 0, 0), Vector3.ONE, Vector3(i * 0.9, 0, 0))
	for w in [["lamp", Vector3(0.07, 0.07, 0.07), Vector3(-0.3, 1.24, 0), Color(1, 0.3, 0.2)], ["bar", Vector3(0.02, 0.05, 0.28), Vector3(-0.39, 1.08, 0), Color(0.4, 1.0, 0.5)]]:
		var m := Cute._mi(Cute.box(w[1]), StandardMaterial3D.new(), n, w[2])
		m.name = w[0]
		(m.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(m.material_override as StandardMaterial3D).albedo_color = w[3]
	return n
