extends SubViewport
## The result page's raccoons (rush_ui.gd draws the picture beside the headline): you on the
## left, the others on the right. Whoever won cheers; thieves who lost stand behind bars.
## Only a picture: nothing here touches the simulation.

const TALL := 1.72             # metres from the bottom to the top of the picture
const MARGIN := 112.0          # from the page's edge to your middle, in page pixels
const CHEERS := ["party", "flex", "twirl", "party", "slide"]
const SULKS := ["sideeye", "bonk", "sideeye"]

var key := ""                  # which result this was built for
var _figs: Array = []          # [figure, won, seconds to the next emote, how many so far]
var _t := 0.0
var _stage: Node3D


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED


## who: [[player, guard?, won?, behind bars?], ...], you first. page: the picture's size in page pixels.
func build(new_key: String, who: Array, page: Vector2) -> void:
	key = new_key
	size = Vector2i(page * 1.5)
	_figs.clear()
	if _stage != null:
		_stage.free()
	_stage = Node3D.new()
	add_child(_stage)
	_light()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = TALL
	cam.position = Vector3(0, TALL / 2.0 + 0.28, 6.0)
	cam.rotation.x = -0.07
	_stage.add_child(cam)
	var m := TALL / page.y     # metres per page pixel
	var edge := (page.x / 2.0 - MARGIN) * m
	_stand(who[0], Vector3(-edge, 0, 0), 1.0, PI + 0.35)
	if who[0][3]:
		_bars(-edge, 1.16)
	# up to three others in a row, those in the cell together behind one set of bars
	var rest := who.slice(1).filter(func(w): return not w[3]) + who.slice(1).filter(func(w): return w[3])
	rest = rest.slice(maxi(0, rest.size() - 3)) if who[0][1] else rest.slice(0, 3)
	if rest.is_empty():
		return
	var k: float = [1.0, 0.72, 0.54][rest.size() - 1]
	var gap := 1.02 * k
	var caged: Array = []
	for i in rest.size():
		var x := edge + (i - (rest.size() - 1) / 2.0) * gap
		_stand(rest[i], Vector3(x, 0, -0.3 * (i % 2)), k, PI - 0.35)
		if rest[i][3]:
			caged.append(x)
	if not caged.is_empty():
		_bars((caged[0] + caged[-1]) / 2.0, caged[-1] - caged[0] + 1.16 * k)


func _stand(w: Array, at: Vector3, k: float, yaw: float) -> void:
	var col: Color = Gfx.PLAYER[w[0]]
	var look: Dictionary = Cosmetics.look_of(w[0])
	if w[1]:      # (as in the building: Heist3D._make_character)
		look = {"body": "officer", "hat": "officer", "hat_col2": col, "mask": look.get("mask", "band")}
		col = Color(0.16, 0.24, 0.46).lerp(col, 0.12)
	var f := Cute.thief(col, false, look)
	f["seed"] = _figs.size() * 1.7 + 0.4
	f["root"].position = at
	f["root"].scale = Vector3.ONE * k
	f["root"].rotation.y = yaw
	_stage.add_child(f["root"])
	_figs.append([f, w[2], 0.35 + 0.3 * _figs.size(), _figs.size()])


func _bars(x: float, wide: float) -> void:
	var steel := Cute.satin(Color(0.42, 0.45, 0.52), 0.3, Color.WHITE, 0.0, 0.0, 0.02, 0.2, 0.6)
	var n := maxi(3, roundi(wide / 0.25))
	for i in n + 1:
		Cute._mi(Cute.cyl(0.02, 1.16), steel, _stage, Vector3(x + (float(i) / n - 0.5) * wide, 0.58, 1.0))
	for y in [0.03, 1.15]:
		Cute._mi(Cute.cyl(0.028, wide + 0.06), steel, _stage, Vector3(x, y, 1.0)).rotation.z = PI / 2


func _light() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.62)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.55, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.93, 0.82)
	_stage.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.35, PI - 0.5, 0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.65, 0.78, 1.0)
	_stage.add_child(rim)


func step(delta: float) -> void:
	_t += delta
	for q in _figs:
		q[2] -= delta
		if q[2] <= 0.0 and not Gfx.calm_fx:
			var list: Array = CHEERS if q[1] else SULKS
			Cute.emote(q[0], list[q[3] % list.size()])
			q[3] += 1
			q[2] = 2.1 if q[1] else 4.2
		Cute.animate_thief(q[0], delta, _t, false, false, false)
