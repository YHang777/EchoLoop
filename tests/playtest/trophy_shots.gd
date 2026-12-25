extends SceneTree
## Screenshots of the trophy shelf and the trophy hats (needs a GPU, not headless):
##   godot --path . --resolution 1280x720 --script res://tests/playtest/trophy_shots.gd -- --no-save
## Writes tests/playtest/shots/trophy_*.png. Never writes the save (--no-save, persist off).

const OUT := "res://tests/playtest/shots/"
const HATS := ["hat_party", "hat_antenna", "hat_propeller", "hat_chef", "hat_top", "hat_crown", "hat_flower", "hat_halo"]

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + "trophy_%s.png" % name)
	print("shot ", name, " ", game.state_name(), " hideout=", hw.active if hw else false)


func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis(), from).looking_at(to, Vector3.UP)


func _at(p: Vector2, yaw: float, pitch := -0.15) -> void:
	hw.pos = p
	hw.yaw = yaw
	hw.pitch = pitch
	hw.third_person = true
	hw.vel = Vector2.ZERO


func _shots() -> void:
	await _wait(5)
	var prog: Progression = game.prog
	prog.persist = false
	prog.reset_state()
	hw = game.hideout_world
	hw.force = true
	hw.visited = true
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	await _wait(10)
	var shelf_cam := _look(Vector3(10.3, 1.45, 8.75), Vector3(10.3, 1.3, 11.0))
	# ---- the shelf: fresh, part way, full
	_at(Vector2(6.0, 6.0), 0.0)
	hw.shot_cam = shelf_cam
	hw.room.refresh(prog, game)
	await _snap("01_shelf_empty", 60)
	prog.clears = {"0": 2, "1": 1, "4": 1, "5": 1}
	prog.star_goals = {"0": 7, "1": 2}
	prog.refresh_trophies(null, false)
	hw.room.refresh(prog, game)
	await _snap("02_shelf_some")
	for id in Trophies.ids():
		prog.trophies[id] = true
	prog.refresh_trophies(null, false)
	hw.room.refresh(prog, game)
	await _snap("03_shelf_full")
	hw.shot_cam = _look(Vector3(10.0, 1.5, 9.9), Vector3(10.3, 1.25, 11.0))
	await _snap("03b_shelf_close")
	# ---- walking up to it: the trophy card (part way)
	prog.trophies = {}
	prog.wardrobe = {}
	prog.refresh_trophies(null, false)
	hw.room.refresh(prog, game)
	hw.shot_cam = null
	_at(Vector2(10.0, 9.85), PI + 0.15, -0.12)
	await _snap("04_card", 60)
	# ---- the eight trophy hats on the crew, in the room's light (and two echoes)
	var figs: Array = []
	var cols := ["A", "B", "C", "D", "A", "B", "C", "D"]
	for i in HATS.size():
		var o := Cosmetics.DEFAULT.duplicate()
		o["hat"] = HATS[i]
		var c := Cute.thief(Gfx.PLAYER[cols[i]], false, Cosmetics.outfit_look(o))
		c["seed"] = i * 0.7
		c["root"].position = Vector3(5.2 + i * 0.8, 0, 6.9 + 0.25 * absf(i - 3.5) / 3.5)
		c["root"].rotation.y = PI + 0.3 - i * 0.085
		hw.room.add_child(c["root"])
		figs.append(c)
	for i in 30:
		for c in figs:
			Cute.animate_thief(c, 0.016, i * 0.016, false, false, false)
		await process_frame
	_at(Vector2(2.0, 2.5), 0.0)
	hw._shelf_k = 0.0
	hw.shot_cam = _look(Vector3(8.0, 1.55, 10.3), Vector3(8.0, 0.75, 7.0))
	await _snap("05_hats_lineup", 10)
	hw.shot_cam = _look(Vector3(6.4, 1.25, 8.6), Vector3(6.4, 0.95, 6.9))
	await _snap("06_hats_close_left", 10)
	hw.shot_cam = _look(Vector3(9.6, 1.25, 8.6), Vector3(9.6, 0.95, 6.9))
	await _snap("06b_hats_close_right", 10)
	for c in figs:
		c["root"].queue_free()
	figs.clear()
	var gh: Array = []
	for i in 4:
		var o := Cosmetics.DEFAULT.duplicate()
		o["hat"] = HATS[[1, 2, 5, 7][i]]
		o["trail"] = ["trail_echo", "trail_amber", "trail_rose", "trail_lime"][i]
		var c := Cute.thief(Gfx.PLAYER[cols[i]], true, Cosmetics.outfit_look(o))
		c["root"].position = Vector3(6.9 + i * 0.95, 0, 6.9)
		c["root"].rotation.y = PI + 0.2
		hw.room.add_child(c["root"])
		gh.append(c)
	for i in 20:
		for c in gh:
			Cute.animate_thief(c, 0.016, i * 0.016, true, false, false)
		await process_frame
	hw.shot_cam = _look(Vector3(8.3, 1.5, 9.5), Vector3(8.3, 0.8, 6.9))
	await _snap("07_hats_ghosts", 5)
	for c in gh:
		c["root"].queue_free()
	hw.shot_cam = null
	# ---- the wardrobe: a locked trophy hat (padlock), then an owned one being worn
	prog.clears = {"0": 1}
	prog.refresh_trophies(null, false)
	prog.personal = 640
	var ui = prog.hideout
	var lounge = ui.lounge if ui.get("lounge") != null else null
	prog.hideout.open(ui.T_WARDROBE)
	await _wait(5)
	if lounge != null:
		lounge.wslot = 0
		lounge.preview_yaw = PI + 0.4
	var items := Cosmetics.items_in("hat")
	var crown := items.find(items.filter(func(it): return it["id"] == "hat_crown")[0])
	ui.sel[ui.T_WARDROBE] = Cosmetics.SLOTS.size() + crown
	await _snap("08_wardrobe_locked", 40)
	prog.equip("hat_party")
	var party := items.find(items.filter(func(it): return it["id"] == "hat_party")[0])
	ui.sel[ui.T_WARDROBE] = Cosmetics.SLOTS.size() + party
	await _snap("09_wardrobe_owned", 40)
	prog.hideout.close()
	await _wait(10)
	# ---- in a heist: the crowned crew in third person (the hats ride Cosmetics.look_of)
	hw.leave()
	for id in Trophies.ids():
		prog.trophies[id] = true
	prog.refresh_trophies(null, false)
	prog.equip("hat_crown")
	game.set_players(2)
	Cosmetics.seat_outfits = {"A": prog.outfit, "B": {"hat": "hat_propeller"}}
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	game.third_person = true
	for i in 30:
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		await process_frame
	await _snap("10_heist_third_person", 30)
	quit()
