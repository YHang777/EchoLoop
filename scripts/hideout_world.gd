class_name HideoutWorld
extends Node
## The walkable hideout: the Print Shop (hideout_set.gd) as a cosy 3D loft you walk around
## as your egg. Each hideout tab is a station (hideout_stations.gd); walk up, press Use and
## the camera eases onto it while the classic tab UI (hideout_ui.gd) opens on that tab; Esc
## closes it back to walking. Tab (gamepad View) opens the classic menu directly; H (gamepad B)
## leaves; Esc (gamepad Start) opens the Esc menu (esc_menu.gd: Settings, leave, Exit game).
##
## Presentation only. Nothing here touches the simulation: positions of crewmates online go
## through this node's own low-rate unreliable RPCs (never the lockstep, never world_hash),
## the host relays them at 10 Hz and never between loop ticks of a heist (PLAYING).
##
## Hooks: game.gd creates this node, hides its own 3D views and captures the mouse while
## we cover the screen; Progression.open_hideout() calls enter() when the setting
## "Hideout" is Walkable; Progression.start_contract() and the Job Board call note_start().

const ST := preload("res://scripts/hideout_stations.gd")
const R := ST.ROOM
const HideoutUi := preload("res://scripts/hideout_ui.gd")
const WALK := 3.4               # m/s (a small room: a touch slower than the heist)
const RUN := 5.2
const TP_PIVOT := 0.85
const TP_SHOULDER := 0.42
const TP_DIST := 2.2
const EYE := 1.0
const SELF_BIT := 2             # render layer of your own body (hidden in first person)
const EASE := 0.42              # s: the camera's ease onto a station
const NET_HZ := 10.0
const NET_SIZE := 6             # per seat: in, x, z, yaw, walking, emote tag (scripts/lobby_ready.gd)
const IDLE_SPOTS := [Vector2(2.15, 10.2), Vector2(3.15, 10.2), Vector2(3.9, 8.0), Vector2(1.6, 8.1)]
## Idle spots that are sofa seats (the crew sits there, render only): spot index -> seat height
const SOFA_SEATS := {0: 0.4, 1: 0.4}
## Idle crew (decoration only, desktop): a seat nobody plays is filled by its crew member
## at a station, in that seat's colour: never a player, never in the sim, never in a lobby
## list; it steps away the moment a real crewmate takes the seat. [spot, yaw, pose]
const IDLERS := {"A": [Vector2(1.25, 5.65), PI / 2.0, "tinker"], "B": [Vector2(2.15, 10.2), 0.0, "nap"],
	"C": [Vector2(4.45, 9.97), PI, "feed"], "D": [Vector2(15.0, 2.7), -PI / 2.0, "ponder"]}
var idlers := {}                 # seat letter -> figure dict
var idle_all := false            # shots only: fill your own seat's station too
const GREET_R := 1.8             # m: a crewmate walking this close gets a wave (both ways)
const GREET_CD := 10.0           # s between waves for the same two
## The trophy shelf (hideout_set.gd _trophies, trophies.gd): not a station (it opens no tab);
## walking up to it and looking at it shows a card listing every trophy.
const SHELF := Vector2(10.3, 10.6)
const SHELF_R := 1.3             # m from the shelf (clear of the ready mat, LobbyReady.MAT)
var _shelf_k := 0.0              # the card's fade 0..1
var _shelf_was := false          # the card was up last frame (its opening sound)
var _greet := {}                 # "a|b" -> {"d": last distance, "t": last wave}

var game
var force := false              # tests / shots: allowed without a window or in bot mode
var active := false
var room: HideoutSet
var vp: SubViewport
var cam: Camera3D
var _layer: CanvasLayer
var _view: Control
var me := {}
var _me_key := ""
var pos := ST.SPAWN
var vel := Vector2.ZERO
var yaw := 0.0
var pitch := -0.15
var third_person := true
var tp_dist := TP_DIST
var tight := 0.0                # a wall at your back: the camera is up and out to the side (as game._tp_xform)
var focus := {}                 # the station you stand at ({} if none)
var _fk := {}                   # id -> smoothed focus 0..1
var mode := "walk"              # walk / ease_in / menu / ease_out
var _ease_t := 0.0
var _ease_from := Transform3D()
var _ease_to := Transform3D()
var _cam_xf := Transform3D()
var _pending_tab := -1
var _ui_up := false
var _state0 := -1
var _level0 = null
var _start_pending := false
var _start_t := 0.0
var _saw_deal := false
var _toast := ""
var _toast_good := false
var _toast_t := -10.0
var _enter_t := -10.0
var _step_d := 0.0
var _t := 0.0
var visited := false            # the contracts board has been opened once (first-visit arrows off)
var host_pick := -1             # the host's selected contract (clients see it on the board / door)
var peers := {}                 # seat -> {"in", "pos", "yaw", "walk", "fig", "key", "shown"}
var _net_in := {}               # host: seat -> PackedFloat32Array from that client
var _net_t := 0.0
var _warm_spin := 0
var _warm: ShaderWarm           # the browser: the first build's staggered mesh return (scripts/shader_warm.gd)
var _tour: Array = []           # the browser, first build: views still to draw behind the curtain (_tour_views)
var _tour_n := 0
var _tour_t0 := 0
var _tour_copies: Array = []    # stand-ins for the room's hidden meshes, drawn during the tour
const TOUR_MAX_MS := 30000      # the tour never keeps the curtain up longer than this
const TOUR_HOLD := "hideout_tour"
var _rate := {}                 # host: peer id -> [window start ms, count]
var stats := {"sim_writes": 0}  # tests
var shot_cam = null             # screenshots: a fixed camera Transform3D instead of the player's
var lobby: LobbyReady           # the waiting lobby's ready mat, countdown and emote wheel
var tag_rects: Array = []       # [[station id, Rect2], ...]: the station tags drawn last frame (tests)
var tag_hidden := {}            # seat -> true: that crewmate's name tag sits under a HUD panel this frame
var emote_tag := 0              # your last hideout emote: count * 8 + Cute.WHEEL index (0 = none yet)


# ---------------------------------------------------------------- flow

func _ready() -> void:
	name = "HideoutWorld"
	lobby = LobbyReady.new()
	lobby.game = game
	lobby.hw = self
	add_child(lobby)
	if game != null and game._save != null:
		visited = bool(game._save.get_value("progress", "hideout_walked", false))


static func setting_walkable() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--web-hideout="):      # (?stats&hideout=walk|menu: the browser checks' override)
			return a.get_slice("=", 1) == "walk"
	return GameSettings.inst().get_i("hideout_mode") == 0


## Whether the hideout opens as the walkable Print Shop (else the classic menu).
func wants() -> bool:
	if game == null or game.intro != null:
		return false
	if not force and (game.test_mode or game.bot_driven or DisplayServer.get_name() == "headless"):
		return false
	return setting_walkable()


func enter(tab := -1) -> void:
	var prog = game.prog
	if tab >= 0:
		prog.hideout.tab = tab
	if active:
		return
	var behind_page: bool = game.online_ui != null and game.online_ui.visible     # (Find a crew's room page covers the build itself)
	if game.curtain != null and room == null and not behind_page:
		# the build + first pipelines happen behind it (the browser: a longer first visit, _tour_views)
		game.curtain.cover("Setting up the print shop…" if OS.has_feature("web") else "Back to the print shop…")
	_ensure_built()
	active = true
	_state0 = game.state
	_level0 = game.level
	_start_pending = false
	mode = "walk"
	_ui_up = false
	_enter_t = Gfx.now()
	third_person = true
	if pos == ST.SPAWN:
		yaw = 0.0
		pitch = -0.15
	room.refresh(prog, game)
	room.apply_quality(GameSettings.inst().get_i("shadows"))
	_layer.visible = true
	game.hud.visible = false     # (hidden under us anyway: skip its drawing)
	for v in game.views:
		v.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_cam_xf = _player_cam(0.0)
	game.tablet_up = false
	game._play_ui("door", -12.0, 1.1)


