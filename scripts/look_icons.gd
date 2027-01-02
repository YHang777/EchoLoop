class_name LookIcons
extends Node
## The wardrobe's item pictures: every item of one page on the real figure, side by side in one
## small viewport that is drawn once (no image is read back). The figures are made two a frame and
## thrown away after the picture. Until it is there `draw` says false and the page shows its swatch.

const CELL := 128              # px of one item
const COLS := 6
const SPAN := 1.5              # m of height one cell shows
## Which part of the cell each slot looks at: centre (0..1) and size.
const CROP := {"hat": [Vector2(0.5, 0.33), 0.56], "mask": [Vector2(0.5, 0.43), 0.48], "body": [Vector2(0.5, 0.52), 0.86],
	"mitt": [Vector2(0.17, 0.7), 0.3], "back": [Vector2(0.5, 0.52), 0.86]}

var _vp: SubViewport
var _w: Node3D
var _cam: Camera3D
var _key := ""
var _ids: Array = []
var _todo: Array = []
var _wait := 0
var _ready_key := ""


func _build() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_w = Node3D.new()
	_vp.add_child(_w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.72, 0.8)
	env.environment.ambient_light_energy = 0.75
	_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.75, 0.55, 0)
	key.light_energy = 1.3
	key.light_color = Color(1.0, 0.94, 0.85)
	_vp.add_child(key)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.position = Vector3(0, 0, 10)
	_vp.add_child(_cam)


## The page with these items, on a raccoon in colour `col`.
func want(slot: String, items: Array, col: Color) -> void:
	var key := "%s|%s|%d" % [slot, col.to_html(), items.size()]
	if key == _key or not CROP.has(slot):
		return
	_key = key
	_ready_key = ""
	_wait = 0
	if _vp == null:
		_build()
	for n in _w.get_children():
		n.queue_free()
	_ids = items.map(func(it): return it["id"])
	_todo = []
	for i in items.size():
		_todo.append([i, slot, items[i]["id"], col])
	var rows := ceili(items.size() / float(COLS))
	_vp.size = Vector2i(COLS, rows) * CELL
	_cam.size = rows * SPAN
	# the cells are SPAN high and wide
	_cam.position = Vector3(COLS * SPAN / 2.0, -rows * SPAN / 2.0, 10)


func _process(_d: float) -> void:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:      # drawn: the figures have done their job
			_ready_key = _key
			for n in _w.get_children():
				n.queue_free()
		return
	for k in 2:
		if _todo.is_empty():
			break
		var t: Array = _todo.pop_front()
		var c := Cute.thief(t[3], false, Cosmetics.outfit_look({t[1]: t[2]}))
		var r: Node3D = c["root"]
		_w.add_child(r)
		r.position = Vector3((int(t[0]) % COLS + 0.5) * SPAN, -(int(t[0]) / COLS + 1) * SPAN + 0.3, 0)
		r.rotation.y = {"back": 0.35, "mitt": PI - 0.5}.get(t[1], PI - 0.3)
		Cute.animate_thief(c, 0.0, 1.0, false, false, false)
		if c.has("tail") and t[1] != "back":      # (a slice of it stuck out at the side)
			c["tail"].visible = false
		if _todo.is_empty():
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			_wait = 3


func draw(ci: CanvasItem, box: Rect2, slot: String, id: String) -> bool:
	var i := _ids.find(id)
	if _ready_key == "" or i < 0 or not _ready_key.begins_with(slot + "|"):
		return false
	var cr: Array = CROP[slot]
	var at := Vector2(i % COLS, i / COLS) * CELL
	var sz: float = cr[1] * CELL
	ci.draw_texture_rect_region(_vp.get_texture(), box, Rect2(at + cr[0] * CELL - Vector2(sz, sz) / 2.0, Vector2(sz, sz)))
	return true
