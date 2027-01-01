class_name GuardSmarts
extends RefCounted
## Sharper guards (docs/GADGETS.md "Sharper guards"): three reactions to what the crew does
## DURING a loop. Every loop still starts with the same patrols (Level.reset puts every
## guard back on his timetable), so echoes keep working; only what happens this loop can
## pull a guard off it. On from PRO up in dealt jobs (Level.sharp; a level may set "sharp").
## Casing, the training heists and the web demo keep the plain guards.
##
##   Notice evidence  a smart guard (not a lamp drone or the guard pup) who sees, inside his
##                    own cone and range, a door left open that was shut at the start of the
##                    loop (a key door, a solved keypad, a lever door: not one somebody is
##                    holding open on a plate), an empty display or safe, or a darted or gooed
##                    colleague stops ("Huh?" and a line), walks over, looks round and the
##                    alert goes up a step (suspicion fills 20 % faster per step, max 3). A
##                    Radio Chief radios it in: two steps, and his crew comes to look too.
##                    Each piece of evidence is noticed once a loop and gets a mark. Shut doors
##                    behind you ([use] by an open key / keypad / lever door) and nothing shows.
##   Search as a team a guard who cuffs someone, or goes to look where he nearly saw someone,
##                    shouts: up to two smart guards within 8 tiles who can hear join in. One
##                    holds the nearest doorway or exit by the spot for 6 s, the other sweeps
##                    the rooms round it (a BFS route over two far points), then they go back.
##                    Picks are by distance, then guard order: the same on every PC.
##   Guard the cuffed co-op: the guard who cuffs a crewmate stays within 2 tiles of them for
##                    5 of the 7 s, facing them and scanning to both sides. Anything that
##                    would distract him works: a lure or a thrown item (even a plain guard
##                    on watch goes to look), a dart, goo on the way, smoke, an echo's noise.
##
## Everything here is a pure function of sim state and ticks (DMath only): hashed, replayed.

const G_HOLD := 7                 # team search: holding a doorway / exit near the spot
const G_SWEEP := 8                # team search: sweeping the rooms round the spot
const G_WARD := 9                 # standing over a cuffed crewmate
const ALERT_MAX := 3
const ALERT_K := 0.2              # suspicion fill per alert step
const SEE_EVERY := 3              # evidence is looked for every 3rd tick (guard-staggered)
const HUH_TICKS := 54             # the "Huh?" beat before walking over (0.9 s)
const TEAM_HEAR := 8.0 * 32.0     # who hears the shout
const TEAM_COOL := 600            # a guard shouts for help at most every 10 s
const TEAM_MAX := 2
const HOLD_TICKS := 360           # 6 s at the doorway
const HOLD_DEPTH := 10            # doorways / exits this many cells round the spot
const HOLD_ROUTE := 30
const SWEEP_DEPTH := 7
const SWEEP_PAUSE := 45           # a look round at every sweep point
const SWEEP_POINTS := 2
const WARD_TICKS := 300           # 5 s of the 7 s rescue window
const WARD_R := 2.0 * 32.0
const WARD_ROUTE := 12
const LOOT_KINDS := ["loot", "gold", "gem"]


static var force_sharp := -1      # tests: 0 / 1 overrides sharp_for
static var tally := {}            # tests / tuning: "evidence", "team", "ward" -> count (not sim state)


static func _count(k: String) -> void:
	tally[k] = int(tally.get(k, 0)) + 1


## Dealt jobs from PRO up (or a level's own "sharp").
static func sharp_for(d: Dictionary) -> bool:
	if force_sharp >= 0:
		return force_sharp == 1
	if d.has("sharp"):
		return bool(d["sharp"])
	var gen: Dictionary = d.get("gen", {})
	return not gen.is_empty() and int(gen.get("tier", 0)) >= 1


## Guards who notice evidence and join a search: smart ones, not drones or the pup.
static func sharp_type(g: Dictionary) -> bool:
	var t := GuardTypes.type_of(g)
	return bool(g["smart"]) and t != "drone" and t != "pup"


static func reset_guard(g: Dictionary) -> void:
	g["ev"] = ""
	g["say"] = ""
	g["ward"] = -1
	g["team_t"] = 0
	g["sweep_pts"] = []
	g["si"] = 0
	g["face0"] = 0.0


static func reset(lv: Level) -> void:
	lv.alert_lvl = 0
	lv.evidence_seen.clear()
	lv.marks.clear()
	lv._ev_at = -1
	for dr in lv.doors:
		dr["shut"] = false
	for lk in lv.locks:
		lk["used"] = false