func leave() -> void:
	if not active:
		return
	_end_tour()
	active = false
	mode = "walk"
	_layer.visible = false
	game.hud.visible = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if game.prog.hideout.visible:
		game.prog.hideout.visible = false     # (a start closes it anyway; never close() here: no reload)


## A contract / job is being started from the hideout: leave once the heist loads.
func note_start() -> void:
	if active:
		_start_pending = true
		_start_t = Gfx.now()
		_saw_deal = false


func covers() -> bool:
	return active


func walking() -> bool:
	return active and mode == "walk" and not game.prog.hideout.visible and not _modal()


func _modal() -> bool:
	var g = game
	return g.settings_open or g.pause_open or not g.confirm.is_empty() or g.dealing != "" or g.typing_ip or g.esc_menu_open() \
		or (g.prog.payout_ui != null and g.prog.payout_ui.visible) or g.intro != null


func _ensure_built() -> void:
	if room != null:
		return
	WebBoot.scene("hideout")     # (the browser: the page's shader prelink, the room's programs first)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(1152, 648)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	room = HideoutSet.new()
	vp.add_child(room)
	room.build()
	lobby.build_mat(room)
	_warm_spin = 4
	# the browser: first-draw shader compiles spread over frames, then a tour of the room
	(func() -> void: _warm = ShaderWarm.stagger(room, null, func() -> bool: return vp.render_target_update_mode != SubViewport.UPDATE_DISABLED, "hideout")).call_deferred()
	if OS.has_feature("web"):
		_tour = _tour_views()
		_tour_n = _tour.size()
		_tour_t0 = 0
		ShaderWarm.hold(TOUR_HOLD, true)
	cam = Camera3D.new()
	cam.near = 0.03
	cam.fov = 62.0
	vp.add_child(cam)
	cam.make_current()
	var post := Look.post_quad()
	post.material_override.set_shader_parameter("grain", 0.05 if GameSettings.inst().get_b("film_grain") else 0.0)
	cam.add_child(post)
	_layer = CanvasLayer.new()
	_layer.layer = 3       # over the HUD (1), under the hideout menu (5), online (50/55), settings (60), the curtain (90)
	_layer.visible = false
	add_child(_layer)
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	_layer.add_child(_view)


func _build_me() -> void:
	var seat: String = game.prog.my_seat()
	var col: Color = Gfx.PLAYER[seat]
	var look := Cosmetics.outfit_look(game.prog.outfit)
	var key := "%s|%s" % [col.to_html(), str(look)]
	if key == _me_key:
		return
	_me_key = key
	if not me.is_empty():
		me["root"].queue_free()
	me = Cute.thief(col, false, look)
	room.add_child(me["root"])
	Heist3D.set_layers(me["root"], SELF_BIT)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if game == null:
		return
	_net_tick(delta)
	if not active:
		return
	_t += delta
	var prog = game.prog
	# the game moved on under us (a heist loaded, the session ended): back out
	if game.state != _state0:
		leave()
		return
	if game.level != _level0:
		if _start_pending or (game.net.active and not game.net.is_host):
			leave()
			return
		_level0 = game.level          # a loadout reload from the briefing: stay
	if _start_pending:
		_saw_deal = _saw_deal or game.dealing != ""
		if game.dealing == "" and (_saw_deal or Gfx.now() - _start_t > 1.5):
			_start_pending = false     # the deal was cancelled (Esc) or the start refused
	# the menu opened / closed (a station, Tab, or its own Esc)
	var up: bool = prog.hideout.visible
	if up and not _ui_up:
		mode = "menu"
	elif not up and _ui_up:
		_on_menu_closed()
	_ui_up = up
	if mode == "ease_in":
		_ease_t += delta / EASE
		if _ease_t >= 1.0:
			mode = "menu"
			prog.hideout.open(_pending_tab)
			_ui_up = true
	elif mode == "ease_out":
		_ease_t += delta / EASE
		if _ease_t >= 1.0:
			mode = "walk"
	_build_me()
	_move(delta)
	_update_focus(delta)
	var shelf := near_shelf()
	if shelf and not _shelf_was and _shelf_k <= 0.01:
		game._play_ui("trophy_card")
	_shelf_was = shelf
	_shelf_k = move_toward(_shelf_k, 1.0 if shelf else 0.0, delta * 6.0)
	_update_figure(delta)
	_update_peers(delta)
	_update_idlers(delta)
	_update_camera(delta)
	room.show_hint(not visited and not ST.locked(ST.by_id("contracts"), prog))
	room.animate(delta)
	_fit_viewport()
	var render: bool = mode != "menu" or not up
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if render else SubViewport.UPDATE_DISABLED
	_view.queue_redraw()


func _on_menu_closed() -> void:
	room.refresh(game.prog, game)
	_me_key = ""
	_ease_from = _station_cam(focus) if not focus.is_empty() else _cam_xf
	_ease_t = 0.0
	mode = "ease_out"
	game._play_ui("whoosh", -16.0, 1.3)


func _fit_viewport() -> void:
	var w := get_window().size
	if w.x < 2 or w.y < 2:
		return
	if vp.size != w:
		vp.size = w
	cam.fov = clampf(GameSettings.vertical_fov(GameSettings.inst().get_f("fov")) - (6.0 if third_person else 0.0), 40.0, 90.0)


func _stick(ax: JoyAxis, ay: JoyAxis) -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(pads[0], ax), Input.get_joy_axis(pads[0], ay))
	var dz := GameSettings.inst().get_f("deadzone") / 100.0
	return v if v.length() > dz else Vector2.ZERO


func _move(delta: float) -> void:
	var wish := Vector2.ZERO
	if walking():
		wish.y = Input.get_action_strength("p1_up") - Input.get_action_strength("p1_down")
		wish.x = Input.get_action_strength("p1_right") - Input.get_action_strength("p1_left")
		var s := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
		if s != Vector2.ZERO:
			wish += Vector2(s.x, -s.y)
		if game.touch_move != Vector2.ZERO:
			wish += Vector2(game.touch_move.x, -game.touch_move.y)     # the on-screen stick (touch_controls.gd)
		var look := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if look != Vector2.ZERO:
			var gs := GameSettings.inst()
			var k := 3.2 * gs.get_f("pad_sens") * delta
			yaw = wrapf(yaw - look.x * k, -PI, PI)
			pitch = _clamp_pitch(pitch - look.y * 0.6 * k * (-1.0 if gs.get_b("pad_invert") else 1.0))
	wish = wish.limit_length(1.0)
	var sprint := walking() and GameSettings.inst().held("p1_sprint")
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var target := (fwd * wish.y + right * wish.x) * (RUN if sprint else WALK)
	vel = vel.move_toward(target, delta * (40.0 if target.length() > vel.length() else 60.0))
	var before := pos
	pos = ST.collide(pos + vel * delta)
	var moved := pos.distance_to(before)
	_step_d += moved
	if _step_d > (0.75 if sprint else 0.6):
		_step_d = 0.0
		if game.sfx:
			game.sfx.play("step_carpet" if Rect2(1.0, 7.85, 3.2, 2.3).has_point(pos) else "step_wood", -20.0, randf_range(1.05, 1.2), "SFX")


func _clamp_pitch(p: float) -> float:
	return clampf(p, -1.1, 0.6) if third_person else clampf(p, -1.35, 1.35)


func _update_focus(delta: float) -> void:
	focus = ST.nearest(pos) if mode == "walk" or mode == "ease_out" else focus
	for st in ST.LIST:
		var id: String = st["id"]
		var want := 1.0 if not focus.is_empty() and focus["id"] == id else 0.0
		var k := move_toward(float(_fk.get(id, 0.0)), want, delta * 5.0)
		_fk[id] = k
		room.set_focus(id, k)
	# one gold floor ring: the nearest station's, fading in over the last ~2 m
	var near := ""
	var nd := 1e9
	for st in ST.LIST:
		var d := pos.distance_to(st["use"])
		if d < nd:
			nd = d
			near = st["id"]
	var walk_ui := mode == "walk" or mode == "ease_out"
	for st in ST.LIST:
		var id: String = st["id"]
		var a := 0.0
		if walk_ui and id == near:
			a = 0.78 * clampf((2.0 - nd) / 1.4, 0.0, 1.0)
		room.set_ring(id, a)


