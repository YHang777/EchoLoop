extends SceneTree
## The title's crew scene (scripts/title_scene.gd): every hand-made heist and a dealt job of each
## tier gives it a spot, the figures and the camera stand on floor, nothing blocks the view of
## the crew, and leaving the title hides it. Also the floor centrepieces of the same maps.
## Run: godot --headless --path . --script res://tests/title_scene_test.gd -- --no-save

var fails := 0
var pieces := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _floor(level, p: Vector3) -> bool:
	return level.tile_at(Vector2i(floori(p.x / 2.0), floori(p.z / 2.0))) == Level.FLOOR


## The floor centrepieces (scripts/props/floor_art.gd) lie on open floor, clear of every device.
func _floor_art(game, tag: String) -> void:
	var busy: Dictionary = game.heist._keep_clear.duplicate()
	busy.merge(FloorArt.device_cells(game.level))
	pieces += game.heist.floor_art.size()
	for p in game.heist.floor_art:
		var at: Vector3 = p[0]
		for i in 24:
			for r in [0.5, 1.0]:
				var q: Vector3 = at + Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0)) * float(p[1]) * r
				ok(_floor(game.level, q), tag + ": floor art under a wall")
				ok(not busy.has(Vector2i(floori(q.x / 2.0), floori(q.z / 2.0))), tag + ": floor art under a device")


func _initialize() -> void:
	_run()


func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.prog.persist = false
	var ts: TitleScene = game.title_scene
	for i in 9:
		for sd in ([1] if i < 4 else [401, 402, 403]):
			game.level_seed = sd
			game.load_level(i)
			var tag := "level %d seed %d" % [i, sd]
			_floor_art(game, tag)
			ok(not ts.spot.is_empty(), tag + ": no spot for the crew")
			if ts.spot.is_empty():
				continue
			game.state = game.State.TITLE
			ts.update(0.016, true)
			ok(ts.visible and ts.figs.size() == 4, tag + ": the crew isn't there")
			var cam := ts.cam_xform(false)
			ok(_floor(game.level, cam.origin), tag + ": the camera is in a wall")
			for c in ts.figs.values() + [ts.echo]:
				var p: Vector3 = c["root"].position
				ok(_floor(game.level, p), tag + ": a figure stands in a wall")
				for k in range(1, 20):
					ok(_floor(game.level, cam.origin.lerp(p, k / 20.0)), tag + ": a wall hides a figure")
				ok((-c["root"].global_basis.z).dot((cam.origin - p).normalized()) > 0.6, tag + ": a figure looks away")
			ts.update(0.016, false)
			ok(not ts.visible, tag + ": still there after the title")
	# a new hat from the wardrobe shows on the title's crew, and nothing is rebuilt without one
	ts.update(0.016, true)
	var fig: Node3D = ts.figs["A"]["root"]
	ok(not ts.redress(), "wardrobe: rebuilt for nothing")
	var had: Dictionary = Cosmetics.seat_outfits.duplicate(true)
	Cosmetics.seat_outfits["A"] = Cosmetics.sanitize({"hat": "beanie_cherry"})
	ok(ts.redress(), "wardrobe: the new outfit isn't noticed")
	ts.update(0.016, true)
	ok(ts.figs["A"]["root"] != fig, "wardrobe: the crew kept the old clothes")
	Cosmetics.seat_outfits = had
	# a phone: the crew lands in the job grid's empty place, and the plain lens comes back after
	var cam: Camera3D = game.local_view().cam
	Ui.compact = true
	ts.gap = Rect2(0.7, 0.71, 0.275, 0.245)
	ts.aspect = 844.0 / 390.0
	ts._clear()
	ts.update(0.016, true)
	ts.lens(cam)
	ok(ts.figs.size() == 2, "phone: it builds figures nobody sees")
	ok(ts.visible and cam.projection == Camera3D.PROJECTION_FRUSTUM, "phone: the crew isn't in the gap")
	var view := ts.cam_xform(false).affine_inverse()
	var th := tan(deg_to_rad(ts.fov()) * 0.5)
	for c in [ts.figs["A"], ts.figs["B"], ts.echo]:
		var q: Vector3 = view * ((c["root"].position as Vector3) + Vector3.UP * 0.6)
		var at := Vector2(q.x / -q.z / th / ts.aspect, -q.y / -q.z / th) * 0.5 + ts.gap.get_center()
		ok(ts.gap.has_point(at), "phone: a figure stands outside the gap, at %s" % at)
	ts.gap = Rect2()
	ts.update(0.016, true)
	ts.lens(cam)
	ok(not ts.visible and cam.projection == Camera3D.PROJECTION_PERSPECTIVE, "phone: no gap, no crew, the plain lens")
	Ui.compact = false
	ok(pieces > 20, "hardly any floor art: %d" % pieces)
	print("ALL TITLE SCENE TESTS PASSED" if fails == 0 else "%d TITLE SCENE TEST(S) FAILED" % fails)
	quit(1 if fails else 0)
