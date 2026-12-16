extends RefCounted
## Generator and solver hooks for the cryptex vault, the strongroom floor scale and the mail
## chute (docs/DEVICES.md 8-10, docs/LEVELGEN.md). They live here, not in levelgen.gd, so
## the registry entries point at them as [script path, static method] hooks:
##   place_*(gen: LevelGen, ctx) -> instance Dictionary ({} = can't place it here)
##   solve_*(solver: LevelSolver, dv) -> Array of solver tasks
## Everything they write is levels.gd data; the sim is scripts/devices.gd.


# ---------------------------------------------------------------- cryptex vault

## Cryptex rings on the vault (role "vault"): a ring on a wall of the security office and
## one in the store (and one in the archive at Legend, when there is one). Every ring must
## show its notch at the same moment (they creep back to rest after `back` s), so a body
## per ring: echoes from earlier loops take the others. The notches are seeded; a sight
## glass in the antechamber shows them, readable only up close.
static func place_cryptex_vault(gen, ctx: Dictionary) -> Dictionary:
	var rooms: Array = [gen.office, gen.store]
	if gen.tier >= 3 and not (gen.archive as Dictionary).is_empty():
		rooms.append(gen.archive)
	var spots: Array = []
	for a in rooms:
		var ws: Array = gen.wall_spot(a)
		if ws.is_empty():
			return {}
		spots.append(ws)
	var sight: Array = gen.wall_spot(gen.ante, [gen.vault_door])
	if sight.is_empty():
		return {}
	var c_: int = gen.ch()
	var grp := "vault%d" % c_
	var back: float = [6.0, 5.5, 5.0, 4.5][gen.tier]
	var info: String = gen.lg({"type": "cryptex", "group": grp, "ch": c_, "back": back, "notches": 6})
	# ring k is the k-th in map order (the order Level loads them): sort the spots that way
	spots.sort_custom(func(p, q): return p[0].y < q[0].y or (p[0].y == q[0].y and p[0].x < q[0].x))
	var cells: Array = []
	var fronts: Array = []
	for s in spots:
		gen.put(s[0], info)
		gen.wallish[s[0]] = true
		gen.reserved[s[1]] = true
		gen.protect.append(s[1])
		cells.append(s[0])
		fronts.append(s[1])
	gen.put(sight[0], gen.lg({"type": "cryptex_sight", "group": grp}))
	gen.wallish[sight[0]] = true
	gen.reserved[sight[1]] = true
	gen.put(gen.vault_door, gen.lg({"type": "door", "ch": c_, "latch": true}))
	return {"door": gen.vault_door, "rings": cells, "fronts": fronts, "ch": c_, "group": grp, "back": back,
		"sight": sight[0], "sight_front": sight[1]}


## One body per ring, all turning at one loop time (a sync group like the relay chain), each
## turning until its ring shows this attempt's notch (Devices.plan_for "cryptex").
static func solve_cryptex(solver, dv: Dictionary) -> Array:
	var out: Array = []
	var fronts: Array = dv["fronts"]
	var plan := Devices.plan_for({"kind": "cryptex", "cells": dv["rings"], "ch": int(dv["ch"]),
		"params": {"group": dv["group"], "at": 0.0, "seed": int(solver.def.get("gen", {}).get("seed", 0))}}, null)
	for i in fronts.size():
		out.append({"t": "press", "cell": fronts[i], "zone": int(dv["zone"]), "group": "ring%d" % int(dv["ch"]),
			"offset": 0, "order": i, "ring": dv["rings"][i], "uses": (plan["roles"][i] as Array).size() - 2})
	return out


# ---------------------------------------------------------------- strongroom floor scale

## The strongroom's west strip (two columns, wall to wall, between the vault door and the
## safe) is a floor scale with a limit of one body: the robber walks in fine, but not out
## with the money bag. Throw it out through the vault door, walk out, pick it up.
static func place_scale_floor(gen, _ctx: Dictionary) -> Dictionary:
	var s0 := int(gen.strong["x0"])
	var cells: Array = []
	for x in [s0, s0 + 1]:
		for y in range(int(gen.strong["y0"]), int(gen.strong["y1"]) + 1):
			var c := Vector2i(x, y)
			if gen.at(c) != "." or c == gen.safe_cell:
				return {}
			cells.append(c)
	var from := Vector2i(s0 + 2, gen.vault_door.y)
	if gen.at(from) != "." or from == gen.safe_cell:
		return {}
	var info: String = gen.lg({"type": "scale", "group": "strong", "max": 3, "grace": 0.25})
	for c in cells:
		gen.put(c, info)
		gen.reserved[c] = true
	gen.reserved[from] = true
	return {"plates": cells, "from": from, "dir": [-1, 0]}


## The robber's steps once the bag is in hand: to the throw spot, throw it west out through
## the vault door (Devices.plan_for "scale"), walk out, pick it up wherever it came down.
static func solve_scale(_solver, dv: Dictionary) -> Array:
	var d := Vector2(int(dv["dir"][0]), int(dv["dir"][1]))
	return [{"t": "rob", "step": "plan", "after": true, "order": 40,
		"plan": [{"go": dv["from"]}, {"throw": d}, {"fetch": true}]}]


# ---------------------------------------------------------------- mail chute

## A mail belt from the strongroom (west of the safe) along the spine's bottom row to a tray
## beside the exit: through every wall on the way (slots), under any beams. Drop the bag on
## it and walk out with free hands; or let an echo crack the safe and load it while you wait
## at the tray. The belt is a "devices" spec (its cells may share a cell with a laser).
static func place_mail_chute(gen, _ctx: Dictionary) -> Dictionary:
	var y: int = gen.yc0 + 2
	var x0 := int(gen.strong["x0"]) + 1
	var cells: Array = []
	for x in range(x0, 1, -1):
		var c := Vector2i(x, y)
		var ch: String = gen.at(c)
		if c == gen.safe_cell or ch == "X" or ch == "$":
			return {}
		if ch == "#" and gen.wallish.has(c):
			return {}       # (a wall-mounted prop: never on this row, but don't drill through one)
		cells.append([x, y])
		if ch == ".":
			gen.reserved[c] = true
	if cells.size() < 8:
		return {}
	return {"specs": [{"kind": "belt", "cells": cells, "params": {"speed": 3.5}}],
		"intake": Vector2i(x0, y), "tray": Vector2i(2, y)}


## The robber drops the bag on the intake, walks out with free hands and takes it out of the
## tray by the exit (Devices.plan_for "belt").
static func solve_chute(_solver, dv: Dictionary) -> Array:
	return [{"t": "rob", "step": "plan", "after": true, "order": 50,
		"plan": [{"go": dv["intake"]}, {"use": 1}, {"fetch": dv["tray"]}]}]