## Standing by the trophy shelf, facing it, at no station: the trophy card shows.
func near_shelf() -> bool:
	if mode != "walk" or not focus.is_empty() or game.prog.hideout.visible:
		return false
	var to := SHELF - pos
	if to.length() > SHELF_R:
		return false
	return to.length() < 0.6 or Vector2(-sin(yaw), -cos(yaw)).dot(to.normalized()) > 0.35


## The trophy card: every trophy on the shelf, earned (gold, with the hat it unlocked) or
## locked (how to earn it, how far along). Bottom right, clear of the controls row.
func _draw_trophy_card(c: Control, sz: Vector2, prog) -> void:
	var a := Ui.ease_out(_shelf_k)
	if a <= 0.01:
		return
	var rows: Array = Trophies.LIST
	var n := 0
	for t in rows:
		n += 1 if prog.trophies.has(t["id"]) else 0
	var rh := 25.0
	var w := 470.0
	var cols := 1             # a phone (a short screen): two columns, so the list fits its height
	if Ui.compact or sz.y < 66.0 + rows.size() * rh + 10.0 + 170.0:
		cols = 2
		w = minf(sz.x - 64.0, 820.0)
	var per := ceili(rows.size() / float(cols))
	var h := 66.0 + per * rh + 10.0
	var r := Rect2(sz.x - 32.0 - w + (1.0 - a) * 24.0, maxf(84.0, sz.y - 86.0 - h), w, h)
	if cols == 2:
		r.position.y = clampf(sz.y - 70.0 - h, 70.0, maxf(70.0, sz.y - 8.0 - h))
	var colw := (w - 16.0) / cols
	Ui.panel(c, r, 1, 0.94 * a, Gfx.GOLD)
	Ui.eyebrow(c, r.position + Vector2(20, 26), "TROPHY SHELF", Color(Gfx.TEXT_DIM, a))
	var cnt := "%d / %d" % [n, rows.size()]
	Ui.display(c, Vector2(r.end.x - 20 - Gfx.text_w(Gfx.display(), cnt, 18), r.position.y + 30), cnt, 18, Color(Gfx.GOLD, a))
	Ui.meter(c, Rect2(r.position.x + 20, r.position.y + 42, w - 40, 4), float(n) / maxf(rows.size(), 1), Gfx.GOLD,
		Color(1, 1, 1, 0.08 * a))
	var bf: Font = Gfx.bold()
	var ff: Font = Gfx.font()
	var namew := 130.0
	for ti in rows.size():
		var t: Dictionary = rows[ti]
		var x0 := r.position.x + (ti / per) * colw
		var y := r.position.y + 70.0 + (ti % per) * rh
		var got: bool = prog.trophies.has(t["id"])
		var ic := Vector2(x0 + 28, y - 4)
		if got:
			Ui.sparkle(c, ic, 7.0, Color(Gfx.GOLD, a))
		else:
			Ui.lock(c, ic, 5.5, Color(Gfx.TEXT_DIM, 0.8 * a))
		c.draw_string(bf, Vector2(x0 + 46, y), Ui.fit(bf, String(t["name"]), 13, namew - 4), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(Gfx.TEXT, a) if got else Color(Gfx.TEXT_DIM.lightened(0.1), a))
		var sub: String = Trophies.how(t["id"])
		var hat := Trophies.hat_for(t["id"])
		if got:
			sub = ("Unlocked: " + String(hat["name"])) if not hat.is_empty() else "Earned"
		else:
			var pr := Trophies.progress_text(t["id"], prog)
			if pr != "":
				sub += "  (%s)" % pr
			if not hat.is_empty():
				sub += "  ·  " + String(hat["name"])
		var sc: Color = Color(Gfx.GOLD.lightened(0.15), a) if got else Color(Gfx.TEXT_DIM, 0.9 * a)
		var subw := colw - 46.0 - namew - 10.0
		c.draw_string(ff, Vector2(x0 + 46 + namew, y), Ui.fit(ff, sub, 12, subw), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sc)


func _update_figure(delta: float) -> void:
	if me.is_empty():
		return
	var root: Node3D = me["root"]
	root.position = Vector3(pos.x, 0, pos.y)
	root.rotation.y = lerp_angle(root.rotation.y, yaw, 1.0 - exp(-14.0 * delta))
	Cute.animate_thief(me, delta, _t, vel.length() > 0.2, false, false)


func _player_cam(delta: float) -> Transform3D:
	var t := Transform3D()
	if not third_person:
		t.basis = Basis.from_euler(Vector3(pitch, yaw, 0))
		t.origin = Vector3(pos.x, EYE, pos.y)
		return t
	t.basis = Basis.from_euler(Vector3(pitch - 0.1, yaw, 0))
	var head := Vector3(pos.x, TP_PIVOT, pos.y)
	var room := _cast(head + t.basis.x * _cast(head, t.basis.x, TP_SHOULDER), t.basis.z, TP_DIST)
	var tk := 1.0 - smoothstep(PlayerView.TP_TIGHT.x, PlayerView.TP_TIGHT.y, room)
	tight = lerpf(tight, tk, 1.0 - exp(-7.0 * delta)) if delta > 0.0 else tk
	head.y += _cast(head, Vector3.UP, PlayerView.TP_TIGHT_LIFT * tight)
	var pivot := head + t.basis.x * _cast(head, t.basis.x, lerpf(TP_SHOULDER, PlayerView.TP_TIGHT_SHOULDER, tight))
	var want := _cast(pivot, t.basis.z, TP_DIST)
	tp_dist = want if want < tp_dist or delta <= 0.0 else lerpf(tp_dist, want, 1.0 - exp(-8.0 * delta))
	t.origin = pivot + t.basis.z * tp_dist
	return t


## How far the camera can go from `from` along `dir` before leaving the room or entering
## tall furniture (the station blocks, ~2.2 m high).
func _cast(from: Vector3, dir: Vector3, max_d: float) -> float:
	var d := 0.0
	while d < max_d:
		var nd := minf(d + 0.05, max_d)
		var q := from + dir * nd
		if q.x < 0.2 or q.z < 0.2 or q.x > R.x - 0.2 or q.z > R.z - 0.2 or q.y < 0.2 or q.y > R.y - 0.45:
			return d
		if q.y < 2.0:
			for b: Rect2 in ST.BLOCKS:
				if b.grow(0.1).has_point(Vector2(q.x, q.z)):
					return d
		d = nd
	return max_d


func _station_cam(st: Dictionary) -> Transform3D:
	var look: Vector3 = st["look"]
	var use: Vector2 = st["use"]
	var flat := Vector2(look.x, look.z) - use
	var back := -flat.normalized() * 0.25
	var p := Vector3(use.x + back.x, clampf(look.y + 0.35, 1.15, 1.85), use.y + back.y)
	return Transform3D(Basis(), p).looking_at(look, Vector3.UP)


