extends "res://tests/playtest/raccoon_shots.gd"
## The raccoon crew, but stupid: bulging eyes that look two ways, buck teeth, a tongue, floppy arms.
## Design studies, nothing here is in the game. Needs a GPU. Writes shots/silly_<n>.png and _face_.

const GOOFY := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec3 lid : source_color;
uniform vec2 look = vec2(0.0);
uniform float pupil = 0.34;
uniform float top = 2.0;       // the upper lid: everything above this height
uniform float tilt = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float dot_(vec2 p, vec2 c, float r) { float d = length(p - c) - r; float w = fwidth(d) + 0.01; return 1.0 - smoothstep(-w, w, d); }
void fragment() {
	vec2 p = vec2(-lp.x, lp.y);
	float front = step(lp.z, 0.0);
	vec3 c = mix(vec3(0.98, 0.97, 0.95), vec3(0.03, 0.02, 0.04), dot_(p, look, pupil) * front);
	float g = dot_(p, look + vec2(-0.3, 0.34) * pupil, pupil * 0.3) * front;
	c = mix(c, vec3(1.0), g);
	float d = top + tilt * p.x - p.y + 0.12 * p.x * p.x;
	float w = fwidth(d) + 0.01;
	float l = 1.0 - smoothstep(-w, w, d);
	c = mix(c, lid, l);
	ALBEDO = c;
	ROUGHNESS = mix(0.2, 0.8, l);
	SPECULAR = 0.4;
	EMISSION = c * 0.06 + vec3(0.8 * g * (1.0 - l));
}
"""
static var _gsh: Shader


func _ball(p: Node3D, at: Vector3, r: float, look: Vector2, pupil: float, top: float, tilt: float, lid: Color, turn := 0.0) -> void:
	if _gsh == null:
		_gsh = Shader.new()
		_gsh.code = GOOFY
	var m := ShaderMaterial.new()
	m.shader = _gsh
	for kv in [["lid", lid], ["look", look], ["pupil", pupil], ["top", top], ["tilt", tilt]]:
		m.set_shader_parameter(kv[0], kv[1])
	var b := SphereMesh.new()
	b.radius = 1.0
	b.height = 2.0
	b.radial_segments = 40
	b.rings = 20
	Cute._mi(b, m, p, at, Vector3(1, 1.05, 0.85) * r, Vector3(0, turn, 0))


## mouth: 0 open with two buck teeth, 1 a small crooked line with the tongue out, 2 a tiny straight line
func _mouth(p: Node3D, at: Vector3, kind: int, s: float) -> void:
	var ink := Cute.pbr(Color(0.12, 0.04, 0.07), 0.5)
	var pink := Cute.pbr(Color(0.95, 0.45, 0.5), 0.5)
	if kind == 0:
		Cute._mi(Cute.csphere(0.06 * s), ink, p, at, Vector3(1.25, 0.9, 0.35))
		Cute._mi(Cute.csphere(0.036 * s), pink, p, at + Vector3(0, -0.026, -0.012) * s, Vector3(1.2, 0.6, 0.4))
		for x in [-0.017, 0.017]:
			Cute._mi(ArtKit.squircle(0.017 * s, 4.0), _mat(0, Color(1, 0.99, 0.94)), p, at + Vector3(x, 0.034, -0.02) * s, Vector3(0.95, 1.5, 0.5))
	elif kind == 1:
		var pts: Array = []
		for k in 7:
			var t := (k - 3) / 3.0
			pts.append(at + Vector3(0.062 * t, 0.012 * sin(t * 4.0), 0.016 * t * t) * s)
		_tube(p, pts, func(_t): return 0.0075 * s, ink)
		Cute._mi(Cute.csphere(0.027 * s), pink, p, at + Vector3(0.03, -0.027, -0.012) * s, Vector3(0.95, 1.35, 0.5), Vector3(0.2, 0, 0.15))
	else:
		_tube(p, [at + Vector3(-0.035, 0, 0.004) * s, at, at + Vector3(0.035, 0, 0.004) * s], func(_t): return 0.0075 * s, ink)


func _nub(p: Node3D, at: Vector3, s := 1.0) -> void:
	Cute._mi(Cute.csphere(0.036 * s), Cute.pbr(Color(0.07, 0.05, 0.08), 0.18), p, at, Vector3(1.35, 0.95, 0.9))


func _limbs(p: Node3D, sh: Vector3, r: float, pose: String, sleeve: Material, cuff: Material, feet: float) -> void:
	for x in [-1.0, 1.0]:
		var s := Vector3(sh.x * x, sh.y, sh.z)
		if pose == "panic":      # both arms in the air
			_arm(p, s, s + Vector3((0.2 if x < 0.0 else 0.16) * x, 0.1, -0.02), s + Vector3((0.15 if x < 0.0 else 0.26) * x, 0.33 if x < 0.0 else 0.27, -0.04), r, sleeve, cuff, x)
		elif pose == "gold":
			_arm(p, s, s + Vector3(0.1 * x, -0.1, -0.14), Vector3(0.13 * x, sh.y - 0.09, sh.z - 0.38), r, sleeve, cuff, x)
		else:      # hanging, forgotten
			_arm(p, s, s + Vector3(0.09 * x, -0.1, 0.0), s + Vector3(0.1 * x, -0.25, -0.03), r, sleeve, cuff, x)
		var lift := 0.1 if pose == "panic" and x > 0.0 else 0.0
		Cute._mi(Cute.csphere(0.1), _mat(0, DARK), p, Vector3(feet * x, 0.06 + lift, -0.045), Vector3(1.0, 0.62, 1.35), Vector3(0.5 * lift * 10.0, 0, 0))
	if pose == "gold":
		Cute._mi(BoxMesh.new(), Cute.pbr(Color(1.0, 0.75, 0.25), 0.3, 0.5), p, Vector3(0, sh.y - 0.08, sh.z - 0.45), Vector3(0.2, 0.09, 0.1))


func _silly(kind: int, col: Color, pose: String) -> Node3D:
	var root := Node3D.new()
	var p := Cute._joint(root, Vector3.ZERO)
	p.scale = Vector3.ONE * Cute.THIEF_SCALE
	var cuff := _mat(0, CREAM)
	var wild := pose == "panic"
	if kind == 0:      # the hoodie raccoon, not very bright
		var body := _blob(func(d: Vector3) -> Vector3:
			var w := 1.0 + 0.16 * smoothstep(0.6, -0.6, d.y)
			return Vector3(d.x * 0.25 * w, 0.31 + d.y * 0.27, d.z * 0.225 * w))
		Cute._mi(body, _mat(0, col), p, Vector3.ZERO)
		Cute._mi(Cute.csphere(0.1), _mat(0, col.darkened(0.12)), p, Vector3(0, 0.25, -0.205), Vector3(1.35, 0.75, 0.55))
		var ring := TorusMesh.new()
		ring.inner_radius = 0.13
		ring.outer_radius = 0.285
		Cute._mi(ring, _mat(0, col.lightened(0.05)), p, Vector3(0, 0.535, 0.015), Vector3(1, 0.95, 0.95), Vector3(0.12, 0, 0))
		var h := Cute._joint(p, Vector3(0, 0.82, -0.01))
		h.rotation.z = 0.1 if pose == "stand" else -0.05
		var r := Vector3(0.39, 0.32, 0.34)
		Cute._mi(_head_mesh(r), _mat(3, FUR, CREAM, {"size": r * Vector3(1.08, 1, 1)}), h, Vector3.ZERO)
		_ball(h, Vector3(-0.125, 0.05, -0.3), 0.125, Vector2(0.34, -0.1), 0.26 if wild else 0.36, 0.95 if wild else 0.42, 0.1, DARK.lightened(0.07), 0.12)
		_ball(h, Vector3(0.13, 0.065, -0.29), 0.137, Vector2(-0.4, 0.22), 0.22 if wild else 0.32, 2.0 if wild else 0.62, -0.12, DARK.lightened(0.07), -0.12)
		_nub(h, Vector3(0, -0.085, -0.395))
		_mouth(h, Vector3(0.005, -0.172, -0.366), 0, 1.0)
		_ears(h, Vector3(0.27, 0.27, 0.02), 0.145)
		_tail(p, Vector3(0.03, 0.2, 0.17))
		_limbs(p, Vector3(0.235, 0.42, 0.0), 0.06, pose, _mat(0, col), cuff, 0.125)
	elif kind == 1:    # one long bean in the crew colour, a hat far too small
		var deep := col.darkened(0.62)
		var body := _blob(func(d: Vector3) -> Vector3:
			var w := 1.0 + 0.14 * smoothstep(0.5, -0.7, d.y)
			return Vector3(d.x * 0.29 * w, 0.62 + d.y * 0.55, d.z * 0.27 * w))
		Cute._mi(body, _mat(3, col, CREAM, {"fur": col, "dark": deep, "cream": CREAM.lerp(col, 0.1), "mid": Vector3(0, 0.84, 0), "size": Vector3(0.335, 0.27, 0.27)}), p, Vector3.ZERO)
		var h := Cute._joint(p, Vector3(0, 0.84, 0))
		_ball(h, Vector3(-0.1, 0.06, -0.235), 0.112, Vector2(0.42, 0.1), 0.25 if wild else 0.33, 1.1 if wild else 0.3, 0.0, col.darkened(0.25), 0.1)
		_ball(h, Vector3(0.11, 0.05, -0.23), 0.1, Vector2(-0.38, -0.2), 0.25 if wild else 0.33, 1.1 if wild else 0.3, 0.0, col.darkened(0.25), -0.1)
		_nub(h, Vector3(0, -0.055, -0.3), 0.9)
		_mouth(h, Vector3(0.0, -0.135, -0.293), 1 if not wild else 0, 1.0)
		for x in [-1.0, 1.0]:
			var e := Cute._joint(p, Vector3(0.17 * x, 1.1, 0.02))
			e.rotation.z = -0.55 * x
			Cute._mi(Cute.csphere(0.085), _mat(0, col), e, Vector3.ZERO, Vector3(0.85, 1.25, 0.5))
			Cute._mi(Cute.csphere(0.085), _mat(0, deep), e, Vector3(0, -0.005, -0.014), Vector3(0.55, 0.85, 0.4))
		_beanie(p, Vector3(0.03, 1.17, 0.0), 0.1, CREAM.darkened(0.12) if false else Color(0.95, 0.35, 0.3) if col.h > 0.2 else Color(0.3, 0.5, 0.9))
		_tail(p, Vector3(0.03, 0.22, 0.2), 0.95)
		_limbs(p, Vector3(0.29, 0.5, 0.0), 0.052, pose, _mat(0, col), _mat(0, col.darkened(0.15)), 0.13)
	else:              # a loaf: very wide, tiny eyes far apart, nobody home
		var body := _blob(func(d: Vector3) -> Vector3:
			var w := 1.0 + 0.16 * smoothstep(0.5, -0.5, d.y)
			return Vector3(signf(d.x) * pow(absf(d.x), 0.86) * 0.45 * w, 0.44 + signf(d.y) * pow(absf(d.y), 0.9) * 0.38, d.z * 0.34 * w))
		Cute._mi(body, _mat(4, col, col, {"mid": Vector3(0, 0.62, 0), "size": Vector3(0.56, 0.24, 0.34)}), p, Vector3.ZERO)
		for v in [[-0.25, Vector2(0.15, 0.0)], [0.25, Vector2(-0.1, 0.25)]]:
			_ball(p, Vector3(v[0], 0.63, -0.285), 0.062, v[1], 0.4 if not wild else 0.3, 2.0, 0.0, DARK, -v[0] * 0.9)
		_nub(p, Vector3(0, 0.575, -0.362), 1.15)
		_mouth(p, Vector3(0, 0.51, -0.372), 2 if not wild else 0, 1.0)
		_ears(p, Vector3(0.27, 0.79, 0.02), 0.095)
		_tail(p, Vector3(0.03, 0.2, 0.24), 0.95)
		_limbs(p, Vector3(0.47, 0.37, 0.0), 0.056, pose, _mat(0, col), cuff, 0.17)
	return root


func _run() -> void:
	for k in 3:
		var s := _stage(Vector2i(1150, 560), 24)
		(s[2] as Camera3D).look_at_from_position(Vector3(0, 1.0, 4.5), Vector3(0, 0.6, 0))
		for i in 3:
			var f := _silly(k, COLS[i], ["stand", "panic", "gold"][i])
			s[1].add_child(f)
			f.position = Vector3((i - 1) * 1.2, 0, 0)
			f.rotation.y = PI + [0.25, -0.1, -0.3][i]
		await _save(s[0], "silly_%d" % k)
		var q := _stage(Vector2i(560, 560), 15)
		(q[2] as Camera3D).look_at_from_position(Vector3(0, 0.95, 4.0), Vector3(0, [0.74, 0.74, 0.5][k], 0))
		var f := _silly(k, COLS[0], "stand")
		q[1].add_child(f)
		f.rotation.y = PI + 0.1
		await _save(q[0], "silly_face_%d" % k)
	quit()
