class_name LobbyReady
extends Node
## The walkable waiting lobby's ready-up (PUBG-style): online, you join or host straight into
## the hideout (hideout_world.gd) with a spawn hop and a puff; a glowing ready mat by the
## street door readies you while you stand on it (R / gamepad Y, or the Ready pill under
## touch, toggles it too); a ✓ floats over every ready egg and in the corner crew list. When
## the whole crew is ready the host runs a 3-2-1 countdown, the crew bounces on each beat,
## and the heist starts from the contract picked at the board. Anyone unreadying (or a new
## joiner arriving) stops it. Solo, the mat just starts the heist like the door.
##
## Lobby-only presentation and flow, never the lockstep: a joiner's ready is Net.seat_ready
## (net.gd's reliable _ready_up RPC, as the 2D lobby's Enter); the host's own mat-ready and
## the countdown go through this node's one reliable RPC (_lr_state), host -> crew. Nothing
## here is in an input frame or in world_hash. The start itself is the host's usual
## Progression.start_contract (the same path as the door and the 2D lobby).
##
## Also: the hideout emote wheel (hold T / D-pad left, aim with the mouse or right stick),
## sent to the crew in the hideout's presence packet (HideoutWorld.emote_tag).

const ST := preload("res://scripts/hideout_stations.gd")
const MAT := Vector2(10.9, 8.2)     # by the street door, clear of its use ring, the spawn and the trophy shelf
const MAT_R := 0.95                 # m: standing within this readies you
const MAT_OFF := 0.15               # m of hysteresis before stepping off unreadies you
const COUNT := 3.0                  # s: the 3-2-1
const SPAWN_HOP := 0.55             # m
const BEAT_HOP := 0.26
const WHEEL_R := 128.0

var game
var hw                              # HideoutWorld (our parent)
var host_ready := false             # the host's own mat-ready (clients: the host's copy)
var cd_left := -1.0                 # countdown seconds left; -1 = none, 0 = "Go!"
var on_mat := false
var launched := false               # host: the start went out; waiting for the heist to load
var stats := {"pushes": 0, "starts": 0, "cancels": 0, "launches": 0, "got": 0}   # tests
var wheel := false                  # the hideout emote wheel is up
var _aim := Vector2.ZERO
var _launch_t := 0.0
var _beat := -1
var _beat_t := -10.0
var _t := 0.0
var _was_active := false
var _me_spawn := false
var _prev := [false, false, false, false, false, false]
var _hops: Array = []               # [fig, t, height, dur]
var _puffs: Array = []              # [Node3D, t, material]
var _mat: Node3D
var _disc_m: StandardMaterial3D
var _ring_m: StandardMaterial3D
var _label: Label3D
var _light: OmniLight3D
var _layer: CanvasLayer
var _ui: Control
var _pill := Rect2()
var corner_r := Rect2()     # the crew corner panel, as last drawn (the station tags keep off it)
var status_r := Rect2()     # the status line pill, as last drawn
var code_r := Rect2()       # the room code row in the crew corner (a click / tap copies it), as last drawn
var _copy_wait := -1.0      # web: when an async clipboard write was asked for (Clip.poll)
var _msg := ""
var _msg_t := -10.0
var _respawn_until := -1.0  # a reconnect landed while the hideout was still up: re-enter once it closes (until this _t)


func _ready() -> void:
	name = "LobbyReady"
	_layer = CanvasLayer.new()
	_layer.layer = 58          # over the hideout (3), its menu (5) and the online pages (55); under settings (60)
	add_child(_layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)
	if game != null and game.net != null:
		game.net.joined.connect(_on_joined)
		game.net.seats_changed.connect(_on_seats_changed)


# ---------------------------------------------------------------- pure rules (tests)

## Every taken seat is ready (seat 0, the host, by its mat-ready), and there is a crew.
static func everyone_ready(peers: Array, ready: Array, host_r: bool) -> bool:
	var n := 0
	for s in mini(peers.size(), ready.size()):
		if int(peers[s]) <= 0:
			continue          # a free seat, or one held for a player who is reconnecting (net.gd)
		n += 1
		if not (host_r if s == 0 else bool(ready[s])):
			return false
	return n > 0


## One host step of the countdown: [cd_left, event], event "" / "start" / "cancel" / "go".
static func step(cd: float, all: bool, delta: float) -> Array:
	if not all:
		return [-1.0, "cancel" if cd > 0.0 else ""]
	if cd < 0.0:
		return [COUNT, "start"]
	if cd == 0.0:
		return [0.0, ""]             # (gone: waiting for the heist to load)
	cd -= delta
	if cd <= 0.0:
		return [0.0, "go"]
	return [cd, ""]


## The spawn spot of a seat: a row just inside the street door.
static func spawn_spot(seat: int) -> Vector2:
	return ST.collide(ST.SPAWN + Vector2((clampi(seat, 0, 5) % 4 - 1.5) * 0.75, 0.0 if seat < 4 else 0.75))


# ---------------------------------------------------------------- state