func _update_camera(delta: float) -> void:
	var player := _player_cam(delta)
	var k := _ease_t * _ease_t * (3.0 - 2.0 * _ease_t)
	match mode:
		"walk":
			_cam_xf = player
		"ease_in":
			_cam_xf = _ease_from.interpolate_with(_ease_to, k)
		"menu":
			_cam_xf = _ease_to if not focus.is_empty() else player
		"ease_out":
			_cam_xf = _ease_from.interpolate_with(player, k)
	cam.global_transform = _cam_xf if shot_cam == null else shot_cam
	var touring := false
	if not _tour.is_empty() and _warm_spin == 0 and ShaderWarm.done(_warm):
		touring = _tour_step()
	elif _warm_spin > 0 or (ShaderWarm.busy() and game.curtain != null and game.curtain.is_up()):
		# first build, still behind the curtain: one look each way round the room, so every
		# material's pipeline is compiled now rather than as a hitch on your first turn (and
		# round again while the browser's warm-up returns the meshes: scripts/shader_warm.gd)
		var turn := _warm_spin - 1 if _warm_spin > 0 else Engine.get_process_frames() % 4
		_warm_spin = maxi(_warm_spin - 1, 0)
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(-0.2, turn * PI / 2.0, 0)), Vector3(8.0, 1.7, 5.5))
	_tour_caption()
	var mask := 0xFFFFF
	if touring:
		pass     # (your egg in every view of the tour)
	elif (not third_person and mode == "walk") or mode in ["ease_in", "menu"] or (mode == "ease_out" and _ease_t < 0.45):
		mask &= ~SELF_BIT        # first person, or the camera passing through you onto a station
	cam.cull_mask = mask
	if mode != "menu":
		room.update_mirror(cam.global_position, -cam.global_transform.basis.z, delta)


## The browser, first build: once the warm-up has every mesh back, the views drawn behind the
## curtain, one a frame. A shader variant is compiled the first time a material is drawn with
## a light setup, and which lights reach a mesh depends on where you look from (a light out of
## view is culled) and, for your egg, where you stand: a spin from the room's centre left the
## first walk across the room with 1-3 s frames on a phone (no KHR_parallel_shader_compile;
## the page's prelink can't help: the cost is at the first draw). So: your egg and a third-
## person camera at a grid of spots, four ways round at each; the wardrobe mirror live (its own
## stripped-down environment, so its own variants); and the meshes still hidden (the stations'
## floor rings, emote props, ...) as stand-ins at their place (_tour_begin). Each entry:
## [egg spot, yaw] or [egg spot, yaw, eye, look at].
func _tour_views() -> Array:
	var out: Array = []
	var spots: Array = []
	for z in [2.4, 5.5, 8.4, 10.3]:
		for x in [1.6, 4.6, 8.0, 11.4, 14.4]:
			var p: Vector2 = ST.collide(Vector2(x, z), 0.35)
			var dup := false
			for q: Vector2 in spots:
				dup = dup or q.distance_to(p) < 1.0
			if not dup:
				spots.append(p)
	spots.push_front(ST.SPAWN)
	for p: Vector2 in spots:
		for k in 4:
			out.append([p, k * PI / 2.0])
	# the mirror (scripts/hideout_set.gd update_mirror): live up close, each view held a few
	# frames (it renders at 24 fps), your egg in front of the glass
	var mc: Vector3 = HideoutSet.MIRROR_C
	for e: Vector3 in [Vector3(mc.x, 1.5, mc.z - 2.2), Vector3(mc.x - 1.2, 1.3, mc.z - 1.6), Vector3(mc.x + 1.2, 1.3, mc.z - 1.6)]:
		for i in 3:
			out.append([Vector2(mc.x, mc.z - 0.9), PI, e, mc])
	out.append([ST.SPAWN, 0.0])      # (a last frame from the spawn view: the mirror's rest frame)
	return out


## One view of the tour. True while it runs (this frame drew a tour view).
func _tour_step() -> bool:
	if _tour_t0 == 0:
		_tour_begin()
	if Time.get_ticks_msec() - _tour_t0 > TOUR_MAX_MS:
		_end_tour()
		return false
	var v: Array = _tour.pop_front()
	var p: Vector2 = v[0]
	if not me.is_empty():
		var r: Node3D = me["root"]
		r.position = Vector3(p.x, 0, p.y)
		r.rotation.y = float(v[1])
	if v.size() > 2:
		cam.global_transform = Transform3D(Basis(), v[2]).looking_at(v[3], Vector3.UP)
	else:
		var keep := [pos, yaw, pitch, tp_dist, third_person]
		pos = p
		yaw = float(v[1])
		pitch = -0.15
		third_person = true
		cam.global_transform = _player_cam(0.0)
		pos = keep[0]
		yaw = keep[1]
		pitch = keep[2]
		tp_dist = keep[3]
		third_person = keep[4]
	if _tour.is_empty():
		_end_tour()
	return true


func _tour_begin() -> void:
	_tour_t0 = Time.get_ticks_msec()
	# the hidden meshes: a visible stand-in each at its place (sharing its mesh and materials),
	# so their first draw is now; the originals stay as the game set them
	for g in room.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.is_visible_in_tree() or gi.layers == 0 or gi is GPUParticles3D or gi is CPUParticles3D:
			continue
		var c := gi.duplicate(0) as GeometryInstance3D
		if c == null:
			continue
		for ch in c.get_children():
			c.remove_child(ch)
			ch.free()
		c.visible = true
		room.add_child(c)
		c.global_transform = gi.global_transform
		_tour_copies.append(c)
	# your arrival puff (lobby_ready.gd spawn_fx, played as the curtain lifts): its material too
	if lobby != null and not me.is_empty():
		lobby._puff(Vector3(ST.SPAWN.x, 0.0, ST.SPAWN.y - 0.6))
	if "--web-stats" in OS.get_cmdline_user_args():
		print("[stats] hideout tour: %d views, %d hidden meshes as stand-ins" % [_tour.size(), _tour_copies.size()])


func _end_tour() -> void:
	if _tour_n > 0 and _tour_t0 > 0 and "--web-stats" in OS.get_cmdline_user_args():
		print("[stats] hideout tour done in %d ms (%d views left)" % [Time.get_ticks_msec() - _tour_t0, _tour.size()])
	_tour.clear()
	for c in _tour_copies:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_tour_copies.clear()
	ShaderWarm.hold(TOUR_HOLD, false)


## The first build's curtain line with how far along it is (the warm-up's meshes, then the tour).
func _tour_caption() -> void:
	if _tour_n <= 0 or game.curtain == null or not game.curtain.is_up():
		return
	var k := 1.0
	if _warm != null and is_instance_valid(_warm) and _warm.total > 0:
		k = 1.0 - float(_warm.left()) / _warm.total
	elif _warm_spin > 0:
		k = 0.0
	var f := 0.7 * k + 0.3 * (1.0 - float(_tour.size()) / _tour_n)
	game.curtain.caption("Setting up the print shop… %d%%" % roundi(100.0 * clampf(f, 0.0, 1.0)))


func _exit_tree() -> void:
	ShaderWarm.hold(TOUR_HOLD, false)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if game == null:
		return
	if not active:
		# online clients: H in the lobby walks into the hideout too (the host's H opens it already)
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H \
				and game.state == game.State.LOBBY and game.net.active and not game.net.is_host and wants() and not _modal():
			enter()
			get_viewport().set_input_as_handled()
		return
	if _modal() or game.prog.hideout.visible:
		return
	var vpt := get_viewport()
	if event is InputEventMouseMotion:
		if mode == "walk" and game.mouse_look(event):
			var k: float = game.mouse_sens * game.look_sens
			yaw = wrapf(yaw - event.relative.x * k, -PI, PI)
			pitch = _clamp_pitch(pitch - event.relative.y * k * (-1.0 if game.invert_y else 1.0))
		vpt.set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventAction):
		return      # (InputEventAction: the touch buttons, touch_controls.gd)
	vpt.set_input_as_handled()        # nothing leaks to the title / briefing under us
	if event is InputEventMouseButton and event.pressed and mode == "walk":
		game.look_click()           # (web: the page took the pointer in this click already; window.echoLook)
	if not event.is_pressed() or event.is_echo() or mode != "walk":
		return
	if event.is_action_pressed("p1_use"):
		use_station(focus)
	elif event.is_action_pressed("p1_tablet"):
		open_menu(game.prog.hideout.tab, false)
	elif event.is_action_pressed("p1_camera"):
		third_person = not third_person
		pitch = _clamp_pitch(pitch)
	elif (event is InputEventKey and event.physical_keycode == KEY_ESCAPE) \
			or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START):
		game.open_esc_menu("hideout")     # Resume / Settings / Leave hideout / Exit game (the corner Menu chip too)
	elif (event is InputEventKey and event.physical_keycode == KEY_H) \
			or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B):
		game._play_ui("ui_back", -8.0)
		leave()
	elif event is InputEventKey and event.physical_keycode == KEY_O:
		game._open_settings()


