extends SceneTree
## Menu detail audit (docs/playtest/UI_AUDIT_MENUS.md): every menu screen and state, keyboard
## and gamepad prompts, at several window sizes -> shots/ma_<state>_<WxH>.png (unscaled).
## The first size shoots every state; the other sizes shoot the core screens only.
## Needs a GPU (not headless). The save is never written.
##   godot --path . --script res://tests/playtest/menu_audit_shots.gd -- --no-save [WxH ...] [only=<prefix>]

var game
var gs: GameSettings
var cur := ""
var only := ""
var full := true
var sizes: Array = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(3440, 1440)]
const CORE := ["t0_title", "o0_menu", "o2_host_ready", "o4_join_part", "l0_lobby_host", "l3_join_ip", "h0_invite",
	"s0_graphics", "s2_controls", "p0_pause", "c0_confirm", "w0_curtain_wait", "i1_end_card"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
		elif "x" in a and a.split("x").size() == 2 and a.split("x")[0].is_valid_int():
			if sizes.size() == 4 and sizes[0] == Vector2i(1920, 1080):
				sizes = []
			sizes.append(Vector2i(int(a.split("x")[0]), int(a.split("x")[1])))
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _want(name: String) -> bool:
	if only != "" and not name.begins_with(only):
		return false
	return full or name in CORE


func _snap(name: String, settle := 0.5) -> void:
	await _wait(6)
	await create_timer(settle).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/ma_%s_%s.png" % [name, cur])
	print("shot ma_%s_%s" % [name, cur])


func _pad(on: bool) -> void:
	gs.using_pad = on


func _shots() -> void:
	gs = GameSettings.inst()
	await _wait(10)
	for i in sizes.size():
		var sz: Vector2i = sizes[i]
		full = i == 0
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		root.min_size = Vector2i.ZERO
		root.size = sz
		DisplayServer.window_set_size(sz)
		await _wait(12)
		cur = "%dx%d" % [sz.x, sz.y]
		await _title()
		await _online()
		await _direct()
		await _settings()
		await _pause()
		await _curtain()
		await _intro()
	print("MENU AUDIT SHOTS DONE")
	quit()


# ---------------------------------------------------------------- title
func _title() -> void:
	game.set_players(1)
	game.state = game.State.TITLE
	game.title_msg = ""
	for s in 7:
		var n := "t%d_title" % s if s > 0 else "t0_title"
		if not _want(n):
			continue
		game.menu_sel = s
		await _snap(n, 1.4 if s == 0 else 0.4)
	game.menu_sel = 0
	if _want("t7_title_pad"):
		_pad(true)
		await _snap("t7_title_pad")
		_pad(false)
	if _want("t8_title_msg"):
		game.title_msg = "You left the online game."
		await _snap("t8_title_msg")
		game.title_msg = ""
	if _want("t9_title_frames"):     # jitter: 3 frames in a row
		for k in 3:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://shots/ma_t9_title_frames%d_%s.png" % [k, cur])
	if _want("t10_quit_confirm"):
		game._ask_quit()
		await _snap("t10_quit_confirm")
		game.confirm = {}


# ---------------------------------------------------------------- play online (room codes)
func _online() -> void:
	var o = game.online_ui
	game._open_online()
	if _want("o0_menu"):
		o.sel = 2
		await _snap("o0_menu")
	if _want("o1_menu_locked_toast"):
		o.sel = 0
		o._flash("Room codes need Epic Online Services in this build. Use Direct IP.")
		await _snap("o1_menu_locked_toast", 0.3)
		o._toast = ""
	if _want("o1b_menu_pad"):
		_pad(true)
		await _snap("o1b_menu_pad")
		_pad(false)
	# host page: connecting, ready, error
	o.page = o.Page.HOST
	o.room = ""
	o.busy = true
	o.status = ""
	if _want("o2a_host_busy"):
		await _snap("o2a_host_busy")
	o.busy = false
	o.room = "K7QM2X"
	o.sel = 0
	if _want("o2_host_ready"):
		await _snap("o2_host_ready")
	if _want("o2b_host_copied"):
		o._flash("Invite copied")
		await _snap("o2b_host_copied", 0.3)
		o._toast = ""
	o.room = ""
	o.error = "Couldn't reach Epic Online Services. Check your internet connection and try again."
	if _want("o2c_host_error"):
		await _snap("o2c_host_error")
	# join page
	o._go(o.Page.JOIN)
	if _want("o3_join_empty"):
		await _snap("o3_join_empty")
	o.entry = "K7Q"
	if _want("o4_join_part"):
		await _snap("o4_join_part")
	o.entry = "K7QM2X"
	if _want("o5_join_full"):
		await _snap("o5_join_full")
	if _want("o5b_join_full_pad"):
		_pad(true)
		o.cursor = 5
		await _snap("o5b_join_full_pad")
		_pad(false)
	o.error = "No room with that code. Check it with the host: rooms close when the host leaves."
	if _want("o6_join_error"):
		await _snap("o6_join_error")
	o.error = ""
	o.busy = true
	o.status = "Joining room K7Q-M2X…"
	if _want("o7_join_busy"):
		await _snap("o7_join_busy")
	o.busy = false
	o._go(o.Page.DIRECT)
	if _want("o8_direct"):
		await _snap("o8_direct")
	o.visible = false
	game.settings_open = false


# ---------------------------------------------------------------- direct IP lobby, invite card, guide, crew lobby
func _direct() -> void:
	var o: OnlineHelp = game.online
	game.state = game.State.TITLE
	game._host()
	await _wait(5)
	o.upnp_state = "ready"
	o.public_ip = "203.0.113.7"
	if _want("h0_invite"):
		await _snap("h0_invite", 0.8)
	if _want("h1_invite_hidden"):
		o.hide_public = true
		o._say("Internet address copied")
		await _snap("h1_invite_hidden", 0.3)
		o.hide_public = false
	o.public_ip = ""
	o.upnp_state = "cgnat"
	if _want("h2_invite_cgnat"):
		await _snap("h2_invite_cgnat")
	o.upnp_state = "checking"
	if _want("h3_invite_checking"):
		await _snap("h3_invite_checking")
	o.upnp_state = "ready"
	o.public_ip = "203.0.113.7"
	if _want("h4_invite_pad"):
		_pad(true)
		await _snap("h4_invite_pad")
		_pad(false)
	if full and (only == "" or "g".begins_with(only.left(1))):
		o._open_help(0)
		for i in o.TOPICS.size():
			o.help_sel = i
			await _snap("g%d_help" % i, 0.6)
		_pad(true)
		await _snap("g9_help_pad", 0.3)
		_pad(false)
		o.help_open = false
	# the crew lobby with friends in it
	game.net.is_host = true
	game.net.active = true
	game.net.seat_peer = [1, 2, 3, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "Cyrus the Magnificent", "", "", ""]
	game.net.seat_ready = [true, true, false, false, false, false]
	game.net.seat_ping = [0, 34, 181, 0]
	if _want("l0_lobby_host"):
		await _snap("l0_lobby_host")
	if _want("l0b_lobby_host_pad"):
		_pad(true)
		await _snap("l0b_lobby_host_pad")
		_pad(false)
	game.net.is_host = false
	game.net.local_idx = 1
	if _want("l1_lobby_client"):
		await _snap("l1_lobby_client")
	game.lobby_msg = "Everyone has to be ready first."
	game.net.is_host = true
	game.net.local_idx = 0
	if _want("l2_lobby_msg"):
		await _snap("l2_lobby_msg")
	game.net.leave()
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]
	game.net.active = false
	game.lobby_msg = ""
	# join by IP
	game.typing_ip = true
	game.join_ip = "192.168.1.20"
	game.state = game.State.LOBBY
	if _want("l3_join_ip"):
		await _snap("l3_join_ip")
	if _want("l4_join_ip_pad"):
		_pad(true)
		await _snap("l4_join_ip_pad")
		_pad(false)
	game.lobby_msg = "That port number isn't valid. It should be 1 to 65535 (Take It Back uses 24680)."
	if _want("l5_join_ip_error"):
		await _snap("l5_join_ip_error")
	game.join_ip = ""
	game.lobby_msg = ""
	if _want("l6_join_ip_empty"):
		await _snap("l6_join_ip_empty")
	game.typing_ip = false
	game.lobby_msg = "Connecting to 192.168.1.20"
	if _want("l7_joining"):
		await _snap("l7_joining")
	game.lobby_msg = ""
	game.state = game.State.TITLE