func _off() -> bool:
	return game == null or (game.test_mode and not hw.force)


func lobby_on() -> bool:
	return game != null and game.net.active and game.state == game.State.LOBBY


func ready_of(s: int) -> bool:
	var net = game.net
	if not net.active:
		return false
	if s < 0 or s >= Net.MAX_SEATS or int(net.seat_peer[s]) == 0:
		return false
	return host_ready if s == 0 else bool(net.seat_ready[s])


func my_ready() -> bool:
	return ready_of(game.net.local_idx)


func all_ready() -> bool:
	return everyone_ready(game.net.seat_peer, game.net.seat_ready, host_ready)


func ready_count() -> Vector2i:
	var n := 0
	var r := 0
	for s in Net.MAX_SEATS:
		if int(game.net.seat_peer[s]) != 0:
			n += 1
			r += 1 if ready_of(s) else 0
	return Vector2i(r, n)


## Ready or not (the mat, the R key, the Ready pill). Solo: the mat just starts the heist.
func set_mine(r: bool) -> void:
	var net = game.net
	if not net.active:
		if r and hw.active:
			_cheer(hw.me, "victory")
			hw._start_heist()
		return
	if game.state != game.State.LOBBY:
		if r and hw.active:
			hw._start_heist()        # between heists: the mat is the door (the host starts, clients are told)
		return
	if r == my_ready() or launched:
		return
	if net.is_host:
		host_ready = r
		_push()
	else:
		net.set_ready(r)
	game._play_ui("ready_on" if r else "ui_back", 0.0 if r else -9.0)


func toggle() -> void:
	set_mine(not my_ready() if game.net.active else true)


## Why the host can't launch now ("" = it can).
func start_block() -> String:
	if game.dealing != "":
		return "The fence is still dealing"
	return hw.start_block()


func _on_joined() -> void:
	_reset()
	_spawn_in.call_deferred()      # (the host's state turns LOBBY just after hosting)


func _spawn_in() -> void:
	if _off() or not lobby_on() or not hw.wants():
		return
	if hw.active:
		# a reconnect inside the walkable lobby: the host's welcome reloads the level, which takes
		# the hideout down a frame later (hideout_world.gd _process): walk back in right after
		_respawn_until = _t + 2.0
		return
	_respawn_until = -1.0
	hw.pos = spawn_spot(game.net.local_idx)
	hw.yaw = 0.0
	hw.pitch = -0.15
	hw.vel = Vector2.ZERO
	hw.enter()
	_me_spawn = true


func _on_seats_changed() -> void:
	if not _off() and game.net.active and game.net.is_host:
		_push()                    # a late joiner learns the host's ready and the countdown


func _reset() -> void:
	host_ready = false
	cd_left = -1.0
	launched = false
	_beat = -1


## Host -> crew: the host's own ready and the countdown (ms left; -1 none, 0 go).
func _push() -> void:
	var net = game.net
	if not net.active or not net.is_host:
		return
	stats["pushes"] += 1
	var cd_ms := -1 if cd_left < 0.0 else int(ceilf(cd_left * 1000.0))
	for s in range(1, 4):
		if int(net.seat_peer[s]) > 1:
			_lr_state.rpc_id(net.seat_peer[s], host_ready, cd_ms)


@rpc("authority", "call_remote", "reliable")
func _lr_state(hr: bool, cd_ms: int) -> void:
	if game == null or not game.net.active or game.net.is_host:
		return
	stats["got"] += 1
	receive(hr, cd_ms)


## A crew copy takes the host's word (also the tests' way in).
func receive(hr: bool, cd_ms: int) -> void:
	host_ready = hr
	var was := cd_left
	if cd_ms < 0:
		cd_left = -1.0
		if was > 0.0:
			_say("Countdown stopped")
	else:
		cd_left = clampf(cd_ms / 1000.0, 0.0, COUNT)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if _off():
		return
	_t += delta
	if not lobby_on():
		if cd_left >= 0.0 or host_ready or launched:
			_reset()
	elif game.net.is_host:
		_host_step(delta)
	elif cd_left > 0.0:
		cd_left = maxf(cd_left - delta, 0.01)     # "1" until the host says go
	if hw.active and not _was_active:
		on_mat = hw.pos.distance_to(MAT) < MAT_R  # arriving on it doesn't fire
	elif not hw.active and _was_active:
		if on_mat and lobby_on() and my_ready() and not launched:
			set_mine(false)                       # walking out of the hideout steps off the mat
		on_mat = false
	if _respawn_until >= 0.0:
		if not hw.active and lobby_on():
			_spawn_in()
		elif _t > _respawn_until or not lobby_on():
			_respawn_until = -1.0
	_was_active = hw.active
	if hw.active:
		_track_mat()
	_edges()
	_beats()
	_animate(delta)
	if _copy_wait >= 0.0:
		var cr: String = Clip.poll()
		if cr != "wait" or _t - _copy_wait > 2.0:
			_copy_wait = -1.0
			_copied(cr == "ok")
	if wheel and (not hw.active or not hw.walking()):
		wheel = false
	if wheel:
		var s: Vector2 = hw._stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if s.length() > 0.3:
			_aim = s * 100.0
	_ui.queue_redraw()