## Use a station: its tab with the camera easing in, the door starts the contract.
func use_station(st: Dictionary) -> bool:
	if st.is_empty():
		return false
	var prog = game.prog
	if ST.locked(st, prog):
		toast(ST.lock_text(st), true)
		game._play_ui("ui_locked", -6.0)
		return false
	if int(st["tab"]) == ST.EXIT:
		return _start_heist()
	if st["id"] == "contracts" and not visited:
		visited = true
		if game.persist_save:
			game._save.set_value("progress", "hideout_walked", true)
			game._write_save()
	open_menu(int(st["tab"]), true)
	return true


func open_menu(tab: int, ease: bool) -> void:
	_pending_tab = tab
	game._play_ui("ui_open", -8.0)
	if not ease or focus.is_empty():
		mode = "menu"
		game.prog.hideout.open(tab)
		_ui_up = true
		return
	_ease_from = _cam_xf
	_ease_to = _station_cam(focus)
	_ease_t = 0.0
	mode = "ease_in"


## Why the picked contract can't start now ("" = it can).
func start_block() -> String:
	var prog = game.prog
	var es: Array = prog.hideout.entries(HideoutUi.T_CONTRACTS)
	if es.is_empty():
		return "No contract to start"
	var job: int = es[clampi(int(prog.hideout.sel[0]), 0, es.size() - 1)]["level"]
	if LevelGen.is_dealt(job) and not prog.tier_unlocked(LevelGen.tier_of(job)):
		return "Pick a contract at the board first."
	return ""


func _start_heist() -> bool:
	var prog = game.prog
	if not prog.is_boss():
		toast("The host starts the heist from the door.", true)
		return false
	if game.net.active and game.state == game.State.LOBBY and not game.net.all_ready():
		toast("Waiting for everyone to be ready.", true)
		return false
	var why := start_block()
	if why != "":
		toast(why, true)
		return false
	var es: Array = prog.hideout.entries(HideoutUi.T_CONTRACTS)
	var job: int = es[clampi(int(prog.hideout.sel[0]), 0, es.size() - 1)]["level"]
	game._play_ui("door", -6.0, 0.9)
	note_start()
	prog.start_contract(job)
	return true


## A toast is up now (a phone's lobby status line steps aside for it).
func toasting() -> bool:
	return _toast != "" and Gfx.now() - _toast_t < 2.6


func toast(s: String, bad := false, good := false) -> void:
	_toast = s
	_toast_t = Gfx.now()
	_toast_good = good          # (green: a thing done, "Room code copied"; else the red "can't")
	if not bad:
		game._play_ui("ui_toast", -8.0)


# ---------------------------------------------------------------- co-op presence (presentation only)

func _my_packet() -> PackedFloat32Array:
	return PackedFloat32Array([1.0 if active else 0.0, pos.x, pos.y, yaw, 1.0 if vel.length() > 0.2 else 0.0, float(emote_tag)])


static func _empty() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(NET_SIZE)
	return o


static func _clean(d: PackedFloat32Array) -> PackedFloat32Array:
	var o := PackedFloat32Array([0, ST.SPAWN.x, ST.SPAWN.y, 0, 0, 0])
	for i in mini(d.size(), NET_SIZE):
		o[i] = d[i] if is_finite(d[i]) else 0.0
	o[0] = 1.0 if o[0] > 0.5 else 0.0
	o[1] = clampf(o[1], 0.0, R.x)
	o[2] = clampf(o[2], 0.0, R.z)
	o[3] = wrapf(o[3], -PI, PI)
	o[4] = 1.0 if o[4] > 0.5 else 0.0
	o[5] = floorf(clampf(o[5], 0.0, 8000.0))
	return o


## A hideout emote (the wheel in scripts/lobby_ready.gd): you play it, the crew sees it in
## your next presence packet. Render and sound only.
func play_emote(k: int) -> void:
	if k < 0 or k >= Cute.WHEEL.size():
		return
	var kind: String = Cute.WHEEL[k][0]
	if not me.is_empty():
		Cute.emote(me, kind)
	_emote_sound(kind)
	emote_tag = (emote_tag / 8 + 1) % 1000 * 8 + k
	if emote_tag == 0:
		emote_tag = 8 + k


func _emote_sound(kind: String) -> void:
	if game.sfx == null:
		return
	game.sfx.play("emote_" + kind, -3.0)
	var tab: Dictionary = game.get_script().get_script_constant_map().get("EMOTE_SFX", {})
	var s: Array = tab.get(kind, ["", 0.0, 1.0])
	if String(s[0]) != "":
		game.sfx.play(String(s[0]), float(s[1]) - 2.0, float(s[2]))


func _net_tick(delta: float) -> void:
	var net = game.net
	if not net.active or game.state == game.State.PLAYING or (game.test_mode and not force):
		if not net.active and not peers.is_empty() and not force:
			_clear_peers()
		return
	_net_t -= delta
	if _net_t > 0.0:
		return
	_net_t = 1.0 / NET_HZ
	if net.is_host:
		var all := PackedFloat32Array()
		for s in Net.MAX_SEATS:
			var d: PackedFloat32Array = _my_packet() if s == 0 else _net_in.get(s, _empty())
			if s > 0 and net.seat_peer[s] == 0:
				d = _empty()
				_net_in.erase(s)
			all.append_array(d)
		all.append(float(_pick_job()))
		_apply_all(all)
		for s in range(1, 4):
			if net.seat_peer[s] > 1:
				_hw_down.rpc_id(net.seat_peer[s], all)
	elif active:
		_hw_up.rpc_id(1, _my_packet())


func _pick_job() -> int:
	var es: Array = game.prog.hideout.entries(HideoutUi.T_CONTRACTS)
	return int(es[clampi(int(game.prog.hideout.sel[0]), 0, es.size() - 1)]["level"]) if not es.is_empty() else -1


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _hw_up(d: PackedFloat32Array) -> void:
	var net = game.net
	if not net.active or not net.is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	var s: int = net.seat_peer.find(id)
	if s <= 0 or d.size() != NET_SIZE:
		return
	var now := Time.get_ticks_msec()
	var r: Array = _rate.get(id, [now, 0])
	if now - int(r[0]) > 1000:
		r = [now, 0]
	r[1] = int(r[1]) + 1
	_rate[id] = r
	if int(r[1]) > 30:
		return       # a flooding client: dropped (this channel only; the lockstep never sees it)
	_net_in[s] = _clean(d)


@rpc("authority", "call_remote", "unreliable_ordered")
func _hw_down(d: PackedFloat32Array) -> void:
	if not game.net.active or game.net.is_host or d.size() != NET_SIZE * Net.MAX_SEATS + 1:
		return
	_apply_all(d)


func _apply_all(d: PackedFloat32Array) -> void:
	var mine: int = game.net.local_idx
	var occ: Array = game.net.occupied()
	for s in Net.MAX_SEATS:
		if s == mine or not occ.has(Gfx.SEATS[s]):
			if peers.has(s):
				_drop_peer(s)
			continue
		var p := _clean(d.slice(s * NET_SIZE, s * NET_SIZE + NET_SIZE))
		var e: Dictionary = peers.get(s, {"pos": Vector2(p[1], p[2]), "yaw": p[3], "fig": {}, "key": ""})
		e["in"] = p[0] > 0.5
		e["target"] = Vector2(p[1], p[2]) if e["in"] else IDLE_SPOTS[s % IDLE_SPOTS.size()]
		e["tyaw"] = p[3] if e["in"] else 0.0
		e["walk"] = p[4] > 0.5
		var tag := int(p[5])
		if e.has("em_tag") and tag != int(e["em_tag"]) and tag > 0:
			e["em_new"] = tag % 8          # a new emote: played once their egg is up
		e["em_tag"] = tag
		peers[s] = e
	var j := int(d[d.size() - 1])
	host_pick = j if j >= 0 and j < LevelGen.JOB0 + LevelGen.TIER_COUNT else -1


