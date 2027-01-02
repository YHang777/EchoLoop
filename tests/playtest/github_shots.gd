extends "res://tests/playtest/rush_shots.gd"
## The pictures of the new heists for GitHub (README, portfolio). GPU, 1280x720.
##   godot --path . --resolution 1280x720 --script res://tests/playtest/github_shots.gd [-- only=<name>]
## Writes shots/rush_gh_<name>.png. Then: readme_media.gd -- gallery banner

var _hold := {}      # actor index -> [position, yaw]
var _guards := {}    # guard index -> [position, direction, asleep]


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	await _start(3, 0)
	game.third_person = true
	_hold = {0: [Vector2(8.4, 9.0), 0.0], 1: [Vector2(10.0, 8.35), PI - 0.15], 2: [Vector2(10.1, 9.55), PI + 0.35]}
	await _still(0.0, -0.1)
	await _snap("gh_crew")
	var lv: Level = game.level
	lv.rush_drill["on"] = true
	lv.rush_drill["t"] = 1100
	lv.rush_drill["jams"] = 1
	_hold = {0: [Vector2(30.5, 15.9), 0.0], 1: [Vector2(31.3, 12.0), PI / 2 + 0.3], 2: [Vector2(30.4, 13.2), PI / 2]}
	game.third_person = false
	await _still(-PI / 2 + 0.35, -0.12)
	await _snap("gh_drill")
	game.third_person = true
	lv.rush_drill["on"] = false
	lv.latched[1] = true
	_hold = {0: [Vector2(35.3, 14.6), 0.0], 1: [Vector2(38.2, 12.6), PI - 0.2], 2: [Vector2(37.9, 14.9), PI + 0.2]}
	await _still(0.0, -0.12)
	await _snap("gh_vault")
	# a mate in the bin, and the guard walking past it
	game.third_person = false
	lv.latched.erase(1)
	_hold = {0: [Vector2(7.6, 4.3), 0.85], 2: [Vector2(3.0, 12.0), 0.0]}
	game.lives[1].position = Level.center(Vector2i(9, 6))
	RushHeist.use_bin(lv, game.lives[1])
	_guards = {0: [Vector2(8.3, 6.5), Vector2(-0.3, -1).normalized(), false]}
	await _still(0.85, -0.16)
	await _snap("gh_bin")
	_hold = {2: [Vector2(3.0, 12.0), 0.0], 1: [Vector2(3.0, 13.0), 0.0]}
	game.lives[1].bin = -1
	game.lives[0].position = Level.center(Vector2i(20, 9))
	RushHeist.use_bin(lv, game.lives[0])
	_guards = {0: [Vector2(18.6, 8.7), Vector2(1, 0.1).normalized(), false]}
	await _still(PI + 0.25, -0.05)
	await _snap("gh_bin_inside")
	game.lives[0].bin = -1
	# loot in hand, a guard coming
	var bar: Dictionary = lv.items.filter(func(it): return Rush.worth(it) == 400)[0]
	bar["carrier"] = game.lives[0]
	game.lives[0].held = bar
	_hold = {0: [Vector2(6.5, 9.0), 0.0], 1: [Vector2(3.0, 13.0), 0.0], 2: [Vector2(3.0, 12.0), 0.0]}
	_guards = {0: [Vector2(9.6, 8.95), Vector2.LEFT, false]}
	await _still(0.0, -0.1)
	await _snap("gh_throw")
	# the banner: three of them in the vault (the fourth holds the camera)
	await _start(4, 0)
	lv = game.level
	lv.latched[1] = true
	game.third_person = false
	_guards = {}
	_hold = {0: [Vector2(33.9, 14.4), 0.0], 1: [Vector2(35.95, 13.95), PI + 0.15], 2: [Vector2(35.75, 14.7), PI], 3: [Vector2(35.8, 15.45), PI - 0.2]}
	for i in 2:
		await _still(-0.27, -0.06)
	game.lives[0].hist.fill(game.lives[0].position)
	await _wait(3)
	await _clean("gh_banner")
	# a round with a guard player: freezing a thief
	await _start(4, RushPvp.BIT)
	lv = game.level
	lv.tick = 2000
	var cop: int = range(4).filter(func(i): return game.lives[i].cop)[0]
	var thief: int = range(4).filter(func(i): return not game.lives[i].cop)[0]
	for v in game.views:
		v.actor = game.lives[cop]
	game.third_person = true
	_guards = {}
	_hold = {}
	for i in 4:
		_hold[i] = [Vector2(3.0, 12.0 + i * 0.5), 0.0]
	_hold[cop] = [Vector2(7.0, 9.0), 0.0]
	_hold[thief] = [Vector2(10.0, 8.7), 0.4]
	await _still(0.0, -0.1)
	game.lives[thief].ice = 400
	await _still(0.0, -0.1)
	await _snap("gh_guard")
	quit()


func _start(n: int, bits: int) -> void:
	game.set_players(n)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1 | bits) << 8))
	await _wait(50)
	for p in game.players:
		game.rush_picks[p] = "thief"
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	game.fx_turn_start = -10.0
	for g in game.level.guards:
		g["sleep_t"] = 1 << 20
	for a in game.lives:
		a.ice = 0


## The 3D picture alone: no HUD over it.
func _clean(name: String) -> void:
	await RenderingServer.frame_post_draw
	var vp: Viewport = game.local_view().cam.get_viewport()
	vp.get_texture().get_image().save_png("res://shots/rush_%s.png" % name)


func _still(yaw: float, pitch: float) -> void:
	for f in 50:
		await process_frame
		var lv: Level = game.level
		for i in _hold:
			var a: Actor = game.lives[i]
			a.position = _hold[i][0] * 32.0
			a.prev_position = a.position
			a.facing = Vector2.from_angle(_hold[i][1])
			a.back_cd = 0
			a.safe = 0
		for i in _guards:
			var g: Dictionary = lv.guards[i]
			g["pos"] = _guards[i][0] * 32.0
			g["prev"] = g["pos"]
			g["dir"] = _guards[i][1]
			g["sleep_t"] = 0
			g["rest"] = 9
		for v in game.views:
			v.yaw = yaw
			v.pitch = pitch
		var me: Actor = game.local_view().actor
		game.sim_tick(game.lives.map(func(a): return Actor.encode(0, 0, Actor.yaw_to_q(yaw if a == me else a.facing.angle()), false, false, false)))
