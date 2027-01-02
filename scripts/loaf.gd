class_name Loaf
extends RefCounted
## The crew: a loaf raccoon. Very wide, tiny eyes far apart, nobody home. Body, ears and nose are
## one skin with the fur, the mask and the clothes painted on by a shader; the arms are one bendy
## tube each, drawn from the shoulder to wherever Cute.animate_thief puts the paw. build() returns
## the parts Cute.thief() always returned, so every walk, emote and reaction works on it.
## Render only, like everything in Cute.

const FUR := Color(0.56, 0.52, 0.53)
const CREAM := Color(0.97, 0.93, 0.87)
const DARK := Color(0.13, 0.105, 0.14)
const SHOULDER := Vector3(0.44, 0.37, 0.0)
const ARM_R := 0.056
const ARM_LEN := 0.4
const HAT := Vector3(0, 0.815, 0.02)

## What the clothes painter knows (Cosmetics "body" kinds).
const WEAR := {"solid": 0, "stripes": 1, "pinstripe": 2, "dots": 3, "camo": 4, "holiday": 5, "suit": 6, "hivis": 7,
	"prison": 8, "dungarees": 9, "banana": 10, "shark": 11, "pyjamas": 12, "hero": 13, "officer": 14, "box": 1}
## Clothes that bring their own colours (the others are in the colour the player chose).
const OWN := ["holiday", "suit", "hivis", "prison", "dungarees", "banana", "shark", "pyjamas", "hero"]
const WHOLE := ["banana", "shark"]      # a costume over the head: no ears, no hat
const MASKS := {"band": 0, "domino": 1, "bandana": 2, "visor": 3}
## How big the wardrobe's hats (made for a rounder head) sit on the flat one.
const HAT_K := {"beret": 0.6, "cap": 0.66, "bucket": 0.66, "party": 0.75, "top": 0.8, "crown": 0.9, "flower": 0.8, "chef": 0.66,
	"antenna": 0.75, "halo": 1.0, "phones": 0.8, "officer": 0.62}

