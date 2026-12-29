class_name Twists
extends RefCounted
## Heist twists (docs/LEVELGEN.md "Twists"): one optional rule on top of a dealt job.
##   power   POWER CUT: the lights go out for a stretch. Guards see a shorter way, cameras
##           and lasers are off. The briefing and a HUD chip count it down.
##   dog     GUARD PUP: a quick little patroller on the spine that hears noise and follows
##           fresh scent trails (a "pup" guard: guards/guard_types.gd).
##   move    MOVING SAFE: at a fixed tick the safe is wheeled to another spot of the
##           strongroom (only if nobody has touched the loot yet).
##   bonus   BONUS ROOM: a shut side room opens for a window of the loop, with extra loot.
##           Whoever is inside when it shuts can still get out (the door opens for them).
##   cat     NIGHT CAT: a soft little cat paces a stretch of the spine. It only sees what
##           moves (freeze and it looks past you) and chases any laser dot it sees (a "cat"
##           guard: guards/guard_types.gd; the Laser Pointer gadget). Dealt in place of one of
##           the four older twists on a slice of the seeds that had one (pick), so every seed
##           that doesn't get the cat keeps exactly the twist it had.
##
## Lockstep: the twist id rides in the job's full seed (bits SHIFT.. above the 20-bit layout
## seed and the 14 bits of tuned clocks), so the existing "level" command carries it and every
## PC builds the same twisted level dict (LevelGen.generate -> apply()). Everything the sim
## reads is in that dict as plain ints (ticks, cells); the per-tick rules below are integer
## comparisons on Level.tick plus float multiplies the sim already does (no trig, no rng,
## no wall clock). A level with no "twist" key never reaches any of this code.

const NONE := 0
const POWER := 1
const DOG := 2
const MOVE := 3
const BONUS := 4
const CAT := 5
const COUNT := 6
const OLD_COUNT := 5               # the four twists before the cat: pick() keeps their formula

const SHIFT := 34                  # 20 layout bits + 14 tuned-clock bits (LevelGen.SEED_BITS / TUNE_MASK)
const MASK := 7
const DROPPED := 7                 # twist bits of a job whose twist the fairness gate dropped (plays plain)
const SOFT_SHIFT := 37             # 1 bit: the fairness gate softened the twist (LevelGen.fair_twist)
const BONUS_CH := 77               # the bonus room door's channel (never dealt by the generator: ch() counts from 1)
const POWER_SIGHT := 0.55          # guards' sight range in the dark
const PUP_SPEED := 1.9             # tiles / s (patrols walk 1.1 - 1.6, the crew walks 2)
const PUP_SPEED_SOFT := 1.4        # a softened twist: a sleepier pup...
const PUP_BEAT_SOFT := 4           # ...on a shorter beat (half-length in cells; the full one is up to 7)
const PUP_FRESH_SOFT := 1.5        # ...that only follows trails this fresh (s; the pup's own: 6)
const CAT_SPEED := 1.2             # tiles / s: the Night Cat strolls (a softened twist: slower, nearer-sighted)
const CAT_SPEED_SOFT := 0.9
const CAT_BEAT := 6                # half-length of its beat in cells (softened: 4)
const CAT_BEAT_SOFT := 4
const CAT_RANGE_SOFT := 3.5        # tiles (the cat's own: 5)
const CAT_FOV_SOFT := 110.0        # degrees (the cat's own: 140)
const CAT_CHANCE := 25             # % of the twisted contracts (and of the dailies) that get the cat instead

## Briefing / HUD text. "line": the one-line rule (UI text starts with a capital).
const INFO := [
	{"id": "", "name": "", "line": ""},
	{"id": "power", "name": "Power cut", "col": Color(0.55, 0.7, 1.0),
		"line": "The lights go out for a while: guards see less, cameras and lasers switch off."},
	{"id": "dog", "name": "Guard pup", "col": Color(1.0, 0.72, 0.4),
		"line": "A speedy pup on patrol. It hears noise and sniffs out your trail, never your echoes'."},
	{"id": "move", "name": "Moving safe", "col": Color(0.98, 0.84, 0.36),
		"line": "Mid-loop the safe is wheeled across the strongroom, unless someone stands at it."},
	{"id": "bonus", "name": "Bonus room", "col": Color(0.5, 0.92, 0.6),
		"line": "A locked side room opens for a short window. Extra loot inside."},
	{"id": "cat", "name": "Night Cat", "col": Color(0.72, 0.95, 0.45),
		"line": "A cat prowls the main hall. It only sees what moves, and it can't resist a laser dot."},
]