## After reset's first world update: which doors are shut at the start of the loop.
static func note_start(lv: Level) -> void:
	for dr in lv.doors:
		dr["open0"] = bool(dr["open"])


## Suspicion fill multiplier from the alert level (guards only).
static func sus_k(lv: Level) -> float:
	return 1.0 + ALERT_K * lv.alert_lvl


# ---------------------------------------------------------------- doors you can shut

## A door that stays open with nobody on it: every channel latched (a keypad, the vault
## wheel, dual keys) or held by a lever left ON. Not plate doors, wedges or doors open at
## the loop start (inverted ones).
static func persist_open(lv: Level, dr: Dictionary) -> bool:
	if not dr["open"] or dr["invert"] or dr.get("wedged", false):
		return false
	for c in dr["chs"]:
		if lv.latched.has(c):
			continue
		var lever := false
		for l in lv.levers:
			if int(l["ch"]) == int(c) and l["on"] and not l["spring"]:
				lever = true
				break
		if not lever:
			return false
	return true


## The door (or unlocked key door) `a` could pull shut or push open with [use]: within 1.25
## tiles, facing it, not standing in it. {} if none. {"d": door or lock, "lock": bool, "open": bool}
static func door_near(lv: Level, a: Actor) -> Dictionary:
	if lv.rush:
		return {}      # (the Rush: smashed doors stay open, the others have their plates)
	var best := {}
	var bd := 1.25 * Level.TILE
	for dr in lv.doors:
		var shut: bool = dr.get("shut", false)
		if not shut and not persist_open(lv, dr):
			continue
		var d := _door_reach(lv, a, dr["cell"])
		if d < bd:
			bd = d
			best = {"d": dr, "lock": false, "open": not shut}
	for lk in lv.locks:
		if not lk.get("used", false):
			continue
		var d := _door_reach(lv, a, lk["cell"])
		if d < bd:
			bd = d
			best = {"d": lk, "lock": true, "open": bool(lk["open"])}
	return best


static func _door_reach(lv: Level, a: Actor, c: Vector2i) -> float:
	if a.overlaps_cell(c):
		return INF
	var to: Vector2 = Level.center(c) - a.position
	var d := to.length()
	if d < 1.0 or to.normalized().dot(a.facing) < 0.5:
		return INF
	return d


## [use] on a door from door_near: shut it, or push it back open.
static func toggle_door(lv: Level, a: Actor, dn: Dictionary) -> String:
	var dr: Dictionary = dn["d"]
	var c: Vector2i = dr["cell"]
	if dn["lock"]:
		dr["open"] = not bool(dr["open"])
	else:
		dr["shut"] = bool(dn["open"])
	lv.sounds.append(["door", Level.center(c)])
	lv.events.append("%s %s the door" % [a.tag, "closed" if dn["open"] else "opened"])
	return "close door" if dn["open"] else "open door"


# ---------------------------------------------------------------- notice evidence

## This tick's evidence: [key, point, kind, the guard it is (-1: not a guard)].
static func _evidence(lv: Level) -> Array:
	if lv._ev_at == lv.tick:
		return lv._ev
	lv._ev_at = lv.tick
	var out: Array = []
	var vault_chs := {}
	for wh in lv.wheels:
		vault_chs[int(wh["ch"])] = true
	for dk in lv.dualkeys:
		vault_chs[int(dk["ch"])] = true
	for dr in lv.doors:
		if not dr.get("open0", false) and persist_open(lv, dr):
			var vault := false
			for c in dr["chs"]:
				if vault_chs.has(int(c)):
					vault = true
			out.append(["door%s" % dr["cell"], Level.center(dr["cell"]), "vault" if vault else "door", -1])
	for lk in lv.locks:
		if lk["open"]:
			out.append(["lock%s" % lk["cell"], Level.center(lk["cell"]), "door", -1])
	for i in lv.items.size():
		var it: Dictionary = lv.items[i]
		if not String(it["kind"]) in LOOT_KINDS:
			continue
		if it["gone"] or it["carrier"] != null or (it["pos"] as Vector2).distance_to(it["start"]) > 20.0:
			out.append(["item%d" % i, it["start"], "safe" if it["kind"] == "loot" else "case", -1])
	for o in lv.guards:
		if int(o["sleep_t"]) > 0 or int(o["stuck_t"]) > 0:
			out.append(["guard%d" % int(o["gi"]), o["pos"], "colleague", int(o["gi"])])
	lv._ev = out
	return out