const PAINT := """
uniform vec3 crew : source_color;
uniform vec3 acc : source_color;
uniform vec3 fur : source_color;
uniform vec3 cream : source_color;
uniform vec3 dark : source_color;
uniform vec3 mask1 : source_color;
uniform vec3 mask2 : source_color;
uniform vec4 echo : source_color = vec4(0.0);
uniform int wear = 0;
uniform int mask = 0;
float aa(float d) { float w = fwidth(d) + 0.0015; return 1.0 - smoothstep(-w, w, d); }
float el(vec2 p, vec2 c, vec2 r, float t) {
	p -= c; p = vec2(cos(t) * p.x + sin(t) * p.y, -sin(t) * p.x + cos(t) * p.y);
	return (length(p / r) - 1.0) * min(r.x, r.y);
}
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float dots(vec2 p, float k, float r) { p *= k; p.x += 0.5 * mod(floor(p.y), 2.0); return aa((length(fract(p) - 0.5) - r) / k); }
vec3 face(vec3 l, vec2 p, float front, float ang) {
	p.x = abs(p.x) + max(0.0, l.z + 0.12) * 0.9;      // (round the sides: the mask ends in a curve, not at a line)
	vec3 c = fur;
	c = mix(c, cream, front * aa(el(p, vec2(0.215, 0.615), vec2(0.345, 0.128), 0.1)));
	float m = el(p, vec2(0.235, 0.617), vec2(0.27, 0.097), 0.13);
	c = mix(c, mask == 1 ? mask1 : dark, front * aa(m));
	if (mask == 1) { c = mix(c, mask2, front * aa(abs(m + 0.004) - 0.008)); }
	c = mix(c, fur * 0.62, front * aa(el(p, vec2(0.0, 0.74), vec2(0.045, 0.1), 0.0)));
	if (mask >= 2) {      // a band all the way round
		float b = abs(l.y - 0.63) - (mask == 2 ? 0.085 : 0.075);
		vec3 k = mask == 2 ? mix(mask1, mask2, dots(vec2(ang * 0.42, l.y), 17.0, 0.24)) : mask1;
		c = mix(c, k, aa(b));
		if (mask == 3) { c = mix(c, dark, aa(abs(l.y - 0.557) - 0.008)); }
	}
	c = mix(c, cream, front * aa(el(p, vec2(0.0, 0.52), vec2(0.165, 0.068), 0.0)));
	return c;
}
vec3 cloth(vec3 l, vec2 p, float front, float ang) {
	vec2 wrap = vec2(ang * 0.45, l.y);
	vec3 c = crew;
	float ax = abs(p.x);
	if (wear == 1) { c = mix(crew, cream, aa(-sin(l.y * 46.0 + 0.6) / 46.0)); }
	if (wear == 2) { c = mix(crew, cream, aa(abs(fract(wrap.x * 14.0) - 0.5) / 14.0 - 0.004)); }
	if (wear == 3) { c = mix(crew, cream, dots(wrap, 8.5, 0.27)); }
	if (wear == 4) {
		float n = sin(wrap.x * 17.0 + sin(l.y * 21.0)) + sin(l.y * 25.0 + 2.0 * sin(wrap.x * 11.0));
		c = mix(crew, crew * 0.5, smoothstep(0.35, 0.45, n)); c = mix(c, mix(crew, cream, 0.5), smoothstep(-0.75, -0.85, n));
	}
	if (wear == 5) {      // holiday shirt: flowers and buttons
		vec2 g = wrap * 6.5; g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 f = fract(g) - 0.5; float a = atan(f.y, f.x) + 6.28 * h2(floor(g)); float r = length(f);
		c = mix(c, h2(floor(g) + 3.0) > 0.45 ? cream : acc, aa((r - 0.3 - 0.11 * cos(a * 5.0)) / 6.5)); c = mix(c, vec3(1.0, 0.62, 0.05), aa((r - 0.1) / 6.5));
		c = mix(c, crew * 0.55, front * aa(ax - 0.004));
	}
	if (wear == 6) {      // the suit: lapels, a white shirt, a tie that is too short
		float v = ax - 0.16 * smoothstep(0.2, 0.47, p.y);
		c = mix(c, crew * 1.9, front * aa(v - 0.045) * step(0.2, p.y));
		c = mix(c, vec3(0.95), front * aa(v));
		float tie = ax - mix(0.05, 0.018, smoothstep(0.27, 0.42, p.y));
		c = mix(c, acc, front * aa(max(tie, 0.28 - p.y + ax * 0.6)));
		c = mix(c, vec3(0.75, 0.6, 0.3), front * aa(length(vec2(p.x, p.y - 0.16)) - 0.014));
		c = mix(c, vec3(0.95), front * aa(max(abs(p.x - 0.24) - 0.035, abs(p.y - 0.34 + 0.25 * abs(p.x - 0.24)) - 0.014)));
	}
	if (wear == 7) {      // hi-vis: nobody questions a vest
		vec3 silver = vec3(0.82, 0.85, 0.9);
		float vest = max(0.014 - ax * front, abs(ang) - 2.0 > 0.0 ? -1.0 : abs(ang) - 1.15);
		c = mix(c, acc, aa(vest));
		c = mix(c, silver, aa(max(abs(ax - 0.21) - 0.026, vest)));
		c = mix(c, silver, aa(max(abs(l.y - 0.2) - 0.026, vest)));
	}
	if (wear == 8) {      // prison stripes, with a number
		c = mix(vec3(0.92), vec3(0.09), aa(-sin(l.y * 52.0) / 52.0));
		c = mix(c, acc, front * aa(max(abs(p.x - 0.17) - 0.085, abs(p.y - 0.3) - 0.042)));
		float d = 1.0; for (int i = 0; i < 4; i++) { float x = p.x - 0.117 - 0.035 * float(i); d = min(d, max(abs(x) - 0.0055, abs(p.y - 0.3) - (i == 2 ? 0.014 : 0.024))); }
		c = mix(c, vec3(0.09), front * aa(d));
	}
	if (wear == 9) {      // dungarees over a striped shirt
		c = mix(crew, cream, aa(-sin(l.y * 60.0) / 60.0));
		c = mix(c, acc, max(aa(l.y - 0.22), front * aa(max(ax - 0.19, p.y - 0.37))));
		c = mix(c, acc, aa(max(abs(ax - 0.165) - 0.03, 0.3 - p.y)));
		c = mix(c, acc * 1.7, front * aa(abs(max(ax - 0.08, abs(p.y - 0.28) - 0.045)) - 0.003));
		c = mix(c, vec3(1.0, 0.72, 0.2), front * aa(length(vec2(ax - 0.165, p.y - 0.345)) - 0.018));
	}
	if (wear == 12) {      // pyjamas: moons
		vec2 g = wrap * 6.0; g.x += 0.5 * mod(floor(g.y), 2.0); vec2 f = fract(g) - 0.5;
		c = mix(crew, acc, aa(max((length(f) - 0.26) / 6.0, (0.23 - length(f - vec2(0.12, 0.07))) / 6.0)));
		c = mix(c, cream, front * aa(ax - 0.01));
	}
	if (wear == 13) {      // the hero: a star and a belt
		vec2 q = vec2(ax, p.y - 0.3); float s = -1.0;
		for (int i = 0; i < 5; i++) { float a = 1.2566 * float(i); vec2 n = vec2(sin(a), cos(a)); s = max(s, -1.0); }
		float a = atan(q.x, q.y); float seg = abs(mod(a + 0.6283, 1.2566) - 0.6283);
		vec2 k = length(q) * vec2(cos(seg), sin(seg));
		s = dot(k - vec2(0.085, 0.0), normalize(vec2(0.0294, 0.0570)));
		c = mix(c, acc, front * aa(s));
		c = mix(c, acc, aa(abs(l.y - 0.145) - 0.024));
		c = mix(c, vec3(0.95), front * aa(el(p, vec2(0.0, 0.145), vec2(0.055, 0.036), 0.0)));
	}
	if (wear == 14) {      // a guard player: navy shirt, black tie, gold badge, belt
		float tie = ax - mix(0.035, 0.018, smoothstep(0.25, 0.42, p.y));
		c = mix(c, vec3(0.03, 0.035, 0.06), front * aa(max(tie, 0.24 - p.y + ax * 0.6)));
		c = mix(c, vec3(1.0, 0.68, 0.16), front * aa(el(p, vec2(0.2, 0.33), vec2(0.04, 0.05), 0.0)));
		c = mix(c, vec3(0.03, 0.035, 0.06), aa(abs(l.y - 0.16) - 0.028));
		c = mix(c, vec3(1.0, 0.68, 0.16), front * aa(max(ax - 0.04, abs(p.y - 0.16) - 0.022)));
	}
	return c;
}
vec3 paint(vec3 l, vec4 part, float v, inout float r, inout float glow) {
	vec3 c;
	if (part.r > 0.85) { c = mix(fur, dark, aa(-sin((v * 4.0 + 0.38) * 6.2832) * 0.03)); }      // the tail's rings
	else if (part.r > 0.65) { c = vec3(0.012, 0.008, 0.015); r = 0.16; }                            // nose
	else if (part.r > 0.4) { c = dark; }                                                             // inside the ears
	else if (part.r > 0.15) { c = fur; }
	else {
		float front = smoothstep(0.03, -0.03, l.z);
		vec2 p = vec2(-l.x, l.y);
		float ang = atan(l.x, -l.z);
		c = face(l, p, front, ang);
		float neck = l.y - 0.447 - 0.035 * (1.0 - cos(l.x * 5.0));
		if (wear == 10 || wear == 11) {      // a whole costume, the face looks out of a hole
			float hole = el(p, vec2(0.0, 0.6), vec2(0.43, 0.165), 0.0);
			vec3 s = crew;
			if (wear == 10) { s = mix(s, acc, aa(abs(fract(ang * 0.955 + 0.5) - 0.5) / 2.2 - 0.005)); }
			else { s = mix(s, acc, front * aa(el(p, vec2(0.0, 0.19), vec2(0.32, 0.2), 0.0)));
				s = mix(s, crew * 0.45, front * aa(max(abs(abs(abs(p.x) - 0.4) - 0.025) - 0.005, abs(p.y - 0.3) - 0.05))); }
			s = mix(s, s * 0.6, front * aa(hole - 0.018));
			c = mix(s, c, front * aa(hole));
		} else {
			c = mix(c, cloth(l, p, front, ang), aa(neck));
			vec3 hem = wear == 8 ? vec3(0.09) : wear == 6 ? crew * 1.9 : mix(crew, vec3(1.0), 0.15);
			c = mix(c, hem, aa(abs(neck) - 0.012));
		}
		if (mask == 3) { float b = aa(abs(l.y - 0.697) - 0.009); c = mix(c, mask2, b); glow = b * 1.5; }
	}
	return mix(c, echo.rgb, echo.a);
}
"""

