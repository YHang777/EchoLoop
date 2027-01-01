extends "res://tests/playtest/ui_shots.gd"
## Game modes UI (docs/MODES.md) -> shots/modes_<screen>.png. Needs a GPU; never writes the save:
##   godot --path . --script res://tests/playtest/modes_shots.gd -- --no-save


func _m(name: String, frames := 24) -> void:
	game.fx_turn_start = -10.0
	await _wait(frames)
	await create_timer(1.4).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/modes_%s.png" % name)
	print("shot modes_%s" % name)


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	game.deal_solves = false
	var prog = game.prog
	_wallet(prog)
	var md: Modes = game.modes
	md.std_mods = Modes.M_LIGHTS | Modes.M_PATROLS
	md.boards = {}
	md._record(Modes.DAILY, {"score": 9420, "ticks": 4210, "loops": 3, "loot": 2140, "stealth": "A", "crew": 1, "day": md.today()})
	md._record(Modes.DAILY, {"score": 7310, "ticks": 5380, "loops": 4, "loot": 1460, "stealth": "B", "crew": 2, "day": md.today()})
	md.mastery = {"4": 1, "5": 3}
	await _set_sz(Vector2i(1280, 720))
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.menu_sel = 1
	await _m("00_title", 30)
	var h = prog.hideout
	h.open(h.T_JOBS)
	var b = h.board
	for m in Modes.MODE_COUNT:
		b._focus(0, m)
		await _m("01_board_%d" % m, 20)
	b._focus(1, 1)
	await _m("02_board_mod_focus", 10)
	md.new_spree()
	md.spree["bag"] = 2350
	md.spree["stage"] = 1
	md.spree["heat"] = 2
	md.spree["hires"] = Modes.H_DRIVER
	md.spree["log"] = [{"name": "The Copperline Reserve", "tier": 0, "net": 1840, "result": "won"}]
	md.pick_offer(1)
	b._focus(0, Modes.SPREE)
	b._focus(1, 1)
	await _m("03_board_spree", 20)
	h.close()
	# a modified job: briefing, then in play (Lights Out + Double Patrols + Speedrun)
	game.set_players(1)
	game.run_cmd("mode", Modes.encode(Modes.DAILY, Modes.M_LIGHTS | Modes.M_PATROLS | Modes.M_SPEED, 0, 0, 0, md.today()))
	var arg := [-1]
	game.with_level_arg(LevelGen.JOB0 + 1, func(a: int) -> void: arg[0] = a, true)
	game.run_cmd("level", arg[0])
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _m("04_briefing", 30)
	game.start_turn()
	game.freeze_ticks = 0
	game.test_mode = false
	for i in 200:
		game.sim_tick([Actor.encode(0, 1, 0, false, false, false)])
	await _m("05_playing_lights_out", 40)
	# the win card with the run summary
	md.last_run = {"mode": Modes.DAILY, "mods": Modes.M_LIGHTS, "loops": 3, "par": 3, "ticks": 4210, "loot": 2140, "stealth": "A",
		"challenges": Modes.C_GHOST | Modes.C_LOOT, "crew": 1, "day": md.today(), "won": true, "score": 9420, "unlocked": ["trail_gold"]}
	game.state = game.State.WON
	game.fx_card_at = Gfx.now()
	await _m("06_won_summary", 30)
	# the online lobby with a daily picked
	game.state = game.State.LOBBY
	game.net.is_host = true
	game.net.active = true
	game.net.seat_peer = [1, 2, 0, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "", "", "", ""]
	game.net.seat_ready = [true, true, false, false, false, false]
	game.lobby_mode = Modes.DAILY
	await _m("07_lobby", 20)
	game.net.active = false
	game.net.is_host = false
	print("MODES SHOTS DONE")
	quit(0)
