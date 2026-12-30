extends "res://tests/shots.gd"
## Art-direction review set (docs/ART_BIBLE.md): the same cameras before / after an art pass.
## Per building theme (one dealt job each, the first seed that builds it, plus the hand-made
## heists): the briefing overview, gameplay first person and third person, an eye-level room
## view, a crew close-up and a guard close-up. Plus the title. 1920x1080 by default.
## Run (needs a GPU, not headless):
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/art_shots.gd -- --no-save tag=before [art=old|new] [only=docks,title,...] [quality=0..3]
## (add --rendering-method gl_compatibility for the web demo's renderer)
## Writes shots/art_<tag>_<theme>_<view>.png.

var tag := "before"
var only: Array = []
var ov_only := false     # ov_only: just the title + briefing overviews (a short batch)
var pin: ArtPin


class ArtPin extends Node:
	## Pins the local camera after the game moved it, sees every layer but the arms.
	var cam: Camera3D
	var xf := Transform3D()
	var fov := 50.0
	var on := false

	func _ready() -> void:
		process_priority = 100000

	func _process(_d: float) -> void:
		if on and cam:
			cam.global_transform = xf
			cam.fov = fov
			cam.cull_mask = 0xFFFFF & ~(8 | 16 | 128 | 256)


func _want(s: String) -> bool:
	return only.is_empty() or s in only


func _g(name: String, raw := false) -> void:
	game.fx_turn_start = -10.0
	await _wait(45)
	var t0 := Time.get_ticks_msec()
	while game.curtain != null and game.curtain.is_up() and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var tex: Texture2D = game.local_view().vp.get_texture() if raw else root.get_texture()
	tex.get_image().save_png("res://shots/art_%s_%s.png" % [tag, name])
	print("shot art_", tag, "_", name)


func _shots() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		elif a == "ov_only":
			ov_only = true
		elif a.begins_with("only="):
			only = Array(a.substr(5).split(","))
		elif a.begins_with("quality="):
			var st = root.get_node_or_null("Settings")
			if st != null:
				st.set_value("preset", int(a.substr(8)), false)
	await _wait(5)
	game.prog.persist = false
	game.show_paths = false
	pin = ArtPin.new()
	root.add_child(pin)
	if _want("title"):
		game.menu_sel = 0
		await _g("title")
	var jobs: Array = []
	for th in ["docks", "bank", "museum", "casino"]:
		if not _want(th):
			continue
		for sd in range(400, 520):
			if String(LevelGen.generate(1, sd, 2).get("theme", "")) == th:
				jobs.append([th, (LevelGen.JOB0 + 1) | (sd << 8)])
				break
	for i in 4:
		if _want("h%d" % (i + 1)):
			jobs.append(["h%d" % (i + 1), i])
	for j in jobs:
		await _job(j[0], j[1])
	quit()


## The floor cell + direction with the longest clear straight view (deterministic).
func _vista(lv: Level, skip := {}) -> Array:
	var best: Array = [Vector2i(2, 2), Vector2i(1, 0), 0]
	for y in range(1, lv.h - 1):
		for x in range(1, lv.w - 1):
			var c := Vector2i(x, y)
			if lv.tile_at(c) != Level.FLOOR or skip.has(c):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if lv.tile_at(c - d) != Level.WALL:
					continue
				var n := 0
				while lv.tile_at(c + d * (n + 1)) == Level.FLOOR and n < 14:
					n += 1
				# prefer views across wide rooms: count open cells beside the line too
				var wide := 0
				for k in n:
					for s in [Vector2i(d.y, d.x), -Vector2i(d.y, d.x)]:
						if lv.tile_at(c + d * k + s) == Level.FLOOR:
							wide += 1
				var score := n * 3 + wide
				if score > best[2]:
					best = [c, d, score]
	return best


func _yaw(d: Vector2i) -> float:
	return Heist3D.yaw_of(Vector2(d))


func _idle() -> Array:
	var out: Array = []
	for i in game.lives.size():
		out.append(Actor.NEUTRAL)
	return out