func _host_step(delta: float) -> void:
	if launched:
		if game.dealing == "" and _t - _launch_t > 2.0:
			_reset()                 # the deal was cancelled or refused: everyone steps on again
			_say("The start was cancelled")
			_push()
		return
	var all := all_ready() and start_block() == ""
	var r := step(cd_left, all, delta)
	cd_left = r[0]
	match r[1]:
		"start":
			stats["starts"] += 1
			_push()
		"cancel":
			stats["cancels"] += 1
			_say("Countdown stopped")
			_push()
		"go":
			_launch()


func _launch() -> void:
	stats["launches"] += 1
	launched = true
	_launch_t = _t
	cd_left = 0.0
	_push()
	if not hw._start_heist():
		_reset()
		_push()


func _track_mat() -> void:
	if not hw.walking():
		return
	var d: float = hw.pos.distance_to(MAT)
	if not on_mat and d < MAT_R:
		on_mat = true
		game._play_ui("ready_step")
		set_mine(true)
	elif on_mat and d > MAT_R + MAT_OFF:
		on_mat = false
		if lobby_on() and my_ready():
			set_mine(false)


## Someone became ready: their egg hops (render only).
func _edges() -> void:
	for s in Net.MAX_SEATS:
		var r := ready_of(s)
		if r and not _prev[s]:
			_cheer(_fig(s), "victory")
		_prev[s] = r


func _beats() -> void:
	var b := -1 if cd_left < 0.0 else ceili(cd_left)
	if b == _beat:
		return
	if b > 0 and (b < _beat or _beat <= 0):
		_beat_t = _t
		game._play_ui("count_beep", 0.0, [1.0, 1.1225, 1.26][clampi(3 - b, 0, 2)])     # A, B, C#: then Go! lands on D
		for f in _crew_figs():
			_hop(f, BEAT_HOP, 0.34)
			Cute.trigger(f, "jump")
	elif b == 0 and _beat > 0:
		_beat_t = _t
		game._play_ui("ready_go")
		for f in _crew_figs():
			_cheer(f, "victory")
	_beat = b


func _fig(s: int) -> Dictionary:
	if s == game.net.local_idx:
		return hw.me
	var e: Dictionary = hw.peers.get(s, {})
	return e.get("fig", {})


func _crew_figs() -> Array:
	var out: Array = []
	if not hw.me.is_empty():
		out.append(hw.me)
	for s in hw.peers:
		var f: Dictionary = hw.peers[s].get("fig", {})
		if not f.is_empty():
			out.append(f)
	return out


func _cheer(f: Dictionary, kind: String) -> void:
	if not f.is_empty():
		Cute.emote(f, kind)


# ---------------------------------------------------------------- spawn hop, puffs, the mat

## A crewmate (or you) pops in: a hop out of a little dust puff.
func spawn_fx(f: Dictionary, at := Vector3.INF) -> void:
	if f.is_empty() or hw.room == null:
		return
	_hop(f, SPAWN_HOP, 0.5)
	Cute.trigger(f, "jump")
	if at == Vector3.INF:
		at = (f["root"] as Node3D).position
	_puff(Vector3(at.x, 0.0, at.z))
	if game.sfx:
		game.sfx.play("whoosh", -14.0, 1.4, "SFX")


func _hop(f: Dictionary, h: float, dur: float) -> void:
	for e in _hops:
		if is_same(e[0], f):
			e[1] = 0.0
			e[2] = maxf(float(e[2]) * 0.5, h)
			e[3] = dur
			return
	_hops.append([f, 0.0, h, dur])


func _puff(at: Vector3) -> void:
	var n := Node3D.new()
	n.position = at
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.96, 0.9, 0.0)
	var sm := SphereMesh.new()
	sm.radius = 0.08
	sm.height = 0.16
	sm.radial_segments = 12
	sm.rings = 6
	for i in 8:
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	hw.room.add_child(n)
	_puffs.append([n, 0.0, m])


func _animate(delta: float) -> void:
	if _me_spawn and not hw.me.is_empty() and (game.curtain == null or not game.curtain.is_up()):
		_me_spawn = false
		spawn_fx(hw.me)
	for i in range(_hops.size() - 1, -1, -1):
		var e: Array = _hops[i]
		var f: Dictionary = e[0]
		if f.is_empty() or not is_instance_valid(f["root"]):
			_hops.remove_at(i)
			continue
		e[1] = float(e[1]) + delta
		var u: float = float(e[1]) / float(e[3])
		if u >= 1.0:
			Cute.trigger(f, "land")
			_hops.remove_at(i)
			continue
		(f["root"] as Node3D).position.y += float(e[2]) * sin(u * PI)   # (the hideout set y = 0 this frame)
	for i in range(_puffs.size() - 1, -1, -1):
		var p: Array = _puffs[i]
		var n: Node3D = p[0]
		p[1] = float(p[1]) + delta
		var u: float = float(p[1]) / 0.6
		if u >= 1.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			_puffs.remove_at(i)
			continue
		var e := 1.0 - pow(1.0 - u, 3.0)
		for k in n.get_child_count():
			var a := TAU * k / 8.0 + 0.3
			var mi := n.get_child(k) as Node3D
			mi.position = Vector3(cos(a) * (0.18 + 0.5 * e), 0.08 + 0.22 * e + 0.05 * sin(k * 1.7), sin(a) * (0.18 + 0.5 * e))
			mi.scale = Vector3.ONE * (0.6 + 0.9 * e) * (1.0 - 0.5 * u)
		(p[2] as StandardMaterial3D).albedo_color.a = 0.5 * (1.0 - u) * (1.0 - u) * smoothstep(0.0, 0.08, u)
	_animate_mat()


