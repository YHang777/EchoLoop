class_name CrewPings
extends Node3D
## Co-op without voice chat: aimed, context-aware pings and crewmates' name tags.
## Presentation only. The ping itself is still the lockstep PING input bit (game.gd, Actor):
## it plays the sound, makes the pinger wave, goes into the recording (so the echo pings
## again next loop) and is dropped by the No Talking modifier. This file only decides WHERE
## the pin goes and what it says:
##   - the pinger's machine aims a ray from its camera (what the crosshair is on) when the
##     ping key / pad button / touch PING button is let go: "Guard!" on a guard, "Loot!" on
##     loot, "Door!" on a door or a device, else "Here!" (or the wheel's Danger / Wait) on the floor;
##   - that aim goes to the crew as a crew mark (Net.send_mark, a reliable RPC through the
##     host, never in the sim or its hash) and is matched to the sim ping of the same player;
##   - each aim is remembered per loop, so the echo of that loop pings the same spot.
## Pins are cute map pins in the pinger's colour; they last LIFE seconds, at most PER_PLAYER
## per player, with an arrow at the screen edge while off screen.
## Name tags: a crewmate's name over their head in their colour, fading out up close and
## going faint behind walls.

const LIFE := 5.5              # s a pin stays up
const FADE := 0.6              # s of fading at the end
const PER_PLAYER := 3          # pins per player at once (the oldest goes)
const AIM_WAIT := 1.5          # s: an aim and its sim ping are matched within this
const MK_PING := 1             # crew mark kind (scripts/net.gd send_mark): [MK_PING, x, y, ctx, kind, ref, tick]
const RAY_STEP := 0.1          # m
const RAY_MAX := 34.0          # m
const GUARD_R := 0.8           # m from the aim ray: that guard is the target
const LOOT_R := 0.6
const DEVICE_R := 0.85
const PIN_Y := 1.45            # m: the pin floats over the floor (over a guard's head: GUARD_PIN_Y)
const GUARD_PIN_Y := 2.15
const TAG_Y := 1.45            # m: crewmates' name tags, just over the hat
const TAG_NEAR := Vector2(2.2, 4.5)   # m: a tag fades out this close (gone .. solid)
const TAG_WALL := 0.55         # a crewmate behind a wall: the tag at this alpha
const WHO_FRESH := 1.5         # s: the pinger's name shows under a fresh pin this long

enum { CTX_HERE, CTX_GUARD, CTX_LOOT, CTX_DOOR }
const CTX_WORDS := ["Here!", "Guard!", "Loot!", "Door!"]
const KIND_WORDS := ["Here!", "Danger!", "Wait!"]     # a floor ping, by the wheel's kind (Actor.PING_*)

var heist             # Heist3D
var game
var level: Level
var pins: Array = []      # {player, tag, color, pos, ctx, kind, ref, born, ghost, aimed, node, tick}
var _seen := {}           # sim ping key -> true (already a pin)
var _pending := {}        # player letter -> [{pos, ctx, ref, t, tick}] aims that came before their sim ping
var _aim_log := {}        # recording tag ("A1") -> {tick: [pos, ctx, ref]}: where that loop's pings were aimed
var _cand := {}           # the local aim taken when the ping key was let go
var _tags := {}           # player letter -> {"alpha"}: the name tags handed to the label layout this frame
var labels: LabelLayout   # the one screen-space layout of every world label (pins, tags, echo badges, warnings)
var _overlay: Control
var _layer: CanvasLayer
var _loop_seen := -1
var _tick_seen := -1
var _t := 0.0
var sent: Array = []      # tests: crew marks this machine sent


