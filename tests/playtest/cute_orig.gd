## First-edition (git HEAD) character builder, kept only for design comparison shots.
extends RefCounted
## Chibi characters built from primitives with a cartoon shader and ink outlines.
## Thief: round striped burglar with a mask, beanie, big eyes and mitten hands.
## Guard: chubby, mustache, sleepy eyes, donut in one hand, flashlight in the other.

const TOON := """
shader_type spatial;
render_mode diffuse_toon, specular_toon;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 stripe_col : source_color = vec4(1.0);
uniform float stripes = 0.0;
uniform float rim = 0.5;
uniform float gloss = 0.4;
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	vec3 c = albedo.rgb;
	if (stripes > 0.0) {
		c = mix(albedo.rgb, stripe_col.rgb, step(0.5, fract(lpos.y * stripes)));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0 - gloss;
	SPECULAR = 0.5;
	float r = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * r * rim + c * 0.06;
}
"""

const OUTLINE := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform float width = 0.018;
uniform vec4 color : source_color = vec4(0.06, 0.04, 0.09, 1.0);
void vertex() { VERTEX += NORMAL * width; }
void fragment() { ALBEDO = color.rgb; }
"""

const HOLO := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add;
uniform vec4 tint : source_color = vec4(0.4, 0.75, 1.0, 1.0);
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float scan = 0.6 + 0.4 * step(0.5, fract(wp.y * 10.0 - TIME * 1.5));
	ALBEDO = tint.rgb * (0.04 + fres * 0.9) * scan;
}
"""

static var _toon_shader: Shader
static var _outline_mat: ShaderMaterial
static var _holo_shader: Shader


static func toon(col: Color, stripe := Color.WHITE, stripes := 0.0, gloss := 0.4, outline := true) -> ShaderMaterial:
	if _toon_shader == null:
		_toon_shader = Shader.new()
		_toon_shader.code = TOON
		_outline_mat = ShaderMaterial.new()
		var os := Shader.new()
		os.code = OUTLINE
		_outline_mat.shader = os
	var m := ShaderMaterial.new()
	m.shader = _toon_shader
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("stripe_col", stripe)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("gloss", gloss)
	if outline:
		m.next_pass = _outline_mat
	return m


static func holo(col: Color) -> ShaderMaterial:
	if _holo_shader == null:
		_holo_shader = Shader.new()
		_holo_shader.code = HOLO
	var m := ShaderMaterial.new()
	m.shader = _holo_shader
	m.set_shader_parameter("tint", col.lerp(Gfx.GHOST_TINT, 0.35))
	return m