func _update_peers(delta: float) -> void:
	for s in peers.keys():
		var e: Dictionary = peers[s]
		var seat: String = Gfx.SEATS[s]
		var look := Cosmetics.look_of(seat)
		var key := str(look)
		if e["fig"].is_empty() or e["key"] != key:
			if not e["fig"].is_empty():
				e["fig"]["root"].queue_free()
			var arrived: bool = e["fig"].is_empty() and e["key"] == ""
			e["fig"] = Cute.thief(Gfx.PLAYER[seat], false, look)
			e["fig"]["seed"] = s * 0.9
			e["key"] = key
			room.add_child(e["fig"]["root"])
			if arrived:           # a crewmate arrives: they wave, and so do you
				Cute.emote(e["fig"], "wave")
				if not me.is_empty():
					Cute.emote(me, "wave")
				lobby.spawn_fx(e["fig"], Vector3(e["pos"].x, 0, e["pos"].y))   # ...popping in with a hop and a puff
		if int(e.get("em_new", -1)) >= 0:
			var k: int = e["em_new"]
			e["em_new"] = -1
			if k < Cute.WHEEL.size():
				Cute.emote(e["fig"], Cute.WHEEL[k][0])
				_emote_sound(Cute.WHEEL[k][0])
		var tgt: Vector2 = e.get("target", e["pos"])
		var before: Vector2 = e["pos"]
		e["pos"] = before.lerp(tgt, 1.0 - exp(-10.0 * delta)) if before.distance_to(tgt) < 4.0 else tgt
		e["yaw"] = lerp_angle(float(e["yaw"]), float(e.get("tyaw", 0.0)), 1.0 - exp(-10.0 * delta))
		var root: Node3D = e["fig"]["root"]
		root.position = Vector3(e["pos"].x, 0, e["pos"].y)
		root.rotation.y = e["yaw"]
		var spot := IDLE_SPOTS.find(tgt)
		Cute.set_sit(e["fig"], not e.get("in", true) and SOFA_SEATS.has(spot) and e["pos"].distance_to(tgt) < 0.1,
			float(SOFA_SEATS.get(spot, 0.4)))
		Cute.animate_thief(e["fig"], delta, _t, before.distance_to(e["pos"]) > 0.004, false, false)
	_greetings()


func _update_idlers(delta: float) -> void:
	if OS.has_feature("web"):
		return                     # each figure is ~30 draws: the browser keeps the room flat
	var used := {} if idle_all else {String(game.prog.my_seat()): true}
	for s in peers:
		used[Gfx.SEATS[s]] = true
	if game.net.active:
		for s in Net.MAX_SEATS:
			if int(game.net.seat_peer[s]) != 0:
				used[Gfx.SEATS[s]] = true
	for L: String in IDLERS:
		var want := not used.has(L)
		if want and not idlers.has(L):
			var spec: Array = IDLERS[L]
			var c := Cute.thief(Gfx.PLAYER[L], false, Cosmetics.look_of(L))
			c["seed"] = 0.37 * float(Gfx.SEATS.find(L)) + 0.11
			c["pose"] = spec[2]
			var root: Node3D = c["root"]
			root.position = Vector3(spec[0].x, 0, spec[0].y)
			root.rotation.y = spec[1]
			if spec[2] == "nap":
				Cute.set_sit(c, true, 0.4)
				var z := Label3D.new()   # a little "z" drifting up off the sleeper
				z.text = "z"
				z.font = Gfx.bold()
				z.font_size = 64
				z.pixel_size = 0.003
				z.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				z.modulate = Color(0.85, 0.9, 1.0, 0.0)
				z.outline_size = 0
				root.add_child(z)
				c["zz"] = z
			room.add_child(root)
			idlers[L] = c
		elif not want and idlers.has(L):
			(idlers[L]["root"] as Node3D).queue_free()
			idlers.erase(L)
	for L: String in idlers:
		var c: Dictionary = idlers[L]
		# walk up to one who's awake and they look up and wave (a sleeper sleeps on)
		var near: bool = pos.distance_to(IDLERS[L][0]) < GREET_R
		if near and not c.get("near", true) and c["pose"] != "nap" and not Cute.emoting(c):
			Cute.emote(c, "wave")
		c["near"] = near
		Cute.animate_thief(c, delta, _t, false, false, false, false, false, c["pose"] == "tinker")
		if c.has("zz"):
			var u := fposmod(_t * 0.4, 1.0)
			var z: Label3D = c["zz"]
			z.position = Vector3(0.25 + 0.12 * u + 0.04 * sin(u * 9.0), 1.25 + 0.45 * u, -0.1)
			z.modulate.a = 0.8 * smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.6, 1.0, u))
			z.scale = Vector3.ONE * (0.6 + 0.6 * u)


## Crewmates greet each other with a wave when one walks up to another (render only).
func _greetings() -> void:
	var figs := {}
	if not me.is_empty():
		figs[-1] = [me, pos]
	for s in peers:
		var e: Dictionary = peers[s]
		if not e["fig"].is_empty():
			figs[s] = [e["fig"], e["pos"]]
	var ks := figs.keys()
	for i in ks.size():
		for j in range(i + 1, ks.size()):
			var key := "%d|%d" % [ks[i], ks[j]]
			var g: Dictionary = _greet.get(key, {"d": 99.0, "t": -99.0})
			var d: float = (figs[ks[i]][1] as Vector2).distance_to(figs[ks[j]][1])
			if d < GREET_R and float(g["d"]) >= GREET_R and _t - float(g["t"]) > GREET_CD:
				for k in [ks[i], ks[j]]:
					if not Cute.emoting(figs[k][0]):
						Cute.emote(figs[k][0], "wave")
				g["t"] = _t
			g["d"] = d
			_greet[key] = g


func _drop_peer(s: int) -> void:
	var e: Dictionary = peers[s]
	if not e["fig"].is_empty():
		e["fig"]["root"].queue_free()
	peers.erase(s)


func _clear_peers() -> void:
	for s in peers.keys():
		_drop_peer(s)
	host_pick = -1


# ---------------------------------------------------------------- overlay (2D, over the 3D view)

## Where the shop's neon sign is on screen (empty when it is behind the camera).
func _sign_rect() -> Rect2:
	var r := Rect2()
	var hx := HideoutSet.SIGN_SIZE.x / 2.0
	var hy := HideoutSet.SIGN_SIZE.y / 2.0
	for k in 4:
		var p := HideoutSet.SIGN_AT + Vector3(hx if k % 2 == 0 else -hx, hy if k < 2 else -hy, 0.0)
		var s := _to_screen(p)
		if s.z < 0.0:
			return Rect2()
		r = Rect2(s.x, s.y, 0, 0) if k == 0 else r.expand(Vector2(s.x, s.y))
	return r


func _to_screen(p: Vector3) -> Vector3:
	var behind := cam.is_position_behind(p)
	var s := cam.unproject_position(p) * (_view.size / Vector2(vp.size))
	return Vector3(s.x, s.y, -1.0 if behind else 1.0)


## A crewmate's name tag at `at` (with its ready tick on the right): under any of `panels`?
static func peer_tag_hidden(at: Vector2, nm: String, panels: Array) -> bool:
	var w := Gfx.text_w(Gfx.bold(), nm, 12) + 14.0
	var r := Rect2(at - Vector2(w / 2.0, 11.0), Vector2(w + 30.0, 22.0)).grow(4.0)
	for b: Rect2 in panels:
		if b.size.x > 0.0 and b.intersects(r):
			return true
	return false