func setup(h) -> void:
	heist = h
	game = h.game
	level = h.level
	name = "CrewPings"
	_layer = CanvasLayer.new()
	_layer.name = "PingArrows"
	_layer.layer = 2      # over the 3D view (drawn on the HUD's layer 1), hidden under menus (see _Arrows)
	add_child(_layer)
	_overlay = _Arrows.new()
	_overlay.fx = self
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_overlay)
	labels = LabelLayout.new()
	labels.name = "WorldLabels"
	labels.fx = self
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(labels)
	if game != null and game.get("net") != null and game.net.has_signal("crew_mark"):
		game.net.crew_mark.connect(on_crew_mark)


func now() -> float:
	return _t


# ---------------------------------------------------------------- per frame

func update(delta: float, sim_pings: Array) -> void:
	_t += delta
	if labels != null:
		labels.clear()      # (this runs first each frame; echo_marks.gd adds its labels after)
		labels.queue_redraw()
	if game == null or level == null:
		return
	var loop: int = game.loop_no
	if loop != _loop_seen or game.tick < _tick_seen:
		_new_loop()
		_loop_seen = loop
	_tick_seen = game.tick
	if game.state == game.State.PLAYING and InputMap.has_action("p1_ping") and Input.is_action_just_released("p1_ping") \
			and not game.pause_open:
		_cand = aim_now()
		_cand["t"] = _t
	var live := {}
	for p in sim_pings:
		var key := "%s|%d" % [p.get("tag", ""), int(p.get("until", 0))]
		live[key] = true
		if not _seen.has(key):
			_seen[key] = true
			on_sim_ping(p)
	for k in _seen.keys():
		if not live.has(k):
			_seen.erase(k)
	_update_pins()
	_update_tags()
	_quiet_pinned_guards()
	if _overlay != null:
		_overlay.queue_redraw()


func _new_loop() -> void:
	for p in pins:
		if is_instance_valid(p["node"]):
			p["node"].queue_free()
	pins.clear()
	_pending.clear()
	_seen.clear()
	_cand = {}


## A ping the simulation just made (an entry of game.pings): becomes a pin.
func on_sim_ping(p: Dictionary) -> void:
	var tag: String = p.get("tag", "")
	var player := tag.left(1)
	var ghost: bool = p.get("ghost", tag.length() > 1)
	var tick: int = int(p.get("until", 0)) - int(game.PING_TICKS)
	var kind: int = clampi(int(p.get("kind", Actor.PING_GO)), 0, 2)
	var aim := {}
	if not ghost:
		if player == _local_player():
			aim = _cand if not _cand.is_empty() and _t - float(_cand.get("t", -99.0)) < AIM_WAIT else aim_now()
			_cand = {}
			_send(aim, kind, tick)
		else:
			var q: Array = _pending.get(player, [])
			while not q.is_empty():
				var a: Dictionary = q.pop_front()
				if _t - float(a["t"]) < AIM_WAIT:
					aim = a
					break
		if not aim.is_empty():
			_log_aim(player + str(game.loop_no), tick, aim)
	else:
		var la = _aim_log.get(tag, {}).get(tick)
		if la != null:
			aim = {"pos": la[0], "ctx": la[1], "ref": la[2]}
	var pos: Vector2 = aim.get("pos", p.get("pos", Vector2.ZERO))
	add_pin({"player": player, "tag": tag, "color": p.get("color", Gfx.PLAYER.get(player, Gfx.GOLD)), "pos": pos,
		"ctx": int(aim.get("ctx", CTX_HERE)), "kind": kind, "ref": int(aim.get("ref", -1)), "ghost": ghost,
		"aimed": not aim.is_empty(), "tick": tick})