## Level._update_guard, before he moves: a guard on his rounds who sees evidence reacts.
static func look(lv: Level, g: Dictionary) -> void:
	if not lv.sharp or not sharp_type(g) or int(g["radio_t"]) > 0:
		return
	if not int(g["state"]) in [Level.G_PATROL, Level.G_RETURN]:
		return
	if (lv.tick + int(g["gi"])) % SEE_EVERY != 0 or not GuardTypes.can_see(lv, g):
		return
	var ev := _evidence(lv)
	if ev.is_empty():
		return
	var ang := DMath.angle(g["dir"])
	for e in ev:
		if lv.evidence_seen.has(e[0]) or int(e[3]) == int(g["gi"]):
			continue
		if not GuardTypes.sees(lv, g, g["pos"], ang, e[1]):
			continue
		lv.evidence_seen[e[0]] = int(g["gi"])
		_count("evidence:" + String(e[2]))
		lv.marks.append({"pos": e[1], "kind": e[2], "tick": lv.tick, "guard": int(g["gi"])})
		var who := _cap(GuardTypes.label(g))
		match String(e[2]):
			"door": lv.events.append("%s found a door left open. Shut doors behind you!" % who)
			"vault": lv.events.append("%s found the vault standing open" % who)
			"safe": lv.events.append("%s found the safe empty" % who)
			"case": lv.events.append("%s found an empty display case" % who)
			_: lv.events.append("%s found a colleague out cold" % who)
		lv._investigate(g, e[1], true)
		if int(g["state"]) == Level.G_SUSPICIOUS:
			g["ev"] = String(e[2])
			g["say"] = String(e[2])
			g["timer"] = HUH_TICKS
		return


## Level G_LOOK, when he's done looking round: evidence raises the alert.
static func look_done(lv: Level, g: Dictionary) -> void:
	var ev := String(g.get("ev", ""))
	g["say"] = ""
	if ev == "":
		return
	g["ev"] = ""
	if ev == "colleague":
		for o in lv.guards:          # "Hey! Wake up!"
			if int(o["gi"]) != int(g["gi"]) and int(o["sleep_t"]) > 20 and (o["pos"] as Vector2).distance_to(g["pos"]) < 2.0 * Level.TILE:
				o["sleep_t"] = 20
	var up := 1
	if GuardTypes.type_of(g) == "chief" and not (lv.gear != null and lv.gear.jammed(g["pos"])):
		up = 2
		lv.sounds.append(["radio", g["pos"]])
	var before := lv.alert_lvl
	lv.alert_lvl = mini(ALERT_MAX, lv.alert_lvl + up)
	if lv.alert_lvl > before:
		lv.events.append("%s the guards are on edge (alert %d/%d)" % ["Radioed in:" if up == 2 else "Evidence:",
			lv.alert_lvl, ALERT_MAX])


## Routes for evidence: a door cell isn't walkable for guards, so he walks up to it.
static func route_near(lv: Level, from: Vector2i, to: Vector2i, max_len: int) -> Array:
	if lv._guard_walkable(to):
		return lv._guard_route(from, to, max_len)
	var best: Array = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var r: Array = lv._guard_route(from, to + d, max_len)
		if not r.is_empty() and (best.is_empty() or r.size() < best.size()):
			best = r
	return best


# ---------------------------------------------------------------- search as a team

## A guard cuffed someone, or goes to look where he nearly saw someone: he shouts and up to
## two smart guards within earshot join (nearest to the spot sweeps, the next holds a door).
static func call_team(lv: Level, src: Dictionary, spot: Vector2) -> void:
	if not lv.sharp or int(src.get("team_t", 0)) > lv.tick:
		return
	var cands: Array = []
	for o in lv.guards:
		if int(o["gi"]) == int(src["gi"]) or not sharp_type(o) or not GuardTypes.can_hear(lv, o) or int(o["radio_t"]) > 0:
			continue
		if not int(o["state"]) in [Level.G_PATROL, Level.G_RETURN]:
			continue
		var d: float = (o["pos"] as Vector2).distance_to(src["pos"])
		if d > TEAM_HEAR:
			continue
		cands.append([int((o["pos"] as Vector2).distance_to(spot)), int(o["gi"]), o])
	if cands.is_empty():
		return
	src["team_t"] = lv.tick + TEAM_COOL
	cands.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var sc := Level.cell_of(spot)
	var hold := _hold_point(lv, sc)
	var joined := 0
	var roles: Array = ["sweep", "hold"] if cands.size() >= 2 else ["hold"]
	for i in mini(TEAM_MAX, cands.size()):
		var o: Dictionary = cands[i][2]
		var role: String = roles[i]
		if role == "hold" and hold.is_empty():
			role = "sweep"
		if role == "hold" and _start_hold(lv, o, hold, spot):
			joined += 1
		elif role == "sweep" and _start_sweep(lv, o, sc):
			joined += 1
	if joined > 0:
		_count("team")
		lv.sounds.append(["huh", src["pos"]])
		lv.events.append("%s called for backup: %d guard%s searching" % [_cap(GuardTypes.label(src)), joined,
			"" if joined == 1 else "s"])


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


