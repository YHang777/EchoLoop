extends "res://tests/playtest/playtest.gd"
## Guard readability and world-life review (docs/ART_BIBLE.md "Guard spec", "Small life").
## Needs a GPU; never writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/guard_shots.gd -- --no-save [tag=a] [old]
## - guards (heist 4): a pinned camera in front of a real guard at first-person eye height
##   (6 m and 20 m) and from a third-person height, each guard type on the map once;
##   `old` = the guards' warm rim off (the "before")
## - the vault door (heist 4's wheel vault) opening: the rumble and the gold sparkle burst, then dust rings
##   and sprint puffs in front of the camera (the render calls the game makes, called directly)
## Writes shots/art_guard_<tag>_<view>.png. Test harness only: it opens the vault by hand.

var tag := "a"
var pin: Node
var xf := Transform3D()


class Pin extends Node:
	var cam: Camera3D
	var owner_test
	func _ready() -> void:
		process_priority = 100000
	func _process(_d: float) -> void:
		if cam:
			cam.global_transform = owner_test.xf


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_guard_%s_%s.png" % [tag, name])
	print("shot ", name)


func _aim(from: Vector3, at: Vector3) -> void:
	xf = Transform3D(Basis(), from).looking_at(at, Vector3.UP)


func _main() -> void:
	var old := "old" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	await _wait(5)
	game.prog.persist = false
	# ---- guards in play
	begin(3, 1)
	var sts := start()
	for f in 150:          # past the GO banner
		game.sim_tick(bot_inputs([[{"wait": 30}]], sts))
		await process_frame
	pin = Pin.new()
	pin.owner_test = self
	pin.cam = game.local_view().cam
	root.add_child(pin)
	var kinds := {}
	for i in game.heist._guards.size():
		var n: Dictionary = game.heist._guards[i]
		var kind: String = n.get("kind", "watchman")
		if kinds.has(kind):
			continue
		kinds[kind] = true
		Cute.guard_rim(n["root"], not old)
		for dist in [6.0, 20.0]:
			for f in 3:
				var r: Node3D = n["root"]
				var fwd := -r.global_transform.basis.z
				_aim(r.global_position + fwd * dist + Vector3(0, 1.2, 0), r.global_position + Vector3(0, 0.9, 0))
				game.sim_tick(bot_inputs([[{"wait": 30}]], sts))
				await process_frame
			await _shot("%s_fp%d" % [kind, int(dist)])
		var r2: Node3D = n["root"]
		var side := r2.global_transform.basis.x
		_aim(r2.global_position + side * 3.0 - r2.global_transform.basis.z * 2.5 + Vector3(0, 2.4, 0), r2.global_position + Vector3(0, 0.8, 0))
		await _wait(3)
		await _shot("%s_tp" % kind)
	# ---- a locked vault door and dust: the first heist that has one ('L' cells)
	if game.level.locks.is_empty():
		pin.cam = null
		finish_loop()
		await _wait(5)
		for li in 4:
			begin(li, 1)
			if not game.level.locks.is_empty():
				break
		sts = start()
		for f in 150:
			game.sim_tick(bot_inputs([[{"wait": 30}]], sts))
			await process_frame
		pin.cam = game.local_view().cam
	print("vault heist: ", game.level.def.get("name", "?"), " locks ", game.level.locks.size())
	var vd: Dictionary = {}
	for d in game.heist._doors:
		if d["lock"]:
			vd = d
	if vd.is_empty():
		print("no vault door")
		quit()
		return
	var droot: Node3D = (vd["slab"] as Node3D).get_parent()
	var front := droot.global_transform.basis.z
	_aim(droot.global_position + front * 5.5 + Vector3(0, 1.5, 0), droot.global_position + Vector3(0, 1.3, 0))
	await _wait(5)
	await _shot("vault_0")
	game.level._lock_at[vd["cell"]]["open"] = true
	var marks := {0.25: "vault_1", 0.45: "vault_2", 0.7: "vault_3"}
	var t := 0.0
	for k in [0.25, 0.45, 0.7]:
		while t < float(k):
			await process_frame
			t += 1.0 / 60.0
		await _shot(marks[k])
	# dust: a landing ring and a run of sprint puffs, just in front of the camera
	var p0 := droot.global_position + front * 3.0
	game.heist._dust_ring(p0, 5, 1.0)
	for i in 4:
		game.heist._dust_ring(p0 + droot.global_transform.basis.x * (0.5 * i - 1.0), 2, 0.6)
	await _wait(6)
	await _shot("dust")
	quit()