static func of_seed(full: int) -> int:
	var v := (full >> SHIFT) & MASK if full > 0 else 0
	return v if v < COUNT else NONE


static func strip(full: int) -> int:
	return full & ((1 << SHIFT) - 1) if full > 0 else full


static func with_twist(full: int, tw: int, soft := false) -> int:
	return strip(full) | ((clampi(tw, 0, COUNT - 1) & MASK) << SHIFT) | ((1 if soft and tw != NONE else 0) << SOFT_SHIFT)


## Was the twist already settled for this seed (by the fairness gate, LevelGen.fair_twist)?
## Then nobody picks one again (game.twisted).
static func decided(full: int) -> bool:
	return full > 0 and (full >> SHIFT) != 0


static func soft_of(full: int) -> bool:
	return full > 0 and ((full >> SOFT_SHIFT) & 1) == 1


## The plain job, marked: its twist was dropped because the twisted job wasn't provably fair.
static func drop(full: int) -> int:
	return strip(full) | (DROPPED << SHIFT)


static func dropped(full: int) -> bool:
	return full > 0 and ((full >> SHIFT) & MASK) == DROPPED


static func info(tw: int) -> Dictionary:
	return INFO[clampi(tw, 0, COUNT - 1)]


## The twist of a dealt job (host side, before the "level" command). A pure function of the
## layout seed: the daily heist always has one; contracts get one on the harder tiers only
## (Mastermind about half the time, Legend most of the time); Casing and Pro never.
static func pick(t: int, layout_seed: int, daily := false) -> int:
	var s := layout_seed & LevelGen.SEED_MASK
	if daily:
		return CAT if _cat_roll(s, "twist-daily-cat", t) else 1 + Level.h3(s, "twist-daily", t) % (OLD_COUNT - 1)
	if t < 2:
		return NONE
	var h := Level.h3(s, "twist", t)
	if h % 100 >= (45 if t == 2 else 65):
		return NONE
	return CAT if _cat_roll(s, "twist-cat", t) else 1 + (h / 100) % (OLD_COUNT - 1)


## The night cat (added 2026-12): a separate roll on top of the old pick, so a seed that
## doesn't get the cat keeps the twist it always had.
static func _cat_roll(s: int, salt: String, t: int) -> bool:
	return Level.h3(s, salt, t) % 100 < CAT_CHANCE


## The twisted level dict (d is a private copy). A twist that has no room in this layout
## (no clean side room, no free stretch of hall) falls back to the power cut.
## A softened twist (soft bit of the full seed, set by the fairness gate): a slower pup on a
## shorter beat, a safe that only rolls a short way.
static func apply(d: Dictionary, tw: int, layout_seed: int) -> Dictionary:
	var loop_t := int(d.get("loop_seconds", 60)) * 60
	var s := layout_seed & LevelGen.SEED_MASK
	var soft := soft_of(layout_seed)
	var out := {}
	match tw:
		DOG:
			out = _place_pup(d, s, soft)
		MOVE:
			out = _place_move(d, s, loop_t, soft)
		BONUS:
			out = _place_bonus(d, s, loop_t)
		CAT:
			out = _place_cat(d, s, soft)
	if out.is_empty():
		tw = POWER
		var a := loop_t * (30 + Level.h3(s, "tw-power", 0) % 16) / 100
		var n := clampi(loop_t * 22 / 100, 12 * 60, 25 * 60)
		out = {"from": a, "to": mini(a + n, loop_t - 60)}
	out["id"] = tw
	out["kind"] = INFO[tw]["id"]
	if soft and (tw == DOG or tw == MOVE or tw == CAT):
		out["soft"] = true
	d["twist"] = out
	if d.has("gen"):
		d["gen"]["twist"] = tw
	return d


static func _row(d: Dictionary, y: int) -> String:
	var m: Array = d["map"]
	return String(m[y]) if y >= 0 and y < m.size() else ""


static func _ch(d: Dictionary, c: Vector2i) -> String:
	var r := _row(d, c.y)
	return r[c.x] if c.x >= 0 and c.x < r.length() else "#"


static func _put(d: Dictionary, c: Vector2i, ch: String) -> void:
	var m: Array = d["map"]
	var r := String(m[c.y])
	m[c.y] = r.substr(0, c.x) + ch + r.substr(c.x + 1)


