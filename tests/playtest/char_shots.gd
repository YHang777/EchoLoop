extends "res://tests/playtest/playtest.gd"
## Character design review shots (render only, does not change game code).
## Run: godot --path . --script res://tests/playtest/char_shots.gd -- --no-save
## - c_cmp_*: first edition (git HEAD, left) vs refined (right): crew A, crew B, ghost, guard
## - c_line_*: refined line-up front / 3-4 / back / walk / moods, c_heads, c_guard_head
## - c_tp_*, c_fp_*: in-game third / first person (idle, walking, use, carrying, safe, dark)

const Orig := preload("res://tests/playtest/cute_orig.gd")

var walk_fwd := 0
var figs: Array = []     # [dict, kind]


func _initialize() -> void:
	shots = true
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_main.call_deferred()


func _sim_loop() -> void:
	while true:
		await physics_frame
		if game.state_name() != "PLAYING":
			continue
		var v = game.local_view()
		game.sim_tick([Actor.encode(walk_fwd, 0, Actor.yaw_to_q(v.yaw), false, false, false)])


func _secs(s: float) -> void:
	await create_timer(s).timeout


func _shot(name: String) -> void:
	await _wait(4)
	var t0 := Time.get_ticks_msec()      # (the load curtain and its "GO" fade in wall-clock time)
	while game.curtain != null and game.curtain.is_up() and Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	if not _curtain_gone:
		_curtain_gone = true
		await create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


var _curtain_gone := false


## Pose every refined figure: walk (mid-hop) or idle; moods: A startled, B cuffed,
## ghost focused + carrying the loot, guard on alarm.
func _pose(t: float, walk: bool, moods := false) -> void:
	for f in figs:
		var c: Dictionary = f[0]
		if f[1].begins_with("orig"):
			continue
		if f[1] == "guard":
			c["phase"] = 1.2 if walk else 0.0
			Cute.animate_guard(c, 0.0, t, moods, 0.0)
			continue
		c["amp"] = 1.0 if walk else 0.0
		c["phase"] = 1.1 if walk else 0.0
		c["alert_k"] = 1.0 if moods and f[1] == "A" else 0.0
		Cute.animate_thief(c, 0.0, t, walk, moods and f[1] == "A", moods and f[1] == "ghost", false,
			moods and f[1] == "B", moods and f[1] == "ghost")


