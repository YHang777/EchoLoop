extends "res://tests/playtest/crew_reactions.gd"
## Character ideas side by side (nothing here is in the game): today's crew, the egg with short
## arms, a raccoon, a hooded bean; each from the front, from behind, and its first-person hands.
## Needs a GPU. Writes shots/concept_<name>.png and shots/concept_fp_<name>.png.

const FUR := Color(0.47, 0.47, 0.52)
const FUR_L := Color(0.86, 0.85, 0.84)
const DARK := Color(0.13, 0.13, 0.16)


func _soft(c: Color, stripes := 0.0) -> Material:
	return Cute.satin(c, 0.74, Cute.CREAM, stripes, 0.0, 0.05, 0.25, 0.3, 46.0, 0.8)


## A soft tube along a bent line, thick at the shoulder.
func _tube(p: Node3D, a: Vector3, b: Vector3, c: Vector3, r0: float, r1: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 18
	var seg := 24
	for i in n + 1:
		var t := float(i) / n
		var q := a.lerp(b, t).lerp(b.lerp(c, t), t)
		var d := (a.lerp(b, t) - b.lerp(c, t)).normalized()
		var x := d.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var y := d.cross(x)
		for j in seg + 1:
			var o := x * cos(TAU * j / seg) + y * sin(TAU * j / seg)
			st.set_normal(o)
			st.add_vertex(q + o * lerpf(r0, r1, t))
	for i in n:
		for j in seg:
			var k := i * (seg + 1) + j
			for v in [k, k + 1, k + seg + 1, k + 1, k + seg + 2, k + seg + 1]:
				st.add_index(v)
	var m: Material = mat.duplicate()
	var mi := Cute._mi(st.commit(), m, p, Vector3.ZERO)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	Cute._mi(Cute.csphere(r0), mat, p, a)


## A hand on the end of an arm: a mitten, or a paw with four toes.
func _hand(p: Node3D, at: Vector3, from: Vector3, s: float, kind: String, side: float, cuff: Material) -> void:
	var h := Cute._joint(p, at)
	var up := (at - from).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.8 else Vector3.DOWN).normalized()
	h.basis = Basis(x, up, x.cross(up))
	var dark := Cute.satin(DARK, 0.6, Color.WHITE, 0.0, 0.0, 0.07, 0.35, 0.35)
	Cute._mi(Cute.csphere(s), cuff, h, Vector3(0, -0.75 * s, 0), Vector3(0.95, 0.42, 0.95))
	if kind == "paw":
		Cute._mi(Cute.csphere(s), dark, h, Vector3.ZERO, Vector3(1.0, 0.95, 0.82))
		for i in 4:
			var f := (i - 1.5) / 1.5
			Cute._mi(Cute.csphere(s * 0.36), dark, h, Vector3(f * s * 0.72, s * (0.95 - 0.22 * f * f), 0), Vector3(0.9, 1.25, 0.9))
		Cute._mi(Cute.csphere(s * 0.34), dark, h, Vector3(-side * s * 0.98, s * 0.1, -s * 0.1), Vector3(1, 1.2, 1))
	else:
		Cute._mi(Cute.csphere(s), dark, h, Vector3(0, s * 0.18, 0), Vector3(0.98, 1.15, 0.85))
		Cute._mi(Cute.csphere(s * 0.42), dark, h, Vector3(-side * s * 0.9, s * 0.25, -s * 0.1), Vector3(0.9, 1.3, 0.9))


func _arms(p: Node3D, kind: String, sleeve: Material, cuff: Material, shoulder: Vector3) -> void:
	for side in [-1.0, 1.0]:
		var a := Vector3(shoulder.x * side, shoulder.y, shoulder.z)
		var b := a + Vector3(0.17 * side, -0.06, -0.02)
		var c := a + Vector3(0.16 * side, -0.24, -0.12)
		_tube(p, a, b, c, 0.085, 0.07, sleeve)
		_hand(p, c + (c - b).normalized() * 0.06, b, 0.085, kind, side, cuff)


func _eyes(p: Node3D, y: float, z: float, gap: float, s: float, iris: Color) -> void:
	for x in [-gap, gap]:
		var e := Cute._joint(p, Vector3(x, y, z))
		Cute._mi(Cute.csphere(0.105 * s), Cute.pbr(Color(0.97, 0.97, 0.98), 0.25), e, Vector3.ZERO, Vector3(1, 1.1, 0.62))
		Cute._mi(Cute.csphere(0.07 * s), Cute.pbr(iris.darkened(0.35), 0.2), e, Vector3(0, 0, -0.05 * s), Vector3(1, 1.15, 0.5))
		Cute._mi(Cute.csphere(0.05 * s), Cute.pbr(Color(0.02, 0.02, 0.03), 0.1), e, Vector3(0, 0, -0.06 * s), Vector3(1, 1.15, 0.5))
		Cute._mi(Cute.csphere(0.022 * s), Cute.eye_mat(Color.WHITE, 1.6), e, Vector3(0.024, 0.034, -0.088) * s)