## The ready mat: a soft glowing disc with a ring and "Ready up" on the floor. Built with the
## room (hideout_world.gd _ensure_built).
func build_mat(room: Node3D) -> void:
	if _mat != null:
		return
	_mat = Node3D.new()
	_mat.name = "ReadyMat"
	_mat.position = Vector3(MAT.x, 0.0, MAT.y)
	room.add_child(_mat)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = MAT_R
	cm.bottom_radius = MAT_R
	cm.height = 0.025
	cm.radial_segments = 40
	cm.rings = 1
	disc.mesh = cm
	_disc_m = StandardMaterial3D.new()
	_disc_m.albedo_color = Color(0.1, 0.14, 0.16)
	_disc_m.roughness = 0.55
	_disc_m.emission_enabled = true
	_disc_m.emission = Gfx.GOLD
	_disc_m.emission_energy_multiplier = 0.25
	disc.material_override = _disc_m
	disc.position.y = 0.0125
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.add_child(disc)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = MAT_R - 0.07
	tm.outer_radius = MAT_R
	tm.rings = 40
	tm.ring_segments = 6
	ring.mesh = tm
	_ring_m = StandardMaterial3D.new()
	_ring_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_m.albedo_color = Gfx.GOLD
	ring.material_override = _ring_m
	ring.scale = Vector3(1.0, 0.35, 1.0)
	ring.position.y = 0.03
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.add_child(ring)
	_label = Label3D.new()
	_label.text = "Ready up"
	_label.font = Gfx.heading()
	_label.font_size = 72
	_label.pixel_size = 0.0026
	_label.outline_size = 0
	_label.modulate = Color(1.0, 0.92, 0.7, 0.9)
	# flat on the floor along the mat's near edge (at the centre it hid under the eggs standing
	# on the mat, and floating over the mat it left the close hideout camera's frame)
	_turn_label(PI)
	_mat.add_child(_label)
	if not OS.has_feature("web"):
		_light = OmniLight3D.new()     # a warm glow on the eggs standing on it (desktop only)
		_light.position = Vector3(0, 0.45, 0)
		_light.omni_range = 2.0
		_light.light_energy = 0.35
		_light.light_color = Gfx.GOLD
		_light.shadow_enabled = false
		_mat.add_child(_light)


## The mat's words stand along its edge at `yaw` (0 = the +z side), upright for a viewer there.
func _turn_label(yaw: float) -> void:
	_label_yaw = yaw
	var b := Basis(Vector3.UP, yaw)
	_label.basis = b * Basis(Vector3.RIGHT, -PI / 2.0)
	_label.position = b * Vector3(0, 0.031, MAT_R * 0.7)


var _label_yaw := 0.0