static func _cell_of(v) -> Vector2i:
	if v is Vector2i:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


static func _spawns(d: Dictionary) -> Array:
	var out: Array = []
	for y in (d["map"] as Array).size():
		var r := _row(d, y)
		for x in r.length():
			if r[x] in "1234X":
				out.append(Vector2i(x, y))
	return out


# ---------------------------------------------------------------- the guard pup

## A run of plain floor along the corridor spine, clear of the lobby (spawns, exits).
static func _place_pup(d: Dictionary, s: int, soft := false) -> Dictionary:
	var gen: Dictionary = d.get("gen", {})
	var sp: Array = gen.get("spine", [])
	if sp.size() < 3:
		return {}
	var spawns := _spawns(d)
	var runs: Array = []
	for y in [int(sp[2]) - 1, int(sp[2]), int(sp[2]) + 1]:
		var x0 := -1
		for x in range(int(sp[0]), int(sp[1]) + 2):
			var c := Vector2i(x, y)
			var ok := _ch(d, c) in [".", "c"] and x <= int(sp[1])
			if ok:
				for q in spawns:
					if absi((q as Vector2i).x - x) + absi((q as Vector2i).y - y) < 9:
						ok = false
						break
			if ok and x0 < 0:
				x0 = x
			elif not ok and x0 >= 0:
				if x - 1 - x0 >= 6:
					runs.append([x0, x - 1, y])
				x0 = -1
	if runs.is_empty():
		return {}
	# the middle row first (the corridor's centre line), then the longest
	runs.sort_custom(func(a, b): return (int(a[2]) == int(sp[2])) and not (int(b[2]) == int(sp[2])) \
		or (int(a[2]) == int(sp[2])) == (int(b[2]) == int(sp[2])) and (int(a[1]) - int(a[0]) > int(b[1]) - int(b[0]) \
		or int(a[1]) - int(a[0]) == int(b[1]) - int(b[0]) and int(a[0]) < int(b[0])))
	var best: Array = runs[(Level.h3(s, "tw-pup", 0) + (1 if soft else 0)) % mini(runs.size(), 2)]     # (softened: the other beat)
	var x0 := int(best[0]) + 1
	var x1 := int(best[1]) - 1
	var half := PUP_BEAT_SOFT if soft else 7
	if x1 - x0 > half * 2:
		var mid := (x0 + x1) / 2
		x0 = mid - half
		x1 = mid + half
	var gl: Array = d["guards"]
	var pup := {"type": "pup", "path": [[x0, int(best[2])], [x1, int(best[2])]], "speed": PUP_SPEED_SOFT if soft else PUP_SPEED,
		"offset": float(Level.h3(s, "tw-pup-off", 1) % maxi(x1 - x0, 1))}
	if soft:
		# a sleepy pup: doesn't come running at noises, only sniffs trails a second or two old
		pup["smart"] = false
		pup["hear"] = 2.5
		pup["fresh"] = PUP_FRESH_SOFT
	gl.append(pup)
	return {"guard": gl.size() - 1}


# ---------------------------------------------------------------- the night cat

## The Night Cat strolls a stretch of the spine (the other run than the pup would take, the
## top or bottom row first: a crew member frozen in the next row isn't in its whiskers).
static func _place_cat(d: Dictionary, s: int, soft := false) -> Dictionary:
	var runs := _spine_runs(d)
	if runs.is_empty():
		return {}
	var sp: Array = d["gen"]["spine"]
	runs.sort_custom(func(a, b): return (int(a[2]) != int(sp[2])) and not (int(b[2]) != int(sp[2])) \
		or (int(a[2]) != int(sp[2])) == (int(b[2]) != int(sp[2])) and (int(a[1]) - int(a[0]) > int(b[1]) - int(b[0]) \
		or int(a[1]) - int(a[0]) == int(b[1]) - int(b[0]) and (int(a[0]) < int(b[0]) or int(a[0]) == int(b[0]) and int(a[2]) < int(b[2]))))
	var best: Array = runs[(Level.h3(s, "tw-cat", 0) + (1 if soft else 0)) % mini(runs.size(), 2)]
	var x0 := int(best[0]) + 1
	var x1 := int(best[1]) - 1
	var half := CAT_BEAT_SOFT if soft else CAT_BEAT
	if x1 - x0 > half * 2:
		var mid := (x0 + x1) / 2
		x0 = mid - half
		x1 = mid + half
	var gl: Array = d["guards"]
	var cat := {"type": "cat", "path": [[x0, int(best[2])], [x1, int(best[2])]], "speed": CAT_SPEED_SOFT if soft else CAT_SPEED,
		"offset": float(Level.h3(s, "tw-cat-off", 1) % maxi(x1 - x0, 1))}
	if soft:
		cat["range"] = CAT_RANGE_SOFT
		cat["fov"] = CAT_FOV_SOFT
	gl.append(cat)
	return {"guard": gl.size() - 1}