# ---------------------------------------------------------------- settings
func _settings() -> void:
	game.state = game.State.TITLE
	game._open_settings()
	var ui = gs.ui
	for t in gs.TABS.size():
		ui._set_tab(t)
		ui.sel[t] = 0
		ui._snap_scroll()
		var n := "s%d_%s" % [t, String(gs.TABS[t]).to_lower()]
		if _want(n):
			await _snap(n)
		# deep rows: last row (scroll), a disabled row if any
		var rs: Array = gs.rows_in(t)
		if full and (only == "" or n.begins_with(only)):
			ui.sel[t] = rs.size() - 1
			ui._snap_scroll()
			await _snap(n + "_end")
			ui.sel[t] = rs.size() / 2
			ui._snap_scroll()
			await _snap(n + "_mid")
			_pad(true)
			await _snap(n + "_pad")
			_pad(false)
	# controls: listening for a key, and a conflict
	ui._set_tab(2)
	var bi := _idx(2, "p1_use")
	if full and (only == "" or "s9".begins_with(only.left(2))):
		ui.sel[2] = bi
		ui.col = 1
		ui._snap_scroll()
		await _snap("s9_bind_focus")
		ui.listening = true
		ui._listen_at = Gfx.now()
		await _snap("s9b_bind_listen")
		ui.listening = false
		ui.col = 0
		ui.toast("E is already used by Pick up. Swapped.", true)
		await _snap("s9c_toast_bad", 0.3)
		ui.toast("Bindings reset to the defaults")
		await _snap("s9d_toast_good", 0.3)
		ui._set_tab(0)
		ui.sel[0] = _idx(0, "display_mode")
		ui._snap_scroll()
		gs.revert_until = Gfx.now() + 11.4
		await _snap("s9e_revert", 0.2)
		gs.revert_until = -1.0
	ui.close()
	game.settings_open = false