func _feet(p: Node3D, mat: Material, sole: Material) -> void:
	for x in [-0.16, 0.16]:
		Cute._mi(Cute.csphere(0.11), mat, p, Vector3(x, 0.07, -0.04), Vector3(1.05, 0.66, 1.4))
		Cute._mi(Cute.csphere(0.112), sole, p, Vector3(x, 0.03, -0.04), Vector3(1.06, 0.3, 1.43))


func _beanie(p: Node3D, at: Vector3, col: Color, r: float) -> void:
	var knit := Cute.satin(col, 0.8, col.darkened(0.16), 0.0, 22.0, 0.05, 0.2, 0.3, 120.0, 0.9)
	var h := Cute._joint(p, at)
	h.rotation.x = 0.1
	Cute._mi(Cute.csphere(r), knit, h, Vector3.ZERO, Vector3(1, 0.8, 1))
	Cute._mi(Cute.csphere(r), _soft(Cute.CREAM), h, Vector3(0, -0.02, 0), Vector3(1.07, 0.24, 1.07))
	Cute._mi(Cute.csphere(r * 0.25), _soft(Cute.CREAM), h, Vector3(0, r * 0.86, 0))


func _figure(kind: String, col: Color) -> Node3D:
	if kind in ["now", "egg"]:
		var c := Cute.thief(col, false, {})
		if kind == "egg":
			for h in c["hands"]:
				h.visible = false
			_arms(c["pivot"], "mitten", _soft(col, 6.5), _soft(Cute.CREAM), Vector3(0.36, 0.66, -0.02))
		return c["root"]
	var root := Node3D.new()
	var p := Cute._joint(root, Vector3.ZERO)
	p.scale = Vector3.ONE * Cute.THIEF_SCALE
	var ink := Cute.pbr(Color(0.03, 0.03, 0.04), 0.3)
	if kind == "raccoon":
		var fur := _soft(FUR)
		var light := _soft(FUR_L)
		var dark := _soft(DARK)
		Cute._mi(Cute.csphere(0.33), _soft(col, 6.5), p, Vector3(0, 0.36, 0), Vector3(1.02, 0.98, 0.94))      # the jumper
		_arms(p, "paw", _soft(col, 6.5), _soft(Cute.CREAM), Vector3(0.27, 0.46, -0.02))
		_feet(p, dark, _soft(Cute.CREAM))
		var h := Cute._joint(p, Vector3(0, 0.85, -0.02))
		Cute._mi(Cute.csphere(0.36), fur, h, Vector3.ZERO, Vector3(1.14, 0.9, 0.94))
		for x in [-1.0, 1.0]:
			Cute._mi(Cute.csphere(0.15), light, h, Vector3(0.26 * x, -0.1, -0.16), Vector3(1.1, 0.8, 0.9))       # cheeks
			Cute._mi(Cute.csphere(0.15), dark, h, Vector3(0.165 * x, 0.02, -0.25), Vector3(1.25, 0.95, 0.6), Vector3(0, 0, -0.3 * x))   # the mask it was born with
			Cute._mi(Cute.csphere(0.1), light, h, Vector3(0.17 * x, 0.15, -0.25), Vector3(1.3, 0.35, 0.6), Vector3(0, 0, -0.3 * x))
			Cute._mi(Cute.csphere(0.12), fur, h, Vector3(0.31 * x, 0.27, 0.02), Vector3(0.95, 1.1, 0.55), Vector3(0, 0, -0.45 * x))
			Cute._mi(Cute.csphere(0.075), light, h, Vector3(0.315 * x, 0.275, -0.04), Vector3(0.95, 1.1, 0.4), Vector3(0, 0, -0.45 * x))
		Cute._mi(Cute.csphere(0.13), light, h, Vector3(0, -0.1, -0.31), Vector3(1.15, 0.8, 0.9))             # muzzle
		Cute._mi(Cute.csphere(0.045), ink, h, Vector3(0, -0.045, -0.425), Vector3(1.25, 0.85, 0.8))
		Cute._mi(Cute.smirk_mesh(), ink, h, Vector3(0.01, -0.13, -0.425), Vector3.ONE * 0.9)
		_eyes(h, 0.02, -0.33, 0.15, 0.82, Color(0.75, 0.5, 0.2))
		_beanie(h, Vector3(0, 0.24, 0.03), col, 0.25)
		var t := Vector3(0, 0.2, 0.26)      # the ringed tail
		for i in 9:
			var k := i / 8.0
			Cute._mi(Cute.csphere(0.1 + 0.055 * sin(k * 2.6)), dark if i % 2 else fur, p, t + Vector3(0.22 * k, 0.52 * k * k + 0.06 * k, 0.3 * sin(k * 2.2)), Vector3(1, 0.85, 1))
	else:      # the hooded bean
		var cloth := _soft(col)
		var cream := _soft(Cute.CREAM)
		Cute._mi(Cute.csphere(0.36), cloth, p, Vector3(0, 0.42, 0), Vector3(1.0, 1.1, 0.94))
		Cute._mi(Cute.csphere(0.39), cloth, p, Vector3(0, 0.82, 0.03), Vector3(1.02, 0.95, 0.96))      # the hood
		Cute._mi(Cute.csphere(0.12), cloth, p, Vector3(0, 1.14, 0.14), Vector3(1, 1.2, 1), Vector3(0.7, 0, 0))
		Cute._mi(Cute.csphere(0.33), cream, p, Vector3(0, 0.8, -0.1), Vector3(0.96, 0.86, 0.9))        # the face in it
		Cute._mi(Cute.csphere(0.335), Cute.satin(DARK, 0.5), p, Vector3(0, 0.85, -0.103), Vector3(0.965, 0.4, 0.905))
		Cute._mi(Cute.csphere(0.14), _soft(col.darkened(0.14)), p, Vector3(0, 0.34, -0.25), Vector3(1.5, 0.75, 0.75))   # the pocket
		for x in [-0.08, 0.08]:
			Cute._mi(Cute.cyl(0.012, 0.16), cream, p, Vector3(x, 0.5, -0.335), Vector3.ONE, Vector3(0.12, 0, 0))
			Cute._mi(Cute.csphere(0.02), cream, p, Vector3(x, 0.42, -0.345))
		_eyes(p, 0.85, -0.38, 0.13, 0.9, col)
		Cute._mi(Cute.smirk_mesh(), ink, p, Vector3(0.01, 0.66, -0.385))
		_arms(p, "mitten", cloth, cream, Vector3(0.3, 0.56, -0.02))
		_feet(p, Cute.satin(DARK, 0.4), cream)
	return root


