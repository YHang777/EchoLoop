extends "res://tests/shots.gd"
## Prop audit: free-camera views of every heist and one dealt job per building style, with
## the crew and guards hidden -> shots/props_<tag>_<level>_<n>.png (tag: before / after / ...).
## Run (needs a GPU, not headless):
##   godot --path . --script res://tests/playtest/props_shots.gd -- --no-save [tag] [only=<substr>]

var pin: Node
var tag := "after"
var only := ""


func _shots() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
		elif a != "--no-save":
			tag = a
	get_root().size = Vector2i(1280, 720)
	await _wait(5)
	game.prog.persist = false
	game.show_paths = false
	pin = load("res://tests/playtest/props_cam.gd").new()
	root.add_child(pin)
	var jobs: Array = []
	for i in 4:
		jobs.append(["h%d" % (i + 1), i])
	var want := {"bank": true, "museum": true, "casino": true, "docks": true}
	var seed := 11
	var t := 1
	if only != "" and not only.begins_with("gen"):
		want.clear()
	while not want.is_empty() and seed < 400:
		var s := LevelGen.deal(t, 2, seed, false)
		var d: Dictionary = LevelGen.generate(t, s, 2)
		var st: String = d.get("theme", "")
		if want.has(st):
			want.erase(st)
			jobs.append(["gen_" + st, (LevelGen.JOB0 + t) | (s << 8)])
		seed += 1
		t = (t + 1) % LevelGen.TIER_COUNT
	for j in jobs:
		if only != "" and not (j[0] as String).contains(only):
			continue
		game.set_players(2)
		game.run_cmd("level", j[1])
		game.start_turn()
		game.freeze_ticks = 0
		pin.heist = game.heist
		await _views(j[0])
	quit()


func _snap(name: String) -> void:
	game.fx_turn_start = -10.0
	await _wait(30)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	game.local_view().vp.get_texture().get_image().save_png("res://shots/%s.png" % name)
	print("shot ", name)


func _cam(pos: Vector3, look: Vector3, fov := 62.0) -> void:
	pin.cam = game.local_view().cam
	pin.xf = Transform3D(Basis(), pos).looking_at(look, Vector3.UP)
	pin.fov = fov


func _clear(lv: Level, a: Vector2i, b: Vector2i) -> bool:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for k in n + 1:
		var c := Vector2i(roundi(lerpf(a.x, b.x, float(k) / maxf(n, 1))), roundi(lerpf(a.y, b.y, float(k) / maxf(n, 1))))
		if lv.tile_at(c) != Level.FLOOR:
			return false
	return true


## Eye-level view of a target cell from `back` tiles away along a clear line.
func _focus(lv: Level, cell: Vector2i, name: String, back := 2, h := 1.35, ty := 0.6) -> bool:
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		for bk in [back, back + 1, back - 1]:
			if bk < 1:
				continue
			var from: Vector2i = cell + d * bk
			if _clear(lv, cell + d, from):
				_cam(Heist3D.c3(from, h) + Vector3(d.x, 0, d.y) * 0.6, Heist3D.c3(cell, ty))
				await _snap(name)
				return true
	return false


func _views(job: String) -> void:
	var lv: Level = game.level
	var pre := "props_%s_%s" % [tag, job]
	# eye level, looking across rooms (spread over the map)
	var cands: Array = []
	for y in range(1, lv.h - 1):
		for x in range(1, lv.w - 1):
			var c := Vector2i(x, y)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if lv.tile_at(c - d) == Level.WALL and _clear(lv, c, c + d * 4):
					cands.append([c, d])
	var n := 0
	if not cands.is_empty():
		for i in 5:
			var e: Array = cands[int((i + 0.37) * cands.size() / 5.0) % cands.size()]
			var c: Vector2i = e[0]
			var d: Vector2i = e[1]
			_cam(Heist3D.c3(c, 1.55) - Vector3(d.x, 0, d.y) * 0.5, Heist3D.c3(c + d * 4, 0.55))
			await _snap("%s_eye%d" % [pre, n])
			n += 1
	# high three-quarter views without the ceiling
	pin.ceiling = false
	for i in 3:
		var cx := lv.w * 2.0 * (0.2 + 0.3 * i)
		var cz := lv.h * 2.0 * (0.35 + 0.15 * (i % 2))
		_cam(Vector3(cx - 4.0, 9.0, cz + 7.0), Vector3(cx, 0.0, cz))
		await _snap("%s_high%d" % [pre, i])
	pin.ceiling = true
	# close-ups of the gameplay props
	for it in lv.items:
		if it["kind"] == "loot":
			await _focus(lv, Level.cell_of(it["start"]), pre + "_loot")
			break
	if not lv.doors.is_empty():
		await _focus(lv, lv.doors[0]["cell"], pre + "_door", 2, 1.4, 1.1)
	if not lv.lasers.is_empty():
		await _focus(lv, lv.lasers[0]["cell"], pre + "_laser", 2, 1.4, 0.9)
	if not lv.cams.is_empty():
		var cc := Level.cell_of(lv.cams[0]["pos"])
		await _focus(lv, cc, pre + "_cam", 2, 1.2, 2.0)
	if not lv.plates.is_empty():
		await _focus(lv, lv.plates[0]["cell"], pre + "_plate", 2, 1.5, 0.0)
	if not lv.infos.is_empty():
		await _focus(lv, lv.infos[0]["cell"], pre + "_info", 2, 1.4, 0.9)
	if not lv.terminals.is_empty():
		await _focus(lv, lv.terminals[0], pre + "_terminal", 2, 1.4, 0.8)
	var gen: Dictionary = lv.def.get("gen", {})
	if gen.has("vault_door"):
		await _focus(lv, gen["vault_door"], pre + "_vault", 3, 1.4, 1.0)
