extends SceneTree
## Walkthrough screenshots of the walkable hideout (needs a GPU, not headless).
## Run:  godot --path . --resolution 1920x1080 --script res://tests/hideout_world_shots.gd -- --no-save
## Writes shots/hideout_*.png. Never writes the save (--no-save, persist off).

var game
var hw: HideoutWorld


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _snap(name: String, frames := 30) -> void:
	await _wait(frames)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/hideout_%s.png" % name)
	print("shot ", name)


func _at(p: Vector2, yaw: float, pitch := -0.15, tp := true) -> void:
	hw.pos = p
	hw.yaw = yaw
	hw.pitch = pitch
	hw.third_person = tp
	hw.vel = Vector2.ZERO


func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis(), from).looking_at(to, Vector3.UP)


func _late(prog: Progression) -> void:
	prog.crew_fund = 8400
	prog.personal = 900
	prog.rep = Progression.rep_for_rank(7)
	for id in ["smoke_charge", "door_wedge", "decoy_egg", "emp_puck", "tranq_dart", "bump_key", "sticky_cam"]:
		prog.stock[id] = 2
	for it in Progression.items_in("tool"):
		prog.owned[it["id"]] = true
	var n := 0
	for it in Cosmetics.for_sale():
		if n < 7:
			prog.wardrobe[it["id"]] = true
			n += 1
	for i in game.levels.size():
		prog.clears[str(i)] = 1
	for it in Progression.perk_items().slice(0, 4):
		prog.perks[it["id"]] = true


func _shots() -> void:
	await _wait(5)
	var prog: Progression = game.prog
	prog.persist = false
	prog.reset_state()
	hw = game.hideout_world
	hw.force = true
	hw.visited = false
	var args := OS.get_cmdline_user_args()
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	await _wait(10)
	# ---- fresh profile
	_at(HideoutStations.SPAWN, 0.0)
	await _snap("01_fresh_entry", 60)
	hw.shot_cam = _look(Vector3(8.0, 3.05, 10.6), Vector3(8.0, 0.7, 2.6))
	await _snap("02_fresh_overview")
	# ---- late game
	_late(prog)
	hw.visited = true
	hw.room.refresh(prog, game)
	hw._me_key = ""
	await _snap("03_late_overview")
	hw.shot_cam = _look(Vector3(15.4, 3.0, 10.4), Vector3(6.0, 0.6, 3.0))
	await _snap("04_late_overview_se")
	hw.shot_cam = _look(Vector3(0.6, 3.0, 10.4), Vector3(10.0, 0.8, 2.0))
	await _snap("05_late_overview_sw")
	hw.shot_cam = null
	var i := 6
	for st in HideoutStations.LIST:
		var use: Vector2 = st["use"]
		var look: Vector3 = st["look"]
		var d := Vector2(look.x, look.z) - use
		_at(use, atan2(-d.x, -d.y), -0.12)
		hw.tp_dist = 0.0
		await _snap("%02d_station_%s" % [i, st["id"]], 25)
		i += 1
	# co-op: crewmates walking about (presentation state injected as the relay would)
	game.net.seat_name = ["Ace", "Bo", "Cy", "Di", "", ""]
	hw.peers = {1: {"pos": Vector2(7.2, 6.4), "yaw": 0.4, "fig": {}, "key": "", "in": true, "target": Vector2(7.2, 6.4), "tyaw": 0.4}}
	_at(Vector2(9.4, 8.6), 0.35, -0.2)
	await _snap("22_coop_2crew", 40)
	hw.peers[2] = {"pos": Vector2(2.4, 3.4), "yaw": 1.4, "fig": {}, "key": "", "in": true, "target": Vector2(2.4, 3.4), "tyaw": 1.4}
	hw.peers[3] = {"pos": Vector2(2.4, 9.3), "yaw": 0.0, "fig": {}, "key": "", "in": false, "target": Vector2(2.4, 9.3), "tyaw": 0.0}
	_at(Vector2(10.5, 8.8), 0.7, -0.22)
	await _snap("23_coop_4crew", 40)
	hw._clear_peers()
	# the menu opening from a station (mid ease, then open)
	var arm := HideoutStations.by_id("armory")
	_at(arm["use"], PI / 2.0)
	await _wait(5)
	hw.use_station(hw.focus)
	await _snap("20_menu_ease", 8)
	await _snap("21_menu_open", 40)
	prog.hideout.close()
	await _wait(30)
	if "quit" in args or true:
		quit()