func _animate_mat() -> void:
	if _mat == null or not hw.active:
		return
	# the words slide round the edge to whoever looks: from the street door they were upside down
	var cam: Camera3D = hw.cam
	if cam != null:
		var to := cam.global_position - _mat.global_position
		if Vector2(to.x, to.z).length() > MAT_R * 0.5:      # (right over the mat there is no near edge)
			_turn_label(lerp_angle(_label_yaw, atan2(to.x, to.z), 1.0 - exp(-6.0 * get_process_delta_time())))
	var rc := ready_count() if game.net.active else Vector2i(1 if on_mat else 0, 1)
	var k := float(rc.x) / float(maxi(rc.y, 1))
	var col: Color = Gfx.GOLD.lerp(Gfx.GOOD, k)
	var counting := cd_left >= 0.0
	var pulse := 0.5 + 0.5 * sin(_t * (9.0 if counting else 2.6))
	var e := 0.5 + 0.2 * pulse + (0.6 if on_mat else 0.0) + (0.5 if counting else 0.0)
	if counting:
		e += 1.2 * maxf(0.0, 1.0 - (_t - _beat_t) / 0.35)       # a flash on each beat
	_disc_m.emission = col
	_disc_m.emission_energy_multiplier = e
	_ring_m.albedo_color = Color(col.lightened(0.2 * pulse), 1.0)
	_label.modulate = Color(col.darkened(0.78), 0.92)     # dark "paint" on the glowing mat (light text vanished on it)
	_label.visible = not counting     # (the big HUD countdown counts; no second small number)
	_label.text = "Ready up" if not counting else ("Go!" if cd_left == 0.0 else str(ceili(cd_left)))
	if _light != null:
		_light.light_color = col
		_light.light_energy = 0.25 + 0.3 * pulse + (0.6 if counting else 0.0)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if _off() or not hw.active or game.prog.hideout.visible or hw._modal() or hw.mode != "walk":
		return
	var vpt := get_viewport()
	if wheel and event is InputEventMouseMotion:
		_aim = (_aim + event.relative).limit_length(WHEEL_R)
		vpt.set_input_as_handled()
		return
	if event.is_action("p1_emote") and not event.is_echo():
		if event.is_pressed() and not wheel:
			wheel = true
			_aim = Vector2.ZERO
		elif not event.is_pressed() and wheel:
			wheel = false
			var k := wheel_choice()
			if k >= 0:
				hw.play_emote(k)
		vpt.set_input_as_handled()
		return
	if event is InputEventScreenTouch and event.pressed and _pill.size.x > 0.0 and _pill.grow(10.0).has_point(_local(event.position)):
		toggle()
		vpt.set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and _pill.size.x > 0.0 and _pill.grow(10.0).has_point(_local(event.position)):
		if not Touch.on:
			toggle()                 # (under touch the finger's own event above did it)
		vpt.set_input_as_handled()
		return
	if event is InputEventScreenTouch and event.pressed and code_r.size.x > 0.0 and code_r.has_point(_local(event.position)):
		copy_code()
		vpt.set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and code_r.size.x > 0.0 \
			and code_r.has_point(_local(event.position)):
		if not Touch.on:
			copy_code()              # (a click on the code: copied, and the click takes no pointer lock)
		vpt.set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo():
		return
	if ((event is InputEventKey and event.physical_keycode == KEY_C and not game._key_bound(KEY_C))
			or (event is InputEventJoypadButton and event.button_index == COPY_PAD)) and room_code() != "":
		copy_code()                  # C / gamepad X: the room code on the clipboard
		vpt.set_input_as_handled()
		return
	if (event is InputEventKey and event.physical_keycode == KEY_R) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_Y):
		if game.net.active and game.state == game.State.LOBBY:
			toggle()
			vpt.set_input_as_handled()


func _local(p: Vector2) -> Vector2:
	return _ui.get_global_transform_with_canvas().affine_inverse() * p


## The gamepad button that copies the room code while walking the lobby (X: free there).
const COPY_PAD := JOY_BUTTON_X


## The room code (pretty, "ABC-DEF"), or "" when there is none (LAN / no room).
func room_code() -> String:
	var net = game.net
	if net.transport in ["eos", "webrtc"] and game.online_ui != null and String(game.online_ui.room) != "":
		return RoomCode.pretty(game.online_ui.room)
	return ""


## Copies only the room code (OnlineRooms.invite_text) and says so. Called inside the input
## event: on the web the page's copy needs the click / key's user activation (Clip.copy).
func copy_code() -> void:
	if room_code() == "":
		return
	var r: String = Clip.copy(game.online_ui.invite_text(game.online_ui.room))
	if r == "wait":
		_copy_wait = _t
	else:
		_copied(r == "ok")


func _copied(ok: bool) -> void:
	if ok:
		hw.toast("Room code copied", false, true)
	else:
		hw.toast("Couldn't copy: the code is %s" % room_code(), true)


## The wheel's pick: an index into Cute.WHEEL (clockwise from the top), or -1 (the centre).
func wheel_choice() -> int:
	if _aim.length() < 22.0:
		return -1
	var a := atan2(_aim.x, -_aim.y)
	return posmod(roundi(a / (TAU / Cute.WHEEL.size())), Cute.WHEEL.size())


func _say(s: String) -> void:
	_msg = s
	_msg_t = _t


# ---------------------------------------------------------------- overlay

func _draw_ui() -> void:
	code_r = Rect2()
	if _off():
		return
	var c := _ui
	var sz := c.size
	var walk_ui: bool = hw.active and hw.cam != null and not game.prog.hideout.visible and hw.mode in ["walk", "ease_out"] \
		and not hw._modal()
	_pill = Rect2()
	corner_r = Rect2()
	status_r = Rect2()
	if walk_ui:
		_draw_checks(c)
		if game.net.active:
			_draw_corner(c, sz)
		_draw_status(c, sz)
		if Touch.on and lobby_on():
			_draw_pill(c, sz)
		if wheel:
			_draw_wheel(c, sz)
	if lobby_on() and cd_left >= 0.0 and not game.settings_open:
		_draw_count(c, sz)


## The overlay's panels as last drawn (crewmates' name tags hide under them).
func hud_rects() -> Array:
	return [corner_r, status_r, _pill]


