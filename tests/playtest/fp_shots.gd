extends "res://tests/shots_coop.gd"
## First-person mittens review: posed FP shots -> tests/playtest/shots/fp_*.png
## Run (needs a GPU, not headless):  godot --path . --script res://tests/playtest/fp_shots.gd -- --no-save

const FP_OUT := "res://tests/playtest/shots/"


func _v() -> PlayerView:
	return game.local_view()


## Waits for the scene to settle, then poses the first-person rig right before drawing
## (`pose` sets the walk phase / timers) and saves the frame.
func _fp(name: String, pose := Callable(), frames := 30) -> Image:
	game.fx_turn_start = -10.0
	await _wait(frames)
	var v := _v()
	for f in 4:
		await RenderingServer.frame_pre_draw
		for i in 40:
			if pose.is_valid():
				pose.call(v)
			game._update_fp_arms(v)
			game._update_held_view(v)
		if not game.third_person:
			v.cam.global_transform = game._fps_xform(v)
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FP_OUT))
	img.save_png(FP_OUT + name + ".png")
	print("shot ", name)
	return img


func _walk_pose(bob: float) -> Callable:
	return func(v: PlayerView) -> void:
		v.bob = bob
		v.bob_amp = 1.0


func _throw_pose(ago: float) -> Callable:
	return func(v: PlayerView) -> void:
		v.throw_kind = "gold"
		v.throw_at = Gfx.now() - ago
		v.use_at = v.throw_at


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	# ---- L1 solo: idle, walk, use, carrying, lock pick, throw
	_fresh(1, 0)
	game.third_person = false
	var a: Actor = game.lives[0]
	_look(a.facing.angle(), -0.05)
	await _fp("fp_idle")
	await _fp("fp_walk_hop", _walk_pose(PI * 4.5))
	await _fp("fp_walk_land", _walk_pose(PI * 5.02))
	await _fp("fp_use_squash", func(v: PlayerView) -> void: v.use_at = Gfx.now() - 0.04)
	await _fp("fp_use_reach", func(v: PlayerView) -> void: v.use_at = Gfx.now() - 0.2)
	a.held = {"kind": "loot"}
	await _fp("fp_carry_loot")
	a.held = {"kind": "gold"}
	await _fp("fp_carry_gold")
	await _fp("fp_carry_gold_walk", _walk_pose(PI * 6.5))
	a.held = null
	game.lockpick = Lockpick.new()
	await _fp("fp_lockpick")
	game.lockpick = null
	await _wait(10)
	await _fp("fp_throw_windup", _throw_pose(0.11))
	await _fp("fp_throw_toss", _throw_pose(0.21))
	# ---- side by side: third-person close-up and first person, same moment
	game.third_person = true
	_look(a.facing.angle(), -0.05)
	await _wait(20)
	game.set_process(false)
	var cam: Camera3D = _v().cam
	var p := Heist3D.p3(game.heist.render_pos(a))
	var fwd := Vector3(a.facing.x, 0, a.facing.y).normalized()
	var rgt := fwd.cross(Vector3.UP)
	cam.cull_mask = 0xFFFFF & ~(game.L_ARMS["A"])
	cam.global_position = p + fwd * 1.5 + rgt * 0.5 + Vector3(0, 0.95, 0)
	cam.look_at(p + Vector3(0, 0.55, 0), Vector3.UP)
	await _wait(4)
	await RenderingServer.frame_post_draw
	var tp := root.get_texture().get_image()
	game.set_process(true)
	game.third_person = false
	var fp := await _fp("fp_side_fp_only")
	var half := Vector2i(tp.get_width() / 2, tp.get_height() / 2)
	tp.resize(half.x, half.y)
	fp.resize(half.x, half.y)
	var both := Image.create(half.x * 2 + 8, half.y, false, tp.get_format())
	both.fill(Color.BLACK)
	both.blit_rect(tp, Rect2i(Vector2i.ZERO, half), Vector2i.ZERO)
	both.blit_rect(fp, Rect2i(Vector2i.ZERO, half), Vector2i(half.x + 8, 0))
	both.save_png(FP_OUT + "fp_side_by_side.png")
	print("shot fp_side_by_side")
	# ---- dark room (L3)
	_fresh(1, 2)
	game.third_person = false
	_look(PI * 0.75, -0.25)
	await _fp("fp_dark")
	# ---- H4 co-op: hold E on the vault wheel (first person), and the bottom HUD stack
	_fresh(2)
	var lv: Level = game.level
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	for ch in [1, 2, 4]:
		lv.latched[ch] = true
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_put(A, Vector2i(45, 23))
	_put(B, Vector2i(44, 24))
	var hold := Actor.NEUTRAL | Actor.USE_HELD
	for i in 60:
		game.sim_tick([hold | Actor.yaw_to_q(PI / 2), hold])
	_look(PI / 2, -0.2)
	await _fp("fp_hold_wheel")
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	A.held = {"kind": "loot"}
	_look(PI / 2 + 0.6, -0.1)
	await _fp("fp_hud_carry_vote")
	quit()