## Station name tags: screen-space plates pinned above each station (so they never sink
## into furniture and always face you), the same size everywhere, in the UI fonts; a
## locked station adds its unlock line on a row of its own under the name.
func _draw_station_tags(c: Control, sz: Vector2, prog, keep_off: Array = [], hide_under: Array = [], slide_off: Array = []) -> void:
	var eye := cam.global_position
	var tags: Array = []
	tag_rects.clear()
	for st in ST.LIST:
		var id: String = st["id"]
		var wp: Vector3 = room.stations[id]["tag"]
		var p := _to_screen(wp)
		if p.z < 0.0 or p.x < -100.0 or p.x > sz.x + 100.0 or p.y < -40.0 or p.y > sz.y + 40.0:
			continue
		tags.append([eye.distance_to(wp), st, Vector2(p.x, p.y)])
	tags.sort_custom(func(x, y): return x[0] > y[0])     # far ones first, near ones on top
	var hf: Font = Gfx.heading()
	var bf: Font = Gfx.bold()
	for t in tags:
		var st: Dictionary = t[1]
		var at: Vector2 = t[2]
		var d: float = t[0]
		var lk := ST.locked(st, prog)
		var foc: bool = not focus.is_empty() and focus["id"] == st["id"]
		if foc and mode == "walk":
			continue     # the prompt panel at the bottom already names the station you're at
		var a := clampf(1.25 - d / 12.0, 0.55, 1.0)
		if d < 0.9:
			a *= clampf((d - 0.4) / 0.5, 0.0, 1.0)     # right in your face: get out of the way
		if a <= 0.01:
			continue
		var name: String = String(st["name"]).capitalize()     # "Echo Lab", like the menu tabs
		var fs := 15
		var w := Gfx.text_w(hf, name, fs) + 26.0
		var sub := ""
		if lk:
			sub = ST.lock_text(st)
			w = maxf(w, Gfx.text_w(bf, sub, 12) + 40.0)
		var h := 28.0 + (18.0 if lk else 0.0)
		var r := Rect2(at - Vector2(w / 2.0, h), Vector2(w, h))
		var under := false
		for hu: Rect2 in hide_under:
			under = under or (hu.size.x > 0.0 and r.intersects(hu))
		if under:
			continue      # behind the crew panel: hidden, not peeking out from under it
		for ko: Rect2 in keep_off:
			if ko.size.x > 0.0 and r.grow(4.0).intersects(ko):
				# under the pick pill (online) or the wallet: the tag steps down below it, never
				# peeks out from behind it
				var dy := ko.end.y + 6.0 - r.position.y
				r.position.y += dy
				at.y += dy
		# a phone's touch buttons (View, Emote, Run...): the tag slides sideways toward the middle,
		# off them (its stem with it); still on one, or pushed off the screen: hidden
		var moved := false
		for _n in 3:
			for so: Rect2 in slide_off:
				if r.intersects(so):
					var dx := (so.position.x - 6.0 - r.end.x) if so.get_center().x > sz.x / 2.0 else (so.end.x + 6.0 - r.position.x)
					r.position.x += dx
					at.x += dx
					moved = true
		if moved:
			var still := r.position.x < 4.0 or r.end.x > sz.x - 4.0
			for so: Rect2 in slide_off:
				still = still or r.intersects(so)
			for hu: Rect2 in hide_under:
				still = still or (hu.size.x > 0.0 and r.intersects(hu))
			if still:
				continue
		var edge: Color = (Color(0.6, 0.6, 0.65) if lk else Gfx.GOLD)
		if room.hint_on and st["id"] == "contracts":
			foc = true     # first visit: the contracts tag glows and a gold arrow bobs over it
			a = 1.0
			var bob := 6.0 * sin(Gfx.now() * 4.0)
			var tip := Vector2(at.x, r.position.y - 8.0 + bob)
			c.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-11, -14), tip + Vector2(11, -14)]), Color(Gfx.GOLD, 0.95))
		tag_rects.append([st["id"], r])
		Ui.rrect(c, r, Color(Ui.INK_1, 0.86 * a), Ui.R_MD, Color(edge, (0.85 if foc else 0.3) * a), 2 if foc else 1)
		# a little stem down to the station
		c.draw_line(Vector2(at.x, r.end.y), Vector2(at.x, r.end.y + 7.0), Color(edge, 0.5 * a), 2.0)
		var nc: Color = Color(0.62, 0.62, 0.66, a) if lk else (Color(Gfx.GOLD, a) if foc else Color(1, 0.95, 0.86, a))
		Gfx.text_c(c, hf, Vector2(at.x, r.position.y + 14.5), name, fs, nc)
		if lk:
			var tw := Gfx.text_w(bf, sub, 12)
			var lx := at.x - tw / 2.0 - 8.0
			var ly := r.position.y + 34.0
			Ui.lock(c, Vector2(lx, ly), 6, Color(Gfx.TEXT_DIM, 0.9 * a))
			Gfx.text_c(c, bf, Vector2(at.x + 6.0, ly), sub, 12, Color(Gfx.TEXT_DIM.lightened(0.15), a))


## A phone's on-screen buttons while walking (touch_controls.gd: Use, Run, Tabs, Emote, View), as
## rects with a little room round each: the station tags keep off them. Empty off a phone.
func touch_button_rects() -> Array:
	var out: Array = []
	var tc = game.get("touch_ui") if Touch.on else null
	if tc == null or not is_instance_valid(tc):
		return out
	for b in tc._buttons():
		var r := float(b[2]) + 4.0
		out.append(Rect2(Vector2(b[1]) - Vector2(r, r), Vector2(r, r) * 2.0))
	return out


func _padlock_icon(c: Control, at: Vector2, col: Color) -> void:
	c.draw_rect(Rect2(at + Vector2(-4.5, -2.0), Vector2(9, 7)), col)
	c.draw_arc(at + Vector2(0, -2.0), 3.0, PI, TAU, 10, col, 1.6)


