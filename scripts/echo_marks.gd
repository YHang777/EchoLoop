class_name EchoMarks
extends Node3D
## Echo clarity and echo notes (presentation only: derived from the recordings and the sim
## state, never written back).
##   Badges: every echo wears a small round badge with its loop's number ("1", "2", "3") in
##     its loop's tint (the hologram ladder of Cute HOLO / Heist3D._echo_trail), just over
##     its hat (drawn by the shared label layout, scripts/label_layout.gd).
##   Action warnings: about a second before an echo opens, presses, grabs or unlocks
##     something (the "marks" its recording kept: Game.cur[i]["marks"]), a ring closes in on
##     the spot; in the last 0.6 s a word and a countdown ("Grab 0.6") show over it. Warnings
##     close together share one ring, the soonest action's.
##   Paradox wobble: when the live crew have already spoiled what an echo is about to do
##     (the loot it reaches for is in someone else's hands, it has been knocked off its
##     recorded path, it has no key for the door it will unlock), the echo wobbles with a
##     red "!" before it fails.
##   Echo notes: Z / LB (hold: pick) drops a short note at your feet for your future loops
##     ("Wait here", "Go now", "Hide", "Look out"). From the next loop on it stands there;
##     it bounces when the loop clock reaches the moment you dropped it. The crew see your
##     notes too (fainter), unless No Talking is on. Sent as a crew mark (Net.send_mark).

const WARN_TICKS := 60         # warn this long before an echo's action (1 s)
const PARADOX_TICKS := 75      # look for a spoiled action this far ahead
const OFF_PX := 10.0           # an echo this far off its recorded path has been knocked off it
const NEAR_ITEM := 1.6 * Level.TILE
const HAT_Y := 1.42            # m over an echo's feet: just over its hat (the badge sits here)
const BADGE_PX := 15.0         # the badge disc, HUD px across
const WARN_LABEL_TICKS := 36   # the warning's words show this close to the action (0.6 s); the ring alone before
const WARN_MERGE_M := 1.0      # warnings this close (m) share one ring
const WARN_MERGE_PX := 60.0    # ... or this close on screen (HUD px; at least 1.2 m across the screen there)
const BADGE_VIEW := 18.0       # m
const MK_NOTE := 2             # crew mark kind: [MK_NOTE, x, y, preset, loop, tick]
const NOTE_HOLD := 0.22        # s: a tap drops "Wait here", a hold opens the wheel
const NOTES_PER_PLAYER := 6
const NOW_TICKS := 90          # a note bounces this close (either side) to its moment
const NOTES := ["Go now", "Look out", "Wait here", "Hide"]      # wheel: up, right, down, left
const NOTE_GLYPH := [">", "!", "II", "~"]
const NOTE_TAP := 2            # a tap: "Wait here"
const WARN_WORDS := {"grab": "Grab", "snatch": "Grab", "button": "Press", "lever": "Lever", "unlock": "Unlock",
	"key turn": "Turn key", "code": "Code", "rescue": "Free", "give": "Pass", "climb": "Climb", "drop": "Drop",
	"vault": "Vault", "hop down": "Hop down", "throw": "Throw"}

var heist
var game
var level: Level
var notes: Array = []          # {player, pos, preset, loop, tick, mine, node, born}
var _badges := {}              # char id -> {text, col, bad, shown}: the badge handed to the label layout
var _warns := {}               # lead char id -> {root, ring, inner, mat, mat2, col, text}
var _recs := {}                # echo tag -> recording
var _recs_loop := -1
var _loop_seen := -1
var _down := -1.0
var _wobbling := {}            # char id -> true
var _hmm := {}                 # "tag|tick" -> true: a spoiled action already made its sound
var _rang := {}                # "tag|tick" -> true: a warning ring already made its faint ting (sound only)
var _wheel: Control
var _layer: CanvasLayer
var _t := 0.0
var sent: Array = []           # tests: crew marks this machine sent