## A ✓ badge over your own egg, and right beside each ready crewmate's name tag (the tag
## hideout_world.gd draws at 1.55 m: same text, same pill metrics).
func _draw_checks(c: Control) -> void:
	if not game.net.active:
		return
	for s in Net.MAX_SEATS:
		if not ready_of(s):
			continue
		var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - (_t - _beat_t) / 0.3) if cd_left >= 0.0 else 1.0
		if s == game.net.local_idx:
			if not hw.third_person:
				continue
			var q: Vector3 = hw._to_screen(Vector3(hw.pos.x, 1.62, hw.pos.y))
			if q.z > 0.0:
				check_badge(c, Vector2(q.x, q.y), 13.0 * pop)
			continue
		var e: Dictionary = hw.peers.get(s, {})
		if e.is_empty() or hw.tag_hidden.has(s):
			continue      # (its name tag is hidden under a HUD panel: so is the tick)
		var p: Vector3 = hw._to_screen(Vector3(e["pos"].x, 1.55, e["pos"].y))
		if p.z < 0.0:
			continue
		var nm: String = str(game.net.seat_name[s]) if str(game.net.seat_name[s]) != "" else Gfx.SEATS[s]
		if not e.get("in", false):
			nm += "  ·  in the lobby"
		var half := (Gfx.text_w(Gfx.bold(), nm, 12) + 14.0) / 2.0
		check_badge(c, Vector2(p.x + half + 14.0, p.y), 10.0 * pop)


## Two small overlapping sheets: "copy".
static func _copy_icon(c: CanvasItem, at: Vector2) -> void:
	var col := Color(Gfx.TEXT, 0.7)
	c.draw_rect(Rect2(at + Vector2(-5, -6), Vector2(8, 10)), col, false, 1.4)
	c.draw_rect(Rect2(at + Vector2(-2, -3), Vector2(8, 10)), Color(Ui.INK_1, 1.0))
	c.draw_rect(Rect2(at + Vector2(-2, -3), Vector2(8, 10)), col, false, 1.4)


static func check_badge(c: CanvasItem, at: Vector2, r: float) -> void:
	c.draw_circle(at + Vector2(0, 2), r + 1.5, Color(0, 0, 0, 0.35))
	c.draw_circle(at, r + 1.5, Color(1, 1, 1, 0.9))
	c.draw_circle(at, r, Gfx.GOOD.darkened(0.08))
	check_mark(c, at, r * 0.62, Color(1, 1, 1), maxf(2.0, r * 0.22))


static func check_mark(c: CanvasItem, at: Vector2, s: float, col: Color, w: float) -> void:
	c.draw_polyline(PackedVector2Array([at + Vector2(-0.85, 0.05) * s, at + Vector2(-0.25, 0.62) * s, at + Vector2(0.9, -0.6) * s]),
		col, w, true)


const ROW_PHONE := 20.0      # a phone's crew rows (two names a row)


## The crew corner for `n` crew: top left under the header; a phone: under the corner Menu
## button (TouchBack.corner_rect), two names a row, so it ends above the move stick's ring
## (TouchLayout.stick: 130 px down on a 568 x 320 phone).
static func corner_rect(sz: Vector2, n: int, notes := 0) -> Rect2:
	if not Touch.on:
		return Rect2(24, 96, 272, 50.0 + n * 26.0 + notes * NOTE_H)
	var mb := TouchBack.corner_rect("Menu", true, sz)
	return Rect2(mb.position.x, mb.end.y + 4.0, clampf(sz.x * 0.42, 236.0, 300.0), 30.0 + ceili(n / 2.0) * ROW_PHONE + notes * NOTE_H)


const NOTE_H := 20.0


## The crew corner's lines under the names: a held seat ("Pip lost connection · Waiting 26 s"),
## Find a crew's wait ("Waiting for crew… 1/4 · Start solo anytime") and a public room ("Public ·
## Strangers can join · 1/4"). [[text, colour], ...]
func corner_notes() -> Array:
	var net = game.net
	var out: Array = []
	if not net.active:
		return out
	for s in range(1, 4):
		if int(net.seat_peer[s]) == -1 and s != net.local_idx:
			var left_s := maxi(0, ceili((int(net.hold_until[s]) - Time.get_ticks_msec()) / 1000.0))
			out.append(["%s lost connection  ·  Waiting %d s" % [net.seat_label(s), left_s], Gfx.GOLD])
	var o = game.online_ui
	if net.is_host and o != null and lobby_on():
		var n: int = net.seat_count()
		if o.quick and n <= 1:
			out.append([QuickPlay.waiting_line(n), Gfx.GOOD])
		if o.public_room and String(o.room) != "":
			out.append(["Public  ·  Strangers can join  ·  %d/%d" % [n, Net.MAX_SEATS] if n < Net.MAX_SEATS
				else "Public  ·  Full  ·  %d/%d" % [n, Net.MAX_SEATS], Gfx.TEXT_DIM.lightened(0.2)])
	return out


## A phone: the status line's height (low in the middle, clear of the stick and the buttons, just
## over the station prompt; the hideout's toasts take the same spot).
static func status_y(sz: Vector2) -> float:
	return sz.y - 150.0