## A crewmate's aim (Net crew_mark). Matched to their sim ping, whichever comes first.
func on_crew_mark(seat: int, m: Array) -> void:
	if m.is_empty() or int(m[0]) != MK_PING or m.size() < 7 or seat < 0 or seat >= Gfx.SEATS.size():
		return
	var player: String = Gfx.SEATS[seat]
	var aim := {"pos": Vector2(float(m[1]), float(m[2])), "ctx": clampi(int(m[3]), 0, CTX_WORDS.size() - 1),
		"ref": int(m[5]), "t": _t, "tick": int(m[6])}
	if level != null:      # inside the map, or it isn't drawn
		aim["pos"] = (aim["pos"] as Vector2).clamp(Vector2.ZERO, Vector2(level.w, level.h) * Level.TILE)
	for p in pins:
		if p["player"] == player and not p["ghost"] and not p["aimed"] and _t - float(p["born"]) < AIM_WAIT:
			p["pos"] = aim["pos"]
			p["ctx"] = aim["ctx"]
			p["ref"] = aim["ref"]
			p["aimed"] = true
			_rebuild(p)
			_log_aim(player + str(game.loop_no), int(p["tick"]), aim)
			return
	if not _pending.has(player):
		_pending[player] = []
	_pending[player].append(aim)
	while _pending[player].size() > PER_PLAYER:
		_pending[player].pop_front()


func _send(aim: Dictionary, kind: int, tick: int) -> void:
	if aim.is_empty():
		return
	var pos: Vector2 = aim["pos"]
	var m := [MK_PING, roundi(pos.x), roundi(pos.y), int(aim["ctx"]), kind, int(aim.get("ref", -1)), tick]
	sent.append(m)
	if game.get("net") != null and game.net.active:
		game.net.send_mark(m)


func _log_aim(rec_tag: String, tick: int, aim: Dictionary) -> void:
	if not _aim_log.has(rec_tag):
		_aim_log[rec_tag] = {}
	_aim_log[rec_tag][tick] = [aim["pos"], int(aim["ctx"]), int(aim.get("ref", -1))]


func _local_player() -> String:
	return game.local_view().player if game.has_method("local_view") else "A"


## Adds a pin (and drops that player's oldest past PER_PLAYER).
func add_pin(p: Dictionary) -> Dictionary:
	p["born"] = _t
	var mine: Array = pins.filter(func(q): return q["tag"] == p["tag"])
	while mine.size() >= PER_PLAYER:
		var old: Dictionary = mine.pop_front()
		_free(old)
		pins.erase(old)
	pins.append(p)
	_rebuild(p)
	var snd: String = Sfx.PING_CTX[clampi(int(p["ctx"]), 0, Sfx.PING_CTX.size() - 1)]
	if game.get("sfx") != null and game.sfx != null:     # what it says, as a little motif (the sim's ping sound already played)
		game.sfx.play_at(snd, p["pos"], -7.0 if p["ghost"] else 0.0)
	if game.get("hud") != null and game.hud != null and not p["ghost"]:     # Settings > Sound captions
		game.hud.sound_caption(snd, p["pos"])
	return p


## The words on a pin.
static func words(ctx: int, kind: int) -> String:
	if ctx == CTX_HERE:
		return KIND_WORDS[clampi(kind, 0, 2)]
	return CTX_WORDS[clampi(ctx, 0, CTX_WORDS.size() - 1)]


## A pin's accent colour: the pinger's colour on the floor, red on a guard (and a Danger
## ping), the loot colour on loot (gold on a Wait ping), the interact mint on a door.
static func accent(ctx: int, kind: int, col: Color) -> Color:
	match ctx:
		CTX_GUARD: return Gfx.DANGER
		CTX_LOOT: return Art.LOOT        # (Palette: colour-blind modes)
		CTX_DOOR: return Art.INTERACT
	return [col, Gfx.DANGER, Gfx.GOLD][clampi(kind, 0, 2)]


func _free(p: Dictionary) -> void:
	if p.get("node") != null and is_instance_valid(p["node"]):
		p["node"].queue_free()
	p["node"] = null