func setup(h) -> void:
	heist = h
	game = h.game
	level = h.level
	name = "EchoMarks"
	_layer = CanvasLayer.new()
	_layer.name = "NoteWheel"
	_layer.layer = 2      # over the 3D view (the HUD's layer 1)
	add_child(_layer)
	_wheel = _Wheel.new()
	_wheel.fx = self
	_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wheel.visible = false
	_layer.add_child(_wheel)
	if game != null and game.get("net") != null and game.net.has_signal("crew_mark"):
		game.net.crew_mark.connect(on_crew_mark)


func update(delta: float, playing: bool) -> void:
	_t += delta
	if game == null or level == null:
		return
	if game.loop_no != _loop_seen:
		if game.loop_no < _loop_seen:      # undo, or a fresh attempt: notes of loops that are gone go
			var keep: int = game.loop_no if game.loop_no > 1 else 0
			for n in notes.duplicate():
				if int(n["loop"]) >= keep:
					_drop_node(n)
					notes.erase(n)
		_loop_seen = game.loop_no
		_hmm.clear()
		_rang.clear()
	if _recs_loop != game.loop_no or _recs.size() != game.recordings.size():
		refresh_recordings()
	_note_input()
	_update_echoes(playing)
	_update_notes()
	if _wheel != null:
		_wheel.visible = game.note_wheel
		if game.note_wheel:
			_wheel.queue_redraw()


func refresh_recordings() -> void:
	_recs.clear()
	for r in game.recordings:
		_recs[game.ghost_tag(r)] = r
	_recs_loop = game.loop_no


# ---------------------------------------------------------------- echoes

## The next action in an echo's recording: {mark, eta (ticks)} or {} if none within `within`.
func upcoming(g: Actor, within := WARN_TICKS) -> Dictionary:
	var rec = _recs.get(g.tag)
	if rec == null:
		return {}
	var fi: int = g.frame_i
	for m in rec.get("marks", []):
		var mt: int = int(m["tick"])
		if mt < fi:
			continue
		if mt - fi > within:
			break
		if WARN_WORDS.has(String(m["text"])):
			return {"mark": m, "eta": mt - fi}
	return {}


## Has the live crew already spoiled the action `m` this echo is about to do?
func blocked(g: Actor, m: Dictionary, eta: int) -> bool:
	if g.cuffed:
		return false
	var rec = _recs.get(g.tag)
	if rec != null:
		var path: PackedVector2Array = rec.get("path", PackedVector2Array())
		var fi: int = g.frame_i - 1
		if fi >= 0 and fi < path.size() and g.position.distance_to(path[fi]) > OFF_PX:
			return true      # knocked off its recorded path: it will reach for thin air
	var what := String(m["text"])
	if what in ["grab", "snatch"] and g.held == null:
		var free := false
		var taken := false
		for it in level.items:
			if it["gone"] or it["kind"] == "coin" or int(it.get("guard", -1)) >= 0:
				continue
			if it["carrier"] == null:
				if (it["pos"] as Vector2).distance_to(m["pos"]) <= NEAR_ITEM:
					free = true
			elif not (it["carrier"] as Actor).is_ghost and (it["start"] as Vector2).distance_to(m["pos"]) <= NEAR_ITEM:
				taken = true
		if taken and not free:
			return true
	if what == "unlock" and eta <= 30 and (g.held == null or g.held["kind"] != "key"):
		return true
	return false


## The loop number an echo's badge shows ("A3" -> "3").
static func badge_text(a: Actor) -> String:
	return a.tag.substr(1) if a.tag.length() > 1 else ""