## The Ready pill's width (the phone's wallet sits left of it, hideout_world.gd).
func pill_w() -> float:
	return Gfx.text_w(Gfx.heading(), "Not ready" if my_ready() else "Ready", 18) + 56.0


## The room code (never an address) and the crew with their ready ticks, top left.
func _draw_corner(c: Control, sz: Vector2) -> void:
	var net = game.net
	var code := room_code()
	var rows: Array = []
	for s in Net.MAX_SEATS:
		if int(net.seat_peer[s]) != 0:
			rows.append(s)
	var notes := corner_notes()
	var r := corner_rect(sz, rows.size(), notes.size())
	var w := r.size.x
	var two := Touch.on       # a phone: two columns of names, under the corner Menu button
	var col_w := w / 2.0
	corner_r = r
	Ui.panel(c, r, 1, 0.88, Gfx.GOLD if cd_left >= 0.0 else Color(0, 0, 0, 0), Ui.R_MD)
	var eb := ("CODE" if two else "ROOM CODE") if code != "" else "CREW"     # (a phone: a narrower card)
	Ui.eyebrow(c, r.position + Vector2(14, 22), eb, Color(Gfx.GOLD, 0.9))
	if code != "":
		var ew := Ui.eyebrow_w(eb)
		c.draw_string(Gfx.bold(), r.position + Vector2(22 + ew, 23), code, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
		var cw := Gfx.text_w(Gfx.bold(), code, 14)
		_copy_icon(c, r.position + Vector2(22 + ew + cw + 14, 18))      # (a click / tap on the code copies it)
		code_r = Rect2(r.position, Vector2(22 + ew + cw + 30, 30.0 if two else 36.0))
	var rc := ready_count()
	var tally := "%d/%d ready" % [rc.x, rc.y]
	var tw := Gfx.text_w(Gfx.font(), tally, 12)
	c.draw_string(Gfx.font(), Vector2(r.end.x - 14 - tw, r.position.y + 22), tally, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Gfx.GOOD if rc.x == rc.y else Gfx.TEXT_DIM)
	var y := r.position.y + 48.0
	for i in rows.size():
		var s: int = rows[i]
		var lx := r.position.x
		var rx := r.end.x
		if two:      # (a phone: two to a row, a little smaller)
			lx = r.position.x + (i % 2) * col_w + (0.0 if i % 2 == 0 else 6.0)
			rx = lx + col_w + (6.0 if i % 2 == 0 else 0.0)
			y = r.position.y + 42.0 + floori(i / 2.0) * ROW_PHONE
		var seat: String = Gfx.SEATS[s]
		var fs := 12 if two else 13
		var nm := corner_name(net, s, (rx - lx) - (54.0 if two else 80.0), not two, fs)     # (a phone's two columns: no "· Host")
		c.draw_circle(Vector2(lx + (16.0 if two else 22.0), y - 4), 5.0 if two else 6.0, Gfx.PLAYER[seat])
		c.draw_string(Gfx.bold(), Vector2(lx + (28.0 if two else 36.0), y), nm, HORIZONTAL_ALIGNMENT_LEFT,
			(rx - lx) - (54.0 if two else 80.0), fs, Gfx.TEXT)
		var at := Vector2(rx - (16.0 if two else 24.0), y - 4)
		var br := 7.0 if two else 8.0
		if ready_of(s):
			check_badge(c, at, br)
		else:
			c.draw_arc(at, br, 0, TAU, 20, Color(Gfx.TEXT_DIM, 0.6), 1.5, true)
		y += 26.0
	# held seats, Find a crew's wait, a public room: one line each under the names
	var ny := r.end.y - notes.size() * NOTE_H - 4.0
	for nt in notes:
		c.draw_string(Gfx.font(), Vector2(r.position.x + 14, ny + 13), Ui.fit(Gfx.font(), String(nt[0]), 12, w - 28.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, nt[1])
		ny += NOTE_H


## A crew corner row: the name, then " (you)" / "  ·  Host". A long name is shortened with
## "…" so the role always fits in `room` px (13 px bold).
static func corner_name(net, s: int, room: float, host_tag := true, fs := 13) -> String:
	var nm: String = str(net.seat_name[s]) if str(net.seat_name[s]) != "" else Gfx.SEATS[s]
	var tail := ""
	if s == net.local_idx:
		tail += " (you)"
	if s == 0 and host_tag:
		tail += "  ·  Host"
	return Ui.fit(Gfx.bold(), nm, fs, room - Gfx.text_w(Gfx.bold(), tail, fs) - 2.0) + tail


## The line under the pick: what the mat wants of you.
func _draw_status(c: Control, sz: Vector2) -> void:
	var gs := GameSettings.inst()
	var s := ""
	var col: Color = Gfx.TEXT
	if lobby_on():
		if cd_left >= 0.0:
			s = ""
		elif my_ready():
			var rc := ready_count()
			var block := start_block() if game.net.is_host and rc.x == rc.y else ""
			if block != "":
				s = block
				col = Gfx.GOLD
			elif rc.x < rc.y:
				s = "Ready!  Waiting for %d more" % (rc.y - rc.x)
				col = Gfx.GOOD
			else:
				s = "Ready!"
				col = Gfx.GOOD
		else:
			var how := "tap Ready" if Touch.on and Touch.last else "press " + gs.menu_glyph("R")
			s = "Step on the ready mat or %s" % how
	elif not game.net.active and hw.pos.distance_to(MAT) < 2.4 and not hw.near_shelf():     # (not over the trophy card)
		s = "Step on the mat to start the heist"
	if _msg != "" and _t - _msg_t < 2.4:
		s = _msg
		col = Gfx.DANGER.lightened(0.2)
	if Touch.on and hw.toasting():
		s = ""          # (a phone: the toast is on this spot just now)
	if s != "":
		status_r = Gfx.pill(c, Vector2(sz.x / 2.0, status_y(sz) if Touch.on else 76.0), s, 13, Color(Ui.INK_1, 0.85), col, 10)


## Under touch: one Ready pill (the phone layout's own controls are touch_controls.gd).
func _draw_pill(c: Control, sz: Vector2) -> void:
	var r_on := my_ready()
	var txt := "Not ready" if r_on else "Ready"
	var f := Gfx.heading()
	var w := pill_w()
	# top right of the safe area: clear of the touch buttons (Use and its arc bottom right, Emote
	# and View in the row under it) and of the crew corner and the status line
	var sr := TouchLayout.safe_rect(sz, Touch.insets())
	_pill = Rect2(sr.end.x - w - 10.0, sr.position.y + 10.0, w, 48.0)
	Ui.rrect(c, _pill, Color(Gfx.GOOD.darkened(0.45), 0.92) if not r_on else Color(Ui.INK_1, 0.9), 24.0,
		Color(Gfx.GOOD, 0.9), 2)
	if r_on:
		check_mark(c, _pill.position + Vector2(24, 24), 7.0, Gfx.GOOD, 2.5)
	Gfx.text_c(c, f, _pill.get_center() + Vector2(10 if r_on else 0, 0), txt, 18, Gfx.TEXT)


func _draw_wheel(c: Control, sz: Vector2) -> void:
	var at := sz / 2.0
	var pick := wheel_choice()
	c.draw_circle(at, WHEEL_R + 54.0, Color(0, 0, 0, 0.35))
	c.draw_arc(at, 20.0, 0, TAU, 24, Color(1, 1, 1, 0.35), 2.0, true)
	var n: int = Cute.WHEEL.size()
	for i in n:
		var a := TAU * i / n
		var p := at + Vector2(sin(a), -cos(a)) * WHEEL_R
		var on := i == pick
		Gfx.pill(c, p, String(Cute.WHEEL[i][1]), 15 if on else 13, Color(Gfx.GOLD, 0.95) if on else Color(Ui.INK_1, 0.88),
			Ui.ACCENT_INK if on else Gfx.TEXT, 10)
	if _aim.length() >= 22.0:
		c.draw_line(at, at + _aim.limit_length(WHEEL_R - 30.0), Color(Gfx.GOLD, 0.7), 3.0, true)
	Gfx.text_c(c, Gfx.bold(), at + Vector2(0, WHEEL_R + 40.0), "Emote", 13, Gfx.TEXT_DIM)


## 3-2-1-Go!, big in the middle (also over the 2D lobby, for a crewmate who stayed there).
func _draw_count(c: Control, sz: Vector2) -> void:
	var at := Vector2(sz.x / 2.0, sz.y * 0.28)
	var go := cd_left == 0.0
	if not hw.covers():
		# over the 2D lobby: dim it and give the count a card of its own
		at = sz / 2.0 - Vector2(0, 20)
		Ui.scrim(c, Rect2(Vector2.ZERO, sz), 0.8)
		Ui.panel(c, Rect2(at - Vector2(150, 110), Vector2(300, 250)), 1, 0.95, Gfx.GOLD if not go else Gfx.GOOD)
	var txt := "Go!" if go else str(ceili(cd_left))
	var age := _t - _beat_t
	var s := 1.0 + 0.45 * maxf(0.0, 1.0 - age / 0.22)
	var a := clampf(1.2 - age / 0.9, 0.8, 1.0) if not go else 1.0
	Ui.light(c, at, Vector2(220, 160), Color(Gfx.GOLD if not go else Gfx.GOOD, 0.18 * a))
	var did := Ui.scale_at(c, at, s)
	Ui.display_c(c, at + Vector2(0, 4), txt, 132, Color(0, 0, 0, 0.45 * a))
	Ui.display_c(c, at, txt, 132, Color(Gfx.GOLD if not go else Gfx.GOOD, a))
	Ui.unscale(c, did)
	var sub := "The heist starts" if go else "Get ready"
	Gfx.text_c(c, Gfx.heading(), at + Vector2(0, 94), sub, 20, Color(0, 0, 0, 0.5))
	Gfx.text_c(c, Gfx.heading(), at + Vector2(0, 92), sub, 20, Color(Gfx.TEXT, 0.95))