static func _leave(g: Dictionary) -> void:
	if int(g["state"]) == Level.G_PATROL:
		g["home"] = g["pos"]
	g["lured_by"] = -1
	g["ev"] = ""


## The nearest doorway (a guard cell next to a door or lock) or exit cell round the spot, at
## least 2 steps away, BFS in a fixed order. {} if none within HOLD_DEPTH. {"cell", "face"}
static func _hold_point(lv: Level, sc: Vector2i) -> Dictionary:
	if not lv._guard_walkable(sc):
		return {}
	var depth := {sc: 0}
	var q: Array = [sc]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		var dc: int = depth[c]
		if dc >= 2:
			if c in lv.exit_cells:
				return {"cell": c, "face": Level.center(sc), "say": "exit"}
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if lv._door_at.has(n) or lv._lock_at.has(n):
					return {"cell": c, "face": Level.center(sc), "say": "door"}
		if dc >= HOLD_DEPTH:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if depth.has(n) or not lv._guard_walkable(n):
				continue
			depth[n] = dc + 1
			q.append(n)
	return {}


static func _start_hold(lv: Level, g: Dictionary, hp: Dictionary, _spot: Vector2) -> bool:
	var route: Array = lv._guard_route(Level.cell_of(g["pos"]), hp["cell"], HOLD_ROUTE)
	if route.is_empty():
		return false
	_leave(g)
	g["state"] = G_HOLD
	g["route"] = route
	g["ri"] = 0
	g["timer"] = HOLD_TICKS
	g["target"] = Level.center(hp["cell"])
	var to: Vector2 = (hp["face"] as Vector2) - Level.center(hp["cell"])
	g["face0"] = DMath.angle(to) if to.length() > 1.0 else DMath.angle(g["dir"])
	g["say"] = "hold_" + String(hp["say"])
	return true


## Two sweep points: the farthest cell from the spot (BFS depth, first found), then the cell
## farthest (Manhattan) from both. The guard walks spot -> p1 -> p2, looking round at each.
static func _start_sweep(lv: Level, g: Dictionary, sc: Vector2i) -> bool:
	if not lv._guard_walkable(sc):
		return false
	var depth := {sc: 0}
	var q: Array = [sc]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if int(depth[c]) >= SWEEP_DEPTH:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if depth.has(n) or not lv._guard_walkable(n):
				continue
			depth[n] = int(depth[c]) + 1
			q.append(n)
	var pts: Array = [sc]
	for k in SWEEP_POINTS:
		var best := Vector2i(-1, -1)
		var bv := -1
		for c in q:
			var m := 1 << 20
			for p in pts:
				m = mini(m, absi((c as Vector2i).x - (p as Vector2i).x) + absi((c as Vector2i).y - (p as Vector2i).y))
			if m > bv:
				bv = m
				best = c
		if bv < 3:
			break
		pts.append(best)
	var route: Array = lv._guard_route(Level.cell_of(g["pos"]), sc, HOLD_ROUTE)
	if route.is_empty():
		return false
	_leave(g)
	g["state"] = G_SWEEP
	g["route"] = route
	g["ri"] = 0
	g["sweep_pts"] = pts
	g["si"] = 0
	g["timer"] = SWEEP_PAUSE
	g["target"] = Level.center(sc)
	g["say"] = "sweep"
	return true


# ---------------------------------------------------------------- guard the cuffed