func _rebuild(p: Dictionary) -> void:
	_free(p)
	var col: Color = p["color"]
	var kc := accent(int(p["ctx"]), int(p["kind"]), col)
	var root := Node3D.new()
	root.position = Heist3D.p3(pin_pos(p))
	add_child(root)
	p["node"] = root
	var y := GUARD_PIN_Y if int(p["ctx"]) == CTX_GUARD else PIN_Y
	# floor: a pulsing ring in the accent colour and a soft dot
	var ring := MeshInstance3D.new()
	ring.name = "ring"
	ring.mesh = _ring_mesh()
	ring.material_override = Heist3D.glow_mat(kc, 3.0)
	ring.position.y = 0.05
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	# a thin stem from the floor up to the pin
	var stem := MeshInstance3D.new()
	stem.name = "stem"
	stem.mesh = Cute.cyl(0.014, y - 0.2)
	stem.material_override = Heist3D.glow_mat(col, 1.6)
	stem.position.y = (y - 0.2) / 2.0
	stem.transparency = 0.45
	stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(stem)
	# the pin: a round head in the pinger's colour with a white shine, a cone tip pointing down
	var pin := Node3D.new()
	pin.name = "pin"
	pin.position.y = y
	root.add_child(pin)
	var head := MeshInstance3D.new()
	head.mesh = Cute.csphere(0.15)
	head.material_override = Heist3D.glow_mat(col, 2.4)
	head.position.y = 0.17
	pin.add_child(head)
	var dot := MeshInstance3D.new()
	dot.mesh = Cute.csphere(0.065)
	dot.material_override = Heist3D.glow_mat(kc.lerp(Color.WHITE, 0.55), 3.5)
	dot.position = Vector3(0, 0.17, 0)
	pin.add_child(dot)
	dot.name = "dot"
	var shine := MeshInstance3D.new()
	shine.mesh = Cute.csphere(0.035)
	shine.material_override = Heist3D.glow_mat(Color.WHITE, 4.0)
	shine.position = Vector3(-0.06, 0.25, 0.09)
	pin.add_child(shine)
	var tip := MeshInstance3D.new()
	tip.mesh = Cute.cyl(0.1, 0.24, 0.0)
	tip.material_override = Heist3D.glow_mat(col, 2.4)
	tip.position.y = 0.02
	pin.add_child(tip)
	for m in [head, dot, shine, tip]:
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.scale = Vector3.ONE * 0.01


## Where a pin is now: on a guard or loot it follows its target.
func pin_pos(p: Dictionary) -> Vector2:
	var ref: int = p.get("ref", -1)
	if ref >= 0 and not p["ghost"]:
		if int(p["ctx"]) == CTX_GUARD and ref < level.guards.size():
			return level.guards[ref]["pos"]
		if int(p["ctx"]) == CTX_LOOT and ref < level.items.size():
			var it: Dictionary = level.items[ref]
			if not it["gone"] and it["carrier"] == null:
				return it["pos"]
	return p["pos"]


func _update_pins() -> void:
	for p in pins.duplicate():
		var age := _t - float(p["born"])
		if age >= LIFE:
			_free(p)
			pins.erase(p)
			continue
		var root: Node3D = p["node"]
		if root == null or not is_instance_valid(root):
			continue
		var pos := pin_pos(p)
		root.position = root.position.lerp(Heist3D.p3(pos), 0.35) if age > 0.05 else Heist3D.p3(pos)
		# pop in with an overshoot, bob, fade out at the end
		var pop := 1.0 + 0.35 * sin(clampf(age / 0.28, 0.0, 1.0) * PI) if age < 0.28 else 1.0
		var k := clampf(age / 0.12, 0.05, 1.0) * pop
		root.scale = Vector3.ONE * k
		var fade := 1.0 - clampf((age - (LIFE - FADE)) / FADE, 0.0, 1.0)
		var pin: Node3D = root.get_node("pin")
		var y := GUARD_PIN_Y if int(p["ctx"]) == CTX_GUARD else PIN_Y
		pin.position.y = y + sin(_t * 3.6 + float(p["tick"])) * 0.06
		pin.rotation.y = sin(_t * 1.7) * 0.5
		var ring: Node3D = root.get_node("ring")
		var u := fmod(age * 1.3, 1.0)
		ring.scale = Vector3.ONE * (0.35 + u * 0.9)
		# under the camera: the floor bits fade so no glowing band sweeps the screen
		var d: float = Vector2(root.global_position.x - heist.view_pos.x, root.global_position.z - heist.view_pos.z).length()
		var near := smoothstep(1.2, 3.0, d)
		for m in root.get_children():
			if m is GeometryInstance3D:
				var base := 0.45 if m.name == "stem" else 0.0
				(m as GeometryInstance3D).transparency = 1.0 - (1.0 - base) * fade * near * (1.0 - u * 0.7 if m.name == "ring" else 1.0)
		for m in pin.get_children():
			(m as GeometryInstance3D).transparency = 1.0 - fade
		_pin_label(p, root, pin, age, fade * smoothstep(1.0, 2.2, d))