func _draw_view() -> void:
	var c := _view
	var sz := c.size
	c.draw_texture_rect(vp.get_texture(), Rect2(Vector2.ZERO, sz), false)
	if game.prog.hideout.visible or mode == "ease_in":
		return
	var prog = game.prog
	var gs := GameSettings.inst()
	# where you are (fades out) + the wallet
	var age := Gfx.now() - _enter_t
	var ta := clampf(1.0 - (age - 3.0) / 0.8, 0.0, 1.0)
	Ui.vfade(c, Rect2(0, 0, sz.x, 120), Color(0, 0, 0, 0.45))
	# a phone: the corner Menu button sits top left while walking (touch_back.gd)
	var menu_r := TouchBack.corner_rect("Menu", true, sz) if Touch.on else Rect2()
	var phone_lobby: bool = Touch.on and game.net.active      # (the crew corner sits under the Menu button)
	if ta > 0.0 and not phone_lobby:
		# (a phone: right of the corner Menu button, whatever the safe area's inset)
		Ui.header(c, Vector2(menu_r.end.x + 24.0 if Touch.on else 32.0, 34), "THE PRINT SHOP", "HIDEOUT", ta)     # (as on the hideout menu)
	# the wallet, in the hideout header's style: eyebrow over a display figure. A phone's lobby:
	# left of the Ready pill (top right), the fund only (the rank is on the hideout's menus)
	var fund := Progression.money(prog.crew_fund)
	var rk := str(prog.rank())
	var pill_w := lobby.pill_w() if Touch.on and lobby.lobby_on() else 0.0
	var fx := 0.0
	if pill_w > 0.0:
		var sr0 := TouchLayout.safe_rect(sz, Touch.insets())
		fx = sr0.end.x - 10.0 - pill_w - 20.0 - maxf(Gfx.text_w(Gfx.display(), fund, 22), Ui.eyebrow_w("CREW FUND"))
	else:
		var rx := sz.x - 32 - maxf(Gfx.text_w(Gfx.display(), rk, 22), Ui.eyebrow_w("CREW RANK"))
		Ui.eyebrow(c, Vector2(rx, 30), "CREW RANK")
		Ui.display(c, Vector2(rx, 54), rk, 22, Gfx.TEXT)
		fx = rx - 28 - maxf(Gfx.text_w(Gfx.display(), fund, 22), Ui.eyebrow_w("CREW FUND"))
	var wallet_r := Rect2(fx - 8, 12, sz.x - fx, 52)
	Ui.eyebrow(c, Vector2(fx, 30), "CREW FUND")
	Ui.display(c, Vector2(fx, 54), fund, 22, Gfx.GOLD)
	# the pick (online): worked out first, so the station tags keep clear of its pill
	var pick_s := ""
	if game.net.active:
		var job: int = _pick_job() if game.net.is_host else host_pick
		if job >= 0:
			pick_s = ("Your pick: " if game.net.is_host else "Host's pick: ") + game.job_label(job)
	var pick_at := Vector2(sz.x / 2.0, 40)
	var pick_r := Rect2()
	if pick_s != "":
		var pw := Gfx.text_w(Gfx.bold(), pick_s, 13) + 20.0
		if Touch.on and pick_at.x + pw / 2.0 > wallet_r.position.x - 8.0:
			pick_at.x = maxf(wallet_r.position.x - 8.0 - pw / 2.0, menu_r.end.x + 8.0 + pw / 2.0)     # (a small phone)
		pick_r = Rect2(pick_at - Vector2(pw, 13 + 9.0) / 2.0, Vector2(pw, 13 + 9.0))
		# the shop's neon sign is up there too: never let it peek out from behind the pill
		var sr := _sign_rect()
		if sr.size.x > 0.0 and sr.grow(6.0).intersects(pick_r):
			var below := sr.end.y + 10.0 + pick_r.size.y / 2.0
			var above := sr.position.y - 10.0 - pick_r.size.y / 2.0
			pick_at.y = above if above >= 20.0 and below > 120.0 else below
			pick_r.position.y = pick_at.y - pick_r.size.y / 2.0
	# (tags hide under the crew corner and the corner Menu button: never peeking out from under them)
	_draw_station_tags(c, sz, prog, [pick_r, wallet_r], lobby.hud_rects() + [menu_r.grow(4.0)], touch_button_rects())
	# crewmates' name tags: hidden while they'd sit under a HUD panel (the crew corner, the
	# wallet, the pick, the status line, the Ready pill), never peeking through it
	tag_hidden.clear()
	var panels: Array = [wallet_r, pick_r] + lobby.hud_rects()
	if not focus.is_empty():
		panels.append(Rect2(sz.x / 2.0 - 220.0, sz.y - 136.0, 440.0, 78.0))     # the station prompt
	for s in peers:
		var e: Dictionary = peers[s]
		var p := _to_screen(Vector3(e["pos"].x, 1.55, e["pos"].y))
		if p.z < 0.0:
			continue
		var seat: String = Gfx.SEATS[s]
		var nm: String = game.net.seat_name[s] if s < game.net.seat_name.size() else seat
		if not e.get("in", false):
			nm += "  ·  in the lobby"
		if peer_tag_hidden(Vector2(p.x, p.y), nm, panels):
			tag_hidden[s] = true
			continue
		Gfx.pill(c, Vector2(p.x, p.y), nm, 12, Color(0.03, 0.035, 0.05, 0.7), Gfx.PLAYER[seat], 7)
	if pick_s != "":
		Gfx.pill(c, pick_at, pick_s, 13, Color(Ui.INK_1, 0.95), Gfx.GOLD, 10)
	# first visit: point at the contracts board
	if not visited and not focus.has("id"):
		var hp := _to_screen(room.hint_target)
		var txt := "Start at the Contracts board"
		Gfx.pill(c, Vector2(sz.x / 2.0, sz.y - 112.0), txt, 14, Color(Ui.INK_1, 0.85), Gfx.TEXT, 10)
		var onscreen := hp.z > 0.0 and Rect2(Vector2(40, 40), sz - Vector2(80, 80)).has_point(Vector2(hp.x, hp.y))
		if not onscreen:
			var dir := (Vector2(hp.x, hp.y) - sz / 2.0) * (1.0 if hp.z > 0.0 else -1.0)
			if dir.length() < 1.0:
				dir = Vector2(0, -1)
			dir = dir.normalized()
			var at := sz / 2.0 + dir * minf(sz.x, sz.y) * 0.36
			var pulse := 0.7 + 0.3 * sin(Gfx.now() * 5.0)
			var pts := PackedVector2Array([at + dir * 18.0, at + dir.rotated(2.4) * 14.0, at + dir.rotated(-2.4) * 14.0])
			c.draw_colored_polygon(pts, Color(Gfx.GOLD, pulse))
	_draw_trophy_card(c, sz, prog)
	# the station prompt
	if not focus.is_empty():
		var lk := ST.locked(focus, prog)
		var verb: String = focus["verb"]
		if int(focus["tab"]) == ST.EXIT:
			var job2: int = _pick_job() if prog.is_boss() else host_pick
			verb = ("Start: " + game.job_label(job2)) if job2 >= 0 and prog.is_boss() else ("Waiting for the host" if not prog.is_boss() else verb)
		var cap: String = (ST.lock_text(focus) if lk else verb)
		var title: String = String(focus["name"]).capitalize()
		var bw := maxf(Gfx.text_w(Gfx.heading(), title, 20), Gfx.text_w(Gfx.font(), cap, 14) + 44) + 48
		var r := Rect2(sz.x / 2.0 - bw / 2.0, sz.y - 132, bw, 70)
		Ui.panel(c, r, 1, 0.92, Color(0.6, 0.6, 0.65) if lk else Gfx.GOLD)
		Gfx.text_c(c, Gfx.heading(), Vector2(sz.x / 2.0, r.position.y + 28), title, 20, Gfx.TEXT_DIM if lk else Gfx.TEXT)
		if lk:
			Gfx.text_c(c, Gfx.font(), Vector2(sz.x / 2.0, r.position.y + 52), cap, 14, Gfx.TEXT_DIM)
		else:
			var kw := Ui.key_hint_w(gs.hint("p1_use"), cap, 14)
			Ui.key_hint(c, Vector2(sz.x / 2.0 - kw / 2.0, r.position.y + 52), gs.hint("p1_use"), cap, 14)
	# controls
	var keys: Array = [[gs.move_hint(), "Move"], [gs.hint("p1_use"), "Use"], [gs.hint("p1_tablet"), "Wardrobe and more"],
		[gs.hint("p1_emote"), "Emote"], [gs.hint("p1_camera"), "Camera"],
		[gs.menu_glyph("ESC") if gs.using_pad else "H", "Leave"],
		[gs.code_label("jb:%d" % JOY_BUTTON_START) if gs.using_pad else "ESC", "Menu"]]
	if lobby.lobby_on():
		keys.insert(1, [gs.code_label("jb:%d" % JOY_BUTTON_Y) if gs.using_pad else "R", "Ready"])
	if lobby.room_code() != "":
		keys.append([gs.code_label("jb:%d" % LobbyReady.COPY_PAD) if gs.using_pad else "C", "Copy code"])
	if not (Touch.on and Touch.last):     # (a phone: no key hints; the corner chip is Back)
		Ui.vfade(c, Rect2(0, sz.y - 72, sz.x, 72), Color(0, 0, 0, 0.5), true)     # the keys stay legible over the floor
		var x := 32.0
		for k in keys:
			x += Ui.key_hint(c, Vector2(x, sz.y - 28), k[0], k[1], 12, 0.9) + Ui.S5
	var tage := Gfx.now() - _toast_t
	if _toast != "" and tage < 2.6:
		# (a phone: on the lobby's status line, which steps aside for it, LobbyReady.status_y)
		Ui.toast(c, Vector2(sz.x / 2.0, LobbyReady.status_y(sz) if Touch.on else sz.y - 158), _toast,
			Gfx.GOOD if _toast_good else Gfx.DANGER, tage)
