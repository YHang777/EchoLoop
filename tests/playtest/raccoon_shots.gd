extends "res://tests/playtest/crew_reactions.gd"
## The raccoon crew, design studies (nothing here is in the game): one smooth head with painted
## markings, big eyes, mitten paws, a fluffy ringed tail. Needs a GPU. Writes shots/rac_<name>.png.

const SH := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform int mode = 0;            // 0 plain, 1 rings along the length, 2 rings by height, 3 the head, 4 head and jumper in one
uniform vec3 a : source_color = vec3(0.5);
uniform vec3 b : source_color = vec3(0.9);
uniform vec3 fur : source_color = vec3(0.5);
uniform vec3 cream : source_color = vec3(0.9);
uniform vec3 dark : source_color = vec3(0.1);
uniform float n = 6.0;
uniform float off = 0.0;
uniform vec3 size = vec3(1.0);
uniform vec3 mid = vec3(0.0);
uniform float rough = 0.85;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float el(vec2 p, vec2 c, vec2 r, float t) {
	p -= c; p = vec2(cos(t) * p.x + sin(t) * p.y, -sin(t) * p.x + cos(t) * p.y);
	return length(p / r) - 1.0;
}
float in_(float d) { float w = fwidth(d) + 0.02; return 1.0 - smoothstep(-w, w, d); }
vec3 face(vec3 q) {
	vec2 p = vec2(abs(q.x), q.y);
	float front = smoothstep(0.12, -0.02, q.z);
	vec3 c = fur;
	c = mix(c, cream, front * in_(el(p, vec2(0.38, -0.02), vec2(0.62, 0.53), 0.16)));
	c = mix(c, dark, front * in_(el(p, vec2(0.42, -0.02), vec2(0.48, 0.40), 0.22)));
	c = mix(c, fur * 0.62, front * in_(el(p, vec2(0.0, 0.5), vec2(0.085, 0.42), 0.0)));
	c = mix(c, cream, front * in_(el(p, vec2(0.0, -0.42), vec2(0.3, 0.25), 0.0)));
	return c;
}
void fragment() {
	vec3 c = a;
	if (mode == 1) { float s = sin((UV.y * n + off) * 6.2832); c = mix(a, b, smoothstep(-0.12, 0.12, s)); }
	if (mode == 2) { float s = sin((lp.y * n + off) * 6.2832); float w = fwidth(lp.y * n) * 6.0 + 0.02; c = mix(a, b, smoothstep(-w, w, s)); }
	if (mode == 3) { c = face((lp - mid) / size); }
	if (mode == 4) {
		c = face((lp - mid) / size);
		float s = sin((lp.y * n + off) * 6.2832);
		float e = lp.y + 0.05 * cos(lp.x * 5.0) ;
		c = mix(mix(a, b, smoothstep(-0.12, 0.12, s)), c, smoothstep(0.455, 0.465, e));
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	EMISSION = c * (0.03 + 0.28 * f);
}
"""
const FUR := Color(0.56, 0.52, 0.53)
const CREAM := Color(0.97, 0.93, 0.87)
const DARK := Color(0.20, 0.16, 0.21)
var _sh: Shader


func _mat(mode: int, a := Color.WHITE, b := Color.WHITE, o := {}) -> ShaderMaterial:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = SH
	var m := ShaderMaterial.new()
	m.shader = _sh
	m.set_shader_parameter("mode", mode)
	for kv in [["a", a], ["b", b], ["fur", FUR], ["cream", CREAM], ["dark", DARK]]:
		m.set_shader_parameter(kv[0], kv[1])
	for k in o:
		m.set_shader_parameter(k, o[k])
	return m


## A ball pushed into shape by fn(direction) -> point.
func _blob(fn: Callable, cols := 64, rows := 40) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(u: float, v: float) -> Vector3:
		return fn.call(Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)))
	for i in rows + 1:
		for j in cols + 1:
			var v := clampf(PI * i / rows, 0.0005, PI - 0.0005)
			var u := TAU * j / cols
			var du: Vector3 = at.call(u + 0.004, v) - at.call(u - 0.004, v)
			var dv: Vector3 = at.call(u, minf(v + 0.004, PI - 0.0001)) - at.call(u, maxf(v - 0.004, 0.0001))
			var nm := du.cross(dv).normalized()
			st.set_normal(nm if nm.dot(at.call(u, v) - fn.call(Vector3.ZERO)) > 0.0 else -nm)
			st.set_uv(Vector2(float(j) / cols, float(i) / rows))
			st.add_vertex(at.call(u, v))
	for i in rows:
		for j in cols:
			var k := i * (cols + 1) + j
			for q in [k, k + cols + 1, k + 1, k + 1, k + cols + 1, k + cols + 2]:
				st.add_index(q)
	return st.commit()


## A soft tube through the points, thickness by rad(0..1), closed at both ends.
func _tube(p: Node3D, pts: Array, rad: Callable, mat: Material) -> void:
	var cv := Curve3D.new()
	for i in pts.size():
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) / 5.0
		cv.add_point(pts[i], -t, t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var seg := 28
	var len := cv.get_baked_length()
	var ref := Vector3(0.31, 0.2, 0.93).normalized()
	for i in n + 1:
		var t := float(i) / n
		var c := cv.sample_baked(t * len)
		var d := (cv.sample_baked(minf(t + 0.02, 1.0) * len) - cv.sample_baked(maxf(t - 0.02, 0.0) * len)).normalized()
		var x := d.cross(ref).normalized()
		var y := d.cross(x)
		for j in seg + 1:
			var o := x * cos(TAU * j / seg) + y * sin(TAU * j / seg)
			var slope: float = (float(rad.call(minf(t + 0.01, 1.0))) - float(rad.call(maxf(t - 0.01, 0.0)))) / (0.02 * len)
			st.set_normal((o - d * slope).normalized())
			st.set_uv(Vector2(float(j) / seg, t))
			st.add_vertex(c + o * float(rad.call(t)))
	for i in n:
		for j in seg:
			var k := i * (seg + 1) + j
			for q in [k, k + seg + 1, k + 1, k + 1, k + seg + 1, k + seg + 2]:
				st.add_index(q)
	Cute._mi(st.commit(), mat, p, Vector3.ZERO)


## An arm from the shoulder to the paw: jumper sleeve, cuff, a soft mitten paw with a thumb.
func _arm(p: Node3D, s: Vector3, e: Vector3, h: Vector3, r: float, sleeve: Material, cuff: Material, side: float, thumb := Vector3.ZERO) -> void:
	_tube(p, [s, e, h], func(t): return lerpf(r * 1.12, r * 0.92, t), sleeve)
	Cute._mi(Cute.csphere(r * 1.12), sleeve if int(sleeve.get_shader_parameter("mode")) == 0 else _mat(0, sleeve.get_shader_parameter("a")), p, s)
	var up := (h - e).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.8 else Vector3.DOWN).normalized()
	var j := Cute._joint(p, h)
	j.basis = Basis(x, up, x.cross(up))
	Cute._mi(Cute.csphere(r * 1.12), cuff, j, Vector3.ZERO, Vector3(1, 0.5, 1))
	var paw := _mat(0, DARK)
	Cute._mi(Cute.csphere(r * 1.22), paw, j, Vector3(0, r * 0.95, 0), Vector3(1.0, 1.08, 0.88))
	var td := thumb if thumb != Vector3.ZERO else Vector3(-side, 0.5, -0.25)
	Cute._mi(Cute.csphere(r * 0.5), paw, j, Vector3(0, r * 0.75, 0) + td.normalized() * r * 1.15, Vector3(1, 1.2, 1))


var style := 0      # the eyes: 0 round and bright, 1 happy and cheeky, 2 big dark buttons


const EYE := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec3 iris : source_color;
uniform vec3 lid : source_color;
uniform int style = 0;
uniform float side = 1.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float dot_(vec2 p, vec2 c, float r) { float d = length(p - c) - r; float w = fwidth(d) + 0.01; return 1.0 - smoothstep(-w, w, d); }
void fragment() {
	vec2 p = lp.xy;
	p.x = -p.x;      // (+x: the right of the picture)
	vec3 deep = vec3(0.02, 0.012, 0.03);
	vec3 c = vec3(0.97, 0.97, 1.0);
	vec2 m = vec2(0.05 * side, 0.0);
	if (style == 2) {
		c = deep;
		float low = dot_(p, vec2(0.0, -0.06), 0.8) * (1.0 - dot_(p, vec2(0.0, 0.2), 0.78));
		c = mix(c, mix(iris, iris * 1.5 + 0.08, smoothstep(-0.3, -0.85, p.y)), low);
	} else {
		vec3 ir = mix(iris * 0.55, iris * 1.35 + 0.05, smoothstep(0.45, -0.7, p.y));
		c = mix(c, iris * 0.35, dot_(p, m, 0.84));
		c = mix(c, ir, dot_(p, m, 0.78));
		c = mix(c, deep, dot_(p, m + vec2(0.0, 0.03), 0.56));
	}
	float g = max(dot_(p, m + vec2(-0.28, 0.36), 0.235), dot_(p, m + vec2(0.3, -0.34), 0.105));
	c = mix(c, vec3(1.0), g);
	if (style == 1) {      // a smile pushes the lower lid up into an arch
		float d = p.y + 0.36 + 0.34 * p.x * p.x;
		float w = fwidth(d) + 0.01;
		float l = 1.0 - smoothstep(-w, w, d);
		c = mix(c, lid, l);
		g *= 1.0 - l;
	}
	ALBEDO = c;
	ROUGHNESS = 0.22;
	SPECULAR = 0.35;
	EMISSION = c * 0.05 + vec3(0.9 * g);
}
"""
static var _esh: Shader


func _eyes(p: Node3D, y: float, z: float, gap: float, s: float, iris: Color, _look := Vector2.ZERO) -> void:
	if _esh == null:
		_esh = Shader.new()
		_esh.code = EYE
	for x in [-gap, gap]:
		var e := Cute._joint(p, Vector3(x, y, z))
		e.rotation.y = -x * 1.1
		var m := ShaderMaterial.new()
		m.shader = _esh
		m.set_shader_parameter("iris", iris)
		m.set_shader_parameter("lid", DARK)
		m.set_shader_parameter("style", style)
		m.set_shader_parameter("side", signf(x))
		var ball := SphereMesh.new()      # (radius 1, so the shader paints in eye units)
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 40
		ball.rings = 20
		Cute._mi(ball, m, e, Vector3.ZERO, Vector3(1.04, 1.14, 0.5) * 0.102 * s)


func _ears(h: Node3D, at: Vector3, r: float) -> void:
	var fn := func(d: Vector3) -> Vector3:      # a rounded triangle, flat from front to back
		var k := 1.0 - 0.5 * smoothstep(-0.4, 1.0, d.y)
		return Vector3(d.x * k, d.y * 1.15, d.z * 0.42 * k) * r
	var m := _blob(fn, 32, 20)
	for x in [-1.0, 1.0]:
		var e := Cute._joint(h, Vector3(at.x * x, at.y, at.z))
		e.rotation = Vector3(-0.1, 0.25 * x, -0.42 * x)
		Cute._mi(m, _mat(0, FUR), e, Vector3.ZERO)
		Cute._mi(m, _mat(0, DARK), e, Vector3(0, -0.005, -r * 0.16), Vector3(0.68, 0.7, 0.75))


func _head_mesh(r: Vector3) -> Mesh:
	return _blob(func(d: Vector3) -> Vector3:
		var wide := 1.0 + 0.13 * smoothstep(0.5, -0.45, d.y)
		var p := Vector3(d.x * r.x * wide, d.y * r.y, d.z * r.z)
		var tuft := exp(-Vector3(absf(d.x), d.y, d.z).distance_squared_to(Vector3(0.93, -0.36, 0.02)) / 0.035)     # cheek fluff
		p.x += signf(d.x) * 0.035 * tuft
		p.z -= 0.05 * exp(-Vector2(d.x, d.y + 0.33).length_squared() / 0.09) * smoothstep(0.0, -0.5, d.z)        # a hint of a snout
		return p)


func _nose(h: Node3D, y: float, z: float) -> void:
	var ink := Cute.pbr(Color(0.07, 0.05, 0.08), 0.18)
	Cute._mi(Cute.csphere(0.036), ink, h, Vector3(0, y, z), Vector3(1.35, 0.9, 0.8))
	if style == 1:      # an open, laughing mouth
		var g := Cute._mi(Cute.grin_mesh(0.062, 0.062, 0.0), ink, h, Vector3(0, y - 0.05, z + 0.012))
		Cute._mi(Cute.grin_mesh(0.038, 0.026, 0.003), Cute.pbr(Color(0.95, 0.45, 0.47), 0.6), g, Vector3(0, -0.034, 0))
	else:      # a wide smile, corners up
		var pts: Array = []
		for k in 9:
			var t := (k - 4) / 4.0
			pts.append(Vector3(0.068 * t, y - 0.088 + 0.034 * t * t, z + 0.006 + 0.022 * t * t))
		_tube(h, pts, func(t): return 0.0035 + 0.0055 * sin(t * PI), ink)
	for x in [-1.0, 1.0]:      # rosy cheeks
		Cute._mi(Cute.csphere(0.042), _mat(0, Color(0.96, 0.62, 0.58)), h, Vector3(0.2 * x, y - 0.06, z + 0.083), Vector3(1.25, 0.7, 0.3), Vector3(0, -0.55 * x, 0))


func _beanie(h: Node3D, at: Vector3, r: float, col: Color) -> void:
	var knit := Cute.satin(col, 0.8, col.darkened(0.14), 0.0, 22.0, 0.08, 0.2, 0.3, 120.0, 0.9)
	var j := Cute._joint(h, at)
	j.rotation = Vector3(0.14, 0, -0.1)
	Cute._mi(Cute.csphere(r), knit, j, Vector3.ZERO, Vector3(1, 0.86, 1))
	Cute._mi(Cute.csphere(r), _mat(0, CREAM), j, Vector3(0, -0.01, 0), Vector3(1.1, 0.3, 1.1))
	Cute._mi(Cute.csphere(r * 0.3), _mat(0, CREAM), j, Vector3(0, r * 0.98, 0))


func _tail(p: Node3D, at: Vector3, k := 1.0) -> void:
	_tube(p, [at, at + Vector3(0.1, 0.0, 0.25) * k, at + Vector3(0.3, 0.2, 0.34) * k, at + Vector3(0.4, 0.52, 0.27) * k, at + Vector3(0.3, 0.76, 0.2) * k],
		func(t): return 0.155 * k * sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (t - 0.72) / 0.28), 2.0))) * smoothstep(-0.25, 0.45, t), _mat(1, FUR, DARK, {"n": 4.0, "off": 0.38}))


