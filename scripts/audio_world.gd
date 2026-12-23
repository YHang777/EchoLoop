class_name AudioWorld
extends RefCounted
## What the level grid tells the audio (presentation only: reads Level, writes nothing).
##  - walls(a, b): how many sight-blocking cells (walls, shut doors) lie between two cells, on a
##    grid line (Bresenham), capped at 3. Cached per cell pair; the director asks at 10 Hz for
##    the voices that are playing, never per frame, never a physics raycast.
##  - openness(c): 0..1, how much floor surrounds a cell (a duct .. a great hall), cached per cell.
##  - room(c): what kind of room the listener stands in ("vault", "office", "hall", ""), cached.

const CAP := 3

var level: Level
var _walls := {}
var _open := {}
var _room := {}
var _safe := Vector2i(-99, -99)
var _offices: Array = []


func _init(lv: Level) -> void:
	level = lv
	var gen: Dictionary = lv.def.get("gen", {})
	if gen.has("safe") and gen["safe"] is Vector2i:
		_safe = gen["safe"]
	else:
		for it in lv.items:
			if it["kind"] == "loot":
				_safe = Level.cell_of(it["start"]) if it.has("start") else Level.cell_of(it["pos"])
				break
	_offices = lv.terminals.duplicate()


func walls(a: Vector2i, b: Vector2i) -> int:
	if a == b or not is_instance_valid(level):     # (the level was freed: a voice outlived it)
		return 0
	var key := (a.x * 4096 + a.y) * 16777216 + b.x * 4096 + b.y
	if _walls.has(key):
		return _walls[key]
	if _walls.size() > 8192:
		_walls.clear()
	var n := 0
	var x0 := a.x
	var y0 := a.y
	var dx := absi(b.x - x0)
	var dy := -absi(b.y - y0)
	var sx := 1 if x0 < b.x else -1
	var sy := 1 if y0 < b.y else -1
	var err := dx + dy
	var last := false
	while not (x0 == b.x and y0 == b.y):
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
		if x0 == b.x and y0 == b.y:
			break
		var blk := level.blocks_sight(Vector2i(x0, y0))
		if blk and not last:          # a thick wall (several cells in a row) counts once
			n += 1
			if n >= CAP:
				break
		last = blk
	_walls[key] = n
	return n


func openness(c: Vector2i) -> float:
	if _open.has(c):
		return _open[c]
	if not is_instance_valid(level):
		return 0.5
	var f := 0
	for y in range(-4, 5):
		for x in range(-4, 5):
			if level.tile_at(c + Vector2i(x, y)) == Level.FLOOR:
				f += 1
	var k := clampf((float(f) / 81.0 - 0.25) / 0.6, 0.0, 1.0)
	_open[c] = k
	return k


func room(c: Vector2i) -> String:
	if _room.has(c):
		return _room[c]
	var r := ""
	if _safe.x > -99 and Vector2(c - _safe).length() <= 6.0 and walls(c, _safe) == 0:
		r = "vault"
	else:
		for t in _offices:
			if Vector2(c - (t as Vector2i)).length() <= 5.0 and walls(c, t) == 0:
				r = "office"
				break
	if r == "" and openness(c) > 0.55:
		r = "hall"
	_room[c] = r
	return r
