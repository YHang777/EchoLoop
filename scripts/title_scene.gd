class_name TitleScene
extends Node3D
## The crew behind the title (presentation only: reads the level's grid, writes nothing).
##
## The camera stands at eye level in the most open lit spot of the map behind the title; the egg
## crew waits there, right of the menu and above the job cards, and player A's echo copies what A
## does half a second later: the game's idea, before a word of it is read.
##  - Picked once per map (find_spot), from the floor grid and the ceiling lamps.
##  - A phone: its job cards fill the right half but for one empty place in the grid (five cards,
##    two columns): A, B and the echo stand small in that gap (Hud.title_gap).
##  - Off in Lights Out jobs, and on a phone with no gap: the view of the whole map from above
##    stays (game.gd _update_cameras).
##  - Reduce motion (Ui.calm_motion): the camera stands still and nobody plays an emote.
##  - Web lite: the picture holds still once it settles (game.gd _title_still), the crew with it.

const FOV := 40.0
const CAM_Y := 1.12
const DIST := 6.3           # m, camera to crew
const SHIFT := 1.4         # m, the crew stands this far right of the picture's middle
const ECHO_LAG := 0.55      # s, A's echo behind A
const GAP := Vector2(3.2, 6.0)      # s between emotes
const GAP_MIN := Vector2(0.2, 0.18)      # a phone's gap must be at least this much of the screen
const GAP_SPAN := 3.9       # m of crew across the gap
const GAP_MID := Vector2(-0.2, 0.6)    # the middle of A, B and the echo: m right of `at` + SHIFT, m up
const ACTS := ["wave", "twirl", "party", "flex", "sideeye", "thumbs", "victory"]
## Where each figure stands: [seat, right (m), towards the camera (m), turn (rad)]
const PLACES := [["A", -0.46, 0.5, 0.2], ["B", 0.9, 0.6, -0.1], ["C", 1.86, -0.15, -0.3], ["D", 0.24, -0.95, 0.05]]
const ECHO_AT := [-1.42, -0.2, 0.32]

var gap := Rect2()          # a phone: the empty place in the job grid, in 0..1 of the screen
var aspect := 2.0
var spot := {}              # {"at" (m), "dir" (camera looks along it)}; empty: no good spot
var figs := {}              # seat -> figure
var echo := {}
var key: SpotLight3D        # a warm key over the menu's shoulder (not on web lite: no extra lights there)
var web_lite := false       # (set by game.gd: Heist3D.web_lite)
var _t := 0.0
var _wait := 1.6
var _worn := 0              # Cosmetics.seat_outfits, hashed, as the crew was built
var _turn := 0              # whose emote is next (A first: the echo joke lands early)
var _echo_q: Array = []     # [when, kind]
var _rng := RandomNumberGenerator.new()     # its own: never the sim's


func _ready() -> void:
	_rng.randomize()
	visible = false


## A new map (or none): find the spot; the crew is built when the title shows.
func setup(level) -> void:
	_clear()
	spot = find_spot(level)


## Someone changed clothes (the hideout's wardrobe) since the crew was built: dress them again.
## True when it did (web lite: the held picture must be drawn again).
func redress() -> bool:
	if figs.is_empty() or _worn == Cosmetics.seat_outfits.hash():
		return false
	_clear()
	return true


func _clear() -> void:
	for c in figs.values() + ([echo] if not echo.is_empty() else []):
		c["root"].queue_free()
	figs.clear()
	echo = {}
	_echo_q.clear()


func ready_to_show() -> bool:
	return not spot.is_empty() and (not Ui.compact or gap.size.x >= GAP_MIN.x and gap.size.y >= GAP_MIN.y)


## The most open place to stand: `dir` runs from the camera past the crew. Every cell the picture's
## near half needs is floor, the room goes on behind the crew, and a ceiling lamp hangs near.
static func find_spot(level) -> Dictionary:
	if level == null:
		return {}
	var best := {}
	var best_k := -1.0
	for y in level.h:
		for x in level.w:
			var c := Vector2i(x, y)
			if level.tile_at(c) != Level.FLOOR:
				continue
			for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				var side := Vector2i(-d.y, d.x)
				var ok := true
				for back in range(-3, 2):
					for s in range(-1, 3):
						if level.tile_at(c + d * back + side * s) != Level.FLOOR:
							ok = false
							break
					if not ok:
						break
				if not ok:
					continue
				var deep := 0
				while deep < 9 and level.tile_at(c + d * (deep + 1)) == Level.FLOOR:
					deep += 1
				var wide := 0
				while wide < 4 and level.tile_at(c + d * 2 - side * (wide + 1)) == Level.FLOOR:
					wide += 1
				# a wall close enough to read behind the crew beats a black hall
				var k := 6.0 - absf(deep - 4.0) + wide * 0.4
				if k > best_k:
					best_k = k
					best = {"at": Heist3D.c3(c), "dir": Vector3(d.x, 0, d.y)}
	return best