func _update_echoes(playing: bool) -> void:
	var alive := {}
	var in_loop: bool = playing and game.state == game.State.PLAYING
	var labels: LabelLayout = heist.pings_fx.labels if heist.get("pings_fx") != null else null
	var cands: Array = []          # [char id, upcoming, spoiled, char]
	for id in heist._chars:
		var c: Dictionary = heist._chars[id]
		var a = c.get("actor")
		if a == null or not is_instance_valid(a) or not a.is_ghost:
			continue
		alive[id] = true
		var root: Node3D = c["root"]
		var b: Dictionary = _badges.get(id, {})
		if b.is_empty():
			b = _make_badge(c, a)
			_badges[id] = b
		var d: float = root.global_position.distance_to(heist.view_pos)
		var show: bool = root.visible and float(c.get("fade", 1.0)) > 0.5 and d < BADGE_VIEW and not heist.hide_all_actors
		# the action warning and the paradox check
		var up := upcoming(a, PARADOX_TICKS) if in_loop else {}
		var bad := false
		if not up.is_empty():
			bad = blocked(a, up["mark"], int(up["eta"]))
		if not up.is_empty() and (int(up["eta"]) <= WARN_TICKS or bad):
			cands.append([id, up, bad, c])
		# the wobble and the red "!"
		if bad:
			root.rotation.z = sin(_t * 26.0) * 0.16
			_wobbling[id] = true
			var key := "%s|%d" % [a.tag, int(up["mark"]["tick"])]
			if not _hmm.has(key):
				_hmm[key] = true
				if game.get("sfx") != null and game.sfx != null:
					game.sfx.play_at("crew_hmm", a.position, -6.0, 1.15)
		elif _wobbling.has(id):
			root.rotation.z = 0.0
			_wobbling.erase(id)
		b["text"] = "!" if bad else badge_text(a)
		b["bad"] = bad
		b["shown"] = show
		# the badge: a small disc just over the echo's hat, in the shared label layout
		if show and labels != null:
			var pulse := 1.0 + 0.18 * absf(sin(_t * 9.0)) if bad else 1.0
			labels.add("badge", root.global_transform * Vector3(0, HAT_Y, 0), b["text"], {"col": Gfx.DANGER if bad else b["col"],
				"size": BADGE_PX * pulse, "alpha": smoothstep(BADGE_VIEW, BADGE_VIEW - 3.0, d), "lift": 1.0})
	# warnings close together (1 m in the world, or WARN_MERGE_PX on screen) share one ring: the soonest
	var shown := {}
	for grp in merge_warnings(cands):
		var lead: Array = grp[0]
		var id = lead[0]
		var w: Dictionary = _warns.get(id, {})
		if w.is_empty():
			w = _make_warn(lead[3])
			_warns[id] = w
		_show_warn(w, lead[1], lead[2], grp.size(), labels)
		shown[id] = true
		var rk := "%s|%d" % [id, int(lead[1]["mark"]["tick"])]
		if not _rang.has(rk) and w["root"].visible:
			_rang[rk] = true      # a faint ting as the ring appears (positional: only near ones are heard)
			if game.get("sfx") != null and game.sfx != null:
				game.sfx.play_at("echo_warn", lead[1]["mark"]["pos"])
	for id in _warns.keys():
		if not alive.has(id):
			if is_instance_valid(_warns[id]["root"]):
				_warns[id]["root"].queue_free()
			_warns.erase(id)
		elif not shown.has(id):
			_warns[id]["root"].visible = false
	for id in _badges.keys():
		if not alive.has(id):
			_badges.erase(id)
	for id in _wobbling.keys():
		if not alive.has(id):
			_wobbling.erase(id)


## Groups the warnings (each [id, upcoming, spoiled, char]) whose spots are within a metre of
## each other in the world or WARN_MERGE_PX on the local screen; each group soonest first.
func merge_warnings(cands: Array) -> Array:
	var order := cands.duplicate()
	order.sort_custom(func(x, y): return int(x[1]["eta"]) < int(y[1]["eta"]))
	var v = game.local_view() if game != null else null
	var groups: Array = []
	for c in order:
		var pos: Vector2 = c[1]["mark"]["pos"]
		var into := -1
		for gi in groups.size():
			var lp: Vector2 = groups[gi][0][1]["mark"]["pos"]
			if lp.distance_to(pos) <= WARN_MERGE_M * Level.TILE / 2.0 or _screen_near(v, lp, pos):
				into = gi
				break
		if into < 0:
			groups.append([c])
		else:
			groups[into].append(c)
	return groups