func _cam(from: Vector3, to: Vector3, fov := 50.0) -> void:
	pin.cam = game.local_view().cam
	pin.xf = Transform3D(Basis(), from).looking_at(to, Vector3.UP)
	pin.fov = fov
	pin.on = true


func _job(name: String, arg: int) -> void:
	game.set_players(4)
	if arg >= LevelGen.JOB0:
		game.run_cmd("level", arg)
	else:
		game.load_level(arg)
	await create_timer(3.0).timeout        # the briefing camera glides in: judge where it settles
	await _g(name + "_overview")
	if ov_only:
		return
	game.start_turn()
	game.freeze_ticks = 0
	for i in 30:
		game.sim_tick(_idle())
	var lv: Level = game.level
	var v: Array = _vista(lv)
	var c: Vector2i = v[0]
	var d: Vector2i = v[1]
	# the crew: you at the vista cell, your three mates a few tiles ahead, facing you
	var a: Actor = game.lives[0]
	_place(a, Level.center(c))
	a.facing = Vector2(d)
	var side := Vector2i(d.y, d.x)
	var mates := [c + d * 3, c + d * 3 + side, c + d * 3 - side]
	for i in range(1, game.lives.size()):
		var mc: Vector2i = mates[i - 1]
		if lv.tile_at(mc) != Level.FLOOR:
			mc = c + d * (2 + i)
		_place(game.lives[i], Level.center(mc))
		game.lives[i].facing = -Vector2(d)
	game.third_person = false
	_look(Vector2(d).angle(), -0.06)
	await _g(name + "_fp")
	game.third_person = true
	_look(Vector2(d).angle() - 0.35, -0.22)
	await _g(name + "_tp")
	game.third_person = false
	# eye-level room view from behind you (free camera, a little above the crew; you step aside)
	_place(a, Level.center(c + d * 5))
	var o := Heist3D.c3(c, 1.25) - Vector3(d.x, 0, d.y) * 0.6
	_cam(o, Heist3D.c3(c + d * 6, 0.5), 62.0)
	await _g(name + "_room", true)
	# crew close-up: the three mates, low camera, toy-photography framing
	var mid := Heist3D.c3(c + d * 3, 0.0)
	var dv := Vector3(d.x, 0, d.y)
	var sv := Vector3(side.x, 0, side.y)
	_cam(mid - dv * 3.4 + sv * 0.6 + Vector3(0, 0.95, 0), mid + Vector3(0, 0.6, 0), 40.0)
	await _g(name + "_crew", true)
	# guard close-up: the first guard, from its most open side
	if not lv.guards.is_empty():
		var g: Dictionary = lv.guards[0]
		var gp: Vector3 = Heist3D.p3(g["pos"])
		var gd: Vector2 = g["dir"]
		var gc := Level.cell_of(g["pos"])
		var look_d := Vector3(gd.x, 0, gd.y).normalized()
		if lv.tile_at(gc + Vector2i(roundi(gd.x), roundi(gd.y))) != Level.FLOOR:
			for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if lv.tile_at(gc + dd) == Level.FLOOR and lv.tile_at(gc + dd * 2) == Level.FLOOR:
					look_d = Vector3(dd.x, 0, dd.y)
					break
		var perp := Vector3(-look_d.z, 0, look_d.x)
		_cam(gp + look_d * 2.4 + perp * 0.6 + Vector3(0, 1.0, 0), gp + Vector3(0, 0.7, 0), 40.0)
		await _g(name + "_guard", true)
		# its vision cone: from high behind the guard, along its gaze
		var gaze := Vector3(gd.x, 0, gd.y).normalized()
		_cam(gp - gaze * 2.0 + Vector3(0, 1.95, 0), gp + gaze * 3.5, 62.0)
		await _g(name + "_cone", true)
		lv.alarm = true
		await _g(name + "_cone_alarm", true)
		_cam(gp + look_d * 2.4 + perp * 0.6 + Vector3(0, 1.0, 0), gp + Vector3(0, 0.7, 0), 40.0)
		await _g(name + "_guard_alarm", true)
		lv.alarm = false
	pin.on = false