## The title's camera. `sway`: the slow drift (desktop; not under Reduce motion or web lite).
func cam_xform(sway: bool) -> Transform3D:
	var d: Vector3 = spot["dir"]
	var right := d.cross(Vector3.UP)
	var at: Vector3 = spot["at"]
	var k := 1.0 if sway and not Ui.calm_motion else 0.0
	if Ui.compact:
		var mid := at + right * (SHIFT + GAP_MID.x) + Vector3.UP * GAP_MID.y
		return Transform3D(Basis(), mid - d * DIST + Vector3.UP * (CAM_Y - GAP_MID.y)).looking_at(mid, Vector3.UP)     # (lens() puts it in the gap)
	var p := at - d * DIST + right * (0.22 * sin(_t * 0.17) * k) + Vector3.UP * (CAM_Y + 0.05 * sin(_t * 0.23) * k)
	return Transform3D(Basis(), p).looking_at(at + Vector3.UP * 0.62, Vector3.UP)


## A phone: the lens is shifted so what the camera looks at lands in the gap (turning the camera
## there instead stretched the eggs); anywhere else the plain lens.
func lens(cam: Camera3D) -> void:
	var want := Camera3D.PROJECTION_FRUSTUM if visible and Ui.compact else Camera3D.PROJECTION_PERSPECTIVE
	if cam.projection != want:
		cam.projection = want
	if want == Camera3D.PROJECTION_FRUSTUM:
		var th := tan(deg_to_rad(fov()) * 0.5) * cam.near
		cam.size = th * 2.0
		cam.frustum_offset = (gap.get_center() * 2.0 - Vector2.ONE) * Vector2(-aspect, 1.0) * th


## The title camera's vertical field of view: on a phone, so that GAP_SPAN fills the gap.
func fov() -> float:
	if not Ui.compact:
		return FOV
	return clampf(rad_to_deg(2.0 * atan(GAP_SPAN / maxf(gap.size.x, 0.05) * 0.5 / aspect / DIST)), 30.0, 75.0)


func _build() -> void:
	_worn = Cosmetics.seat_outfits.hash()
	for p in PLACES:
		if Ui.compact and not p[0] in ["A", "B"]:
			continue      # (a phone's gap has room for two and the echo; its memory is tight)
		var c := Cute.thief(Gfx.PLAYER[p[0]], false, Cosmetics.look_of(p[0]))
		c["seed"] = float(figs.size()) * 1.7
		_place(c, p[1], p[2], p[3])
		figs[p[0]] = c
	echo = Cute.thief(Gfx.PLAYER["A"], true, Cosmetics.look_of("A"))
	_place(echo, ECHO_AT[0], ECHO_AT[1], ECHO_AT[2])
	if key == null and not web_lite:
		key = SpotLight3D.new()
		key.light_color = Color(1.0, 0.86, 0.68)
		key.light_energy = 2.2
		key.light_specular = 0.3
		key.spot_range = 9.0
		key.spot_angle = 34.0
		key.spot_angle_attenuation = 1.6
		add_child(key)
	if key != null:
		var d: Vector3 = spot["dir"]
		var at: Vector3 = (spot["at"] as Vector3) + d.cross(Vector3.UP) * SHIFT
		key.look_at_from_position(at - d * 4.2 - d.cross(Vector3.UP) * 2.0 + Vector3.UP * 1.95, at + Vector3.UP * 0.6)


func _place(c: Dictionary, x: float, z: float, turn: float) -> void:
	var d: Vector3 = spot["dir"]
	var right := d.cross(Vector3.UP)
	add_child(c["root"])
	c["root"].position = (spot["at"] as Vector3) + right * (SHIFT + x) - d * z
	c["root"].rotation.y = atan2(d.x, d.z) + turn      # (a figure faces -z: back at the camera)


func update(delta: float, on: bool) -> void:
	on = on and ready_to_show()
	if visible != on:
		visible = on
	if not on:
		return
	if figs.is_empty():
		_build()
	_t += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = _rng.randf_range(GAP.x, GAP.y)
		if not Ui.calm_motion:
			var kind: String = ACTS[_rng.randi() % ACTS.size()]
			var seat: String = PLACES[_turn % figs.size()][0]
			_turn += 1
			Cute.emote(figs[seat], kind)
			if seat == "A":
				_echo_q.append([_t + ECHO_LAG, kind])
	while not _echo_q.is_empty() and _t >= _echo_q[0][0]:
		Cute.emote(echo, _echo_q.pop_front()[1])
	for s in figs:
		Cute.animate_thief(figs[s], delta, _t, false, false, false)
	Cute.animate_thief(echo, delta, _t, false, false, false)