## A tube along y 0..1 bent through shoulder, elbow and wrist.
const NOODLE := """
instance uniform vec3 a_s = vec3(0.0);
instance uniform vec3 a_e = vec3(0.1, -0.1, 0.0);
instance uniform vec3 a_h = vec3(0.1, -0.3, 0.0);
uniform vec3 cuff : source_color = vec3(1.0);
uniform float arm_r = 0.056;
void vertex() {
	float t = VERTEX.y;
	vec3 p = mix(mix(a_s, a_e, t), mix(a_e, a_h, t), t);
	vec3 d = normalize(mix(a_e - a_s, a_h - a_e, t) + vec3(0.0001, 0.0, 0.0));
	vec3 x = normalize(cross(d, vec3(0.31, 0.2, 0.93)));
	vec3 y = cross(d, x);
	vec3 o = x * VERTEX.x + y * VERTEX.z;
	float cu = smoothstep(0.84, 0.86, t);
	float end = sqrt(max(0.0, 1.0 - pow(max(0.0, 1.0 - t / 0.1), 2.0)));
	VERTEX = p + o * arm_r * (mix(1.15, 0.95, t) + 0.16 * cu) * end;
	NORMAL = o;
	lpos = vec3(0.0, t, 0.0);
}
"""

static var _skin_sh: Shader
static var _arm_sh: Shader
static var _arm_top: Shader
static var _meshes := {}
static var _mats := {}


# ---------------------------------------------------------------- shapes

## The skin in the direction d.
static func skin(d: Vector3) -> Vector3:
	var w := 1.0 + 0.14 * smoothstep(0.5, -0.5, d.y)
	return Vector3(signf(d.x) * pow(absf(d.x), 0.86) * 0.44 * w, 0.44 + signf(d.y) * pow(absf(d.y), 0.9) * 0.38, d.z * 0.335 * w)


## The point of the skin at (x, y), in front (or behind), `out` m off it.
static func on(x: float, y: float, out := 0.0, back := false) -> Vector3:
	var dy := signf(y - 0.44) * pow(absf(y - 0.44) / 0.38, 1.0 / 0.9)
	var w := 1.0 + 0.14 * smoothstep(0.5, -0.5, dy)
	var dx := pow(absf(x) / (0.44 * w), 1.0 / 0.86)
	var z := sqrt(maxf(0.0, 1.0 - dx * dx - dy * dy)) * 0.335 * w + out
	return Vector3(x, y, z if back else -z)


## A paw never goes through the belly: a point inside (or right at) the skin comes out to it.
static func outside(p: Vector3) -> Vector3:
	var dy := (p.y - 0.44) / 0.38
	var w := 1.0 + 0.14 * smoothstep(0.5, -0.5, dy)
	var f := pow(absf(p.x) / (0.44 * w), 2.32) + pow(absf(dy), 2.22) + pow(p.z / (0.335 * w), 2.0)
	if f >= 1.35:
		return p
	var c := Vector3(0, 0.44, 0)
	return c + (p - c) * pow(1.35 / maxf(f, 0.02), 0.46)


static func _ball(st: SurfaceTool, fn: Callable, cols: int, rows: int, part: float, at := Transform3D.IDENTITY) -> void:
	var base := int(st.get_meta("n", 0))
	var p := func(u: float, v: float) -> Vector3: return at * (fn.call(Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))) as Vector3)
	var mid: Vector3 = at * (fn.call(Vector3.ZERO) as Vector3)
	for i in rows + 1:
		for j in cols + 1:
			var v := clampf(PI * i / rows, 0.001, PI - 0.001)
			var u := TAU * j / cols
			var q: Vector3 = p.call(u, v)
			var du: Vector3 = p.call(u + 0.004, v) - p.call(u - 0.004, v)
			var dv: Vector3 = p.call(u, minf(v + 0.004, PI - 0.0001)) - p.call(u, maxf(v - 0.004, 0.0001))
			var n := du.cross(dv).normalized()
			st.set_normal(n if n.dot(q - mid) > 0.0 else -n)
			st.set_color(Color(part, 0, 0))
			st.set_uv(Vector2(float(j) / cols, float(i) / rows))
			st.add_vertex(q)
	for i in rows:
		for j in cols:
			var k := base + i * (cols + 1) + j
			for q in [k, k + cols + 1, k + 1, k + 1, k + cols + 1, k + cols + 2]:
				st.add_index(q)
	st.set_meta("n", base + (rows + 1) * (cols + 1))


static func body_mesh(ears: bool) -> Mesh:
	var key := ["body", ears]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ball(st, skin, 56, 36, 0.0)
		var nose := on(0, 0.572, 0.012)
		_ball(st, func(d: Vector3) -> Vector3: return d * Vector3(0.061, 0.042, 0.04), 16, 10, 0.75, Transform3D(Basis.IDENTITY, nose))
		if ears:
			var r := 0.095
			var ear := func(d: Vector3) -> Vector3:      # a rounded triangle, flat from front to back
				var k := 1.0 - 0.5 * smoothstep(-0.4, 1.0, d.y)
				return Vector3(d.x * k, d.y * 1.15, d.z * 0.42 * k) * r
			for sx in [-1.0, 1.0]:
				var t := Transform3D(Basis.from_euler(Vector3(-0.1, 0.25 * sx, -0.42 * sx)), Vector3(0.265 * sx, 0.79, 0.02))
				_ball(st, ear, 20, 12, 0.25, t)
				_ball(st, ear, 20, 12, 0.5, t * Transform3D(Basis.from_scale(Vector3(0.68, 0.7, 0.75)), Vector3(0, -0.005, -r * 0.16)))
		_meshes[key] = st.commit()
	return _meshes[key]