func _idx(tab: int, id: String) -> int:
	var rs: Array = gs.rows_in(tab)
	for i in rs.size():
		if rs[i]["id"] == id:
			return i
	return 0


# ---------------------------------------------------------------- pause, confirm
func _pause() -> void:
	game.set_players(1)
	game.load_level(0)
	await _wait(5)
	game.start_turn()
	game.freeze_ticks = 0
	await _wait(5)
	game.open_pause()
	if _want("p0_pause"):
		await _snap("p0_pause", 0.6)
	if _want("p1_pause_sel2"):
		game.pause_sel = 2
		await _snap("p1_pause_sel2")
		game.pause_sel = 0
	if _want("p2_pause_pad"):
		_pad(true)
		await _snap("p2_pause_pad")
		_pad(false)
	game.net.active = true
	game.net.is_host = false
	if _want("p3_pause_online_client"):
		game.pause_sel = 2
		await _snap("p3_pause_online_client")
		game.pause_sel = 0
	game.net.active = false
	game.pause_open = false
	game.ask_confirm("LEAVE TO THE TITLE?", "Your progress on this heist ends here.", "leave", func(): pass)
	if _want("c0_confirm"):
		await _snap("c0_confirm", 0.6)
	if _want("c1_confirm_long"):
		game.confirm["body"] = "You'll leave the online crew.\nWalk away now and the crew keeps the Smoke Charge x2 and Door Wedge you bought, but the job's cut is lost."
		await _snap("c1_confirm_long")
	if _want("c2_confirm_pad"):
		_pad(true)
		await _snap("c2_confirm_pad")
		_pad(false)
	if _want("c3_confirm_restart"):
		game.ask_confirm("RESTART THIS LOOP?", "The whole crew goes back to the briefing. This loop's moves are thrown away.", "restart", func(): pass)
		await _snap("c3_confirm_restart")
	game.confirm = {}
	game.state = game.State.TITLE


# ---------------------------------------------------------------- load curtain
func _curtain() -> void:
	var c: LoadCurtain = game.curtain
	if c == null:
		return
	if _want("w0_curtain_wait"):
		c.wait("Casing the building for a Hard job")
		await _snap("w0_curtain_wait", 0.6)
		if full:
			for k in 3:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://shots/ma_w1_curtain_frames%d_%s.png" % [k, cur])
		c.unwait()
		await create_timer(0.5).timeout
	if _want("w2_curtain_cover"):
		c.cover()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/ma_w2_curtain_cover_%s.png" % cur)
		await create_timer(0.8).timeout


# ---------------------------------------------------------------- intro end card
func _intro() -> void:
	if not (_want("i0_intro_skip") or _want("i1_end_card")):
		return
	game.play_intro()
	var cin: Cinematic = game.intro
	cin.playing = false
	var ti := -1
	for i in Cinematic.SHOTS.size():
		if String(Cinematic.SHOTS[i]["id"]) == "title":
			ti = i
	var times := {}
	if ti >= 0:
		var start: float = cin.shot_mid(ti) - float(Cinematic.SHOTS[ti]["dur"]) * 0.5
		times["i1_end_card"] = start + float(Cinematic.SHOTS[ti]["dur"]) * 0.7
		times["i2_end_card_late"] = start + float(Cinematic.SHOTS[ti]["dur"]) * 0.95
	times["i0_intro_skip"] = cin.shot_mid(2)
	for n in times:
		if not _want(n):
			continue
		for k in 6:
			cin.seek(times[n])
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/ma_%s_%s.png" % [n, cur])
		print("shot ma_%s_%s" % [n, cur])
	cin.queue_free()
	game.intro = null
	await _wait(3)