## A pinned guard keeps his idle chatter to himself (the pin speaks for him; his alert lines
## still show). Runs after heist3d has set this frame's speech bubbles.
func _quiet_pinned_guards() -> void:
	if not ("_guards" in heist):
		return
	for p in pins:
		var ref: int = p.get("ref", -1)
		if int(p["ctx"]) != CTX_GUARD or ref < 0 or ref >= heist._guards.size():
			continue
		var b = heist._guards[ref].get("bubble")
		if b != null and is_instance_valid(b) and (b as Label3D).text in Heist3D.GUARD_LINES:
			SpeechBubble.show(b as Label3D, "")      # (its bubble goes with it)


## A pin's words for the label layout: "Guard!" with a dot in the pinger's colour; the
## pinger's name, small, under it only while the pin is fresh (WHO_FRESH).
func _pin_label(p: Dictionary, root: Node3D, pin: Node3D, age: float, a: float) -> void:
	if labels == null or a <= 0.01:
		return
	var v = game.local_view()
	if v != null and v.cam != null and v.cam.is_inside_tree() and not arrow_for(p, v, Rect2(Vector2.ZERO, Vector2(_hud().W, _hud().H))).is_empty():
		return      # at the screen's edge the edge arrow says it (no second label)
	var col: Color = p["color"]
	var kc := accent(int(p["ctx"]), int(p["kind"]), col)
	var who := String(p["tag"])
	who = ("Echo " + who) if who.length() > 1 else _name_of(p["player"])
	var wp := root.global_position + Vector3(0, (pin.position.y + 0.42) * root.scale.y, 0)
	labels.add("pin", wp, words(int(p["ctx"]), int(p["kind"])), {"col": kc.lerp(Color.WHITE, 0.3), "alpha": a,
		"ink": col.darkened(0.78), "dot": col, "sub": who, "sub_a": 1.0 - smoothstep(WHO_FRESH - 0.3, WHO_FRESH, age),
		"sub_col": col.lerp(Color.WHITE, 0.35), "icon": glyph(int(p["ctx"]), int(p["kind"])), "size": 13, "lift": 2.0})


## The one-character glyph of a ping (the edge arrow's bubble, a pin label dropped to its icon).
static func glyph(ctx: int, kind: int) -> String:
	return ["v", "!", "$", ">"][ctx] if ctx != CTX_HERE else ["v", "!", "II"][kind]


static var _rmesh: TorusMesh


static func _ring_mesh() -> TorusMesh:
	if _rmesh == null:
		_rmesh = TorusMesh.new()
		_rmesh.inner_radius = 0.52
		_rmesh.outer_radius = 0.6
		_rmesh.rings = 40
		_rmesh.ring_segments = 6
	return _rmesh


# ---------------------------------------------------------------- aiming