## A tube through the points, `rad`(0..1) thick, round at both ends. Cached by `name`.
static func tube(name: String, pts: Array, rad: Callable, part := 0.9, n := 24, seg := 14) -> Mesh:
	if _meshes.has(name):
		return _meshes[name]
	var cv := Curve3D.new()
	for i in pts.size():
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) / 5.0
		cv.add_point(pts[i], -t, t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
			st.set_color(Color(part, 0, 0))
			st.set_uv(Vector2(float(j) / seg, t))
			st.add_vertex(c + o * float(rad.call(t)))
	for i in n:
		for j in seg:
			var k := i * (seg + 1) + j
			for q in [k, k + seg + 1, k + 1, k + 1, k + seg + 1, k + seg + 2]:
				st.add_index(q)
	_meshes[name] = st.commit()
	return _meshes[name]


## (To his left: the camera looks over his right shoulder, and the tail used to fill the middle of the picture.)
static func tail_mesh() -> Mesh:
	return tube("tail", [Vector3.ZERO, Vector3(-0.1, 0.0, 0.24), Vector3(-0.29, 0.19, 0.32), Vector3(-0.38, 0.5, 0.26), Vector3(-0.29, 0.72, 0.19)],
		func(t): return 0.147 * sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (t - 0.72) / 0.28), 2.0))) * smoothstep(-0.25, 0.45, t), 0.9, 32, 18)


## A mitten of a paw and a stubby thumb, fingers up (+y).
static func paw_mesh(sx: float) -> Mesh:
	var key := ["paw", sx]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ball(st, func(d: Vector3) -> Vector3: return d * Vector3(0.07, 0.078, 0.06), 18, 12, 0.0)
		_ball(st, func(d: Vector3) -> Vector3: return d * Vector3(0.028, 0.036, 0.028), 12, 8, 0.0, Transform3D(Basis.from_euler(Vector3(0, 0, 0.7 * sx)), Vector3(-0.062 * sx, 0.018, 0.0)))
		_meshes[key] = st.commit()
	return _meshes[key]