## Runs of plain floor along the corridor spine, clear of the lobby: [x0, x1, y].
static func _spine_runs(d: Dictionary) -> Array:
	var gen: Dictionary = d.get("gen", {})
	var sp: Array = gen.get("spine", [])
	if sp.size() < 3:
		return []
	var spawns := _spawns(d)
	var runs: Array = []
	for y in [int(sp[2]) - 1, int(sp[2]), int(sp[2]) + 1]:
		var x0 := -1
		for x in range(int(sp[0]), int(sp[1]) + 2):
			var c := Vector2i(x, y)
			var ok := _ch(d, c) in [".", "c"] and x <= int(sp[1])
			if ok:
				for q in spawns:
					if absi((q as Vector2i).x - x) + absi((q as Vector2i).y - y) < 9:
						ok = false
						break
			if ok and x0 < 0:
				x0 = x
			elif not ok and x0 >= 0:
				if x - 1 - x0 >= 6:
					runs.append([x0, x - 1, y])
				x0 = -1
	return runs


# ---------------------------------------------------------------- the moving safe

static func _place_move(d: Dictionary, s: int, loop_t: int, soft := false) -> Dictionary:
	var loot := Vector2i(-1, -1)
	for y in (d["map"] as Array).size():
		var x := _row(d, y).find("$")
		if x >= 0:
			loot = Vector2i(x, y)
			break
	if loot.x < 0:
		return {}
	# walk the strongroom floor (plain floor and loose valuables; doors and devices stop it)
	var dist := {loot: 0}
	var q: Array = [loot]
	var qi := 0
	var cands: Array = []
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if int(dist[c]) >= 8:
			continue
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dd
			if dist.has(n) or not (_ch(d, n) in [".", "c", "G", "J", "C"]):
				continue
			dist[n] = int(dist[c]) + 1
			q.append(n)
			if _ch(d, n) == "." and int(dist[n]) >= 3:
				# a cell with floor all round (not jammed into a corner or a doorway)
				var open := 0
				for e in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if _ch(d, n + e) != "#":
						open += 1
				if open >= 3:
					cands.append(n)
	if cands.is_empty():
		return {}
	# the far half of the room: it should feel like the safe really went somewhere
	var far := 0
	for c in cands:
		far = maxi(far, int(dist[c]))
	var near := 99
	for c in cands:
		near = mini(near, int(dist[c]))
	var pool: Array = cands.filter(func(c): return int(dist[c]) == near) if soft \
		else cands.filter(func(c): return int(dist[c]) >= maxi(3, far - 2))
	var to: Vector2i = pool[Level.h3(s, "tw-move", 0) % pool.size()]
	var at := loop_t * (38 + Level.h3(s, "tw-move-t", 1) % 15) / 100
	return {"at": at, "from_cell": [loot.x, loot.y], "to": [to.x, to.y]}


# ---------------------------------------------------------------- the bonus room