## kind: "a" jumper and beanie, "b" one round piece like today's egg, "c" hoodie, ears free.
func _raccoon(kind: String, col: Color, pose: String) -> Node3D:
	var root := Node3D.new()
	var p := Cute._joint(root, Vector3.ZERO)
	p.scale = Vector3.ONE * Cute.THIEF_SCALE
	var knit := _mat(2, col, CREAM, {"n": 7.2, "off": 0.15})
	var sleeve := _mat(1, col, CREAM, {"n": 2.5, "off": 0.25})
	var cuff := _mat(0, CREAM)
	var iris := col.lerp(Color(0.5, 0.3, 0.12), 0.25).darkened(0.1)
	var sh := Vector3(0.235, 0.41, 0.0)
	var h: Node3D
	if kind == "b":
		var body := _blob(func(d: Vector3) -> Vector3:
			var w := 1.0 + 0.1 * smoothstep(0.7, -0.5, d.y)
			return Vector3(d.x * 0.4 * w, 0.58 + d.y * 0.5, d.z * 0.37 * w - 0.03 * exp(-Vector2(d.x, d.y - 0.22).length_squared() / 0.05) * smoothstep(0.0, -0.5, d.z)))
		Cute._mi(body, _mat(4, col, CREAM, {"n": 7.2, "off": 0.15, "mid": Vector3(0, 0.79, 0), "size": Vector3(0.44, 0.32, 0.4)}), p, Vector3.ZERO)
		h = Cute._joint(p, Vector3(0, 0.79, 0))
		_eyes(h, 0.0, -0.325, 0.155, 1.0, iris)
		_nose(h, -0.085, -0.412)
		_ears(h, Vector3(0.25, 0.24, 0.02), 0.13)
		_beanie(h, Vector3(0, 0.255, 0.02), 0.19, col)
		sh = Vector3(0.36, 0.44, 0.0)
	else:
		var body := _blob(func(d: Vector3) -> Vector3:
			var w := 1.0 + 0.16 * smoothstep(0.6, -0.6, d.y)
			return Vector3(d.x * 0.25 * w, 0.31 + d.y * 0.27, d.z * 0.225 * w))
		if kind == "a":
			Cute._mi(body, knit, p, Vector3.ZERO)
		else:
			Cute._mi(body, _mat(0, col), p, Vector3.ZERO)
			sleeve = _mat(0, col)
			Cute._mi(Cute.csphere(0.1), _mat(0, col.darkened(0.12)), p, Vector3(0, 0.25, -0.205), Vector3(1.35, 0.75, 0.55))
			var ring := TorusMesh.new()
			ring.inner_radius = 0.13
			ring.outer_radius = 0.285
			ring.rings = 48
			ring.ring_segments = 24
			Cute._mi(ring, _mat(0, col.lightened(0.05)), p, Vector3(0, 0.535, 0.015), Vector3(1, 0.95, 0.95), Vector3(0.12, 0, 0))
			Cute._mi(Cute.csphere(0.19), _mat(0, col.lightened(0.05)), p, Vector3(0, 0.49, 0.15), Vector3(1.15, 0.75, 0.75), Vector3(0.5, 0, 0))
			for x in [-0.055, 0.055]:
				_tube(p, [Vector3(x, 0.5, -0.19), Vector3(x * 1.2, 0.43, -0.235), Vector3(x * 1.25, 0.37, -0.25)], func(_t): return 0.011, _mat(0, CREAM))
		h = Cute._joint(p, Vector3(0, 0.82, -0.01))
		h.rotation = Vector3(0, 0, 0.05 if pose == "wave" else -0.04)
		var r := Vector3(0.39, 0.32, 0.34)
		Cute._mi(_head_mesh(r), _mat(3, FUR, CREAM, {"size": r * Vector3(1.08, 1, 1)}), h, Vector3.ZERO)
		_eyes(h, -0.015, -0.305, 0.165, 1.08, iris, Vector2(0.004, 0))
		_nose(h, -0.1, -0.392)
		_ears(h, Vector3(0.27, 0.27, 0.02), 0.145)
		if kind == "a":
			_beanie(h, Vector3(0, 0.29, 0.02), 0.2, col)
		else:      # a tuft of hair
			for i in 3:
				var q := i - 1.0
				_tube(h, [Vector3(0.022 * q, 0.27, -0.03), Vector3(0.045 * q + 0.01, 0.35, -0.035), Vector3(0.09 * q + 0.03, 0.4 + 0.02 * (1.0 - absf(q)), -0.06)],
					func(t): return 0.036 * pow(1.0 - t, 0.6) + 0.001, _mat(0, FUR))
	_tail(p, Vector3(0.03, 0.2, 0.17))
	for x in [-1.0, 1.0]:
		var s := Vector3(sh.x * x, sh.y, sh.z)
		if pose == "wave" and x < 0.0:
			_arm(p, s, s + Vector3(-0.16, 0.02, -0.05), s + Vector3(-0.23, 0.17, -0.1), 0.064, sleeve, cuff, x)
		elif pose == "gold":
			_arm(p, s, s + Vector3(0.07 * x, -0.1, -0.14), Vector3(0.13 * x, 0.32, -0.3), 0.064, sleeve, cuff, x)
		else:
			_arm(p, s, s + Vector3(0.1 * x, -0.07, -0.02), s + Vector3(0.13 * x, -0.17, -0.05), 0.064, sleeve, cuff, x)
		Cute._mi(Cute.csphere(0.1), _mat(0, DARK), p, Vector3(0.125 * x, 0.06, -0.045), Vector3(1.0, 0.62, 1.35))
	if pose == "gold":
		Cute._mi(BoxMesh.new(), Cute.pbr(Color(1.0, 0.75, 0.25), 0.3, 0.5), p, Vector3(0, 0.33, -0.37), Vector3(0.2, 0.09, 0.1))
	return root