func _screen_near(v, a: Vector2, b: Vector2) -> bool:
	if v == null or v.cam == null or not v.cam.is_inside_tree():
		return false
	var wa := Heist3D.p3(a)
	var sa: Vector3 = v.to_screen(wa)
	var sb: Vector3 = v.to_screen(Heist3D.p3(b))
	if sa.z < 0.0 or sb.z < 0.0:
		return false
	# a metre across the screen at that spot (never under WARN_MERGE_PX)
	var s1: Vector3 = v.to_screen(wa + v.cam.global_transform.basis.x * WARN_MERGE_M)
	var metre := Vector2(sa.x, sa.y).distance_to(Vector2(s1.x, s1.y))
	return Vector2(sa.x, sa.y).distance_to(Vector2(sb.x, sb.y)) < maxf(WARN_MERGE_PX, metre * 1.2)


func _make_badge(c: Dictionary, a: Actor) -> Dictionary:
	var col: Color = c.get("trail_col", Gfx.GHOST_TINT)
	col = col.lerp(Color.WHITE, 0.15)
	col.a = 1.0
	return {"text": badge_text(a), "col": col, "bad": false, "shown": false}


func _make_warn(c: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "echo_warn"
	add_child(root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = c.get("trail_col", Gfx.GHOST_TINT)
	var ring := MeshInstance3D.new()
	ring.mesh = Cute.torus(0.9, 1.0)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.05
	root.add_child(ring)
	var mat2 := mat.duplicate() as StandardMaterial3D
	var inner := MeshInstance3D.new()
	inner.mesh = Cute.torus(0.9, 1.0)
	inner.material_override = mat2
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.position.y = 0.05
	inner.scale = Vector3.ONE * 0.32
	root.add_child(inner)
	return {"root": root, "ring": ring, "inner": inner, "mat": mat, "mat2": mat2, "text": "",
		"col": c.get("trail_col", Gfx.GHOST_TINT)}


## The warning ring's size for an action `eta` ticks away: 1.1 m a second out, closing to 0.34 m.
static func warn_scale(eta: int) -> float:
	return lerpf(0.34, 1.1, clampf(float(eta) / float(WARN_TICKS), 0.0, 1.0))


## The words over a warning ring: none until WARN_LABEL_TICKS before the action (the ring
## alone says "soon"), then "Grab 0.6" (or "! Grab" when it's spoiled).
static func warn_text(word: String, eta: int, bad: bool) -> String:
	if eta > WARN_LABEL_TICKS or (Rush.playing and bad):      # (the Rush: what an echo misses is free again, no alarm)
		return ""
	return ("! " + word) if bad else "%s %.1f" % [word, float(eta) / 60.0]


func _show_warn(w: Dictionary, up: Dictionary, bad: bool, merged: int, labels: LabelLayout) -> void:
	var m: Dictionary = up["mark"]
	var eta: int = up["eta"]
	var root: Node3D = w["root"]
	root.visible = not heist.hide_all_actors
	root.position = Heist3D.p3(m["pos"])
	var u := clampf(float(eta) / float(WARN_TICKS), 0.0, 1.0)     # 1 a second out .. 0 now
	var col: Color = Gfx.DANGER if bad else (w["col"] as Color).lerp(Color.WHITE, 0.2)
	w["ring"].scale = Vector3.ONE * warn_scale(eta) * (1.15 if merged > 1 else 1.0)
	(w["mat"] as StandardMaterial3D).albedo_color = Color(col, 0.35 + 0.5 * (1.0 - u))
	(w["mat2"] as StandardMaterial3D).albedo_color = Color(col, 0.55)
	var word: String = WARN_WORDS.get(String(m["text"]), "")
	w["text"] = warn_text(word, eta, bad)
	var d: float = root.global_position.distance_to(heist.view_pos)
	if labels != null and w["text"] != "" and root.visible and d > 1.6 and d < BADGE_VIEW:
		labels.add("warn", root.global_position + Vector3(0, 0.3, 0), w["text"], {"col": col.lerp(Color.WHITE, 0.3),
			"ink": col.darkened(0.8), "size": 12, "icon": "!" if bad else "%.1f" % (float(eta) / 60.0),
			"lift": 6.0})


# ---------------------------------------------------------------- notes

func _note_input() -> void:
	var v = game.local_view()
	var me = v.actor if v != null else null
	var can: bool = game.state == game.State.PLAYING and InputMap.has_action("p1_note") and not game.pause_open \
		and not game.settings_open and game.confirm.is_empty() and game.lockpick == null and not game.keypad_open \
		and not game.tablet_up and not game.ping_wheel and not game.emote_wheel and me != null and not me.cuffed
	if not can:
		_down = -1.0
		game.note_wheel = false
		return
	if Input.is_action_just_pressed("p1_note"):
		_down = _t
		game.ping_aim = Vector2.ZERO
	if _down >= 0.0 and Input.is_action_pressed("p1_note") and _t - _down > NOTE_HOLD:
		game.note_wheel = true
	if _down >= 0.0 and not Input.is_action_pressed("p1_note"):
		var k := note_choice(game.ping_aim) if game.note_wheel else NOTE_TAP
		_down = -1.0
		game.note_wheel = false
		if k >= 0:
			drop_note(k)


## The note wheel's pick for an aim (mouse / stick, wheel px): an index into NOTES, -1 = centre.
static func note_choice(aim: Vector2) -> int:
	if aim.length() < 22.0:
		return -1
	var a := fposmod(rad_to_deg(aim.angle()) + 90.0, 360.0)   # 0 = up, clockwise
	return int(roundf(a / 90.0)) % NOTES.size()


## Drops one of the NOTES at the local player's feet (and tells the crew).
func drop_note(preset: int) -> Dictionary:
	var me = game.local_view().actor
	if me == null:
		return {}
	var n := add_note(me.player, me.position, preset, game.loop_no, game.tick, true)
	var m := [MK_NOTE, roundi(me.position.x), roundi(me.position.y), preset, game.loop_no, game.tick]
	sent.append(m)
	var quiet: bool = level.gear != null and level.gear.has_mod(Modes.M_QUIET)
	if game.get("net") != null and game.net.active and not quiet:
		game.net.send_mark(m)
	if game.get("sfx") != null and game.sfx != null:
		game.sfx.play("note_drop")
	return n


func on_crew_mark(seat: int, m: Array) -> void:
	if m.is_empty() or int(m[0]) != MK_NOTE or m.size() < 6 or seat < 0 or seat >= Gfx.SEATS.size():
		return
	var pos := Vector2(float(m[1]), float(m[2]))
	if level != null:
		pos = pos.clamp(Vector2.ZERO, Vector2(level.w, level.h) * Level.TILE)
	add_note(Gfx.SEATS[seat], pos, clampi(int(m[3]), 0, NOTES.size() - 1), int(m[4]), int(m[5]), false)


func add_note(player: String, pos: Vector2, preset: int, loop: int, tick: int, mine: bool) -> Dictionary:
	var theirs: Array = notes.filter(func(n): return n["player"] == player)
	while theirs.size() >= NOTES_PER_PLAYER:
		var old: Dictionary = theirs.pop_front()
		_drop_node(old)
		notes.erase(old)
	var n := {"player": player, "pos": pos, "preset": clampi(preset, 0, NOTES.size() - 1), "loop": loop, "tick": tick,
		"mine": mine, "node": null, "born": _t}
	notes.append(n)
	return n


## Is a note up in loop `loop_no`: from the loop after it was dropped on (and, as a 2 s
## "saved" ghost, right where it was dropped).
func note_shown(n: Dictionary, loop_no: int) -> bool:
	return int(n["loop"]) < loop_no or (int(n["loop"]) == loop_no and _t - float(n["born"]) < 2.0)


## Is the loop clock at a note's moment (the note bounces)?
static func note_now(n: Dictionary, tick: int) -> bool:
	return absi(tick - int(n["tick"])) <= NOW_TICKS


func _drop_node(n: Dictionary) -> void:
	if n.get("node") != null and is_instance_valid(n["node"]):
		n["node"].queue_free()
	n["node"] = null


func _update_notes() -> void:
	var in_loop: bool = game.state in [game.State.PLAYING, game.State.BRIEFING]
	for n in notes:
		var on: bool = in_loop and note_shown(n, game.loop_no) and not heist.hide_all_actors
		if not on:
			if n["node"] != null and is_instance_valid(n["node"]):
				n["node"].visible = false
			continue
		if n["node"] == null or not is_instance_valid(n["node"]):
			n["node"] = _make_note(n)
		var root: Node3D = n["node"]
		root.visible = true
		var saved: bool = int(n["loop"]) == game.loop_no
		var now: bool = not saved and game.state == game.State.PLAYING and note_now(n, game.tick)
		if now and int(n.get("rang", -1)) != game.loop_no:
			n["rang"] = game.loop_no      # its moment: a little boing where it stands (once a loop)
			if game.get("sfx") != null and game.sfx != null:
				game.sfx.play_at("note_bounce", n["pos"], 0.0 if n["mine"] else -4.0)
		var card: Node3D = root.get_node("card")
		var base := 1.15 if n["mine"] else 0.95
		card.position.y = base + (absf(sin(_t * 7.0)) * 0.12 if now else sin(_t * 1.6 + float(n["tick"])) * 0.025)
		card.scale = Vector3.ONE * ((1.0 + 0.12 * absf(sin(_t * 7.0))) if now else 1.0) * (1.0 if n["mine"] else 0.8)
		var a := 1.0 if n["mine"] else 0.7
		if saved:
			a *= 0.6 * (1.0 - clampf((_t - float(n["born"]) - 1.4) / 0.6, 0.0, 1.0))
		var d: float = root.position.distance_to(heist.view_pos)
		a *= smoothstep(0.6, 1.4, d)
		var sub: Label3D = card.get_node("sub")
		var st := "Saved for your next loop" if saved else ("Now!" if now else _sub_of(n))
		if sub.text != st:
			sub.text = st
		for ch in card.get_children():
			if ch is SpriteBase3D:
				(ch as SpriteBase3D).modulate.a = a
			elif ch is Label3D:
				(ch as Label3D).modulate.a = a
				(ch as Label3D).outline_modulate.a = 0.85 * a
		var post: GeometryInstance3D = root.get_node("post")
		post.transparency = 1.0 - a * 0.8


func _sub_of(n: Dictionary) -> String:
	if n["mine"]:
		return "From loop %d" % int(n["loop"])
	return "%s · loop %d" % [Net.label(game, String(n["player"])), int(n["loop"])]


func _make_note(n: Dictionary) -> Node3D:
	var col: Color = Gfx.PLAYER.get(n["player"], Gfx.GOLD)
	var root := Node3D.new()
	root.position = Heist3D.p3(n["pos"])
	add_child(root)
	var post := MeshInstance3D.new()
	post.name = "post"
	post.mesh = Cute.cyl(0.02, 1.0)
	post.material_override = Heist3D.glow_mat(col, 1.2)
	post.position.y = 0.5
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(post)
	var foot := MeshInstance3D.new()
	foot.mesh = Cute.cyl(0.2, 0.02)
	foot.material_override = Heist3D.glow_mat(col, 1.5)
	foot.position = Vector3(0, -0.49, 0)
	foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post.add_child(foot)
	var card := Node3D.new()
	card.name = "card"
	card.position.y = 1.15
	root.add_child(card)
	var edge := Sprite3D.new()
	edge.texture = card_tex()
	edge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	edge.pixel_size = 0.0058
	edge.modulate = col
	edge.render_priority = 0
	edge.shaded = false
	card.add_child(edge)
	var paper := Sprite3D.new()
	paper.texture = card_tex()
	paper.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	paper.pixel_size = 0.0052
	paper.modulate = Color(1.0, 0.95, 0.78)
	paper.render_priority = 1
	paper.shaded = false
	card.add_child(paper)
	var lb := Label3D.new()
	lb.name = "text"
	lb.text = "%s  %s" % [NOTE_GLYPH[int(n["preset"])], NOTES[int(n["preset"])]]
	lb.font = Gfx.bold()
	lb.font_size = 40
	lb.outline_size = 0
	lb.modulate = col.darkened(0.55)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.pixel_size = 0.0042
	lb.render_priority = 2
	lb.position.y = 0.02
	card.add_child(lb)
	var sub := Label3D.new()
	sub.name = "sub"
	sub.font = Gfx.font()
	sub.font_size = 26
	sub.outline_size = 8
	sub.outline_modulate = Color(0, 0, 0, 0.85)
	sub.modulate = col.lerp(Color.WHITE, 0.3)
	sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sub.pixel_size = 0.0042
	sub.render_priority = 2
	sub.position.y = 0.33
	card.add_child(sub)
	return root


# ---------------------------------------------------------------- textures

static var _card: ImageTexture


## A white rounded card (notes), 192 x 76 px.
static func card_tex() -> ImageTexture:
	if _card == null:
		_card = ImageTexture.create_from_image(_rrect_img(192, 76, 22.0))
	return _card


static func _rrect_img(w: int, h: int, r: float) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var px := Vector2(x + 0.5, y + 0.5)
			var q := Vector2(maxf(absf(px.x - w / 2.0) - (w / 2.0 - r), 0.0), maxf(absf(px.y - h / 2.0) - (h / 2.0 - r), 0.0))
			var a := clampf(r - q.length() + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


# ---------------------------------------------------------------- the note wheel

## Hold Z / LB: four notes round the screen centre, picked with the mouse or right stick.
class _Wheel extends Control:
	var fx

	func _draw() -> void:
		if fx == null or fx.game == null or not fx.game.note_wheel:
			return
		var c := Vector2(EchoMarks._hud().W, EchoMarks._hud().H) / 2.0
		var pick: int = EchoMarks.note_choice(fx.game.ping_aim)
		draw_circle(c, 132.0, Color(0.04, 0.05, 0.08, 0.55))
		draw_arc(c, 132.0, 0, TAU, 64, Color(1, 1, 1, 0.14), 2.0)
		var cols := [Gfx.GOOD, Gfx.DANGER, Gfx.GOLD, Gfx.GHOST_TINT]
		for i in EchoMarks.NOTES.size():
			var ang := -PI / 2.0 + i * PI / 2.0
			var at := c + Vector2.from_angle(ang) * 86.0
			var on := i == pick
			var col: Color = cols[i]
			var r := 40.0 if on else 34.0
			draw_circle(at, r, Color(col, 0.95 if on else 0.45))
			draw_arc(at, r, 0, TAU, 40, Color(1, 1, 1, 0.8 if on else 0.25), 2.0)
			Gfx.text_c(self, Gfx.bold(), at + Vector2(0, -6), EchoMarks.NOTE_GLYPH[i], 18, Color.WHITE)
			Gfx.text_c(self, Gfx.bold(), at + Vector2(0, 13), EchoMarks.NOTES[i], 11, Color.WHITE)
		var aim: Vector2 = fx.game.ping_aim
		if aim.length() > 4.0:
			draw_line(c, c + aim.limit_length(60.0), Color(1, 1, 1, 0.6), 2.0)
		Gfx.text_c(self, Gfx.bold(), c + Vector2(0, -6), "Echo note", 14, Gfx.TEXT)
		Gfx.text_c(self, Gfx.font(), c + Vector2(0, 12), "For your next loops", 10, Gfx.TEXT_DIM)


## Hud by path, not class name (scripts/web_loader.gd: the 3D view compiles apart from the HUD
## in the browser's start-up).
static func _hud() -> Script:
	return load("res://scripts/hud.gd")
