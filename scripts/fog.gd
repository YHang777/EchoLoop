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
# bought intel (progression.gd): drawn on this PC's tablet only, never read by the sim
const I_BLUEPRINT := 1          # the whole layout is scouted from the start (secrets stay hidden)
const I_GUARDS := 2             # guard routes + where every guard is
const I_CAMS := 4               # every camera and its cone
const I_TIP := 8                # one secret's location is marked
var intel := 0
var range_tiles := RANGE        # how far the crew maps (game modes: Lights Out maps only up close)
var tip := Vector2i(-1, -1)     # the secret the Insider Tip points at
var _bp_for := 0                # instance id of the Level whose tablet mask already shows the Blueprint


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
	intel = 0
	tip = Vector2i(-1, -1)
	_bp_for = 0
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


var read := {}                 # code clues (screen / sticky note cells) this player has stood at and read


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
		while d < range_tiles * Level.TILE:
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
	if lv.dev != null:
		sources.append_array(lv.dev.sources())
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


# ---------------------------------------------------------------- intel (visual only)

## Applies bought intel to this tablet (drawn by draw_intel()). Blueprint shows the layout
## (floor and walls) but nothing in it: devices, loot, cameras and secrets stay unscouted.
func apply_intel(mask: int) -> void:
	intel = mask
	_bp_for = 0
	if level == null or seen.size() != w * h:
		return
	tip = Vector2i(-1, -1)
	if mask & I_TIP:
		var cells: Array = level.secrets.keys()
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		for c in cells:
			if not found.has(c):
				tip = c
				break
	version += 1


## Called at the end of Level._draw() (the tablet map), drawing onto the level canvas.
func draw_intel(lv, t: float) -> void:
	if intel & I_BLUEPRINT and _bp_for != lv.get_instance_id() and lv.get("_mask_img") != null:
		# the layout: lift the tablet's fog mask everywhere (floor and walls show), without
		# marking anything as scouted (doors, devices, loot and secrets stay unknown)
		_bp_for = lv.get_instance_id()
		for i in w * h:
			lv._unmask(i)
		lv._mask_tex.update(lv._mask_img)
		version += 1
	if intel & I_GUARDS:
		for g in lv.guards:
			var pts: Array = g["pts"]
			for i in range(1, pts.size()):
				lv._dashed(pts[i - 1], pts[i], Color(1.0, 0.42, 0.36, 0.5), 0.0)
			for p in pts:
				lv.draw_circle(p, 2.5, Color(1.0, 0.42, 0.36, 0.7))
			var gc := Level.cell_of(g["pos"])
			if not is_visible(gc):
				lv.draw_guard_view(g, Color(1, 0.3, 0.25, 0.09))
				lv._draw_guard(g, t)
				lv.draw_arc(g["pos"], 15.0, 0, TAU, 20, Color(1.0, 0.42, 0.36, 0.6), 1.5)
	if intel & I_CAMS:
		for c in lv.cams:
			if lv._known(Level.cell_of(c["pos"])):
				continue          # already drawn by the level
			if c["on"]:
				lv._draw_cone(c["pos"], c["angle"], c["fov"], c["range"], Color(1, 0.9, 0.3, 0.12))
			lv._draw_camera(c, t)
	if intel & I_TIP and tip.x >= 0 and hidden(tip):
		var p := Level.center(tip)
		var pulse := 0.5 + 0.5 * sin(t * 4.0)
		lv.draw_circle(p, 20.0, Color(Gfx.GOLD, 0.18 + 0.1 * pulse))
		lv.draw_arc(p, 24.0 + pulse * 7.0, 0, TAU, 32, Color(Gfx.GOLD, 0.9 - 0.4 * pulse), 3.0)
		Gfx.text_c(lv, Gfx.heading(), p + Vector2(0, 8), "?", 24, Gfx.GOLD)
		Gfx.text_c(lv, Gfx.bold(), p + Vector2(0, -36), "INSIDER TIP", 16, Color(Gfx.GOLD, 0.95))