## Level.step: guard `g` just cuffed live crewmate `i` (co-op): he stands over them.
static func ward(lv: Level, g: Dictionary, i: int, actors: Array) -> void:
	if not lv.sharp or GuardTypes.type_of(g) == "drone" or i < 0 or i >= actors.size():
		return
	var st := int(g["state"])
	if st == Level.G_PATROL or st == Level.G_TALK:
		g["home"] = g["pos"]
	g["talk_by"] = -1
	g["ev"] = ""
	_count("ward")
	g["state"] = G_WARD
	g["ward"] = i
	g["timer"] = WARD_TICKS
	g["say"] = "ward"
	var c: Vector2 = (actors[i] as Actor).position
	g["target"] = c
	g["route"] = [] if (g["pos"] as Vector2).distance_to(c) <= WARD_R \
		else route_near(lv, Level.cell_of(g["pos"]), Level.cell_of(c), WARD_ROUTE)
	g["ri"] = 0
	g["face0"] = 0.0


# ---------------------------------------------------------------- per tick (new states)

## Level._guard_state for HOLD / SWEEP / WARD.
static func update(lv: Level, g: Dictionary, actors: Array) -> void:
	match int(g["state"]):
		G_HOLD:
			if int(g["ri"]) < (g["route"] as Array).size():
				lv._walk_route(g)
				return
			g["timer"] = int(g["timer"]) - 1
			var k := float(HOLD_TICKS - int(g["timer"]))
			g["dir"] = DMath.from_angle(float(g["face0"]) + 0.55 * DMath.sin(k * TAU / 130.0))
			if int(g["timer"]) <= 0:
				go_home(lv, g)
		G_SWEEP:
			if int(g["ri"]) < (g["route"] as Array).size():
				lv._walk_route(g)
				if int(g["ri"]) >= (g["route"] as Array).size():
					g["face0"] = DMath.angle(g["dir"])
				return
			g["timer"] = int(g["timer"]) - 1
			var k := float(SWEEP_PAUSE - int(g["timer"]))
			g["dir"] = DMath.from_angle(float(g["face0"]) + 1.2 * DMath.sin(k * TAU / float(SWEEP_PAUSE)))
			if int(g["timer"]) <= 0:
				g["si"] = int(g["si"]) + 1
				var pts: Array = g["sweep_pts"]
				if int(g["si"]) >= pts.size():
					go_home(lv, g)
					return
				g["route"] = lv._guard_route(Level.cell_of(g["pos"]), pts[int(g["si"])], 1 << 30)
				g["ri"] = 0
				g["timer"] = SWEEP_PAUSE
		G_WARD:
			var i := int(g["ward"])
			g["timer"] = int(g["timer"]) - 1
			if i < 0 or i >= actors.size() or not (actors[i] as Actor).cuffed or int(g["timer"]) <= 0:
				go_home(lv, g)
				return
			var c: Vector2 = (actors[i] as Actor).position
			var route: Array = g["route"]
			if int(g["ri"]) < route.size() and (g["pos"] as Vector2).distance_to(c) > WARD_R:
				lv._walk_route(g)
				return
			g["ri"] = route.size()
			var to: Vector2 = c - g["pos"]
			if to.length() > 4.0:
				g["face0"] = DMath.angle(to)
			var k := float(WARD_TICKS - int(g["timer"]))
			g["dir"] = DMath.from_angle(float(g["face0"]) + 1.15 * DMath.sin(k * TAU / 170.0))


## Back to where he left his rounds (the patrol clock resumes from where it paused).
static func go_home(lv: Level, g: Dictionary) -> void:
	g["route"] = lv._guard_route(Level.cell_of(g["pos"]), Level.cell_of(g["home"]), 1 << 30) + [g["home"]]
	g["ri"] = 0
	g["state"] = Level.G_RETURN
	g["ward"] = -1
	g["say"] = ""


static func hash_parts(lv: Level, parts: Array) -> void:
	parts.append(lv.alert_lvl * 101 + lv.evidence_seen.size() * 7 + lv.marks.size())
	for g in lv.guards:
		parts.append(int(g.get("ward", -1)) * 13 + int(g.get("si", 0)) * 5 + int(g.get("team_t", 0)) % 100003)
	for dr in lv.doors:
		if dr.get("shut", false):
			parts.append(int((dr["cell"] as Vector2i).x) * 97 + int((dr["cell"] as Vector2i).y) + 3)
	for lk in lv.locks:
		if lk.get("used", false):
			parts.append(int((lk["cell"] as Vector2i).x) * 89 + int((lk["cell"] as Vector2i).y) + (5 if lk["open"] else 9))