## What the local player's crosshair is on (their camera's centre ray).
func aim_now() -> Dictionary:
	var v = game.local_view() if game.has_method("local_view") else null
	if v == null or v.cam == null or not v.cam.is_inside_tree():
		var a = v.actor if v != null else null
		return {"pos": a.position if a != null else Vector2.ZERO, "ctx": CTX_HERE, "ref": -1}
	var xf: Transform3D = v.cam.global_transform
	var me = v.actor
	var r := aim_target(xf.origin, -xf.basis.z)
	if r.is_empty():
		return {"pos": me.position if me != null else Vector2.ZERO, "ctx": CTX_HERE, "ref": -1}
	return r


## The ping target of a ray (world origin, direction): {pos (sim px), ctx, ref (guard / item
## index or -1)}, or {} if it hits nothing within RAY_MAX. Walls and shut doors stop it;
## guards, loot and devices close to the ray before that are picked first (guard > loot >
## door), then the floor where it lands (a wall: the floor at its foot).
func aim_target(o: Vector3, d: Vector3) -> Dictionary:
	d = d.normalized()
	var s := Heist3D.S
	var t_hit := -1.0
	var hit := Vector3.ZERO
	var door_cell := Vector2i(-1, -1)
	var t := 0.0
	var prev := o
	while t < RAY_MAX:
		t += RAY_STEP
		var p := o + d * t
		if p.y <= 0.0:
			var tf := (0.0 - o.y) / d.y if absf(d.y) > 1e-6 else t
			t_hit = tf
			hit = o + d * tf
			break
		var c := Level.cell_of(Vector2(p.x, p.z) / s)
		if level.tile_at(c) == Level.WALL or level.blocks_sight(c) or p.y >= Heist3D.WALL_H:
			t_hit = t
			hit = Vector3(prev.x, 0.0, prev.z)
			if _door_cells().has(c):
				door_cell = c
			break
		prev = p
	if t_hit < 0.0:
		return {}
	var best := {}
	var best_rank := 99
	var best_t := INF
	for gi in level.guards.size():
		var gp := Heist3D.p3(level.guards[gi]["pos"], 0.8)
		var r := _ray_dist(o, d, t_hit + 0.3, gp)
		if r[0] < GUARD_R and (best_rank > 0 or r[1] < best_t):
			best = {"pos": level.guards[gi]["pos"], "ctx": CTX_GUARD, "ref": gi}
			best_rank = 0
			best_t = r[1]
	if best_rank > 1:
		for ii in level.items.size():
			var it: Dictionary = level.items[ii]
			if it["gone"] or it["carrier"] != null or int(it.get("guard", -1)) >= 0 or it["kind"] == "coin":
				continue
			var r := _ray_dist(o, d, t_hit + 0.3, Heist3D.p3(it["pos"], 0.5))
			if r[0] < LOOT_R and (best_rank > 1 or r[1] < best_t):
				best = {"pos": it["pos"], "ctx": CTX_LOOT, "ref": ii}
				best_rank = 1
				best_t = r[1]
	if best_rank > 2:
		if door_cell.x >= 0:
			return {"pos": Level.center(door_cell), "ctx": CTX_DOOR, "ref": -1}
		for c: Vector2i in _device_cells():
			var r := _ray_dist(o, d, t_hit + 0.4, Heist3D.c3(c, 0.9))
			if r[0] < DEVICE_R and r[1] < best_t:
				best = {"pos": Level.center(c), "ctx": CTX_DOOR, "ref": -1}
				best_rank = 2
				best_t = r[1]
	if not best.is_empty():
		return best
	return {"pos": Vector2(hit.x, hit.z) / s, "ctx": CTX_HERE, "ref": -1}


## [distance from point q to the ray segment o + d * [0, len], t at the closest point].
static func _ray_dist(o: Vector3, d: Vector3, len: float, q: Vector3) -> Array:
	var t := clampf((q - o).dot(d), 0.0, len)
	return [(o + d * t).distance_to(q), t]


var _doors_c := {}
var _devs_c: Array = []
var _cells_built := false


