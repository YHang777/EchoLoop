class_name ExtractCheck
extends RefCounted
## Static extraction checks (docs/QA.md "Extraction"): can the crew get the loot out of this
## level at all? Pure reads of a loaded Level, no simulation. LevelGen.deal() rejects any job
## that fails them; tests/extract_test.gd runs them on every hand-made heist and on dealt jobs.
##   - every spawn of the crew reaches the vault (the loot) and an exit, devices solved
##     (doors, locks, lasers count as open: something in the level opens each of them)
##   - every valuable (loot, gold, gem) and an exit lie in one region a carrier can cross
##     (no vents with bulky loot; a throw may cross up to THROW_CELLS of chasm)
##   - every exit is plain floor: no prop, device or mounted part on it; decor is render-only
##     (it sits on wall cells only)
##   - co-op devices have enough hands for the crew (echoes count: crew x loop budget)
##   - the loop and the police clock leave a positive margin over the shortest possible run

const THROW_CELLS := 5        # Level.throw: 6 tiles of flight (the last one must land on floor)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## Loads d for the crew (optionally with modifier bits and forced variants) and checks it.
## Returns {"issues": [String], "margin_loop": s, "margin_police": s, "min_run": s}.
static func check(d: Dictionary, crew: int, mods := 0, level_seed := -1, variants := {}) -> Dictionary:
	var lv := Level.new()
	lv.crew_size = clampi(crew, 1, 4)
	lv.level_seed = level_seed if level_seed >= 0 else int(d.get("gen", {}).get("seed", 0))
	lv.forced_variants = variants
	if mods != 0:
		lv.gear = Gear.new()
		lv.gear.mode_bits = mods
	lv.load_level(d)
	var out := check_level(lv, mods)
	lv.free()
	return out


static func issues(d: Dictionary, crew: int, mods := 0) -> Array:
	return check(d, crew, mods)["issues"]


## Floor a body can stand on (devices solved: doors and locks open, lasers off).
static func walkable(lv: Level, c: Vector2i) -> bool:
	return lv.tile_at(c) == Level.FLOOR and not lv._solid.has(c)


## Region reachable from `from`. vents: take leg-up vents (front -> far side; a body, or a
## light item, never bulky loot). throws: an item may also be thrown over a short chasm.
static func region(lv: Level, from: Array, vents_ok: bool, throws := false) -> Dictionary:
	var seen := {}
	var q: Array = []
	for c in from:
		if walkable(lv, c) and not seen.has(c):
			seen[c] = true
			q.append(c)
	var vents := {}
	if vents_ok:
		for v in lv.vents:
			vents[v["front"]] = v["to"]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		var nexts: Array = []
		for dd in DIRS:
			nexts.append(c + dd)
			if throws:
				# a throw: over chasm cells only, landing on floor
				var k := 1
				while k <= THROW_CELLS and lv.tile_at(c + dd * k) == Level.CHASM:
					k += 1
				if k > 1 and k <= THROW_CELLS + 1:
					nexts.append(c + dd * k)
		if vents.has(c):
			nexts.append(vents[c])
		for n in nexts:
			if not seen.has(n) and walkable(lv, n):
				seen[n] = true
				q.append(n)
	return seen