func _stage(size: Vector2i, fov: float) -> Array:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := _world(vp)
	for n in w.get_children():
		if n is WorldEnvironment:
			n.environment.background_color = Color(0.17, 0.2, 0.27)
			n.environment.ambient_light_color = Color(0.72, 0.76, 0.88)
			n.environment.ambient_light_energy = 0.5
			n.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		elif n is MeshInstance3D:
			n.material_override = Cute.pbr(Color(0.2, 0.23, 0.3), 0.9)
		elif n is DirectionalLight3D and n.shadow_enabled:
			n.light_color = Color(1.0, 0.93, 0.84)
			n.light_energy = 0.85
	var cam: Camera3D = w.get_children().filter(func(n): return n is Camera3D)[0]
	cam.fov = fov
	return [vp, w, cam]


func _run() -> void:
	for k in 3:
		style = k
		var s := _stage(Vector2i(1150, 560), 24)
		(s[2] as Camera3D).look_at_from_position(Vector3(0, 1.0, 4.3), Vector3(0, 0.56, 0))
		for i in 3:
			var f := _raccoon("c", COLS[i], ["wave", "gold", "stand"][i])
			s[1].add_child(f)
			f.position = Vector3((i - 1) * 1.15, 0, 0)
			f.rotation.y = PI + [0.3, -0.12, -0.5][i]
		await _save(s[0], "rac_%d" % k)
		var q := _stage(Vector2i(560, 560), 14)      # the face, close
		(q[2] as Camera3D).look_at_from_position(Vector3(0, 0.95, 4.0), Vector3(0, 0.74, 0))
		var f := _raccoon("c", COLS[0], "stand")
		q[1].add_child(f)
		f.rotation.y = PI + 0.12
		await _save(q[0], "rac_face_%d" % k)
	quit()


func _save(vp: SubViewport, nm: String) -> void:
	for f in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/%s.png" % nm)
	vp.queue_free()