func _build_cells() -> void:
	_cells_built = true
	for d in level.doors: _doors_c[d["cell"]] = true
	for d in level.locks: _doors_c[d["cell"]] = true
	var devs := {}
	for arr in [level.buttons, level.levers, level.keypads, level.dualkeys, level.terminals]:
		for e in arr:
			devs[e["cell"] if e is Dictionary else e] = true
	if level.dev != null:
		for key in ["readers", "radios"]:
			var arr = level.dev.get(key)
			if arr is Array:
				for e in arr:
					if e is Dictionary and e.has("cell"):
						devs[e["cell"]] = true
	_devs_c = devs.keys()


func _door_cells() -> Dictionary:
	if not _cells_built:
		_build_cells()
	return _doors_c


func _device_cells() -> Array:
	if not _cells_built:
		_build_cells()
	return _devs_c


# ---------------------------------------------------------------- name tags

func _name_of(player: String) -> String:
	if game != null and game.get("net") != null and game.net.active:
		var seat := Gfx.SEATS.find(player)
		if seat >= 0 and String(game.net.seat_name[seat]) != "":
			return String(game.net.seat_name[seat])
	return "Player " + player


## A guard player on the floor (the big "Flattened!" is up).
static func level_down(a) -> bool:
	return a.cop and a.down > 0


func _update_tags() -> void:
	var playing: bool = game.state == game.State.PLAYING and not heist.hide_all_actors and not game.net.reconnecting   # (no tags over the Reconnecting card)
	var me = heist.viewer
	_tags.clear()
	for a in (game.lives if playing else []):
		if a == null or not is_instance_valid(a) or a == me:
			continue
		if RushPvp.hidden(me, a) or me != null and me.cop != a.cop and walled(Vector2(heist.view_pos.x, heist.view_pos.z) / Heist3D.S, a.position):
			continue          # (the other side: no tag gives them away)
		if a.jailed or me != null and is_instance_valid(me) and (me.jailed or me.ice > 0 or me.grab_t > 0 or level_down(me)):      # (or they would stand in the big "Caught!", or on the face you hold)
			continue          # (the Rush's own "in the cell" label names them)
		if a.cuffed and game.level != null and game.level.coop_rescue() and game.level.cuff_ticks(a) >= 0:
			continue          # held in cuffs on the clock: the HUD's "Free B" / "Free Pip" marker names them
		var col: Color = a.color
		var wp := Heist3D.p3(heist.render_pos(a), TAG_Y + (0.25 if a.cuffed else 0.0))
		var k := tag_alpha(heist.view_pos, wp, me, a)
		_tags[a.player] = {"alpha": k}
		if labels != null and k > 0.01:
			labels.add("tag", wp, _name_of(a.player), {"col": col.lerp(Color.WHITE, 0.25), "alpha": k,
				"ink": col.darkened(0.8), "size": 12, "lift": 0.0}.merged({"rush": true} if game.level.rush else {}))


## A name tag's alpha: gone right next to the camera, solid from TAG_NEAR.y, TAG_WALL when a
## wall is between you and them.
func tag_alpha(cam: Vector3, wp: Vector3, me, a) -> float:
	var d := Vector2(wp.x - cam.x, wp.z - cam.z).length()
	var k := smoothstep(TAG_NEAR.x, TAG_NEAR.y, d)
	if me != null and is_instance_valid(me) and walled(me.position, a.position):
		k *= TAG_WALL
	return snappedf(k, 0.02)


## A wall (or a shut door) between two sim points (the vision cones' cached sight ray).
func walled(from: Vector2, to: Vector2) -> bool:
	var dist := from.distance_to(to)
	if dist < 8.0:
		return false
	return heist.sight_ray(from, (to - from).angle(), dist) < dist - 6.0


# ---------------------------------------------------------------- off-screen arrows