## Can a body standing in `reg` pick up an item resting at p? (Level._item_near: 44 px, in
## line; the item's own cell, or the next one over when it lies by a wall.)
static func grabbable(lv: Level, reg: Dictionary, p: Vector2) -> bool:
	var c := Level.cell_of(p)
	if reg.has(c):
		return true
	for dd in DIRS + [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var n: Vector2i = c + dd
		if not reg.has(n):
			continue
		var lo := Vector2(n) * Level.TILE + Vector2(Actor.HALF, Actor.HALF)
		var q := p.clamp(lo, lo + Vector2(Level.TILE - 2 * Actor.HALF, Level.TILE - 2 * Actor.HALF))
		if q.distance_to(p) < 43.0 and lv._reach(q, p):
			return true
	return false


static func _dist(lv: Level, from: Vector2i, to: Array, bulky: bool) -> int:
	var dist := {from: 0}
	var q: Array = [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c in to:
			return int(dist[c])
		for dd in DIRS:
			var n: Vector2i = c + dd
			if not dist.has(n) and walkable(lv, n):
				dist[n] = int(dist[c]) + 1
				q.append(n)
		if not bulky:
			for v in lv.vents:
				if v["front"] == c and not dist.has(v["to"]):
					dist[v["to"]] = int(dist[c]) + 2
					q.append(v["to"])
	return -1


static func check_level(lv: Level, mods := 0) -> Dictionary:
	var out: Array = []
	var crew := lv.crew_size
	var exits: Array = lv.exit_cells
	if exits.is_empty():
		out.append("no exit")
		return {"issues": out}
	# exits: plain floor, nothing standing on them
	var dev_cells := {}
	for c in lv.dev.cells():
		dev_cells[c] = true
	var reachable_exit := false
	for e in exits:
		if lv.tile_at(e) != Level.FLOOR or lv._solid.has(e) or lv.mounted.has(e) or dev_cells.has(e) or lv._crate_cells.has(e):
			out.append("exit %s blocked" % e)
	for dc in lv.def.get("decor", []):
		var c := Vector2i(int(dc[0]), int(dc[1]))
		if c in exits or lv.tile_at(c) == Level.FLOOR and not lv._solid.has(c) and not lv.mounted.has(c):
			out.append("decor %s on a walkable cell" % c)
	# spawns -> vault and exit
	var seats := ["A", "B", "C", "D"].slice(0, crew)
	var loot_cells: Array = []
	for it in lv.items:
		if it["kind"] == "loot":
			loot_cells.append(Level.cell_of(it["start"]))
	if loot_cells.is_empty():
		out.append("no loot")
	for s in seats:
		var sc := Level.cell_of(lv.spawns.get(s, Vector2.ZERO))
		var reg := region(lv, [sc], true)
		if not reg.has(sc):
			out.append("spawn %s %s not on floor" % [s, sc])
			continue
		var ex_ok := false
		for e in exits:
			ex_ok = ex_ok or reg.has(e)
		reachable_exit = reachable_exit or ex_ok
		if not ex_ok:
			out.append("spawn %s: no exit reachable" % s)
		for lc in loot_cells:
			if not grabbable(lv, reg, Level.center(lc)):
				out.append("spawn %s: vault %s unreachable" % [s, lc])
	# every valuable can be carried to an exit
	for it in lv.items:
		if not it["kind"] in ["loot", "gold", "gem"]:
			continue
		if not carry_ok(lv, it["kind"], it["start"]):
			out.append("%s at %s can't reach an exit" % [it["kind"], Level.cell_of(it["start"])])
	# hands for co-op devices (live + echoes)
	var max_loops := mini(int(lv.def.get("max_loops", 1)), 1 + 12 / crew)
	if mods & Modes.M_TIGHT:
		max_loops = mini(max_loops, int(lv.def.get("par_solo" if crew == 1 else "par", max_loops)))
	var bodies := crew * max_loops
	for wh in lv.wheels:
		if int(wh["need"]) > (wh["spokes"] as Array).size() or int(wh["need"]) > bodies:
			out.append("wheel needs %d hands (%d spokes, %d bodies)" % [wh["need"], (wh["spokes"] as Array).size(), bodies])
	if (not lv.dualkeys.is_empty() or not lv.dev.twins.is_empty()) and bodies < 2:
		out.append("dual key / twin scanner with one body")
	if lv.def.has("gen"):
		var s := LevelSolver.new()
		s.def = lv.def
		s.crew = crew
		var plan := s._assign(s._tasks())
		if (plan["loops"] as Array).size() > max_loops:
			out.append("plan needs %d loops, budget %d" % [(plan["loops"] as Array).size(), max_loops])
	# clocks: the shortest possible run (sprint in, carry out) must fit
	var loop_s := float(lv.def.get("loop_seconds", 0))
	var police_s := lv.police_seconds()
	var res := {"issues": out, "margin_loop": 0.0, "margin_police": 0.0, "min_run": 0.0}
	if loop_s <= 0.0 or police_s <= 0.0:
		out.append("clock not positive (loop %.1f, police %.1f)" % [loop_s, police_s])
		return res
	if not loot_cells.is_empty():
		var sc := Level.cell_of(lv.spawns.get("A", Vector2.ZERO))
		var d_in := _dist(lv, sc, [loot_cells[0]], false)
		var d_out := _dist(lv, loot_cells[0], exits, true)
		if d_in >= 0 and d_out >= 0:
			var w := float(Level.ITEMS["loot"]["weight"])
			if mods & Modes.M_GREEDY:
				w = maxf(1.0 - (1.0 - w) * Modes.GREEDY_WEIGHT, 0.3)
			var t_in := d_in * Level.TILE / (Actor.RUN * 60.0)
			var t_out := d_out * Level.TILE / (Actor.RUN * w * 60.0)
			res["min_run"] = t_in + t_out
			res["margin_loop"] = loop_s - t_in - t_out
			res["margin_police"] = police_s - t_out
			if float(res["margin_loop"]) <= 0.0:
				out.append("loop %.0f s < shortest run %.1f s" % [loop_s, t_in + t_out])
			if float(res["margin_police"]) <= 0.0:
				out.append("police %.1f s < shortest carry out %.1f s" % [police_s, t_out])
		elif d_out < 0 and loot_cells.size() > 0:
			pass    # (reported above)
	return res


## Can an item of `kind` resting at p be picked up and carried (or thrown) to an exit?
static func carry_ok(lv: Level, kind: String, p: Vector2) -> bool:
	var c := Level.cell_of(p)
	var from: Array = []
	for dd in [Vector2i.ZERO] + DIRS + [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var n: Vector2i = c + dd
		if walkable(lv, n) and grabbable(lv, {n: true}, p):
			from.append(n)
	var reg := region(lv, from, kind in Level.LIGHT_ITEMS, true)
	for e in lv.exit_cells:
		if reg.has(e):
			return true
	return false