static func arm_mesh() -> Mesh:
	if not _meshes.has("arm"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 19:
			for j in 13:
				var a := TAU * j / 12.0
				st.set_normal(Vector3(cos(a), 0, sin(a)))
				st.add_vertex(Vector3(cos(a), i / 18.0, sin(a)))
		for i in 18:
			for j in 12:
				var k := i * 13 + j
				for q in [k, k + 13, k + 1, k + 1, k + 13, k + 14]:
					st.add_index(q)
		_meshes["arm"] = st.commit()
	return _meshes["arm"]


## A sheet of cloth hanging off the back, seen from both sides.
static func cape_mesh() -> Mesh:
	if not _meshes.has("cape"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var p := func(u: float, v: float) -> Vector3:
			var a := u * 1.75
			var y := 0.6 - 0.5 * v
			var dy := (y - 0.44) / 0.38
			var w := (1.0 + 0.14 * smoothstep(0.5, -0.5, dy)) * sqrt(maxf(0.0, 1.0 - dy * dy * 0.75))
			var k := 1.05 + 0.3 * v * v + 0.1 * v * sin(a * 9.0)
			return Vector3(sin(a) * 0.45 * w * k, y, cos(a) * 0.345 * w * k)
		for side in 2:
			for i in 15:
				for j in 41:
					var u := j / 20.0 - 1.0
					var v := i / 14.0
					var n: Vector3 = (p.call(u + 0.01, v) - p.call(u - 0.01, v)).cross(p.call(u, v + 0.01) - p.call(u, v - 0.01)).normalized()
					if n.dot(Vector3(sin(u * 1.75), 0, cos(u * 1.75))) < 0.0:
						n = -n
					st.set_normal(n if side == 0 else -n)
					st.add_vertex((p.call(u, v) as Vector3) + n * (0.006 if side == 0 else -0.006))
			for i in 14:
				for j in 40:
					var k := side * 15 * 41 + i * 41 + j
					var q := [k, k + 1, k + 41, k + 1, k + 42, k + 41]
					if side == 0:
						q = [k, k + 41, k + 1, k + 1, k + 41, k + 42]
					for x in q:
						st.add_index(x)
		_meshes["cape"] = st.commit()
	return _meshes["cape"]


# ---------------------------------------------------------------- materials

static func _skin_shader() -> Shader:
	if _skin_sh == null:
		_skin_sh = Shader.new()
		_skin_sh.code = Cute.SATIN.replace("void fragment() {", PAINT + "void fragment() {\n\tfloat glow = 0.0;") \
			.replace("float r = rough;", "float r = rough;\n\tc = paint(lpos, COLOR, UV.y, r, glow);") \
			.replace("EMISSION = c * (lift", "EMISSION = c * (lift + glow")
	return _skin_sh


static func skin_mat(col: Color, acc: Color, wear: int, look: Dictionary, echo: Color, lift: float) -> ShaderMaterial:
	var mk: int = MASKS.get(look.get("mask", "band"), 0)
	var m1: Color = look.get("mask_col", DARK)
	var m2: Color = look.get("mask_col2", CREAM)
	var key := ["skin", col, acc, wear, mk, m1 if mk > 0 else DARK, m2 if mk > 0 else DARK, echo, lift]
	if _mats.has(key):
		return _mats[key]
	var m := Cute.satin(col, 0.8, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.05, 0.0, 0.25).duplicate() as ShaderMaterial
	m.shader = _skin_shader()
	m.set_shader_parameter("rim_add", Cute.RIM_TOY * 0.45)
	for kv in [["crew", col], ["acc", acc], ["wear", wear], ["mask", mk], ["mask1", m1], ["mask2", m2], ["fur", FUR], ["cream", CREAM],
			["dark", DARK], ["echo", echo]]:
		m.set_shader_parameter(kv[0], kv[1])
	_mats[key] = m
	return m


static func arm_mat(col: Color, col2: Color, stripes: float, cuff: Color, lift: float) -> ShaderMaterial:
	var key := ["arm", col, col2, stripes, cuff, lift]
	if _mats.has(key):
		return _mats[key]
	if _arm_sh == null:
		_arm_sh = Shader.new()
		_arm_sh.code = Cute.SATIN.replace("void vertex() { lpos = VERTEX; }", NOODLE) \
			.replace("float fres =", "c = mix(c, cuff, smoothstep(0.84, 0.86, lpos.y));\n\tfloat fres =")
	var m := Cute.satin(col, 0.8, col2, stripes, 0.0, lift, 0.25, 0.3, 0.0, 0.6).duplicate() as ShaderMaterial
	m.shader = _arm_sh
	m.set_shader_parameter("cuff", cuff)
	m.set_shader_parameter("arm_r", ARM_R)
	_mats[key] = m
	return m


## The sleeve of your own arm in first person, drawn over the world like the paw (Cute.on_top).
static func fp_arm(col: Color, look := {}) -> MeshInstance3D:
	var kind: String = look.get("body", "stripes")
	var own := kind in OWN
	var sl := sleeve(kind, look.get("body_col", col) if own else col, look.get("body_col2", CREAM) if own else CREAM)
	var key := ["fparm", sl]
	if not _mats.has(key):
		var m := arm_mat(sl[0], sl[1], float(sl[2]) * 1.5, sl[3], 0.08).duplicate() as ShaderMaterial
		if _arm_top == null:
			_arm_top = Shader.new()
			_arm_top.code = _arm_sh.code.replace("render_mode diffuse_lambert_wrap;", "render_mode diffuse_lambert_wrap, depth_draw_always;") \
				.replace("	lpos = vec3(0.0, t, 0.0);", "	lpos = vec3(0.0, t, 0.0);\n	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));\n	POSITION.z = mix(POSITION.w, POSITION.z, 0.02);") \
				.replace("ALBEDO = c;", "ALBEDO = c;\n	ALPHA = 1.0;")
		m.shader = _arm_top
		m.render_priority = 10
		m.set_shader_parameter("light_knee", 0.9)
		m.set_shader_parameter("arm_r", 0.029)
		_mats[key] = m
	var a := MeshInstance3D.new()
	a.mesh = arm_mesh()
	a.material_override = _mats[key]
	a.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	return a


## Bends that arm from below the corner of the screen to the paw `m` (both children of the view).
static func pose_fp_arm(a: MeshInstance3D, m: Node3D, side: float) -> void:
	var s := Vector3(0.27 * side, -0.5, 0.0)
	var dir := (m.basis * Cute.FP_REACH).normalized()
	var h := m.position - dir * 0.026
	a.set_instance_shader_parameter("a_s", s)
	a.set_instance_shader_parameter("a_e", h - dir * 0.13 + Vector3(0.05 * side, -0.02, 0.0))
	a.set_instance_shader_parameter("a_h", h)
	a.visible = m.visible


## What the sleeves look like with these clothes: [colour, second colour, stripes, cuff].
static func sleeve(kind: String, col: Color, acc: Color) -> Array:
	match kind:
		"stripes", "box", "dungarees": return [col, CREAM, 3.0, CREAM]
		"prison": return [Color(0.92, 0.92, 0.92), Color(0.09, 0.09, 0.09), 3.5, acc]
		"suit": return [col, col, 0.0, Color(0.95, 0.95, 0.95)]
		"banana": return [col, col, 0.0, acc]
		"shark": return [col, col, 0.0, col]
		"hero": return [col, col, 0.0, acc]
		"officer": return [col, col, 0.0, col.darkened(0.4)]
	return [col, col, 0.0, CREAM]


# ---------------------------------------------------------------- the figure

static func build(col: Color, ghost: bool, look := {}) -> Dictionary:
	var root := Node3D.new()
	var model := Cute._joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * Cute.THIEF_SCALE
	var pivot := Cute._joint(model, Vector3.ZERO)       # squash & stretch around the feet
	var tint: Color = look.get("trail", Gfx.GHOST_TINT) if ghost else Gfx.GHOST_TINT
	var lift := 0.4 if ghost else 0.05
	var m := Cute._thief_palette(col, ghost, tint)
	var wc := func(c: Color) -> Color: return c.lerp(tint, 0.45).lightened(0.15) if ghost else c
	var kind: String = look.get("body", "stripes")
	var main := col
	var acc := CREAM
	if kind in OWN:
		main = look.get("body_col", col)
		acc = look.get("body_col2", CREAM)
	var echo := Color(tint.lightened(0.15), 0.45) if ghost else Color(0, 0, 0, 0)
	var mat := skin_mat(main, acc, WEAR.get(kind, 0), look, echo, lift)
	var body := Cute._mi(body_mesh(not kind in WHOLE), mat, pivot, Vector3.ZERO)
	if ghost:
		var seed := fmod(col.h * 7.0, 1.0)
		Cute._mi(Cute.csphere(0.5), Cute.holo(col, seed) if tint == Gfx.GHOST_TINT else Cute.holo_raw(tint.lerp(col, 0.2), seed),
			pivot, Vector3(0, 0.45, 0), Vector3(1.12, 0.92, 0.86))
	var tail := Cute._joint(pivot, Vector3(-0.05, 0.2, 0.24))
	Cute._mi(tail_mesh(), mat, tail, Vector3.ZERO)
	# ---- the face: one eye looks at you, the other at something else
	var eyes: Array = []
	var pupils: Array = []
	for k in 2:
		var x := 0.235 * (-1.0 if k == 0 else 1.0)
		var eye := Cute._joint(pivot, on(x, 0.63, -0.02))
		eye.rotation.y = -x * 0.75
		eye.visible = look.get("mask", "") != "visor"
		var r := 0.068 if k == 0 else 0.074
		Cute._mi(Cute.csphere(r), m["white"], eye, Vector3.ZERO, Vector3(1, 1.05, 0.8))
		var pupil := Cute._joint(eye, Vector3(0, -0.005, -0.052))
		var q := Vector3(-0.006, 0.014, 0.004) if k == 0 else Vector3(-0.008, 0.002, 0.0)
		Cute._mi(Cute.csphere(0.031), m["ink"], pupil, q, Vector3(1, 1.05, 0.42))
		Cute._mi(Cute.csphere(0.009), m["glint"], pupil, q + Vector3(0.01, 0.012, -0.011), Vector3(1, 1, 0.5))
		eyes.append(eye)
		pupils.append(pupil)
	var mid := on(0.0, 0.5, 0.006)
	var ink: Material = m["ink"]
	var pink := Cute.satin(wc.call(Color(0.95, 0.42, 0.47)), 0.5, Color.WHITE, 0.0, 0.0, lift)
	var tooth := Cute.satin(Color(1, 0.99, 0.94), 0.3, Color.WHITE, 0.0, 0.0, lift + 0.05)
	var smirk := Cute._mi(tube("smirk", [Vector3(-0.036, 0, 0.004), Vector3.ZERO, Vector3(0.036, 0, 0.004)],
		func(t): return 0.0085 * pow(sin(PI * clampf(t, 0.02, 0.98)), 0.3), 0.0, 8, 8), ink, pivot, mid)
	var mouth := Cute._joint(pivot, mid + Vector3(0, -0.01, 0))      # "aaa": two buck teeth
	Cute._mi(Cute.csphere(0.06), ink, mouth, Vector3.ZERO, Vector3(1.2, 1.0, 0.35))
	Cute._mi(Cute.csphere(0.034), pink, mouth, Vector3(0, -0.028, -0.012), Vector3(1.2, 0.6, 0.4))
	var grin := Cute._joint(pivot, mid + Vector3(0, 0.022, 0))
	Cute._mi(Cute.grin_mesh(0.078, 0.062, 0.004), ink, grin, Vector3.ZERO)
	if not ghost:
		Cute._mi(Cute.grin_mesh(0.046, 0.026, 0.008), pink, grin, Vector3(0, -0.032, 0))
	for x in [-0.0165, 0.0165]:
		Cute._mi(Cute.box(Vector3(0.029, 0.036, 0.012)), tooth, mouth, Vector3(x, 0.036, -0.02))
		Cute._mi(Cute.box(Vector3(0.029, 0.028, 0.012)), tooth, grin, Vector3(x, -0.014, -0.012))
	mouth.visible = false
	grin.visible = false
	# ---- the hat on the flat of the head
	var hat_kind: String = look.get("hat", "beanie")
	var hat := Cute._joint(pivot, HAT)
	hat.scale = Vector3.ONE * float(HAT_K.get(hat_kind, 0.62))
	hat.rotation.x = 0.1
	var pom := Cute._hat(hat, hat_kind, look, m, wc, col.lerp(tint, 0.45).lightened(0.15) if ghost else col, lift)
	hat.visible = not kind in WHOLE
	_costume(pivot, kind, mat, wc, lift, main, acc)
	var tails := _mask(pivot, look, wc, lift)
	# ---- arms and paws
	var sl := sleeve(kind, main, acc)
	var am := arm_mat(wc.call(sl[0]), wc.call(sl[1]), sl[2], wc.call(sl[3]), lift)
	var paw := paw_mat(look, wc, lift)
	var big: float = 1.45 if look.get("mitt", "") == "boxing" else 1.0
	var hands: Array = []
	var arms: Array = []
	for sx in [-1.0, 1.0]:
		var h := Cute._joint(pivot, Vector3(0.56 * sx, 0.14, 0))
		Cute._mi(paw_mesh(sx), paw, h, Vector3.ZERO, Vector3.ONE * big)
		hands.append(h)
		var a := Cute._mi(arm_mesh(), am, pivot, Vector3.ZERO)
		a.custom_aabb = AABB(Vector3(-1.0, -0.2, -0.9), Vector3(2.0, 1.7, 1.8))
		arms.append(a)
	var feet: Array = []
	for x in [-0.16, 0.16]:
		var f := Cute._joint(model, Vector3(x, 0.06, -0.03))
		Cute._mi(Cute.csphere(0.1), Cute.satin(wc.call(DARK), 0.8, Color.WHITE, 0.0, 0.0, lift, 0.25, 0.3, 0.0, 0.6), f, Vector3.ZERO, Vector3(1.05, 0.62, 1.35))
		f.visible = not ghost
		feet.append(f)
	var back := _back(pivot, look, wc, lift)
	var bag := Cute._joint(pivot, Vector3(0, 0.55, 0.5))      # the loot sack, while carrying loot
	Cute._mi(Cute.csphere(0.26), m["bag"], bag, Vector3.ZERO, Vector3(1, 0.9, 0.8))
	Cute._mi(Cute.cyl(0.07, 0.1, 0.1), m["bag"], bag, Vector3(0, 0.25, 0))
	var sign := Label3D.new()
	sign.text = "$"
	sign.font = Gfx.bold()
	sign.font_size = 72
	sign.pixel_size = 0.004
	sign.modulate = Color(0.35, 0.22, 0.05)
	sign.position = Vector3(0, 0, 0.215)
	bag.add_child(sign)
	bag.visible = false
	var c := {"root": root, "model": model, "pivot": pivot, "body": body, "eyes": eyes, "pupils": pupils,
		"mouth": mouth, "smirk": smirk, "grin": grin, "hands": hands, "feet": feet, "bag": bag, "pom": pom, "hat": hat,
		"tails": tails, "back": back, "phase": 0.0, "amp": 0.0, "alert_k": 0.0, "ghost": ghost, "tint": tint,
		"arms": arms, "tail": tail}
	for i in 2:
		pose_arm(c, i, hands[i].position)
	return c


static func paw_mat(look: Dictionary, wc: Callable, lift: float) -> ShaderMaterial:
	var mc: Color = look.get("mitt_col", DARK)
	match look.get("mitt", "mitt"):
		"jet": return Cute.satin(wc.call(mc), 0.1, Color.WHITE, 0.0, 0.0, lift + 0.02, 0.12, 0.9)
		"knit": return Cute.satin(wc.call(mc), 0.8, wc.call(look.get("mitt_col2", CREAM)), 16.0, 0.0, lift + 0.03, 0.2, 0.3, 120.0, 0.9)
		"boxing": return Cute.satin(wc.call(mc), 0.25, Color.WHITE, 0.0, 0.0, lift + 0.02, 0.2, 0.8)
	return Cute.satin(wc.call(mc), 0.8, Color.WHITE, 0.0, 0.0, lift + 0.02, 0.3, 0.3, 0.0, 0.7)


## Puts paw `i` at `p` (pivot space; Cute.animate_thief's pose, made for a taller body) and bends
## the arm to it. The paw points along the arm; `_rot` is the pose's own twist. `exact`: p is
## meant for this body (a point on the chest, a thing on the bench), not an old pose.
static func pose_arm(c: Dictionary, i: int, p: Vector3, exact := false) -> void:
	var sx := -1.0 if i == 0 else 1.0
	if p.y > 0.3 and not exact:      # (made for a taller body: what was chest height would cover the eyes of this one)
		p.y = minf(0.3 + (p.y - 0.3) * 0.37 if p.y < 0.6 else 0.411 + (p.y - 0.6) * 1.15, 1.08)
	p = outside(p)
	var s := Vector3(SHOULDER.x * sx, SHOULDER.y, SHOULDER.z)
	var d := p - s
	var slack := sqrt(maxf(0.0, ARM_LEN * ARM_LEN - d.length_squared()))
	var out := Vector3(sx, -0.25, 0.0)
	out = (out - d.normalized() * out.dot(d.normalized())).normalized()
	var e := s + d * 0.5 + out * (0.05 + slack * 0.36)
	var y := (p - e.lerp(s, 0.25)).normalized()
	var h: Node3D = c["hands"][i]
	var twist := h.rotation.z * 0.6
	var scl := h.scale
	var thumb := Vector3(-sx * 0.6, 0.15, -1.0)
	thumb = (thumb - y * thumb.dot(y)).normalized()
	var x := thumb * -sx
	h.transform = Transform3D(Basis(x, y, x.cross(y)).rotated(Vector3.BACK, twist).scaled_local(scl), p)
	var a: MeshInstance3D = c["arms"][i]
	a.set_instance_shader_parameter("a_s", s)
	a.set_instance_shader_parameter("a_e", e)
	a.set_instance_shader_parameter("a_h", p - y * 0.045)


## The parts a costume adds to the painted skin.
static func _costume(p: Node3D, kind: String, _mat: Material, wc: Callable, lift: float, main: Color, acc: Color) -> void:
	var sat := func(c: Color, rough := 0.7) -> ShaderMaterial: return Cute.satin(wc.call(c), rough, Color.WHITE, 0.0, 0.0, lift)
	match kind:
		"banana":      # the stalk
			Cute._mi(tube("stalk", [Vector3(0, 0.77, 0.02), Vector3(0.01, 0.93, 0.02), Vector3(0.07, 1.05, 0.03)],
				func(t): return lerpf(0.14, 0.034, pow(t, 0.45)), 0.0, 14, 12), sat.call(main), p, Vector3.ZERO)
			Cute._mi(Cute.csphere(0.042), sat.call(Color(0.35, 0.22, 0.1)), p, Vector3(0.073, 1.055, 0.03))
		"shark":       # a fin, teeth round the hole
			if not _meshes.has("fin"):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_ball(st, func(d: Vector3) -> Vector3: return Vector3(d.x * 0.045, maxf(d.y, -0.3) * 0.25, d.z * 0.17 * (1.0 - 0.55 * maxf(0.0, d.y)) + 0.1 * maxf(0.0, d.y)), 24, 16, 0.0)
				_meshes["fin"] = st.commit()
			Cute._mi(_meshes["fin"], sat.call(main), p, Vector3(0, 0.79, 0.04))
			if not _meshes.has("teeth"):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				var cone := Cute.cyl(0.0, 0.055, 0.021)
				for k in 14:
					var a := PI * (k + 0.5) / 14.0
					st.append_from(cone, 0, Transform3D(Basis.from_euler(Vector3(0, 0, a + PI / 2.0)), on(0.405 * cos(a), 0.605 + 0.15 * sin(a), 0.0)))
				_meshes["teeth"] = st.commit()
			Cute._mi(_meshes["teeth"], sat.call(Color(1, 1, 0.97), 0.4), p, Vector3.ZERO)
		"box":         # the perfect disguise
			var card: Material = sat.call(Color(0.74, 0.56, 0.36), 0.9)
			for v in [[Vector3(0, 0.25, -0.42), Vector3(1.0, 0.32, 0.02)], [Vector3(0, 0.25, 0.42), Vector3(1.0, 0.32, 0.02)],
					[Vector3(-0.5, 0.25, 0.0), Vector3(0.02, 0.32, 0.86)], [Vector3(0.5, 0.25, 0.0), Vector3(0.02, 0.32, 0.86)]]:
				Cute._mi(Cute.box(v[1]), card, p, v[0])
			Cute._mi(Cute.box(Vector3(0.96, 0.015, 0.15)), card, p, Vector3(0, 0.44, -0.485), Vector3.ONE, Vector3(0.5, 0, 0))      # (up and out: hanging down it covered "NOT A")
			Cute._mi(Cute.box(Vector3(0.09, 0.32, 0.004)), sat.call(Color(0.86, 0.74, 0.5), 0.4), p, Vector3(0.34, 0.25, -0.432))
			var l := Label3D.new()
			l.text = "NOT A\nTHIEF"
			l.font = Gfx.bold()
			l.font_size = 64
			l.pixel_size = 0.0016
			l.outline_size = 0
			l.modulate = Color(0.18, 0.11, 0.07)
			l.position = Vector3(-0.08, 0.24, -0.434)
			l.rotation = Vector3(0, PI, 0.06)
			p.add_child(l)


## Over the eyes. Returns the two knot tails the animation swings (empty joints without a knot).
static func _mask(p: Node3D, look: Dictionary, wc: Callable, lift: float) -> Array:
	var kind: String = look.get("mask", "band")
	var c: Color = wc.call(look.get("mask_col", DARK))
	var c2: Color = wc.call(look.get("mask_col2", CREAM))
	var mat := Cute.satin(c, 0.15 if kind == "shades" else 0.45, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.8)
	var acc := Cute.satin(c2, 0.5, Color.WHITE, 0.0, 0.0, lift)
	var thin := func(_t): return 0.012
	match kind:
		"shades":
			for x in [-0.215, 0.215]:
				Cute._mi(ArtKit.squircle(0.115, 4.0), mat, p, on(x, 0.635, 0.05), Vector3(1.12, 0.74, 0.18), Vector3(0, -x * 1.3, 0))
				Cute._mi(Cute.csphere(0.022), Cute.satin(c.lightened(0.55), 0.2, Color.WHITE, 0.0, 0.0, lift), p, on(x + 0.05, 0.668, 0.068), Vector3(1.5, 0.5, 0.3), Vector3(0, -x * 1.3, 0.5))
			for sx in [-1.0, 1.0]:      # the arms, back to the ears
				Cute._mi(tube("temple%d" % int(sx), [on(0.33 * sx, 0.655, 0.045), on(0.41 * sx, 0.67, 0.03), on(0.43 * sx, 0.68, 0.012, true)], thin, 0.0, 10, 8), mat, p, Vector3.ZERO)
			Cute._mi(tube("bridge", [on(-0.11, 0.66, 0.06), on(0, 0.67, 0.056), on(0.11, 0.66, 0.06)], thin, 0.0, 8, 8), mat, p, Vector3.ZERO)
		"disguise":      # glasses, a big nose, a moustache
			for x in [-0.235, 0.235]:
				Cute._mi(Cute.torus(0.084, 0.102), acc, p, on(x, 0.63, 0.052), Vector3.ONE, Vector3(PI / 2, 0, x * 0.8))
			Cute._mi(tube("bridge2", [on(-0.14, 0.645, 0.052), on(0, 0.655, 0.06), on(0.14, 0.645, 0.052)], thin, 0.0, 8, 8), acc, p, Vector3.ZERO)
			Cute._mi(Cute.csphere(0.07), Cute.satin(wc.call(Color(0.95, 0.66, 0.53)), 0.6, Color.WHITE, 0.0, 0.0, lift), p, on(0, 0.58, 0.045), Vector3(0.95, 1.1, 1.0))
			for sx in [-1.0, 1.0]:
				Cute._mi(tube("tache%d" % int(sx), [on(0.005 * sx, 0.525, 0.03), on(0.08 * sx, 0.515, 0.035), on(0.15 * sx, 0.54, 0.025)],
					func(t): return 0.028 * sin(PI * clampf(t * 0.8 + 0.2, 0, 1)) + 0.003, 0.0, 12, 10), mat, p, Vector3.ZERO)
		"visor":      # (the band is painted: two lights where the eyes were)
			var glow := Cute.satin(c2, 0.3, Color.WHITE, 0.0, 0.0, maxf(lift, 0.9))
			for x in [-0.235, 0.235]:
				Cute._mi(Cute.csphere(0.034), glow, p, on(x, 0.635, 0.006), Vector3(1.25, 0.8, 0.35), Vector3(0, -x * 1.3, 0))
		"patch":
			Cute._mi(Cute.csphere(0.1), mat, p, on(0.235, 0.63, -0.005), Vector3(1.0, 1.02, 0.95))
			Cute._mi(tube("strap", [on(0.23, 0.7, 0.008), on(0.0, 0.75, 0.008), on(-0.2, 0.79, 0.006)], thin, 0.0, 12, 6), mat, p, Vector3.ZERO)
	var tails: Array = []
	for sx in [-1.0, 1.0]:
		var tl := Cute._joint(p, on(0.05 * sx, 0.63, 0.0, true))
		tl.rotation = Vector3(-0.5, 0, 0.85 * sx)
		if kind == "bandana":
			Cute._mi(Cute.capsule(0.024, 0.19), mat, tl, Vector3(0, -0.07, 0), Vector3(1.9, 1, 0.45))
		tails.append(tl)
	if kind == "bandana":
		Cute._mi(Cute.csphere(0.05), mat, p, on(0, 0.63, 0.0, true), Vector3(1.3, 1, 0.75))
	return tails


## On the back. Returns the node the loot sack replaces (null: nothing in its way).
static func _back(p: Node3D, look: Dictionary, wc: Callable, lift: float) -> Node3D:
	var kind: String = look.get("back", "none")
	var c: Color = wc.call(look.get("back_col", CREAM))
	var c2: Color = wc.call(look.get("back_col2", CREAM))
	match kind:
		"cape":
			Cute._mi(cape_mesh(), Cute.satin(c, 0.55, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.5, 0.0, 0.3), p, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				Cute._mi(Cute.csphere(0.034), Cute.satin(c2, 0.3, Color.WHITE, 0.0, 0.0, lift), p, on(0.36 * sx, 0.57, 0.01), Vector3(1, 1, 0.6))
			return null
		"duck":
			var ring := Cute.satin(c, 0.3, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.7)
			if not _meshes.has("ring"):
				var t := TorusMesh.new()
				t.inner_radius = 0.43
				t.outer_radius = 0.63
				t.rings = 40
				t.ring_segments = 14
				_meshes["ring"] = t
			Cute._mi(_meshes["ring"], ring, p, Vector3(0, 0.17, 0), Vector3(1, 1, 0.82))
			var h := Cute._joint(p, Vector3(0.12, 0.24, -0.47))
			Cute._mi(tube("neck", [Vector3(0, -0.05, 0.02), Vector3(0, 0.07, -0.05), Vector3(0, 0.14, -0.07)], func(_t): return 0.045, 0.0, 8, 10), ring, h, Vector3.ZERO)
			Cute._mi(Cute.csphere(0.07), ring, h, Vector3(0, 0.17, -0.09))
			Cute._mi(Cute.csphere(0.04), Cute.satin(c2, 0.4, Color.WHITE, 0.0, 0.0, lift), h, Vector3(0, 0.16, -0.16), Vector3(1.1, 0.5, 1.1))
			for x in [-0.035, 0.035]:
				Cute._mi(Cute.csphere(0.013), Cute.satin(Color(0.02, 0.02, 0.03), 0.1, Color.WHITE, 0.0, 0.0, 0.0), h, Vector3(x, 0.195, -0.145))
			return null
	var back := Cute._back(p, look, wc, lift)
	if back != null:
		back.position = Vector3(0.06, 0.5, 0.33)
	return back


## Each frame, from Cute.animate_thief: the tail wags behind the steps.
static func wag(c: Dictionary, t: float, seed: float, ph: float, amp: float, alert: float) -> void:
	(c["tail"] as Node3D).rotation = Vector3(0.05 * sin(t * 1.7 + seed) - 0.25 * alert, 0.0,
		0.16 * sin(ph) * amp + 0.06 * sin(t * 1.3 + seed * 2.0))