## A dead-end room behind a single 1-cell doorway with nothing in it but floor (and coins),
## no guard walking it and no camera in it. Its doorway becomes a door on BONUS_CH.
static func _place_bonus(d: Dictionary, s: int, loop_t: int) -> Dictionary:
	var m: Array = d["map"]
	var h := m.size()
	var w := _row(d, 0).length()
	var spawns := _spawns(d)
	var busy := {}
	for gd in d.get("guards", []):
		for p in gd.get("path", [gd.get("post", [-1, -1])]):
			busy[Vector2i(int(p[0]), int(p[1]))] = true
	for cd in d.get("cameras", []):
		busy[Vector2i(int(cd["cell"][0]), int(cd["cell"][1]))] = true
	var cands: Array = []
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var c := Vector2i(x, y)
			if _ch(d, c) != ".":
				continue
			var sides: Array = []
			if _ch(d, c + Vector2i(-1, 0)) == "#" and _ch(d, c + Vector2i(1, 0)) == "#":
				sides = [c + Vector2i(0, -1), c + Vector2i(0, 1)]
			elif _ch(d, c + Vector2i(0, -1)) == "#" and _ch(d, c + Vector2i(0, 1)) == "#":
				sides = [c + Vector2i(-1, 0), c + Vector2i(1, 0)]
			else:
				continue
			for st in sides:
				var room := _room_behind(d, st, c, busy, spawns)
				if not room.is_empty():
					cands.append([c, room])
	if cands.is_empty():
		return {}
	var pick: Array = cands[Level.h3(s, "tw-bonus", 0) % cands.size()]
	var door: Vector2i = pick[0]
	var cells: Array = pick[1]
	# the loot: the cells furthest from the door
	cells.sort_custom(func(a, b): return absi(a.x - door.x) + absi(a.y - door.y) > absi(b.x - door.x) + absi(b.y - door.y) \
		or absi(a.x - door.x) + absi(a.y - door.y) == absi(b.x - door.x) + absi(b.y - door.y) and (a.y < b.y or a.y == b.y and a.x < b.x))
	var key := ""
	for k in LevelGen.POOL:
		if not d["legend"].has(k) and not _used(d, k):
			key = k
			break
	if key == "":
		return {}
	var tier := int(d.get("gen", {}).get("tier", 2))
	var put := ["G", "J"] + (["G"] if tier >= 3 else []) + ["c", "c"]
	for i in mini(put.size(), cells.size()):
		_put(d, cells[i], put[i])
	d["legend"][key] = {"type": "door", "ch": BONUS_CH}
	_put(d, door, key)
	var x0 := 99999
	var y0 := 99999
	var x1 := -1
	var y1 := -1
	for c in cells:
		x0 = mini(x0, c.x)
		y0 = mini(y0, c.y)
		x1 = maxi(x1, c.x)
		y1 = maxi(y1, c.y)
	var a := loop_t * (32 + Level.h3(s, "tw-bonus-t", 1) % 16) / 100
	var n := clampi(loop_t * 18 / 100, 15 * 60, 25 * 60)
	return {"from": a, "to": mini(a + n, loop_t - 60), "door": [door.x, door.y], "room": [x0, y0, x1, y1]}


static func _used(d: Dictionary, k: String) -> bool:
	for r in d["map"]:
		if String(r).contains(k):
			return true
	return false


## The cells of the room entered at `start` through `door`, if it is a clean dead end.
static func _room_behind(d: Dictionary, start: Vector2i, door: Vector2i, busy: Dictionary, spawns: Array) -> Array:
	if _ch(d, start) != ".":
		return []
	var seen := {start: true, door: true}
	var q: Array = [start]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if q.size() > 48:
			return []          # not a side room: the rest of the building
		var ch := _ch(d, c)
		if not (ch in [".", "c"]) or busy.has(c) or c in spawns:
			return []
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dd
			if seen.has(n) or _ch(d, n) in ["#", "~"]:
				continue
			seen[n] = true
			q.append(n)
	if q.size() < 6:
		return []
	# a real room: at least 2 x 3, and the door isn't a corridor bend
	var xs := {}
	var ys := {}
	for c in q:
		xs[c.x] = true
		ys[c.y] = true
	if xs.size() < 2 or ys.size() < 2 or xs.size() * ys.size() < 6:
		return []
	return q


# ---------------------------------------------------------------- per tick (Level)

## Level.load_level: the twist's per-level setup (guards' own sight range for the power cut).
static func setup(lv: Level) -> void:
	if int(lv.twist.get("id", 0)) == POWER:
		for g in lv.guards:
			g["_r0"] = g["range"]


static func reset(lv: Level) -> void:
	lv.twist_state = {"moved": false, "dark": false, "open": false}
	if int(lv.twist.get("id", 0)) == POWER:
		for g in lv.guards:
			g["range"] = g["_r0"]


static func power_on(lv: Level, t := -1) -> bool:
	var tw: Dictionary = lv.twist
	var k := lv.tick if t < 0 else t
	return int(tw.get("id", 0)) == POWER and k >= int(tw["from"]) and k < int(tw["to"])


static func bonus_open(lv: Level, t := -1) -> bool:
	var tw: Dictionary = lv.twist
	var k := lv.tick if t < 0 else t
	return int(tw.get("id", 0)) == BONUS and k >= int(tw["from"]) and k < int(tw["to"])


static func in_room(lv: Level, c: Vector2i) -> bool:
	var r: Array = lv.twist.get("room", [])
	return r.size() == 4 and c.x >= int(r[0]) and c.x <= int(r[2]) and c.y >= int(r[1]) and c.y <= int(r[3])


