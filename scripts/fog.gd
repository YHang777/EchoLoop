class_name Fog
extends RefCounted
## Fog of war for the planning tablet. Visual only: the simulation never reads it.
## Every cell any crew member (live or ghost) has had a clear line to, within RANGE
## tiles, is remembered for the whole attempt (kept across loops and undo, cleared
## when the heist is restarted). Secret passages and switch -> door links stay off
## the tablet until someone has actually seen them work.

const RANGE := 7.0          # tiles
const RAYS := 64
const STEP := 10.0          # px along a ray

var level: Level
var w := 0
var h := 0
var seen := PackedByteArray()   # remembered for the attempt
var now := PackedByteArray()    # visible at the last update
var found := {}                 # secret cell -> true
var links := {}                 # "sx,sy>tx,ty" -> true (discovered cause -> effect)
var version := 0                # bumps whenever the remembered map changes (tablet redraw)
var fresh := PackedInt32Array() # cells newly seen since the tablet last looked (incremental fog mask)
var _cache := {}                # "cell|doors" -> PackedInt32Array of visible cell indices


func setup(lv: Level) -> void:
	level = lv
	w = lv.w
	h = lv.h
	seen = PackedByteArray()
	seen.resize(w * h)
	now = PackedByteArray()
	now.resize(w * h)
	found.clear()
	links.clear()
	_cache.clear()
	fresh = PackedInt32Array()
	# the exit you came in through is known from the start
	var e := entry_exit(lv)
	if e.x >= 0:
		seen[e.y * w + e.x] = 1
	version += 1


## The exit nearest seat A's spawn: the way the crew came in.
static func entry_exit(lv: Level) -> Vector2i:
	var best := Vector2i(-1, -1)
	var sp: Vector2 = lv.spawns.get("A", Vector2.ZERO)
	for c in lv.exit_cells:
		if best.x < 0 or Level.center(c).distance_to(sp) < Level.center(best).distance_to(sp):
			best = c
	return best


## Same attempt, rebuilt Level object (undo / next loop keep the memory).
func rebind(lv: Level) -> void:
	level = lv


func is_seen(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h and seen[c.y * w + c.x] == 1


func is_visible(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h and now[c.y * w + c.x] == 1


## A secret shows as plain wall until found.
func hidden(c: Vector2i) -> bool:
	return level.secrets.has(c) and not found.has(c)


func link_known(src: Vector2i, dst: Vector2i) -> bool:
	return links.has(_lk(src, dst))


static func _lk(a: Vector2i, b: Vector2i) -> String:
	return "%d,%d>%d,%d" % [a.x, a.y, b.x, b.y]


func reveal(actors: Array) -> void:
	if level == null or seen.size() != w * h:
		return
	now.fill(0)
	var sig := _door_sig()
	if _cache.size() > 6000:
		_cache.clear()
	for a in actors:
		if a == null or not is_instance_valid(a):
			continue
		var c: Vector2i = a.cell()
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
			push_warning("fog: %s off the map at %s (w=%d h=%d)" % [a.tag, c, w, h])
			continue
		var key := "%d,%d|%s" % [c.x, c.y, sig]
		var cells: PackedInt32Array = _cache.get(key, PackedInt32Array())
		if cells.is_empty():
			cells = _cast(Level.center(c))
			_cache[key] = cells
		for i in cells:
			now[i] = 1
			if seen[i] == 0:
				seen[i] = 1
				fresh.append(i)
				version += 1
	_discover()


func _door_sig() -> String:
	var s := ""
	for d in level.doors:
		s += "1" if d["open"] else "0"
	for l in level.locks:
		s += "1" if l["open"] else "0"
	return s


func _cast(p: Vector2) -> PackedInt32Array:
	var got := {}
	var c0 := Level.cell_of(p)
	got[c0.y * w + c0.x] = true
	for i in RAYS:
		var dir := Vector2.from_angle(TAU * i / RAYS)
		var d := STEP
		while d < RANGE * Level.TILE:
			var c := Level.cell_of(p + dir * d)
			if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
				break
			got[c.y * w + c.x] = true
			if level.blocks_sight(c):
				break
			d += STEP
	return PackedInt32Array(got.keys())


## Secrets are found when they visibly work; links when the effect is seen while the cause is known.
func _discover() -> void:
	for d in level.doors:
		if level.secrets.has(d["cell"]) and d["open"] and is_visible(d["cell"]):
			_find(d["cell"])
	for b in level.buttons:
		if level.secrets.has(b["cell"]) and b["timer"] > 0:
			_find(b["cell"])
	for l in level.levers:
		if level.secrets.has(l["cell"]) and l["on"]:
			_find(l["cell"])
	for v in level.vents:
		if level.secrets.has(v["cell"]) and v["uses"] > 0:
			_find(v["cell"])
	for ln in level_links():
		var on: bool = level.channels.get(ln[2], false)
		if not on or hidden(ln[0]) or hidden(ln[1]):
			continue
		if is_seen(ln[0]) and is_visible(ln[1]):
			if not links.has(_lk(ln[0], ln[1])):
				links[_lk(ln[0], ln[1])] = true
				version += 1


func _find(c: Vector2i) -> void:
	if not found.has(c):
		found[c] = true
		version += 1


## Every cause -> effect pair in the level: [source cell, target cell, channel].
func level_links() -> Array:
	return Fog.links_of(level)


static func links_of(lv: Level) -> Array:
	var sources: Array = []
	for p in lv.plates: sources.append([p["cell"], p["ch"]])
	for b in lv.buttons: sources.append([b["cell"], b["ch"]])
	for l in lv.levers: sources.append([l["cell"], l["ch"]])
	for d in lv.dualkeys: sources.append([d["cell"], d["ch"]])
	for k in lv.keypads: sources.append([k["cell"], k["ch"]])
	for wh in lv.wheels: sources.append([wh["cell"], wh["ch"]])
	for dm in lv.deadmen: sources.append([dm["cell"], dm["ch"]])
	var targets: Array = []
	for d in lv.doors:
		for ch in d["chs"]:
			targets.append([d["cell"], ch])
	for z in lv.lasers:
		for ch in z.get("chs", [z["ch"]]):
			targets.append([z["cell"], ch])
	for c in lv.cams:
		if c["ch"] != 0:
			targets.append([Level.cell_of(c["pos"]), c["ch"]])
	var out: Array = []
	for s in sources:
		for t in targets:
			if s[1] == t[1]:
				out.append([s[0], t[0], s[1]])
	return out
