class_name Rush
extends RefCounted
## The Rush (docs/FUN_PASS.md): rob one small building again and again, one more of you every
## loop. Every loop earns: the goal is the money carried out within ONE loop, and echoes carry
## theirs out again. A power is drafted before each loop and stays with that body's echo.
## Getting caught knocks you down (and spills your loot) instead of ending anything.
## Echoes are reliable: the loot one carried out is its alone in later loops, guards chase it but
## can't catch it (a decoy), and it falls only where you fell. Loot that never reached the van
## is free again. Thrown loot counts once it lands at the van, and knocks out a guard it hits. So every loop adds to the last.
## Pure simulation rules, called by Level when the heist's data says "rush": ticks and sim state
## only, so echoes replay exactly. Looks: rush_ui.gd (cards, goal, bombs).

static var playing := false    # the loaded heist is a Rush (for looks only)
const JOB := 32                # the "level" command's job id (beside 0-3 hand-made, 4-7 dealt)
const DOWN := 90              # ticks on the floor
const GLOAT := 200              # ticks a guard stays put, proud of himself, after flattening you
const SAFE := 240               # ticks nobody can knock you down again
const STUN := 240              # ticks a guard sees stars
const POCKET := 3              # jewels you carry at once, next to whatever is in your hands
const CRACK := 150             # ticks of holding E at a safe
const FUSE := 50
const BACK := 240              # ticks a rewind takes you back (4 s)
const BACK_SAFE := 90           # ticks after a rewind in which no guard can grab you (two of them could chain grabs)
const BACK_CD := 900           # ticks until the next one (15 s)
const CELL_SELF := 420         # ticks of holding E inside the cell to pick its lock, playing alone (7 s)
const CELL_CREW := 600         # ...with others (10 s: long enough to be missed, and for a guard to choose)
const WATCH := 3.5             # tiles: a guard player this close who looks at the cell slows the picking
const WATCHED := 4             # ...to one tick in this many (never to nothing: nobody is locked out of the game)
const CELL_HELP := 3           # a friend holding E outside adds this much to every tick
const CALM := 600              # ticks at the start in which guards see only half as far
const GRAB := 45               # ticks a guard holds you before it is the cell: rewind, or a friend shoves him
const SHOVE_CD := 240          # ticks between two shoves
const CHARGE_CD := 360         # ticks between two guards a Bruiser runs over
const LIVES := 3               # alone: caught this often, the round is over
const DOOR := 720              # ticks a door stays open after you step off its plate (a building's "hold")
const HEAT := 9                # points per alarm level
const NAP := 1 << 30
const SHOVE := 60.0            # px: the throw key with empty hands reaches this far
const BLAST := 2.7 * 32.0
const VALUES := {"gem": 150, "gold": 400, "loot": 1000, "coin": 10}
const WEIGHTS := {"gem": 1.0, "gold": 0.8, "loot": 0.8}
const POWERS := {
	"bruiser": {"name": "Bruiser", "line": "Sprint into a guard to flatten them. Cracked doors give way.", "col": Color(0.95, 0.42, 0.32)},
	"sprinter": {"name": "Sprinter", "line": "50% faster, never tired, loot weighs nothing.", "col": Color(0.35, 0.85, 1.0)},
	"cracker": {"name": "Safecracker", "line": "Safes open at a touch. Others need 3 seconds.", "col": Color(0.98, 0.8, 0.36)},
	"sneak": {"name": "Sneak", "line": "Guards don't see you while you carry nothing.", "col": Color(0.66, 0.6, 1.0)},
	"magnet": {"name": "Magnet", "line": "Jewels fly to you, and you can hold eight.", "col": Color(1.0, 0.5, 0.8)},
	"bomber": {"name": "Bomber", "line": "Press F to drop a bomb. Opens doors and safes, every 20 s.", "col": Color(1.0, 0.6, 0.2)},
	"thief": {"name": "Just a thief", "line": "No powers here: find keys, get at the big loot, stay out of sight.", "col": Color(0.55, 0.85, 0.6)},
}