## Level._update_world, before the doors: the bonus room's door channel.
static func channels(lv: Level, actors: Array) -> void:
	if int(lv.twist.get("id", 0)) != BONUS:
		return
	var open := bonus_open(lv)
	if not open:
		for a in actors:
			if not a.cuffed and in_room(lv, a.cell()):
				open = true          # never shut anyone in: the door lets them out
				break
	if open:
		lv.channels[BONUS_CH] = true
	if bonus_open(lv) != bool(lv.twist_state.get("open", false)) and lv.tick > 0:
		lv.twist_state["open"] = bonus_open(lv)
		var dc := _cell_of(lv.twist.get("door", []))
		lv.events.append("The bonus room is open! Grab the loot before it shuts." if bonus_open(lv) else "The bonus room shut.")
		lv.sounds.append(["clunk", Level.center(dc)])


## Level._update_world, after lasers and cameras were worked out: the power cut, the safe.
static func world(lv: Level) -> void:
	match int(lv.twist.get("id", 0)):
		POWER:
			var dark := power_on(lv)
			for g in lv.guards:
				g["range"] = float(g["_r0"]) * POWER_SIGHT if dark else float(g["_r0"])
			if dark:
				for lz in lv.lasers:
					lz["active"] = false
				for c in lv.cams:
					c["on"] = false
			if dark != bool(lv.twist_state.get("dark", false)) and lv.tick > 0:
				lv.twist_state["dark"] = dark
				var p := Level.center(Vector2i(lv.w / 2, lv.h / 2))
				lv.events.append("Power cut! The lights are out." if dark else "The power is back on.")
				lv.sounds.append(["power_off" if dark else "power_on", p])
		MOVE:
			# from its tick on, the first tick nobody stands at it: it never rolls out from
			# under a cracker (fairness: the gate proves the old spot and the new one). Only a
			# still-locked safe: a cracked one stays put.
			if lv.tick >= int(lv.twist["at"]) and not bool(lv.twist_state.get("moved", false)):
				for it in lv.items:
					if it["kind"] == "loot" and it["carrier"] == null and not it["gone"] and float(it["fly"]) <= 0.0 \
							and it["pos"] == it["start"] and it["locked"] and not _someone_at(lv, it["pos"]):
						it["pos"] = Level.center(_cell_of(lv.twist["to"]))
						lv.twist_state["moved"] = true
						lv.events.append("The safe got wheeled across the strongroom!")
						lv.sounds.append(["clunk", it["pos"]])
						break


## Anyone (crew, echoes; not the cuffed) within two tiles of p? A squared distance on the
## positions the sim keeps (no sqrt, no trig: lockstep-safe).
static func _someone_at(lv: Level, p: Vector2) -> bool:
	for a in lv._actors:
		if not a.cuffed and a.position.distance_squared_to(p) < 4.0 * Level.TILE * Level.TILE:
			return true
	return false


## Where a safe stands now (render: the safe body follows the moving-safe twist).
static func safe_home(lv: Level, it: Dictionary) -> Vector2:
	if bool(lv.twist_state.get("moved", false)) and it["kind"] == "loot":
		return Level.center(_cell_of(lv.twist["to"]))
	return it["start"]


static func hash_part(lv: Level) -> int:
	return int(lv.twist.get("id", 0)) * 8 + int(bool(lv.twist_state.get("moved", false))) * 4 \
		+ int(bool(lv.twist_state.get("dark", false))) * 2 + int(bool(lv.twist_state.get("open", false)))


## Ticks until the twist's next moment (HUD): [label, ticks left] or [] when nothing is coming.
static func countdown(lv: Level) -> Array:
	var tw: Dictionary = lv.twist
	match int(tw.get("id", 0)):
		POWER:
			if lv.tick < int(tw["from"]):
				return ["Power cut in", int(tw["from"]) - lv.tick]
			if lv.tick < int(tw["to"]):
				return ["Lights back in", int(tw["to"]) - lv.tick]
		BONUS:
			if lv.tick < int(tw["from"]):
				return ["Bonus room opens in", int(tw["from"]) - lv.tick]
			if lv.tick < int(tw["to"]):
				return ["Bonus room shuts in", int(tw["to"]) - lv.tick]
		MOVE:
			if lv.tick < int(tw["at"]) and not bool(lv.twist_state.get("moved", false)):
				return ["Safe moves in", int(tw["at"]) - lv.tick]
	return []