static func _mi(mesh: Mesh, mat: Material, parent: Node3D, pos: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s


static func cyl(r: float, h: float, rb := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r if rb < 0.0 else rb
	c.height = h
	return c


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	return t


## Returns a dictionary of parts so the game can animate them.
static func thief(col: Color, ghost: bool) -> Dictionary:
	var root := Node3D.new()
	var pivot := Node3D.new()     # squash & stretch around the feet
	root.add_child(pivot)
	var body_m: Material
	var dark_m: Material
	var white_m: Material
	var hat_m: Material
	var pink_m: Material
	# ghosts are the same cute thief, washed out and wrapped in a hologram shell
	var base := col.lerp(Gfx.GHOST_TINT, 0.45).lightened(0.15) if ghost else col
	body_m = toon(base, Color(0.97, 0.96, 0.93), 6.5, 0.3)
	dark_m = toon(Color(0.08, 0.07, 0.12), Color.WHITE, 0.0, 0.6)
	white_m = toon(Color(0.98, 0.98, 1.0), Color.WHITE, 0.0, 0.7)
	hat_m = toon(base.darkened(0.2), Color.WHITE, 0.0, 0.2)
	pink_m = toon(Color(1.0, 0.55, 0.65), Color.WHITE, 0.0, 0.2, false)
	if ghost:
		_mi(sphere(0.52), holo(col), pivot, Vector3(0, 0.66, 0), Vector3(1.05, 1.25, 1.05))
		var tail := _mi(cyl(0.3, 0.35, 0.02), holo(col), pivot, Vector3(0, 0.12, 0))
		tail.name = "tail"

	var body := _mi(sphere(0.42), body_m, pivot, Vector3(0, 0.56, 0), Vector3(1.0, 1.12, 0.95))
	# robber mask band
	_mi(cyl(0.405, 0.15), dark_m, pivot, Vector3(0, 0.74, 0))
	# eyes
	var eyes: Array = []
	for x in [-0.14, 0.14]:
		var eye := Node3D.new()
		eye.position = Vector3(x, 0.75, -0.33)
		pivot.add_child(eye)
		_mi(sphere(0.105), white_m, eye, Vector3.ZERO, Vector3(1, 1.1, 0.65))
		var pupil := _mi(sphere(0.06), dark_m, eye, Vector3(0, -0.005, -0.055), Vector3(1, 1.15, 0.6))
		_mi(sphere(0.02), white_m, pupil, Vector3(0.022, 0.025, -0.04))
		eyes.append(eye)
	# blush + little "o" mouth
	if true:
		for x in [-0.24, 0.24]:
			_mi(sphere(0.06), pink_m, pivot, Vector3(x, 0.6, -0.31), Vector3(1, 0.6, 0.35))
	var mouth := _mi(torus(0.022, 0.04), dark_m, pivot, Vector3(0, 0.55, -0.385), Vector3(1, 0.8, 1))
	mouth.rotation.x = PI / 2
	# beanie + pompom
	_mi(sphere(0.33), hat_m, pivot, Vector3(0, 0.98, 0.02), Vector3(1, 0.62, 1))
	_mi(cyl(0.345, 0.09), white_m, pivot, Vector3(0, 0.93, 0.02))
	var pom := _mi(sphere(0.085), white_m, pivot, Vector3(0, 1.2, 0.04))
	# mitten hands
	var hands: Array = []
	for x in [-0.45, 0.45]:
		hands.append(_mi(sphere(0.095), white_m, pivot, Vector3(x, 0.47, 0)))
	# shoes
	var feet: Array = []
	for x in [-0.16, 0.16]:
		feet.append(_mi(sphere(0.11), dark_m, root, Vector3(x, 0.06, -0.03), Vector3(1, 0.65, 1.4)))
	# loot bag on the back (shown while carrying loot)
	var bag := Node3D.new()
	bag.position = Vector3(0, 0.62, 0.42)
	pivot.add_child(bag)
	var bag_m: Material = toon(Color(0.62, 0.5, 0.3), Color.WHITE, 0.0, 0.1)
	_mi(sphere(0.26), bag_m, bag, Vector3.ZERO, Vector3(1, 0.9, 0.8))
	_mi(cyl(0.07, 0.1, 0.1), bag_m, bag, Vector3(0, 0.25, 0))
	var sign := Label3D.new()
	sign.text = "$"
	sign.font = Gfx.bold()
	sign.font_size = 72
	sign.pixel_size = 0.004
	sign.modulate = Color(0.35, 0.22, 0.05)
	sign.position = Vector3(0, 0, 0.21)
	sign.rotation.y = PI
	bag.add_child(sign)
	bag.visible = false
	if ghost:
		for f in feet:
			f.visible = false
	return {"root": root, "pivot": pivot, "body": body, "eyes": eyes, "mouth": mouth, "hands": hands,
		"feet": feet, "bag": bag, "pom": pom, "phase": 0.0, "ghost": ghost}


static func guard() -> Dictionary:
	var root := Node3D.new()
	var pivot := Node3D.new()
	root.add_child(pivot)
	var uni := toon(Color(0.2, 0.27, 0.55), Color.WHITE, 0.0, 0.3)
	var dark := toon(Color(0.08, 0.08, 0.12), Color.WHITE, 0.0, 0.5)
	var skin := toon(Color(1.0, 0.8, 0.66), Color.WHITE, 0.0, 0.2)
	var gold := toon(Color(1.0, 0.8, 0.25), Color.WHITE, 0.0, 0.9)
	var brown := toon(Color(0.35, 0.2, 0.1), Color.WHITE, 0.0, 0.2)
	_mi(sphere(0.55), uni, pivot, Vector3(0, 0.78, 0), Vector3(1.0, 1.15, 0.92))
	_mi(cyl(0.6, 0.1), dark, pivot, Vector3(0, 0.62, 0))
	_mi(sphere(0.07), gold, pivot, Vector3(-0.2, 1.05, -0.47), Vector3(1, 1, 0.4))
	var head := Node3D.new()
	head.position = Vector3(0, 1.5, -0.02)
	pivot.add_child(head)
	_mi(sphere(0.34), skin, head, Vector3.ZERO)
	# sleepy eyes: dots with heavy lids
	var lids: Array = []
	for x in [-0.12, 0.12]:
		_mi(sphere(0.05), dark, head, Vector3(x, 0.04, -0.3), Vector3(1, 1, 0.5))
		lids.append(_mi(sphere(0.062), skin, head, Vector3(x, 0.075, -0.3), Vector3(1.1, 0.6, 0.6)))
	# big mustache + nose
	_mi(sphere(0.07), skin, head, Vector3(0, -0.02, -0.34))
	for x in [-0.09, 0.09]:
		var m := _mi(cyl(0.035, 0.18, 0.05), brown, head, Vector3(x, -0.1, -0.31))
		m.rotation.z = PI / 2 + (0.35 if x < 0 else -0.35)
	# hat
	_mi(cyl(0.3, 0.2, 0.33), uni, head, Vector3(0, 0.3, 0))
	var brim := _mi(cyl(0.36, 0.03), dark, head, Vector3(0, 0.2, -0.06))
	brim.scale = Vector3(1, 1, 1.15)
	_mi(sphere(0.06), gold, head, Vector3(0, 0.33, -0.3), Vector3(1, 1, 0.4))
	# hands: donut (left) and flashlight (right)
	var lhand := _mi(sphere(0.11), skin, pivot, Vector3(-0.58, 0.75, -0.15))
	var donut := _mi(torus(0.05, 0.12), toon(Color(1.0, 0.55, 0.75), Color.WHITE, 0.0, 0.5), lhand, Vector3(0, 0.08, -0.08))
	donut.rotation.x = PI / 2.4
	var rhand := _mi(sphere(0.11), skin, pivot, Vector3(0.58, 0.85, -0.2))
	var torch := _mi(cyl(0.05, 0.3), dark, rhand, Vector3(0, 0, -0.12))
	torch.rotation.x = PI / 2
	var feet: Array = []
	for x in [-0.2, 0.2]:
		feet.append(_mi(sphere(0.13), dark, root, Vector3(x, 0.07, -0.04), Vector3(1, 0.6, 1.4)))
	return {"root": root, "pivot": pivot, "head": head, "lids": lids, "feet": feet, "rhand": rhand,
		"lhand": lhand, "donut": donut, "phase": 0.0}


## Walk / idle / alert animation for a thief. Visual only.
static func animate_thief(c: Dictionary, delta: float, t: float, walking: bool, alert: bool, carrying_loot: bool) -> void:
	if walking:
		c["phase"] += delta * 13.0
	else:
		c["phase"] = lerpf(c["phase"], roundf(c["phase"] / PI) * PI, delta * 8.0)
	var ph: float = c["phase"]
	var hop := absf(sin(ph)) * (0.09 if walking else 0.0)
	var breathe := sin(t * 2.4) * 0.015
	var squash := (1.0 - absf(sin(ph)) * 0.1) if walking else 1.0 + breathe
	var pivot: Node3D = c["pivot"]
	if c["ghost"]:
		hop += 0.1 + sin(t * 3.0) * 0.04   # ghosts float
	pivot.position.y = hop
	pivot.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))
	pivot.rotation.z = sin(ph) * (0.08 if walking else 0.0)
	var feet: Array = c["feet"]
	feet[0].position.z = -0.03 + sin(ph) * (0.16 if walking else 0.0)
	feet[1].position.z = -0.03 - sin(ph) * (0.16 if walking else 0.0)
	feet[0].position.y = 0.06 + maxf(0.0, sin(ph)) * (0.08 if walking else 0.0)
	feet[1].position.y = 0.06 + maxf(0.0, -sin(ph)) * (0.08 if walking else 0.0)
	var hands: Array = c["hands"]
	hands[0].position = Vector3(-0.45, 0.47 + (0.25 if alert else 0.0), -sin(ph) * (0.14 if walking else 0.0))
	hands[1].position = Vector3(0.45, 0.47 + (0.25 if alert else 0.0), sin(ph) * (0.14 if walking else 0.0))
	# eyes: blink, and pop wide when spotted
	var blink := fmod(t + float(c.get("seed", 0.0)), 3.3) < 0.1
	for e in c["eyes"]:
		var s := 1.35 if alert else 1.0
		e.scale = Vector3(s, s * (0.12 if blink and not alert else 1.0), s)
	c["mouth"].scale = Vector3(1.6, 1.6, 1.6) if alert else Vector3(1, 0.8, 1)
	c["pom"].position.y = 1.2 + sin(ph * 2.0) * (0.03 if walking else 0.0)
	c["bag"].visible = carrying_loot


static func animate_guard(c: Dictionary, delta: float, t: float, alarm: bool, sus: float) -> void:
	c["phase"] += delta * 7.0
	var ph: float = c["phase"]
	var pivot: Node3D = c["pivot"]
	pivot.position.y = absf(sin(ph)) * 0.05
	pivot.rotation.z = sin(ph) * 0.05
	var feet: Array = c["feet"]
	feet[0].position.z = -0.04 + sin(ph) * 0.15
	feet[1].position.z = -0.04 - sin(ph) * 0.15
	# lids open up when suspicious
	var open := clampf(sus * 1.5, 0.0, 1.0)
	if alarm:
		open = 1.0
	for l in c["lids"]:
		l.position.y = 0.075 + open * 0.06
	c["head"].position.y = 1.5 + (0.12 if alarm else 0.0)
	# munch the donut now and then
	var munch := fmod(t, 5.0) > 4.4 and not alarm and sus == 0.0
	c["lhand"].position = Vector3(-0.3, 1.32, -0.35) if munch else Vector3(-0.58, 0.75, -0.15)