func _main() -> void:
	await _wait(10)
	_sim_loop()
	begin(0, 1)
	start()
	game.third_person = false
	await _wait(10)
	var a: Actor = game.local_view().actor
	var base := Heist3D.p3(a.position)
	var fwd := Vector3(a.facing.x, 0, a.facing.y).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var heist: Heist3D = game.heist
	for ch in heist._chars.values():
		ch["root"].visible = false
	game.set_process(false)
	game.local_view().arms.visible = false
	var cam: Camera3D = game.local_view().cam
	cam.cull_mask = 0xFFFFF
	cam.fov = 40.0
	var face_yaw := atan2(-fwd.x, -fwd.z)       # figures face the camera (their forward is -Z)
	# ---- comparison: first edition (left) vs refined (right)
	var center := base + fwd * 6.0
	var kinds := [["A", Gfx.PLAYER["A"], false], ["B", Gfx.PLAYER["B"], false], ["ghost", Gfx.PLAYER["A"], true], ["guard"]]
	var i := 0
	for k in kinds:
		var o: Dictionary = Orig.guard() if k[0] == "guard" else Orig.thief(k[1], k[2])
		o["root"].scale = Vector3.ONE * (Cute.GUARD_SCALE if k[0] == "guard" else Cute.THIEF_SCALE)
		heist.add_child(o["root"])
		o["root"].position = center + right * (-3.0 + i * 0.95)
		figs.append([o, "orig" + k[0]])
		var c: Dictionary = Cute.guard() if k[0] == "guard" else Cute.thief(k[1], k[2])
		c["seed"] = i * 1.3
		heist.add_child(c["root"])
		c["root"].position = center + right * (0.9 + i * 0.95)
		figs.append([c, k[0]])
		i += 1
	for vw in [["front", 0.0], ["34", 0.7]]:
		for f in figs:
			f[0]["root"].rotation.y = face_yaw + PI + float(vw[1])
		_pose(1.0, false)
		cam.global_position = center - fwd * 7.0 + Vector3(0, 1.1, 0) + right * 0.4
		cam.look_at(center + Vector3(0, 0.6, 0) + right * 0.4, Vector3.UP)
		await _shot("c_cmp_" + vw[0])
	# ---- refined line-up close
	for f in figs:
		f[0]["root"].visible = not f[1].begins_with("orig")
	var lc := center + right * 2.3
	cam.fov = 50.0
	for vw in [["front", 0.0], ["34", 0.75], ["back", PI]]:
		for f in figs:
			f[0]["root"].rotation.y = face_yaw + PI + float(vw[1])
		_pose(1.0, false)
		cam.global_position = lc - fwd * 3.4 + Vector3(0, 1.0, 0)
		cam.look_at(lc + Vector3(0, 0.6, 0), Vector3.UP)
		await _shot("c_line_" + vw[0])
	for f in figs:
		f[0]["root"].rotation.y = face_yaw + PI + 0.6
	_pose(1.0, true)
	await _shot("c_line_walk")
	for f in figs:
		f[0]["root"].rotation.y = face_yaw + PI + 0.35
	_pose(1.3, false, true)
	await _shot("c_line_moods")
	_pose(1.0, false)
	cam.global_position = lc - fwd * 1.9 + Vector3(0, 0.95, 0) - right * 1.0
	cam.look_at(lc + Vector3(0, 0.72, 0) - right * 1.0, Vector3.UP)
	await _shot("c_heads")
	cam.global_position = lc - fwd * 2.0 + Vector3(0, 1.25, 0) + right * 1.1
	cam.look_at(lc + Vector3(0, 0.95, 0) + right * 1.45, Vector3.UP)
	await _shot("c_guard_head")
	for f in figs:
		f[0]["root"].queue_free()
	figs.clear()
	game.set_process(true)
	# ---- in-level third person
	for ch in heist._chars.values():
		ch["root"].visible = true
	begin(0, 1)
	start()
	game.third_person = true
	look(0.0, -0.08)
	walk_fwd = 1
	await _secs(1.0)
	await snap("c_tp_walk")
	walk_fwd = 0
	await _secs(0.5)
	look(0.6, -0.08)
	await snap("c_tp_idle")
	# ---- first person hands
	game.third_person = false
	look(0.0, -0.05)
	await _secs(0.6)
	await _shot("c_fp_idle")
	walk_fwd = 1
	await _secs(0.7)
	await _shot("c_fp_walk")
	walk_fwd = 0
	await _secs(0.6)
	var v = game.local_view()
	v.use_at = Gfx.now() + 0.25 - 0.15
	await _secs(0.25)
	await _shot("c_fp_use")
	v.actor.held = {"kind": "gold"}
	await _secs(0.6)
	await _shot("c_fp_carry_gold")
	v.actor.held = {"kind": "loot"}
	await _secs(0.6)
	await _shot("c_fp_carry_loot")
	v.actor.held = null
	game.lockpick = Lockpick.new()
	await _secs(0.6)
	await _shot("c_fp_lockpick")
	game.lockpick = null
	# ---- L3: TP walking, FP in a dim corner
	begin(2, 1)
	start()
	game.third_person = true
	look(0.0, -0.08)
	walk_fwd = 1
	await _secs(1.4)
	walk_fwd = 0
	await snap("c_tp_l3")
	game.third_person = false
	look(PI * 0.75, -0.25)
	await _secs(0.6)
	await _shot("c_fp_dark")
	# ---- L1: next to the safe and a door, FP + TP
	begin(0, 1)
	start()
	await _wait(5)
	var safe_p: Vector2 = game.heist._safes[0]["it"]["start"]
	await _place(safe_p + Vector2(-1.4 * Level.TILE, 0.6 * Level.TILE), safe_p)
	game.third_person = false
	await _secs(0.5)
	await _shot("c_fp_safe")
	game.third_person = true
	await _secs(0.5)
	await _shot("c_tp_safe")
	var door_c: Vector2i = game.level.doors[0]["cell"]
	var dp := Level.center(door_c)
	var off := Vector2(0, 1.8 * Level.TILE) if game.heist._horizontal(door_c) else Vector2(1.8 * Level.TILE, 0)
	await _place(dp + off, dp)
	await _secs(0.5)
	await _shot("c_tp_door")
	game.third_person = false
	await _secs(0.5)
	await _shot("c_fp_door")
	quit()


func _place(p: Vector2, target: Vector2) -> void:
	var act: Actor = game.local_view().actor
	act.position = p
	act.prev_position = p
	var yaw := (target - p).angle()
	act.facing = Vector2.from_angle(yaw)
	look(yaw, -0.12)
	await _wait(2)