func _run() -> void:
	var kinds := ["now", "egg", "raccoon", "bean"]
	for kind in kinds:
		var vp := SubViewport.new()
		vp.size = Vector2i(960, 560)
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var w := _world(vp)
		var cam: Camera3D = w.get_children().filter(func(n): return n is Camera3D)[0]
		cam.fov = 24
		cam.look_at_from_position(Vector3(0, 0.95, 4.6), Vector3(0, 0.55, 0))
		for i in 3:
			var f := _figure(kind, COLS[i])
			w.add_child(f)
			f.position = Vector3((i - 1) * 1.05, 0, 0)
			f.rotation.y = PI + [0.35, -0.1, 2.5][i]
		await _save(vp, "concept_%s" % kind)
		vp.queue_free()
		var v2 := SubViewport.new()
		v2.size = Vector2i(960, 560)
		v2.own_world_3d = true
		v2.msaa_3d = Viewport.MSAA_4X
		v2.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(v2)
		var w2 := _world(v2)
		var c2: Camera3D = w2.get_children().filter(func(n): return n is Camera3D)[0]
		c2.fov = 62
		c2.look_at_from_position(Vector3(0, 0.95, 0), Vector3(0, 0.75, -2.0))
		var fp := Node3D.new()
		c2.add_child(fp)
		var col: Color = COLS[0]
		Cute._mi(BoxMesh.new(), Cute.pbr(Color(1.0, 0.78, 0.3), 0.25, 0.85), fp, Vector3(0, -0.2, -0.62), Vector3(0.24, 0.07, 0.1))
		for side in [-1.0, 1.0]:
			if kind == "now":
				var m := Cute.fp_mitt(col, side, {})
				m.scale = Vector3.ONE * 0.5
				m.position = Vector3(0.14 * side, -0.22, -0.58)
				m.rotation = Vector3(-0.1, 0.9 * side, 0.1 * side)
				fp.add_child(m)
				continue
			var a := Vector3(0.36 * side, -0.55, -0.22)
			var b := Vector3(0.34 * side, -0.33, -0.42)
			var c := Vector3(0.2 * side, -0.23, -0.57)
			var sl := _soft(col) if kind == "bean" else _soft(col, 11.0)
			_tube(fp, a, b, c, 0.1, 0.062, sl)
			_hand(fp, c + (c - b).normalized() * 0.035, b, 0.062, "paw" if kind == "raccoon" else "mitten", side, _soft(Cute.CREAM))
		await _save(v2, "concept_fp_%s" % kind)
		v2.queue_free()
	quit()


func _save(vp: SubViewport, nm: String) -> void:
	for f in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/%s.png" % nm)