## The arrows at the screen edge for pins out of view (HUD coordinates).
class _Arrows extends Control:
	var fx

	func _draw() -> void:
		if fx == null or fx.game == null or fx.pins.is_empty():
			return
		var g = fx.game
		if g.state != g.State.PLAYING or g.get("tablet_up") == true or g.pause_open or g.settings_open or not g.confirm.is_empty():
			return
		var v = g.local_view()
		if v == null or v.cam == null or not v.cam.is_inside_tree():
			return
		var area := Rect2(Vector2.ZERO, Vector2(CrewPings._hud().W, CrewPings._hud().H))
		var inner: Rect2 = fx.arrow_area(area)
		for p in fx.pins:
			var info: Dictionary = fx.arrow_for(p, v, area)
			if info.is_empty():
				continue
			var age: float = fx.now() - float(p["born"])
			var fade := 1.0 - clampf((age - (fx.LIFE - fx.FADE)) / fx.FADE, 0.0, 1.0)
			var at: Vector2 = info["at"]
			var dir: Vector2 = info["dir"]
			var col: Color = p["color"]
			var kc: Color = CrewPings.accent(int(p["ctx"]), int(p["kind"]), col)
			var pop := 1.0 + 0.3 * sin(clampf(age / 0.3, 0.0, 1.0) * PI)
			var r := 17.0 * pop
			# the arrowhead points out towards the pin, the bubble holds a "!" / "v" glyph
			var tipp := at + dir * (r + 13.0)
			var side := dir.orthogonal() * 9.0
			draw_colored_polygon(PackedVector2Array([tipp, at + dir * (r - 2.0) + side, at + dir * (r - 2.0) - side]), Color(col, 0.95 * fade))
			draw_circle(at, r + 3.0, Color(col.darkened(0.6), 0.85 * fade))
			draw_circle(at, r, Color(col, 0.95 * fade))
			draw_circle(at, r * 0.55, Color(kc.lerp(Color.WHITE, 0.5), fade))
			Gfx.text_c(self, Gfx.bold(), at + Vector2(0, 1), CrewPings.glyph(int(p["ctx"]), int(p["kind"])), 14, Color(col.darkened(0.5), fade))
			var dist := int(round(float(info["m"])))
			var label := "%s %d m" % [CrewPings.words(int(p["ctx"]), int(p["kind"])), dist]
			var lp := (at - dir * (r + 16.0)).clamp(inner.position, inner.end)
			Gfx.text_c(self, Gfx.bold(), lp, label, 12, Color(kc.lerp(Color.WHITE, 0.35), fade))


## The band the edge arrows ride in: inside the screen, clear of the HUD's top bar and the
## key hints / timeline along the bottom.
static func arrow_area(area: Rect2) -> Rect2:
	return Rect2(area.position + Vector2(46, 120), area.size - Vector2(92, 120 + 130))


## Where the edge arrow for pin `p` goes, or {} while the pin is on screen:
## {at (HUD px), dir (unit, towards the pin), m (metres away)}.
func arrow_for(p: Dictionary, v, area: Rect2) -> Dictionary:
	var y := GUARD_PIN_Y if int(p["ctx"]) == CTX_GUARD else PIN_Y
	var wp := Heist3D.p3(pin_pos(p), y)
	var s: Vector3 = v.to_screen(wp)
	var sp := Vector2(s.x, s.y)
	var behind := s.z < 0.0
	if not behind and area.grow(-30.0).has_point(sp):
		return {}
	var c := area.get_center()
	var dir := (sp - c)
	if behind:
		dir = -dir      # behind the camera: the projection is mirrored
	if dir.length_squared() < 1.0:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var inner := arrow_area(area)
	var half := inner.size / 2.0
	var k := minf(half.x / maxf(absf(dir.x), 1e-4), half.y / maxf(absf(dir.y), 1e-4))
	var at := inner.get_center() + dir * k
	return {"at": at, "dir": dir, "m": wp.distance_to(heist.view_pos)}


## Hud by path, not class name (scripts/web_loader.gd: the 3D view compiles apart from the HUD
## in the browser's start-up).
static func _hud() -> Script:
	return load("res://scripts/hud.gd")