const DEF := {
	"name": "Jewel Box",
	"about": "The plate opens the vault for 8 seconds. In a crew, someone can stand on it.",
	"opens": {1: "the vault"}, "goals": [5000, 8500, 10500, 12000],
	"rush": true, "target": 5000, "goal": "Carry $5,000 to the van",
	"hint": "Grab it, run it to the van, do it again with one more of you.",
	"loop_seconds": 7200, "max_loops": 1, "par": 1, "par_solo": 1, "theme": "bank", "jail": [13, 9], "hold": 480,
	"map": [
		"##############################",
		"#J..J..#J..$...J.#G..G..G#.$.#",
		"#......#.........#.......#...#",
		"#......a....J....b.......v.$.#",
		"#J....J#J.......J#......p#...#",
		"###.######.#######.###########",
		"#............................#",
		"X..1.........................#",
		"X..2.#####......#####....J...#",
		"X..3.#G.G#......#J.J#........#",
		"X..4.h...d..J...e...f........#",
		"#....##.##......##.##..J.....#",
		"#............................#",
		"#..J......J.........J.....J..#",
		"##############################"],
	"legend": {
		"a": {"type": "door", "ch": 91}, "b": {"type": "door", "ch": 92},
		"h": {"type": "door", "ch": 93}, "d": {"type": "door", "ch": 94},
		"e": {"type": "door", "ch": 95}, "f": {"type": "door", "ch": 96},
		"v": {"type": "door", "ch": 1}, "p": {"type": "plate", "ch": 1}},
	"weak": [91, 92, 93, 94, 95, 96],
	"guards": [
		{"path": [[3, 6], [26, 6]], "speed": 1.8, "range": 5.5, "fov": 90, "offset": 14},
		{"path": [[24, 12], [7, 12]], "speed": 1.8, "range": 5.5, "fov": 90},
		{"path": [[18, 4], [18, 2], [22, 2], [22, 4]], "speed": 1.4, "range": 5.0, "fov": 90},
		{"path": [[27, 7], [27, 12]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 3},
		{"path": [[14, 7], [14, 12]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 5}],
	"cameras": [],
}


## What this very thing brings (a heist's vault holds fuller bags than any safe outside it).
static func worth(it: Dictionary) -> int:
	return int(it.get("worth", value(it["kind"])))


static func value(kind: String) -> int:
	return int(VALUES.get(kind, 0))


## More loot and a higher goal for a crew: [cell, what] per extra player, on top of DEF's map.
const MORE := [
	[[3, 1, "J"], [5, 4, "J"], [14, 1, "G"], [12, 6, "J"], [20, 6, "J"], [26, 1, "$"], [6, 2, "G"]],
	[[3, 3, "G"], [13, 4, "J"], [16, 12, "J"], [25, 10, "J"], [28, 1, "$"], [22, 1, "G"], [14, 8, "G"]],
	[[10, 3, "G"], [8, 7, "J"], [22, 9, "J"], [27, 7, "G"], [28, 4, "$"], [19, 3, "G"], [6, 12, "J"]],
]

## A second way out at the far end: it only opens while someone stands on a plate back near the
## van. One of you holds it and every run from the far rooms gets short.
const MUSEUM := {
	"name": "Night Museum",
	"about": "The far door is a second way out. Its plate, near your van, opens it for 20 seconds.",
	"opens": {2: "the back door"}, "goals": [6000, 9500, 11500, 13000],
	"rush": true, "target": 6000, "goal": "Carry $6,000 out",
	"hint": "The back door is the short way out: somebody has to hold it open.",
	"loop_seconds": 7200, "max_loops": 1, "par": 1, "par_solo": 1, "theme": "museum", "jail": [12, 9], "hold": 1200,
	"map": [
		"##############################",
		"#J....J#..G...G..#J...$..J#..#",
		"#......#.........#........#..X",
		"#..$...a....J....b........w..X",
		"#J....J#..J...J..#J..G...J#..#",
		"###.######.#####.####.########",
		"#............................#",
		"X..1.........................#",
		"X..2####.##...J...###d###....#",
		"X..3#G...G#.......#$...G#..J.#",
		"X..4#..q..#...J...#.....#....#",
		"#...#######.......#######....#",
		"#.......J..........J.......J.#",
		"#J...........J..............J#",
		"##############################"],
	"legend": {
		"a": {"type": "door", "ch": 91}, "b": {"type": "door", "ch": 92}, "d": {"type": "door", "ch": 93},
		"w": {"type": "door", "ch": 2}, "q": {"type": "plate", "ch": 2}},
	"weak": [91, 92, 93],
	"guards": [
		{"path": [[4, 6], [26, 6]], "speed": 1.8, "range": 5.5, "fov": 90, "offset": 14},
		{"path": [[26, 12], [6, 12]], "speed": 1.8, "range": 5.5, "fov": 90},
		{"path": [[23, 4], [23, 2], [19, 2], [19, 4]], "speed": 1.4, "range": 5.0, "fov": 90},
		{"path": [[27, 7], [27, 12]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 3},
		{"path": [[15, 7], [15, 12]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 5}],
	"cameras": [],
}

## Two doors, one behind the other: the first plate opens the room with the second plate, and that
## one opens the vault. It takes a chain of you.
const CASINO := {
	"name": "Lucky Casino",
	"about": "Two plates in a row: the first opens the counting room, the one inside opens the vault. Each for 20 seconds.",
	"opens": {1: "the counting room", 2: "the vault"}, "goals": [6000, 9500, 11500, 13000],
	"rush": true, "target": 6000, "goal": "Carry $6,000 out",
	"hint": "One holds the first door, one holds the vault, the rest carry.",
	"loop_seconds": 7200, "max_loops": 1, "par": 1, "par_solo": 1, "theme": "casino", "jail": [12, 10], "hold": 1200, "vault": [24, 3],
	"map": [
		"##############################",
		"#G..G..#J....J....J#....#$.$.#",
		"#......#...........#.p..#....#",
		"#..J...a.....$.....v....u.$..#",
		"#J....G#..G.....G..#....#$..$#",
		"####.#######.#################",
		"#............................#",
		"X..1.J...........J...........#",
		"X..2..##e##.......##f##......#",
		"X..3..#G.G#...J...#J.J#...J..#",
		"X..4..#...#.......#.$.#......#",
		"#.....#####.......#####......#",
		"#..J.q.....J..........J....J.#",
		"#............................#",
		"##############################"],
	"legend": {
		"a": {"type": "door", "ch": 91}, "e": {"type": "door", "ch": 92}, "f": {"type": "door", "ch": 93},
		"v": {"type": "door", "ch": 1}, "q": {"type": "plate", "ch": 1},
		"u": {"type": "door", "ch": 2}, "p": {"type": "plate", "ch": 2}},
	"weak": [91, 92, 93],
	"guards": [
		{"path": [[3, 6], [26, 6]], "speed": 1.8, "range": 5.5, "fov": 90, "offset": 14},
		{"path": [[26, 12], [6, 12]], "speed": 1.8, "range": 5.5, "fov": 90},
		{"path": [[9, 2], [17, 2]], "speed": 1.4, "range": 5.0, "fov": 90},
		{"path": [[27, 7], [27, 12]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 3},
		{"path": [[15, 7], [15, 12]], "speed": 1.8, "range": 5.5, "fov": 90, "wake": 5}],
	"cameras": [],
}
const BUILDINGS := [DEF, MUSEUM, CASINO, RushHeist.BANK, RushStatue.GALLERY]
const MORE_BUILDINGS := 1 << 19      # the building number's third bit (RushPvp's round is in between)
const SEED_BITS := 13          # a run's seed: the building number above these bits, the draft's luck below


static func building_of(sd: int) -> int:
	return posmod((sd >> SEED_BITS) & 3 | (4 if sd & MORE_BUILDINGS else 0), BUILDINGS.size())


static func seed_for(building: int) -> int:
	return base(building) | (randi() & ((1 << SEED_BITS) - 1))


## A seed's bits that say which building it is.
static func base(building: int) -> int:
	var b := posmod(building, BUILDINGS.size())
	return ((b & 3) << SEED_BITS) | (MORE_BUILDINGS if b & 4 else 0)


## Extra loot where no list names it: jewels and gold on free floor, a safe in a room.
static func _spots(rows: Array, k: int, jail := Vector2i(-9, -9)) -> Array:
	var free: Array = []
	for y in range(1, rows.size() - 1):
		for x in range(2, String(rows[y]).length() - 2):
			if rows[y][x] == "." and rows[y][x - 1] in ".J" and rows[y][x + 1] in ".J":
				free.append([x, y])
	free.sort_custom(func(a, b): return Level.h3(k + 1, "more%d" % (a[0] * 100 + a[1]), 7) < Level.h3(k + 1, "more%d" % (b[0] * 100 + b[1]), 7))
	var out: Array = []
	for c in free.filter(func(c): return c[1] < 5).slice(0, 1):
		out.append([c[0], c[1], "$"])
	for c in free:
		if maxi(absi(c[0] - jail.x), absi(c[1] - jail.y)) < 2:      # (never in the cell)
			continue
		if out.size() < 7 and not out.any(func(o): return absi(o[0] - c[0]) + absi(o[1] - c[1]) < 3):
			out.append([c[0], c[1], "G" if out.size() % 2 == 0 else "J"])
	return out


static func def_for(crew: int, sd := 0) -> Dictionary:
	var n := clampi(crew, 1, 4)
	var b := building_of(sd)
	if n == 1 and not BUILDINGS[b].get("heist", false):
		return BUILDINGS[b]
	var d: Dictionary = BUILDINGS[b].duplicate(true)
	for k in n - 1:
		for m in MORE[k] if b == 0 else _spots(d["map"], k, Vector2i(d["jail"][0], d["jail"][1])):
			var row: String = d["map"][m[1]]
			assert(row[m[0]] == ".", "loot for a crew goes on free floor")
			d["map"][m[1]] = row.substr(0, m[0]) + m[2] + row.substr(m[0] + 1)
	if d.get("heist", false):
		RushHeist.deal(d, sd, n)
	d["target"] = d["goals"][n - 1]
	d["goal"] = "Carry %s out" % RushUi.money(d["target"])
	return d


## The cards on offer to seat `p` ("A".."D") before the next loop: its own draft.
static func offer_for(seed: int, n: int, p: String, recordings: Array) -> Array:
	if BUILDINGS[building_of(seed)].get("heist", false):
		return ["thief"]
	var taken: Array = recordings.filter(func(r): return r["player"] == p).map(func(r): return String(r.get("power", "")))
	return offer(seed + Gfx.SEATS.find(p) * 104729, n, taken)


## What an echo needs beside its inputs: checked when it comes from another PC (a snapshot).
static func valid_rec(r: Dictionary) -> bool:
	if not (r.get("power") is String) or not (r["power"] == "" or POWERS.has(r["power"])) or typeof(r.get("earned")) != TYPE_INT:
		return false
	for k in ["knocks", "took", "loads", "banked"]:
		if not (r.get(k) is Array) or r[k].size() > 4000:
			return false
	if r["knocks"].any(func(x): return typeof(x) != TYPE_INT) or r["took"].any(func(x): return typeof(x) != TYPE_INT):
		return false
	if r["loads"].any(func(x): return not (x is Array) or x.size() != 2 or typeof(x[0]) != TYPE_INT or typeof(x[1]) != TYPE_FLOAT \
			or not (x[1] > 0.1 and x[1] < 3.0)):
		return false
	return not r["banked"].any(func(x): return not (x is Array) or x.size() != 2 or typeof(x[0]) != TYPE_INT or not (x[1] is Array) \
		or x[1].any(func(i): return typeof(i) != TYPE_INT))


## The three cards on offer before loop `n`: never one you already drafted while others are left.
static func offer(seed: int, n: int, taken: Array) -> Array:
	var left: Array = POWERS.keys().filter(func(k): return not k in taken and k != "thief")
	if left.size() < 3:
		left = POWERS.keys().filter(func(k): return k != "thief")
	left.sort_custom(func(a, b): return Level.h3(seed + n * 7919, "draft" + a + str(n), n) < Level.h3(seed + n * 7919, "draft" + b + str(n), n))
	return left.slice(0, 3)


static func reset(lv: Level) -> void:
	lv.rush_alarm = -1
	lv.rush_dark = 0
	lv.rush_heat = 0
	lv.rush_open.clear()
	lv.rush_bombs.clear()
	lv.rush_clues.clear()
	lv.rush_prints.clear()
	lv.rush_hint = {}
	RushHeist.reset(lv)
	lv.rush_shots.clear()
	lv.rush_by.clear()
	lv.rush_claims.clear()
	for i in lv.items.size():
		lv.items[i]["cool"] = 0
		lv.items[i]["id"] = i
		lv.items[i]["by"] = ""
		lv.items[i]["hot"] = false
	for i in lv.guards.size():
		var g: Dictionary = lv.guards[i]
		g["wake"] = int(lv.def["guards"][i].get("wake", 0))
		g["pos"] = g["pts"][0]
		g["sleep_t"] = NAP if g["wake"] > 0 else 0
		g["hunt"] = -1
		g["lost"] = 0
		g["rest"] = 0
		g["path_t"] = 0
		g["lure"] = 0
		g["cells"] = []


# ---------------------------------------------------------------- bodies

## May `a` take this? An echo only what it took back then, the living only what no echo will.
static func free_for(lv: Level, a: Actor, it: Dictionary) -> bool:
	return String(lv.rush_claims.get(it["id"], "" if not a.is_ghost else "-")) == (a.tag if a.is_ghost else "")


static func speed(a: Actor) -> float:
	if a.cop:
		return RushPvp.speed(a)
	if a.power == "sprinter":
		return 1.5
	if a.is_ghost:
		var k := 1.0
		for l in a.loads:
			if int(l[0]) > a.frame_i:
				break
			k = l[1]
		return k
	return RushStatue.speed(a) if a.held == null else float(WEIGHTS.get(a.held["kind"], 1.0))


## The living, before each recorded frame: how fast it goes. Its echo does the same whatever it
## carries, or it would drift off its route.
static func note_load(a: Actor) -> void:
	var k := speed(a)
	if a.loads.is_empty() or float(a.loads[-1][1]) != k:
		a.loads.append([a.rec_n - 1, k])


static func pocket_max(a: Actor) -> int:
	return 8 if a.power == "magnet" else int(a.level.def.get("pocket", POCKET)) if a.level != null else POCKET


static func loaded(a: Actor) -> bool:
	return a.held != null or not a.pocket.is_empty()


static func alarm(lv: Level, at: Vector2) -> void:
	if lv.rush_alarm >= 0:
		return
	lv.rush_alarm = lv.tick
	lv.events.append("ALARM! Grab what you can and run" if not RushHeist.on(lv) else "The guards know that something is missing")
	lv.sounds.append(["siren", at])


static func knock(lv: Level, a: Actor, by: String) -> void:
	a.down = DOWN
	a.spilled = loaded(a)
	if not a.is_ghost:
		a.knocks.append(a.rec_n)
	a.drill_t = 0
	a.vel = Vector2.ZERO
	a.walking = false
	_spill(lv, a)
	lv.events.append("%s got flattened by %s!" % [a.tag, by])
	lv.sounds.append(["shove", a.position])
	alarm(lv, a.position)


## Everything it carries lands on the floor around it.
static func _spill(lv: Level, a: Actor) -> void:
	lv._drop(a)
	var n := 0
	for it in a.pocket:       # the jewels scatter around the body, on floor only
		var p := a.position + DMath.from_angle(n * 2.1) * 26.0
		it["pos"] = a.position if lv.blocks_item(Level.cell_of(p)) or lv.tile_at(Level.cell_of(p)) != Level.FLOOR else p
		it["gone"] = false
		it["carrier"] = null
		it["cool"] = DOWN + 20
		n += 1
	a.pocket.clear()


# ---------------------------------------------------------------- the rewind, the cell, the alarm

static func can_rewind(a: Actor) -> bool:
	return not a.cop and a.ice == 0 and a.back_cd == 0 and not a.jailed and a.down == 0 and a.hist.size() > 30


## Back to where you were 4 s ago. Only you: what you carry stays behind on the floor.
static func rewind(lv: Level, a: Actor) -> String:
	if not can_rewind(a):
		return ""
	var from := a.position
	var trail := PackedVector2Array([from])
	for i in range(a.hist.size() - 1, -1, -24):
		trail.append(a.hist[i])
	RushPvp.clue(lv, a, trail)
	_spill(lv, a)
	a.position = a.hist[0]
	a.prev_position = a.position
	a.vel = Vector2.ZERO
	a.drill_t = 0
	a.back_cd = BACK_CD
	a.back_yaw = a.looks[0]
	a.rewinds += 1
	a.grab_t = 0
	a.bin = -1
	a.safe = maxi(a.safe, BACK_SAFE)
	a.hist.clear()
	a.looks.clear()
	lv.events.append("%s rewound 4 seconds" % a.tag)
	lv.sounds.append(["rewind", from])
	return "rewind"


## A guard has you: your loot is on the floor and you are in the cell.
static func jail(lv: Level, a: Actor) -> void:
	_spill(lv, a)
	a.caught += 1
	a.bin = -1
	a.jailed = true
	a.jail_t = 0
	a.van_t = 0
	a.drill_t = 0
	a.vel = Vector2.ZERO
	a.walking = false
	var mates: int = maxi(1, lv._actors.size())      # (a corner each: two in the middle were one heap of fur)
	a.position = cell_at(lv) + (DMath.from_angle(TAU * maxi(0, lv._actors.find(a)) / mates) * 11.0 if mates > 1 else Vector2.ZERO)
	a.prev_position = a.position
	a.grab_t = 0
	a.hist.clear()
	a.looks.clear()
	lv.events.append("%s got caught!" % a.tag)
	lv.sounds.append(["cuffs", a.position])
	alarm(lv, a.position)


static func cell_at(lv: Level) -> Vector2:
	return Level.center(Vector2i(lv.def["jail"][0], lv.def["jail"][1]))


## Out of the cell, through the vent: back where you came in, by the van (guard players waited there:
## against them, wherever they are not). (Let out next to the cell,
## people were caught again within seconds, over and over.)
static func _free(lv: Level, a: Actor, how: String) -> void:
	a.jailed = false
	a.safe = SAFE if not lv._actors.any(func(o): return o.cop) else SAFE + 120      # (guard players think ahead)
	a.position = lv.spawns.get(a.player, cell_at(lv)) if not lv._actors.any(func(o): return o.cop) else RushPvp.vent(lv, a)
	a.prev_position = a.position
	a.hist.clear()
	a.looks.clear()
	lv.events.append("%s %s" % [a.tag, how])
	lv.sounds.append(["unlock", a.position])


## A guard got hold of somebody: a moment in which a rewind, or a friend's shove, still helps.
static func _grabs(lv: Level, actors: Array) -> void:
	for a in actors:
		if a.grab_t <= 0:
			continue
		var g: Dictionary = lv.guards[a.grab_by] if a.grab_cop < 0 else {}
		var by: Actor = actors[a.grab_cop] if a.grab_cop >= 0 else null
		if by.down > 0 if by != null else int(g["sleep_t"]) > 0:
			a.grab_t = 0
			a.safe = 90
			lv.events.append("%s slipped free" % a.tag)
			continue
		a.grab_t -= 1
		if a.grab_t == 0:
			jail(lv, a)
			a.ice = 0
			if by != null:
				by.nabbed += 1
				if a.ice_cd > 0 and a.iced_by >= 0 and actors[a.iced_by] != by:
					actors[a.iced_by].assists += 1
					lv.events.append("%s helped with a freeze" % actors[a.iced_by].tag)
			# (the others lose sight of you too: no second grab right after the first)
			for o in lv.guards:
				if by == null and is_same(o, g) or int(o["hunt"]) == actors.find(a):
					o["rest"] = maxi(int(o["rest"]), GLOAT)
					o["hunt"] = -1
					o["alert_t"] = 0


## What a building may set for itself (a heist lasts longer): tries alone, and the cell's lock in ticks.
static func tries(lv: Level) -> int:
	return lv.def.get("tries", LIVES)


static func cell_self(lv: Level) -> int:
	return lv.def.get("cell", CELL_SELF) if lv._actors.size() < 2 else CELL_CREW


## A guard player stands at the cell and looks at it: picking the lock unseen takes patience.
static func watched(lv: Level) -> bool:
	var at := cell_at(lv)
	return lv._actors.any(func(c): return c.cop and c.down == 0 and c.position.distance_to(at) < WATCH * Level.TILE \
		and (c.position.distance_to(at) < 20.0 or (at - c.position).normalized().dot(c.facing) > 0.5) and lv._reach(c.position, at))


## The cell's lock: you pick it yourself (hold E); a friend outside makes it much quicker.
static func _cell(lv: Level, actors: Array) -> void:
	var inside: Array = actors.filter(func(a): return a.jailed)
	if inside.is_empty():
		return
	var help: bool = actors.any(func(a): return not a.cop and not a.jailed and a.use_held and a.position.distance_to(cell_at(lv)) < 1.8 * Level.TILE)
	var slow: bool = not help and lv.tick % WATCHED != 0 and watched(lv)
	for a in inside:
		if help or (a.use_held and not slow):      # (let go: the lock stays as far as it is)
			a.jail_t += 1
		if help:
			a.jail_t += CELL_HELP
		if a.jail_t >= cell_self(lv):
			_free(lv, a, "got out of the cell" if help else "picked the lock of the cell")


## Guards win: everyone is in the cell at once. Alone: the third time. Guard players need their
## number of catches (RushPvp.goal).
static func lost(lives: Array, gone: Array) -> bool:
	var thieves: Array = lives.filter(func(a): return not a.cop)
	if thieves.size() < lives.size():
		if RushHeist.on(lives[0].level):      # (a heist: when everybody is in the cell at once)
			var left: Array = range(lives.size()).filter(func(i): return not lives[i].cop and (i >= gone.size() or not gone[i]))
			if left.size() == 1:      # (alone: the third time, as without guard players)
				return lives[left[0]].caught >= tries(lives[0].level)
			return left.all(func(i): return lives[i].jailed)
		if RushPvp.catches(lives) >= RushPvp.goal(lives):
			return true
	elif thieves.size() == 1 and thieves[0].caught >= tries(lives[0].level):
		return true
	if lives.size() == 1:
		return false
	var here: Array = []
	for i in lives.size():
		if not lives[i].cop and (i >= gone.size() or not gone[i]):
			here.append(lives[i])
	if here.is_empty():
		return thieves.size() < lives.size()      # (the last thief left: the guards win)
	return thieves.size() == lives.size() and here.all(func(a): return a.jailed)


## 1 (quiet) to 5: each step makes every guard faster and sharper, and at 3 and 5 one wakes up.
static func level_of(lv: Level) -> int:
	return mini(5, 1 + lv.rush_heat / int(lv.def.get("heat", HEAT)))


static func _heat(lv: Level, n: int) -> void:
	var was := level_of(lv)
	lv.rush_heat += n
	var now := level_of(lv)
	if now == was:
		return
	lv.events.append("Alarm level %d" % now)
	lv.sounds.append(["siren", cell_at(lv)])
	for g in lv.guards:
		if int(g["wake"]) > 0 and int(g["wake"]) <= now and int(g["sleep_t"]) > NAP / 2:
			g["sleep_t"] = 0
			lv.events.append("One of the guards woke up")


static func stun(lv: Level, g: Dictionary, who: String) -> void:
	if int(g["sleep_t"]) > 0:
		return
	g["sleep_t"] = int(lv.def.get("stun", STUN))
	g["hunt"] = -1
	g["alert_t"] = 0
	lv.events.append("%s flattened a guard" % who)
	lv.sounds.append(["shove", g["pos"]])


## The throw key with empty hands. Bomber: the bomb. Everyone: shove the guard in front (short).
static func shove_wait(lv: Level) -> int:      # (alone against several guards: your arms are quicker)
	return SHOVE_CD if lv._actors.filter(func(o): return not o.cop).size() != 1 else SHOVE_CD / 2


static func can_shove(lv: Level, a: Actor) -> bool:
	if a.cop or a.shove_cd > 0:
		return false
	for g in lv.guards:
		if int(g["sleep_t"]) == 0 and _ahead(lv, a, g["pos"]):
			return true
	return a.safe == 0 and lv._actors.any(func(c): return c.cop and c.down == 0 and c.safe == 0 and _ahead(lv, a, c.position))


static func _ahead(lv: Level, a: Actor, at: Vector2) -> bool:
	var to := at - a.position
	return to.length() < SHOVE and to.normalized().dot(a.facing) > 0.5 and lv._reach(a.position, at)


static func act(lv: Level, a: Actor) -> String:
	if a.cop:
		return RushPvp.act(a)
	if a.power == "bomber" and not a.bombed and a.held == null:
		a.bombed = true
		a.bomb_cd = 1200
		lv.rush_bombs.append({"pos": a.position + a.facing * 18.0, "t": FUSE, "by": a.tag})
		if lv.blocks_item(Level.cell_of(lv.rush_bombs[-1]["pos"])):
			lv.rush_bombs[-1]["pos"] = a.position
		lv.events.append("%s lit a bomb" % a.tag)
		lv.sounds.append(["throw", a.position])
		return "bomb"
	if a.shove_cd > 0:
		return ""
	var hit := false
	for g in lv.guards:      # (two in front of you: both go down)
		if int(g["sleep_t"]) == 0 and _ahead(lv, a, g["pos"]):
			hit = true
			a.floored += 1
			stun(lv, g, a.tag)
	if hit:
		a.shove_cd = shove_wait(lv)
		return "shove"
	for c in lv._actors:
		var to: Vector2 = c.position - a.position
		if c.cop and c.down == 0 and c.safe == 0 and a.safe == 0 and to.length() < SHOVE and to.normalized().dot(a.facing) > 0.5 and lv._reach(a.position, c.position):
			a.shove_cd = SHOVE_CD
			a.floored += 1
			RushPvp.floor_cop(lv, c, a.tag)
			return "shove"
	lv.sounds.append(["throw", a.position])      # (into thin air: you hear that you missed)
	return ""


# ---------------------------------------------------------------- the tick

static func step(lv: Level, actors: Array) -> void:
	lv._actors = actors
	for a in actors:
		if a.down > 0:
			a.down -= 1
			if a.down == 0:
				a.safe = SAFE
		elif a.safe > 0:
			a.safe -= 1
		a.back_cd = maxi(0, a.back_cd - 1)
		a.bomb_cd = maxi(0, a.bomb_cd - 1)
		a.bombed = a.bomb_cd > 0
		if not a.jailed:
			a.hist.append(a.position)
			a.looks.append(DMath.angle(a.facing))
			if a.hist.size() > BACK:
				a.hist.remove_at(0)
				a.looks.remove_at(0)
	for it in lv.items:
		it["cool"] = maxi(0, int(it["cool"]) - 1)
	# a plate holds its door open a while after you step off: time to get there alone
	for p in lv.plates:
		if actors.any(func(a): return not a.cop and not a.jailed and a.cell() == p["cell"]):
			lv.rush_open[p["ch"]] = lv.tick + int(lv.def.get("hold", DOOR))
	for ch in lv.rush_open:
		if int(lv.rush_open[ch]) > lv.tick:
			lv.latched[ch] = true
		else:
			lv.latched.erase(ch)
	lv._update_world(actors)
	RushPvp.step(lv, actors)
	_grabs(lv, actors)
	_cell(lv, actors)
	RushHeist.push_out(lv, actors)
	RushHeist.step(lv, actors)
	for it in lv.items:      # the first touch of every piece of loot counts towards the alarm
		if not it["hot"] and (it["carrier"] != null or String(it["by"]) != "") and worth(it) > 0:
			it["hot"] = true
			for a in actors:
				if a.tag == it["by"]:
					RushPvp.clue(lv, a, PackedVector2Array([a.position]))
			_heat(lv, {"gem": 1, "gold": 2, "loot": 4}.get(it["kind"], 1))
	for a in actors:
		if a.is_ghost and a.down == 0 and not a.knocks.is_empty() and a.frame_i >= int(a.knocks[0]):
			a.knocks.pop_front()
			knock(lv, a, "a guard")
	for b in lv.rush_bombs:
		b["t"] -= 1
		if b["t"] == 0:
			_boom(lv, b)
	lv.rush_bombs = lv.rush_bombs.filter(func(b): return b["t"] > -30)
	for it in lv.items:
		_flying(lv, it)
	for a in actors:
		if a.down == 0 and not a.jailed and not a.cop:
			_hands(lv, a)
			if not a.is_ghost:
				_bank(lv, a)
		if a.is_ghost:      # an echo's deliveries are recorded: its income never changes
			while not a.banked.is_empty() and a.frame_i >= int(a.banked[0][0]):
				var ids: Array = a.banked.pop_front()[1]
				if a.held != null and a.held["id"] in ids:
					a.held = null
				a.pocket = a.pocket.filter(func(it): return not it["id"] in ids)
				_credit(lv, a, lv.items.filter(func(it): return it["id"] in ids))
	for g in lv.guards:
		if g["state"] == Level.G_PATROL and int(g["sleep_t"]) == 0:
			g["clock"] += 1
	lv.tick += 1


static func _hands(lv: Level, a: Actor) -> void:
	# jewels: by touch, straight into the pocket
	var reach := 3.5 * Level.TILE if a.power == "magnet" else 22.0
	for it in lv.items:
		if it["kind"] != "gem" or it["gone"] or it["carrier"] != null:
			continue
		if int(it.get("cool", 0)) > 0 and a.power != "magnet":
			continue
		var d: float = a.position.distance_to(it["pos"])
		if d > reach or a.pocket.size() >= pocket_max(a) or not free_for(lv, a, it) or not lv._reach(a.position, it["pos"]):
			continue
		if d > 22.0:
			it["pos"] = (it["pos"] as Vector2).move_toward(a.position, 6.0)
			continue
		it["gone"] = true
		it["by"] = a.tag
		a.pocket.append(it)
		lv.sounds.append(["coin", a.position])
		alarm(lv, a.position)
	# a safe: hold E (a Safecracker only has to stand there)
	var safe = lv.locked_safe_near(a) if a.held == null else null
	if safe == null or not (a.use_held or a.power == "cracker"):
		a.drill_t = maxi(0, a.drill_t - 1)      # (let go for a moment: most of it is still there)
	else:
		a.drill_t += 1
		if a.drill_t >= (1 if a.power == "cracker" else CRACK):
			a.drill_t = 0
			safe["locked"] = false
			lv.events.append("%s opened a safe" % a.tag)
			lv.sounds.append(["unlock", a.position])
			alarm(lv, a.position)
	# a locked door from the inside: push (nobody is ever locked in)
	for dr in lv.doors:
		if not dr["open"] and not dr["chs"][0] in lv.def["weak"] and not lv.def.has("drill") and a.walking and lv._near(a, dr["cell"], 1.5) \
				and lv._inside_of(dr["cell"], a.cell(), lv.plates.filter(func(p): return p["ch"] in dr["chs"])):
			lv.rush_open[dr["chs"][0]] = lv.tick + int(lv.def.get("hold", DOOR))
			lv.latched[dr["chs"][0]] = true
			lv.events.append("%s pushed open a door%s" % [a.tag, where(lv, dr["cell"])])
			lv.sounds.append(["unlock", a.position])
	if a.power == "bruiser" and a.walking:
		for dr in lv.doors:
			if not dr["open"] and dr["chs"][0] in lv.def["weak"] and a.position.distance_to(Level.center(dr["cell"])) < 1.05 * Level.TILE:
				_burst(lv, dr, a.tag)


## " (north-east)": which part of the building (the compass on top of the screen shows the way).
static func where(lv: Level, c: Vector2i) -> String:
	var ns := "north" if c.y < lv.h / 3.0 else ("south" if c.y >= lv.h * 2.0 / 3.0 else "")
	var ew := "west" if c.x < lv.w / 3.0 else ("east" if c.x >= lv.w * 2.0 / 3.0 else "")
	return " (%s)" % (ns + "-" + ew if ns != "" and ew != "" else ns + ew if ns + ew != "" else "middle")


static func _burst(lv: Level, dr: Dictionary, who: String) -> void:
	lv.latched[dr["chs"][0]] = true
	lv.events.append("%s smashed a door%s" % [who, where(lv, dr["cell"])])
	lv.sounds.append(["drop", Level.center(dr["cell"])])


## Thrown or dropped loot: in the van it counts for whoever threw it, and it flattens a guard.
static func _flying(lv: Level, it: Dictionary) -> void:
	if it["gone"] or it["carrier"] != null or it["locked"] or String(it.get("by", "")) == "" or worth(it) <= 0:
		return
	if float(it.get("fly", 0.0)) > 0.0:
		for g in lv.guards:
			if int(g["sleep_t"]) == 0 and (g["pos"] as Vector2).distance_to(it["pos"]) < 26.0:
				stun(lv, g, String(it["by"]))
				it["fly"] = 0.0
		for c in lv._actors:
			if c.cop and c.down == 0 and c.position.distance_to(it["pos"]) < 26.0:
				RushPvp.floor_cop(lv, c, String(it["by"]))
				it["fly"] = 0.0
	if not near_van(lv, it["pos"]):
		return
	for a in lv._actors:
		if a.tag == it["by"] and not a.is_ghost:
			_credit(lv, a, [it])
			return


static func _credit(lv: Level, a: Actor, loot: Array) -> void:
	var sum := 0
	for it in loot:
		sum += worth(it)
		it["gone"] = true
		it["carrier"] = null
		it["fly"] = 0.0
		if not it["id"] in a.took:
			a.took.append(it["id"])
	if not a.is_ghost:
		a.banked.append([a.rec_n, loot.map(func(it): return it["id"])])
	lv.haul += sum
	lv.rush_by[a.tag] = int(lv.rush_by.get(a.tag, 0)) + sum
	lv.events.append("%s put %s in the van" % [a.tag, RushUi.money(sum)])
	lv.sounds.append(["coin", a.position])


## At the van: it takes your loot, and no guard touches you.
static func at_van(lv: Level, a: Actor) -> bool:
	return near_van(lv, a.position) and not RushPvp.overstayed(a)


## The way out to run to: the nearest one that is open (the van, or a back door held open).
## soon: channels of doors an echo opens in a moment (for the HUD).
static func nearest_exit(lv: Level, p: Vector2, soon: Array = []) -> Vector2:
	var best := Level.center(lv.exit_cells[1])
	var bd := INF
	for c in lv.exit_cells:
		var at := Level.center(c)
		var shut: bool = lv.doors.any(func(dr): return not dr["open"] and not dr["chs"][0] in lv.def["weak"] and not dr["chs"][0] in soon \
			and Level.center(dr["cell"]).distance_to(at) < 4.5 * Level.TILE)
		if not shut and p.distance_to(at) < bd:
			bd = p.distance_to(at)
			best = at
	return best


static func near_van(lv: Level, p: Vector2) -> bool:
	for c in lv.exit_cells:
		if p.distance_to(Level.center(c)) < 1.6 * Level.TILE:
			return true
	return false


static func _bank(lv: Level, a: Actor) -> void:
	if not near_van(lv, a.position) or not loaded(a):
		return
	var loot: Array = a.pocket.duplicate()
	if a.held != null and worth(a.held) > 0:
		loot.append(a.held)
		a.held = null
	a.pocket.clear()
	if not loot.is_empty():
		_credit(lv, a, loot)


## When each echo stands on a plate: [[its tag, from tick, to tick, the plate's channel], ...], a
## second or longer.
static func holds(lv: Level, recordings: Array) -> Array:
	var out: Array = []
	for r in recordings:
		var path: PackedVector2Array = r["path"]
		var from := -1
		for i in path.size() + 1:
			var on: bool = i < path.size() and lv.plates.any(func(p): return p["cell"] == Level.cell_of(path[i]))
			if on and from < 0:
				from = i
			elif not on and from >= 0:
				if i - from >= 60:
					out.append([String(r["player"]) + str(r["loop"]), from, i, lv.plates.filter(func(p): return p["cell"] == Level.cell_of(path[from]))[0]["ch"]])
				from = -1
	return out


static func _boom(lv: Level, b: Dictionary) -> void:
	var at: Vector2 = b["pos"]
	lv.events.append("BOOM!")
	lv.sounds.append(["land_heavy", at])
	lv.sounds.append(["clunk", at])
	alarm(lv, at)
	for dr in lv.doors:
		if not lv.latched.has(dr["chs"][0]) and at.distance_to(Level.center(dr["cell"])) < BLAST:
			lv.latched[dr["chs"][0]] = true
	for it in lv.items:
		if it["locked"] and not lv.rush_claims.has(it["id"]) and at.distance_to(it["pos"]) < BLAST:
			it["locked"] = false
	for g in lv.guards:
		if at.distance_to(g["pos"]) < BLAST + 16.0:
			stun(lv, g, b["by"])
	for c in lv._actors:
		if c.cop and at.distance_to(c.position) < BLAST + 16.0:
			RushPvp.floor_cop(lv, c, b["by"])


# ---------------------------------------------------------------- guards

## Patrol -> hunt whoever he sees (or, after the alarm, whoever is near) -> back to his round.
static func guard(lv: Level, g: Dictionary, actors: Array) -> void:
	g["prev"] = g["pos"]
	g["watching"] = null
	if int(g["sleep_t"]) > 0:
		g["sleep_t"] = int(g["sleep_t"]) - 1
		return
	if int(g["rest"]) > 0:
		g["rest"] = int(g["rest"]) - 1
		return
	var lvl := level_of(lv)
	var seen := -1
	var best := INF
	for i in actors.size():
		var a: Actor = actors[i]
		if a.cop or a.down > 0 or a.jailed or a.grab_t > 0 or a.safe > 0 or (a.bin >= 0 and not a.bin_seen) or at_van(lv, a) or (a.power == "sneak" and not loaded(a)):
			continue
		var to: Vector2 = a.position - g["pos"]
		var d := to.length()
		var rng: float = g["range"] * (1.0 + 0.1 * (lvl - 1)) * (0.5 if lv.tick < CALM else 1.0) * (RushHeist.DIM if lv.rush_dark > 0 else 1.0)
		if d > rng or d >= best:
			continue
		if d > 48.0 and absf(wrapf(DMath.angle(to) - DMath.angle(g["dir"]), -PI, PI)) > float(g["fov"]) * 0.5:
			continue
		if not lv._clear_line(g["pos"], a.position):
			continue
		best = d
		seen = i
	if seen >= 0:
		g["lure"] = 0
		if int(g["hunt"]) < 0:
			lv.sounds.append(["huh", g["pos"]])
			_heat(lv, 1)
		g["hunt"] = seen
		g["lost"] = 150
		g["alert_t"] = 30
		g["watching"] = actors[seen]
		g["target"] = actors[seen].position
	elif int(g["hunt"]) >= 0:
		g["lost"] = int(g["lost"]) - 1
		if int(g["lost"]) <= 0:
			g["hunt"] = -1
			g["alert_t"] = 0
	var hunting := int(g["hunt"]) >= 0
	if not hunting:      # (the "!" is only for a guard who is after somebody now: it used to stay on for the whole round)
		g["alert_t"] = 0
	if hunting:
		if g["state"] == Level.G_PATROL:
			g["home"] = g["pos"]
		g["state"] = Level.G_INVESTIGATE
		_run(lv, g, g["target"], 1.16 + 0.07 * (lvl - 1))
		for i in actors.size():
			var a: Actor = actors[i]
			if not a.cop and a.down == 0 and not a.jailed and a.grab_t == 0 and (a.bin < 0 or a.bin_seen) and a.position.distance_to(g["pos"]) < 20.0 and lv._reach(g["pos"], a.position):
				if a.power == "bruiser" and charging(a):
					_charge(lv, a, g)
				elif a.is_ghost:
					g["rest"] = 70         # he grabs thin air and looks silly for a moment
					g["hunt"] = -1
				elif a.safe == 0 and not at_van(lv, a) and not (a.power == "sneak" and not loaded(a)):
					a.bin = -1
					a.grab_t = GRAB
					a.grab_by = lv.guards.find(g)
					a.grab_cop = -1
					g["rest"] = GRAB + 30
					lv.events.append("%s got grabbed!" % a.tag)
					lv.sounds.append(["crew_eep", a.position])
				return
	elif int(g.get("lure", 0)) > 0:      # (a noise he goes to look at)
		g["lure"] = int(g["lure"]) - 1
		_run(lv, g, g["target"], 1.0)
	elif g["state"] != Level.G_PATROL:
		if _run(lv, g, g["home"], 1.0):
			g["state"] = Level.G_PATROL
	else:
		var pose := lv.guard_pose(g, g["clock"])
		g["pos"] = pose[0]
		g["dir"] = pose[1]
		for a in actors:      # a Bruiser walks straight through him
			if a.power == "bruiser" and charging(a) and a.position.distance_to(g["pos"]) < 20.0:
				_charge(lv, a, g)


static func charging(a: Actor) -> bool:
	return a.sprinting and a.shove_cd == 0 and not a.jailed and a.grab_t == 0


static func _charge(lv: Level, a: Actor, g: Dictionary) -> void:
	a.shove_cd = CHARGE_CD
	a.floored += 1
	stun(lv, g, a.tag)


## One tick toward `to` at `k` x walking pace: straight when the way is clear, else along cells.
static func _run(lv: Level, g: Dictionary, to: Vector2, k: float) -> bool:
	var left := Actor.WALK * k
	var aim := to
	if not lv._clear_line(g["pos"], to):
		g["path_t"] = int(g["path_t"]) - 1
		if int(g["path_t"]) <= 0 or (g["cells"] as Array).is_empty():
			g["cells"] = lv._guard_route(Level.cell_of(g["pos"]), Level.cell_of(to), 60)
			g["path_t"] = 20
			if (g["cells"] as Array).size() > 1:      # (not back to the middle of the tile he is on: every new plan pulled him back there, for ever)
				g["cells"].pop_front()
		while not (g["cells"] as Array).is_empty() and (g["pos"] as Vector2).distance_to(g["cells"][0]) < 3.0:
			g["cells"].pop_front()
		if (g["cells"] as Array).is_empty():
			return (g["pos"] as Vector2).distance_to(to) < 6.0
		aim = g["cells"][0]
	else:
		g["cells"] = []
	var d: Vector2 = aim - g["pos"]
	if d.length() <= left:
		g["pos"] = aim
	else:
		g["dir"] = d.normalized()
		g["pos"] = RushHeist.round_bin(lv, g["pos"], g["dir"] * left, to)
	return (g["pos"] as Vector2).distance_to(to) < 6.0


static func hash_into(lv: Level, parts: Array) -> void:
	parts.append(lv.rush_alarm)
	parts.append(lv.rush_dark)
	parts.append(lv.rush_heat)
	for a in lv._actors:
		parts.append(a.grab_t)
	RushPvp.hash_into(lv, parts)
	RushHeist.hash_into(lv, parts)
	for b in lv.rush_bombs:
		parts.append(int(b["t"]) + 100)
	for a in lv._actors:
		parts.append(a.down * 7 + a.safe * 3 + a.pocket.size() + a.back_cd * 5 + a.jail_t * 11 + int(a.jailed) * 13)
	for g in lv.guards:
		parts.append(int(g["pos"].x * 4.0) + int(g["sleep_t"]) + int(g["hunt"]))
