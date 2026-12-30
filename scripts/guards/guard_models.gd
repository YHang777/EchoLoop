class_name GuardModels
extends RefCounted
## 3D figures for the guard archetypes (guard_types.gd), in the designer-toy style of
## cute.gd: satin vinyl, glossy eyes, no humans. Each model returns the same keys as
## Cute.guard() (root, model, pivot, head, lids, eyes, feet, rhand, lhand, radio, phase)
## so Cute.animate_guard and Heist3D._guard_pose drive it, plus "kind" and "lamp" (where
## its light hangs). animate() adds each one's own body language on top. Visual only.
##   sleepy   SNOOZER: a lavender dormouse-blob in a striped nightcap, droopy lids, a lantern
##   hound    SNIFFER: a low teal robot pup, big black nose, floppy ears, collar lamp
##   pup      GUARD PUP (heist twist): a round honey pup in a little navy guard cap, floppy
##            ears, a pink tongue, a wagging tail and a collar lamp
##   chief    RADIO CHIEF: a stout walrus in a gold-braided cap, tusks, a backpack radio
##   drone    LAMP DRONE: a hovering saucer on four rotors, a lamp hanging underneath
##   watcher  NIGHT OWL: a tall round owl with huge amber eyes and ear tufts
##   cat      NIGHT CAT (heist twist): a smoky-blue tuxedo kitten, big lime eyes, pointy ears,
##            a tall question-mark tail, a little navy guard cap with a siren bulb, a bell collar

const S := Cute.GUARD_SCALE


static func has_model(t: String) -> bool:
	return t in ["sleepy", "hound", "pup", "chief", "drone", "watcher", "cat"]


static func make(t: String) -> Dictionary:
	match t:
		"sleepy": return _sleepy()
		"hound": return _hound()
		"pup": return _pup()
		"chief": return _chief()
		"drone": return _drone()
		"watcher": return _owl()
		"cat": return _cat()
	return Cute.guard()


static func _base() -> Dictionary:
	var root := Node3D.new()
	var model := Cute._joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * S
	var pivot := Cute._joint(model, Vector3.ZERO)
	return {"root": root, "model": model, "pivot": pivot, "phase": 0.0}


static func _eyes(c: Dictionary, head: Node3D, xs: Array, y: float, z: float, r: float, lid_col: Color, iris := Color(0, 0, 0, 0)) -> void:
	var ink := Cute.satin(Cute.INK, 0.08, Color.WHITE, 0.0, 0.0, 0.0, 0.15, 0.8)
	var eyes: Array = []
	var lids: Array = []
	for x in xs:
		var eye := Cute._joint(head, Vector3(x, y, z))
		if iris.a > 0.0:
			Cute._mi(Cute.csphere(r * 1.25), Cute.satin(iris, 0.2), eye, Vector3(0, 0, 0.005), Vector3(1, 1, 0.45))
		Cute._mi(Cute.csphere(r), ink, eye, Vector3(0, 0, -0.01), Vector3(0.9, 1.1, 0.5))
		Cute._mi(Cute.csphere(r * 0.26), Cute.eye_mat(Color.WHITE, 2.2), eye, Vector3(r * 0.3, r * 0.4, -r * 0.45))
		eyes.append(eye)
		lids.append(Cute._mi(Cute.csphere(r * 1.25), Cute.satin(lid_col, 0.55), head, Vector3(x, y + r * 1.0, z - r * 0.15), Vector3(1.15, 0.62, 0.62)))
	c["eyes"] = eyes
	c["lids"] = lids
	c["lid_y"] = y
	c["lid_r"] = r


static func _feet(c: Dictionary, parent: Node3D, col: Color, xs := [-0.2, 0.2], z := -0.04, scl := Vector3(1, 0.6, 1.4)) -> void:
	var feet: Array = []
	for x in xs:
		var f := Cute._joint(parent, Vector3(x, 0.07, z))
		Cute._mi(Cute.csphere(0.13), Cute.satin(col, 0.4), f, Vector3(0, 0.01, 0), scl)
		feet.append(f)
	c["feet"] = feet


static func _hand(parent: Node3D, pos: Vector3, col: Color, r := 0.11) -> Node3D:
	var h := Cute._joint(parent, pos)
	Cute._mi(Cute.csphere(r), Cute.satin(col, 0.5), h, Vector3.ZERO)
	return h


static func _torch(hand: Node3D) -> void:
	var dark := Cute.satin(Color(0.11, 0.11, 0.14), 0.32)
	Cute._mi(Cute.cyl(0.05, 0.3), dark, hand, Vector3(0, 0, -0.12), Vector3.ONE, Vector3(PI / 2, 0, 0))
	Cute._mi(Cute.cyl(0.052, 0.01), Heist3D.glow_mat(Color(1.0, 0.95, 0.8), 4.0), hand, Vector3(0, 0, -0.272), Vector3.ONE, Vector3(PI / 2, 0, 0))


# ---------------------------------------------------------------- fitted costume parts
# Clothes are cut from the body they sit on: a zone (coat, belt, strap) or a patch (tummy,
# facial disc) of the same ellipsoid, a little proud of it, with a rounded edge that dives
# under the surface. A second sphere inside the first only ever showed as a jagged sliver.

static var _parts := {}


static func _surface(key: Array, rad: Vector3, dirs: PackedVector3Array, puff: PackedFloat32Array, idx: PackedInt32Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in dirs.size():
		st.add_vertex(dirs[i] * rad + (dirs[i] / rad).normalized() * puff[i])
	for i in idx:
		st.add_index(i)
	st.generate_normals()
	var m := st.commit()
	_parts[key] = m
	return m


## How far a cloth edge stands proud: 0 at the edge (tucked 1 cm under), 1 past the lip.
static func _lip(edge: float, lip: float, thick: float) -> float:
	var k := clampf(edge / lip, 0.0, 1.0)
	return lerpf(-0.012, thick, sqrt(1.0 - (1.0 - k) * (1.0 - k)))


## The zone of an ellipsoid (radii `rad`) between heights lo..hi (-1 the bottom, 1 the top).
static func zone(rad: Vector3, lo: float, hi: float, thick := 0.025) -> ArrayMesh:
	var key := ["zone", rad, lo, hi, thick]
	if _parts.has(key):
		return _parts[key]
	const SEG := 40
	var a0 := asin(clampf(lo, -1.0, 1.0))
	var a1 := asin(clampf(hi, -1.0, 1.0))
	var rows := maxi(6, int((a1 - a0) / 0.13) + 5)
	var lip := minf(0.07, (a1 - a0) * 0.5)
	var dirs := PackedVector3Array()
	var puff := PackedFloat32Array()
	var idx := PackedInt32Array()
	for r in rows + 1:
		# rows bunch up at both hems, where the lip curves
		var u := float(r) / rows
		var a := lerpf(a0, a1, lerpf(u, 0.5 - 0.5 * cos(u * PI), 0.7))
		for i in SEG:
			var b := TAU * i / SEG
			dirs.append(Vector3(cos(a) * sin(b), sin(a), cos(a) * cos(b)))
			puff.append(_lip(minf(a - a0, a1 - a), lip, thick))
	for r in rows:
		for i in SEG:
			var j := (i + 1) % SEG
			var p := r * SEG
			idx.append_array([p + i, p + SEG + i, p + SEG + j, p + i, p + SEG + j, p + j])
	return _surface(key, rad, dirs, puff, idx)


## An oval patch of an ellipsoid round the direction `dir`, `ax` / `ay` radians wide / tall.
static func patch(rad: Vector3, dir: Vector3, ax: float, ay: float, thick := 0.02) -> ArrayMesh:
	var key := ["patch", rad, dir, ax, ay, thick]
	if _parts.has(key):
		return _parts[key]
	const SEG := 32
	const RINGS := 9
	var d := dir.normalized()
	var right := d.cross(Vector3.UP).normalized()
	var up := right.cross(d)
	var dirs := PackedVector3Array([d])
	var puff := PackedFloat32Array([thick])
	var idx := PackedInt32Array()
	for r in range(1, RINGS + 1):
		var u := sin(float(r) / RINGS * PI / 2.0)
		for i in SEG:
			var b := TAU * i / SEG
			var off := right * cos(b) * ax * u + up * sin(b) * ay * u
			var a := off.length()
			dirs.append(d * cos(a) + off / maxf(a, 0.0001) * sin(a))
			puff.append(_lip((1.0 - u) * minf(ax, ay), 0.07, thick))
	for i in SEG:
		var j := (i + 1) % SEG
		idx.append_array([0, 1 + i, 1 + j])
		for r in RINGS - 1:
			var p := 1 + r * SEG
			idx.append_array([p + i, p + SEG + j, p + j, p + i, p + SEG + i, p + SEG + j])
	return _surface(key, rad, dirs, puff, idx)


## A point on an ellipsoid in the direction `dir`, `out` metres proud of it (buttons, badges).
static func on(rad: Vector3, dir: Vector3, out := 0.0) -> Vector3:
	var d := dir.normalized()
	var p := d / (d / rad).length()
	return p + (p / (rad * rad)).normalized() * out


## One mesh per material and joint: the figures are dozens of small parts that never move
## against each other, so each joint draws once per colour. Parts something animates (`lids`,
## `blink`) stay apart, and so do patterned ones (their stripes read the mesh's own space).
static func bake(c: Dictionary, kind: String) -> void:
	var keep: Array = (c.get("lids", []) as Array).duplicate()
	if c.has("blink"):
		keep.append(c["blink"])
	var root: Node3D = c["root"]
	var joints: Array = [root]
	joints.append_array(root.find_children("*", "Node3D", true, false).filter(func(n): return not n is MeshInstance3D))
	for ji in joints.size():
		var by := {}
		for ch in (joints[ji] as Node3D).get_children():
			var mi := ch as MeshInstance3D
			if mi == null or mi in keep or mi.get_child_count() > 0 or not mi.visible or not _plain(mi.material_override):
				continue
			if not by.has(mi.material_override):
				by[mi.material_override] = []
			by[mi.material_override].append(mi)
		var mk := 0
		for mat: Material in by:
			mk += 1
			var parts: Array = by[mat]
			if parts.size() < 2:
				continue
			var key := ["bake", kind, Art.new_look(), ji, mk]
			if not _parts.has(key):
				_parts[key] = _join(parts)
			var one := MeshInstance3D.new()
			one.mesh = _parts[key]
			one.material_override = mat
			(joints[ji] as Node3D).add_child(one)
			for mi: MeshInstance3D in parts:
				(joints[ji] as Node3D).remove_child(mi)
				mi.free()


static func _plain(m: Material) -> bool:
	if m is StandardMaterial3D:
		return true
	var sm := m as ShaderMaterial
	if sm == null:
		return false
	for k in ["stripes", "ribs", "knit", "pattern"]:
		var v = sm.get_shader_parameter(k)
		if v != null and float(v) > 0.0:
			return false
	return true


static func _join(parts: Array) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var idx := PackedInt32Array()
	for mi: MeshInstance3D in parts:
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var v0 := vs.size()
			vs.append_array(mi.transform * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			ns.append_array(Transform3D(mi.transform.basis.inverse().transposed(), Vector3.ZERO) * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			for i in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
				idx.append(v0 + i)
	for i in ns.size():
		ns[i] = ns[i].normalized()
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m


# ---------------------------------------------------------------- Snoozer

static func _sleepy() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var lilac := Color(0.7, 0.62, 0.9)
	var fur := Cute.satin(lilac, 0.72, Color.WHITE, 0.0, 0.0, 0.07, 0.3, 0.35, 0.0, 0.5)
	var belly := Cute.satin(Color(0.95, 0.9, 1.0), 0.75, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.3, 0.0, 0.5)
	var pink := Cute.satin(Color(1.0, 0.68, 0.8), 0.6)
	var white := Cute.satin(Color(0.96, 0.95, 1.0), 0.8, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.3, 0.0, 0.8)
	var gold := Cute.pbr(Color(0.95, 0.75, 0.3), 0.3, 0.8)
	# body: a soft pear, a cream tummy, striped pyjama bottoms that match the nightcap
	var br := Vector3(0.63, 0.6, 0.57)
	var bc := Vector3(0, 0.72, 0)
	Cute._mi(Cute.csphere(0.6), fur, pivot, bc, br / 0.6)
	Cute._mi(patch(br, Vector3(0, 0.12, -1), 0.62, 0.62), belly, pivot, bc)
	Cute._mi(zone(br, -0.97, -0.3, 0.03), Cute.satin(Color(0.3, 0.42, 0.85), 0.7, Color(0.93, 0.94, 1.0), 9.0), pivot, bc)
	Cute._mi(zone(br, -0.36, -0.24, 0.048), white, pivot, bc)      # the waistband, and its bow
	for x in [-0.055, 0.055]:
		Cute._mi(Cute.csphere(0.05), white, pivot, bc + on(br, Vector3(x * 1.8, -0.3, -1), 0.05), Vector3(1.1, 0.75, 0.6), Vector3(0, 0, signf(x) * 0.35))
	# still on duty: a gold shield pinned to the fur
	Cute._mi(ArtKit.squircle(0.07, 2.6), gold, pivot, bc + on(br, Vector3(-0.5, 0.62, -0.95), 0.012), Vector3(0.9, 1.1, 0.4), Vector3(0.55, 0.45, 0))
	var head := Cute._joint(pivot, Vector3(0, 1.38, -0.02))
	var hr := Vector3(0.432, 0.38, 0.4)
	Cute._mi(Cute.csphere(0.4), fur, head, Vector3.ZERO, hr / 0.4)
	for x in [-0.33, 0.33]:
		Cute._mi(Cute.csphere(0.17), fur, head, Vector3(x, 0.28, 0.02), Vector3(1, 1, 0.5))
		Cute._mi(Cute.csphere(0.11), pink, head, Vector3(x, 0.28, -0.045), Vector3(1, 1, 0.4))
	# a pale muzzle, a button nose, round cheeks
	Cute._mi(patch(hr, Vector3(0, -0.36, -1), 0.5, 0.34, 0.03), belly, head, Vector3.ZERO)
	_eyes(c, head, [-0.15, 0.15], 0.02, -0.355, 0.062, Color(0.62, 0.55, 0.82))
	Cute._mi(Cute.csphere(0.05), pink, head, Vector3(0, -0.075, -0.42), Vector3(1.2, 0.85, 0.8))
	for x in [-0.25, 0.25]:
		Cute._mi(Cute.csphere(0.07), pink, head, Vector3(x, -0.09, -0.305), Vector3(1, 0.65, 0.4), Vector3(0, -signf(x) * 0.6, 0))
	# nightcap: striped cone flopping to one side, a fluffy brim, pompom
	var cap := Cute._joint(head, Vector3(0.05, 0.28, 0.02))
	cap.rotation = Vector3(0.15, 0, -0.5)
	var capm := Cute.satin(Color(0.3, 0.42, 0.85), 0.55, Color(0.95, 0.95, 1.0), 6.0)
	Cute._mi(Cute.cyl(0.02, 0.5, 0.31), capm, cap, Vector3(0, 0.22, 0))
	Cute._mi(Cute.torus(0.24, 0.37), white, cap, Vector3(0, -0.02, 0))
	var pom_mat: Material = Cute.satin(Color(0.98, 0.98, 1.0), 0.7)
	if Art.new_look():
		pom_mat = Cute.threat_mats()[1]        # the pompom is its siren bulb
		Cute.threat_band(c, head, Vector3(0, 0.165, -0.375), 0.42, pom_mat, 0.38)   # a sleep mask pushed up
		Cute._mi(zone(hr, 0.37, 0.49, 0.014), Cute.satin(Color(0.12, 0.13, 0.2), 0.6), head, Vector3.ZERO)
	Cute._mi(Cute.csphere(0.09), pom_mat, cap, Vector3(0, 0.49, 0))
	c["cap"] = cap
	var lhand := _hand(pivot, Vector3(-0.66, 0.72, -0.15), lilac, 0.12)
	var rhand := _hand(pivot, Vector3(0.66, 0.82, -0.2), lilac, 0.12)
	# a little lantern (the light hangs off rhand like the flashlight)
	Cute._mi(Cute.cyl(0.07, 0.16), Cute.pbr(Color(1.0, 0.92, 0.6), 0.2), rhand, Vector3(0, -0.02, -0.17))
	Cute._mi(Cute.cyl(0.085, 0.03), gold, rhand, Vector3(0, 0.07, -0.17))
	Cute._mi(Cute.cyl(0.085, 0.03), gold, rhand, Vector3(0, -0.11, -0.17))
	Cute._mi(Cute.torus(0.045, 0.062), gold, rhand, Vector3(0, 0.12, -0.17), Vector3.ONE, Vector3(PI / 2, 0, 0))
	Cute._mi(Cute.csphere(0.05), Heist3D.glow_mat(Color(1.0, 0.85, 0.5), 3.0), rhand, Vector3(0, -0.02, -0.17))
	c["head"] = head
	c["lhand"] = lhand
	c["rhand"] = rhand
	c["radio"] = lhand
	c["donut"] = lhand
	# fluffy pink slippers with a pompom each
	_feet(c, c["model"], Color(1.0, 0.68, 0.8), [-0.21, 0.21], -0.06, Vector3(1.1, 0.65, 1.5))
	for f: Node3D in c["feet"]:
		Cute._mi(Cute.csphere(0.05), white, f, Vector3(0, 0.09, -0.12))
	c["kind"] = "sleepy"
	return c


# ---------------------------------------------------------------- Sniffer

static func _hound() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var teal := Cute.satin(Color(0.2, 0.72, 0.72), 0.35, Color.WHITE, 0.0, 0.0, 0.06)
	var cream := Cute.satin(Color(0.96, 0.93, 0.85), 0.45)
	var dark := Cute.satin(Color(0.12, 0.13, 0.16), 0.3)
	# body: a long rounded bean, low to the ground
	var br := Vector3(0.357, 0.315, 0.567)
	var bc := Vector3(0, 0.55, 0.12)
	Cute._mi(Cute.csphere(0.42), teal, pivot, bc, br / 0.42)
	Cute._mi(patch(br, Vector3(0, -0.45, -1), 0.55, 0.5), cream, pivot, bc)
	# a K9 harness: a navy saddle round the barrel, reflective piping, a gold badge each side
	var hv := Cute.satin(Color(0.82, 0.86, 0.9), 0.25, Color.WHITE, 0.0, 0.0, 0.12, 0.4, 0.8)
	var lay := Vector3(PI / 2, 0, 0)                # zones run round Y: laid along the body
	var lr := Vector3(br.x, br.z, br.y)
	Cute._mi(zone(lr, -0.3, 0.42, 0.028), Cute.satin(Color(0.15, 0.2, 0.42), 0.55), pivot, bc, Vector3.ONE, lay)
	for z in [-0.32, 0.36]:
		Cute._mi(zone(lr, z, z + 0.08, 0.042), hv, pivot, bc, Vector3.ONE, lay)
	var gold := Cute.pbr(Color(1.0, 0.78, 0.3), 0.28, 0.85)
	for x in [-1.0, 1.0]:
		Cute._mi(ArtKit.squircle(0.07, 2.6), gold, pivot, bc + on(br, Vector3(x, 0.35, 0.06), 0.03), Vector3(0.4, 1.1, 0.95), Vector3(0, 0, x * 0.35))
	Cute._mi(Cute.capsule(0.025, 0.24), dark, pivot, bc + Vector3(0, 0.38, 0.03), Vector3.ONE, Vector3(PI / 2, 0, 0))     # the grab handle
	# antenna tail with a blinking tip
	var tail := Cute._joint(pivot, Vector3(0, 0.7, 0.62))
	Cute._mi(Cute.cyl(0.02, 0.35), dark, tail, Vector3(0, 0.15, 0.05), Vector3.ONE, Vector3(0.5, 0, 0))
	var tip: Material = Heist3D.glow_mat(Color(1.0, 0.4, 0.3), 3.0)
	if Art.new_look():
		tip = Cute.threat_mats()[1]
	Cute._mi(Cute.csphere(0.05), tip, tail, Vector3(0, 0.31, 0.14))
	c["tail"] = tail
	var head := Cute._joint(pivot, Vector3(0, 0.85, -0.48))
	Cute._mi(Cute.csphere(0.32), teal, head, Vector3.ZERO, Vector3(1.0, 0.9, 1.0))
	Cute._mi(Cute.csphere(0.2), cream, head, Vector3(0, -0.08, -0.25), Vector3(1.0, 0.8, 1.1))
	var nose := Cute._joint(head, Vector3(0, -0.02, -0.47))
	Cute._mi(Cute.csphere(0.085), Cute.satin(Cute.INK, 0.1, Color.WHITE, 0.0, 0.0, 0.0, 0.3, 0.9), nose, Vector3.ZERO, Vector3(1.2, 0.9, 1))
	c["nose"] = nose
	var ears: Array = []
	for x in [-0.27, 0.27]:
		var ear := Cute._joint(head, Vector3(x, 0.18, 0.02))
		Cute._mi(Cute.csphere(0.14), dark, ear, Vector3(signf(x) * 0.05, -0.12, 0), Vector3(0.45, 1.2, 0.8))
		ear.rotation.z = signf(x) * 0.5
		ears.append(ear)
	c["ears"] = ears
	_eyes(c, head, [-0.13, 0.13], 0.08, -0.27, 0.055, Color(0.2, 0.72, 0.72))
	if Art.new_look():
		Cute.threat_band(c, head, Vector3(0, 0.2, -0.265), 0.36, tip, 0.28)
		Cute._mi(zone(Vector3(0.32, 0.288, 0.32), 0.62, 0.76, 0.012), dark, head, Vector3.ZERO)
	# collar with the lamp
	Cute._mi(Cute.torus(0.2, 0.26), Cute.satin(Color(0.95, 0.35, 0.3), 0.4), pivot, Vector3(0, 0.72, -0.35), Vector3(1, 1, 1), Vector3(1.2, 0, 0))
	var lamp := Cute._joint(pivot, Vector3(0, 0.66, -0.58))
	Cute._mi(Cute.csphere(0.06), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 3.0), lamp, Vector3.ZERO)
	c["head"] = head
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(pivot, Vector3(-0.3, 0.6, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	# four stubby legs: the front pair animate as "feet", the back pair copy them
	_feet(c, c["model"], Color(0.12, 0.13, 0.16), [-0.2, 0.2], -0.35, Vector3(0.8, 0.7, 1.0))
	var back: Array = []
	for x in [-0.2, 0.2]:
		var f := Cute._joint(c["model"], Vector3(x, 0.07, 0.5))
		Cute._mi(Cute.csphere(0.13), dark, f, Vector3(0, 0.01, 0), Vector3(0.8, 0.7, 1.0))
		back.append(f)
	c["back_feet"] = back
	c["kind"] = "hound"
	return c


# ---------------------------------------------------------------- Guard Pup

## The guard dog twist (twists.gd): a cartoon pup, round and soft like the crew, never
## snarling. Same joints as the Sniffer (tail, nose, ears, back feet) so it animates alike.
static func _pup() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var fur := Cute.satin(Color(0.96, 0.72, 0.42), 0.62, Color.WHITE, 0.0, 0.0, 0.07)
	var cream := Cute.satin(Color(1.0, 0.94, 0.84), 0.6)
	var brown := Cute.satin(Color(0.78, 0.5, 0.3), 0.62, Color.WHITE, 0.0, 0.0, 0.05)
	var navy := Cute.satin(Color(0.16, 0.22, 0.45), 0.45)
	var gold := Cute.pbr(Color(1.0, 0.8, 0.32), 0.28, 0.85)
	# body: a short round loaf, cream tummy
	Cute._mi(Cute.csphere(0.4), fur, pivot, Vector3(0, 0.5, 0.1), Vector3(0.9, 0.82, 1.2))
	Cute._mi(patch(Vector3(0.36, 0.328, 0.48), Vector3(0, -0.4, -1), 0.62, 0.62), cream, pivot, Vector3(0, 0.5, 0.1))
	# a fluffy tail held high (wags)
	var tail := Cute._joint(pivot, Vector3(0, 0.66, 0.52))
	Cute._mi(Cute.csphere(0.1), fur, tail, Vector3(0, 0.1, 0.04), Vector3(0.8, 1.5, 0.8), Vector3(0.45, 0, 0))
	Cute._mi(Cute.csphere(0.075), cream, tail, Vector3(0, 0.25, 0.1))
	c["tail"] = tail
	# a big round head (cartoon proportions), cream muzzle and cheeks
	var head := Cute._joint(pivot, Vector3(0, 0.98, -0.34))
	Cute._mi(Cute.csphere(0.4), fur, head, Vector3.ZERO, Vector3(1.05, 0.95, 0.95))
	Cute._mi(Cute.csphere(0.2), cream, head, Vector3(0, -0.13, -0.3), Vector3(1.15, 0.78, 0.8))
	for x in [-0.25, 0.25]:
		Cute._mi(Cute.csphere(0.07), Cute.satin(Color(1.0, 0.62, 0.62), 0.6), head, Vector3(x, -0.08, -0.31), Vector3(1, 0.65, 0.4))
	var nose := Cute._joint(head, Vector3(0, -0.06, -0.47))
	Cute._mi(Cute.csphere(0.07), Cute.satin(Cute.INK, 0.1, Color.WHITE, 0.0, 0.0, 0.0, 0.3, 0.9), nose, Vector3.ZERO, Vector3(1.3, 0.9, 1))
	Cute._mi(Cute.csphere(0.018), Cute.eye_mat(Color.WHITE, 1.4), nose, Vector3(-0.025, 0.03, -0.05))
	c["nose"] = nose
	# a little pink tongue (happy pant)
	var tongue := Cute._joint(head, Vector3(0.03, -0.24, -0.36))
	Cute._mi(Cute.csphere(0.06), Cute.satin(Color(1.0, 0.5, 0.58), 0.4), tongue, Vector3(0, -0.03, 0), Vector3(0.85, 1.15, 0.45))
	c["tongue"] = tongue
	# big floppy ears hanging by the cheeks
	var ears: Array = []
	for x in [-0.33, 0.33]:
		var ear := Cute._joint(head, Vector3(x, 0.16, 0.05))
		Cute._mi(Cute.csphere(0.15), brown, ear, Vector3(signf(x) * 0.02, -0.19, 0), Vector3(0.36, 1.2, 0.75))
		ear.rotation.z = signf(x) * 0.1
		ears.append(ear)
	c["ears"] = ears
	_eyes(c, head, [-0.15, 0.15], 0.05, -0.33, 0.07, Color(0.96, 0.72, 0.42))
	# a small navy guard cap with a gold badge; the siren bulb on top carries the threat colour
	var cap := Cute._joint(head, Vector3(0, 0.3, 0.0))
	cap.rotation.x = -0.12
	Cute._mi(Cute.cyl(0.2, 0.13, 0.24), navy, cap, Vector3(0, 0.04, 0))
	Cute._mi(Cute.cyl(0.25, 0.025), navy, cap, Vector3(0, -0.02, -0.08), Vector3(1, 1, 0.9))
	Cute._mi(Cute.csphere(0.05), gold, cap, Vector3(0, 0.05, -0.21), Vector3(1, 1.1, 0.4))
	var bulb_mat: Material = Heist3D.glow_mat(Color(1.0, 0.85, 0.4), 2.0)
	if Art.new_look():
		var tm := Cute.threat_mats()
		c["threat"] = [tm[0], tm[1]]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
		bulb_mat = tm[1]
	Cute._mi(Cute.csphere(0.055), bulb_mat, cap, Vector3(0, 0.15, 0))
	c["cap"] = cap
	# a red collar with a gold tag; the lamp hangs under the chin
	Cute._mi(Cute.torus(0.19, 0.24), Cute.satin(Color(0.92, 0.3, 0.3), 0.4), pivot, Vector3(0, 0.74, -0.28), Vector3.ONE, Vector3(1.25, 0, 0))
	Cute._mi(Cute.csphere(0.05), gold, pivot, Vector3(0, 0.62, -0.47), Vector3(1, 1, 0.5))
	var lamp := Cute._joint(pivot, Vector3(0, 0.6, -0.5))
	Cute._mi(Cute.csphere(0.035), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 3.0), lamp, Vector3(0, -0.04, -0.02))
	c["head"] = head
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(pivot, Vector3(-0.3, 0.6, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	# four round paws: the front pair animate as "feet", the back pair copy them
	_feet(c, c["model"], Color(1.0, 0.94, 0.84), [-0.18, 0.18], -0.28, Vector3(0.85, 0.7, 1.0))
	var back: Array = []
	for x in [-0.18, 0.18]:
		var f := Cute._joint(c["model"], Vector3(x, 0.07, 0.42))
		Cute._mi(Cute.csphere(0.13), cream, f, Vector3(0, 0.01, 0), Vector3(0.85, 0.7, 1.0))
		back.append(f)
	c["back_feet"] = back
	c["kind"] = "pup"
	return c


# ---------------------------------------------------------------- Radio Chief

static func _chief() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var brown := Color(0.62, 0.45, 0.36)
	var hide := Cute.satin(brown, 0.62, Color.WHITE, 0.0, 0.0, 0.06)
	var pale := Cute.satin(Color(0.8, 0.64, 0.53), 0.6)
	var uni := Cute.satin(Color(0.16, 0.2, 0.4), 0.55, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.45)
	var dark := Cute.satin(Color(0.09, 0.09, 0.11), 0.35)
	var gold := Cute.pbr(Color(1.0, 0.78, 0.3), 0.28, 0.85)
	var ivory := Cute.satin(Color(0.98, 0.95, 0.86), 0.3, Color.WHITE, 0.0, 0.0, 0.1)
	# a barrel in a navy dress coat: gold hem and collar, belt and buckle, two rows of buttons
	var br := Vector3(0.74, 0.69, 0.66)
	var bc := Vector3(0, 0.78, 0)
	Cute._mi(Cute.csphere(0.66), hide, pivot, bc, br / 0.66)
	Cute._mi(zone(br, -0.84, 0.82, 0.03), uni, pivot, bc)
	Cute._mi(zone(br, -0.87, -0.81, 0.045), gold, pivot, bc)
	Cute._mi(zone(br, 0.79, 0.86, 0.05), gold, pivot, bc)
	Cute._mi(zone(br, -0.42, -0.27, 0.046), dark, pivot, bc)
	Cute._mi(ArtKit.squircle(0.08, 4.0), gold, pivot, bc + on(br, Vector3(0, -0.33, -1), 0.05), Vector3(1.2, 0.95, 0.4))
	# shirt front and tie between the lapels
	Cute._mi(patch(br, Vector3(0, 0.62, -1), 0.2, 0.32, 0.042), ivory, pivot, bc)
	Cute._mi(Cute.csphere(0.05), dark, pivot, bc + on(br, Vector3(0, 0.95, -1), 0.05), Vector3(1.1, 0.8, 0.7))
	Cute._mi(patch(br, Vector3(0, 0.6, -1), 0.065, 0.25, 0.058), dark, pivot, bc)
	for x in [-0.3, 0.3]:
		for y in [0.3, 0.06, -0.18]:
			Cute._mi(Cute.csphere(0.04), gold, pivot, bc + on(br, Vector3(x, y, -1), 0.035), Vector3(1, 1, 0.6))
	# a bar of medal ribbons
	var rib := [Color(0.4, 0.75, 0.95), Color(0.95, 0.94, 0.88), Color(0.45, 0.8, 0.5)]
	for i in 3:
		Cute._mi(ArtKit.squircle(0.04, 5.0), Cute.satin(rib[i], 0.5), pivot, bc + on(br, Vector3(-0.46 - i * 0.13, 0.52, -1), 0.035),
			Vector3(0.95, 0.7, 0.4), Vector3(0.45, 0.42 + i * 0.1, 0))
	# gold epaulettes, sitting on the shoulders
	for x in [-1.0, 1.0]:
		Cute._mi(Cute.csphere(0.17), gold, pivot, bc + on(br, Vector3(x, 0.72, -0.05), 0.02), Vector3(1.15, 0.36, 0.95), Vector3(0, 0, -x * 0.72))
	# backpack radio with a whip antenna
	var pack := Cute._joint(pivot, Vector3(0, 0.95, 0.68))
	Cute._mi(ArtKit.squircle(0.5, 5.0), Cute.satin(Color(0.26, 0.33, 0.24), 0.55), pack, Vector3.ZERO, Vector3(0.56, 0.6, 0.3))
	Cute._mi(ArtKit.squircle(0.5, 6.0), dark, pack, Vector3(0, -0.06, 0.14), Vector3(0.38, 0.26, 0.05))
	for x in [-0.1, 0.0, 0.1]:
		Cute._mi(Cute.csphere(0.028), gold, pack, Vector3(x, 0.15, 0.15))
	Cute._mi(Cute.cyl(0.012, 0.9), dark, pack, Vector3(0.17, 0.7, 0.05))
	var blink_mat: Material = Heist3D.glow_mat(Color(1.0, 0.3, 0.25), 4.0)
	if Art.new_look():
		blink_mat = Cute.threat_mats()[1]
	var blink := Cute._mi(Cute.csphere(0.045), blink_mat, pack, Vector3(0.17, 1.15, 0.05))
	c["blink"] = blink
	var head := Cute._joint(pivot, Vector3(0, 1.5, -0.04))
	var hr := Vector3(0.44, 0.38, 0.4)
	Cute._mi(Cute.csphere(0.4), hide, head, Vector3.ZERO, hr / 0.4)
	# whiskery muzzle, a brush of a moustache, two proper tusks
	for x in [-1.0, 1.0]:
		Cute._mi(Cute.csphere(0.17), pale, head, Vector3(x * 0.115, -0.14, -0.33), Vector3(1.05, 0.8, 0.85))
		Cute._mi(Cute.csphere(0.12), Cute.satin(Color(0.36, 0.24, 0.19), 0.8, Color.WHITE, 0.0, 0.0, 0.04, 0.2, 0.3, 0.0, 0.6), head,
			Vector3(x * 0.12, -0.07, -0.45), Vector3(1.35, 0.5, 0.5), Vector3(0, -x * 0.35, -x * 0.28))
		Cute._mi(Cute.cyl(0.042, 0.27, 0.014), ivory, head, Vector3(x * 0.12, -0.36, -0.42), Vector3.ONE, Vector3(0.12, 0, x * 0.1))
	Cute._mi(Cute.csphere(0.07), Cute.satin(Cute.INK, 0.15), head, Vector3(0, -0.005, -0.46), Vector3(1.25, 0.85, 0.8))
	_eyes(c, head, [-0.17, 0.17], 0.08, -0.35, 0.056, brown)
	if Art.new_look():
		Cute.threat_band(c, head, Vector3(0, 0.185, -0.375), 0.42, blink_mat, 0.4)
	# peaked cap: a flared crown, gold braid, a glossy peak
	Cute._mi(Cute.cyl(0.4, 0.17, 0.34), uni, head, Vector3(0, 0.38, 0.0))
	Cute._mi(Cute.csphere(0.4), uni, head, Vector3(0, 0.46, 0.0), Vector3(1.0, 0.16, 1.0))
	Cute._mi(Cute.cyl(0.352, 0.06), gold, head, Vector3(0, 0.29, 0))
	Cute._mi(Cute.csphere(0.3), Cute.satin(Color(0.05, 0.05, 0.07), 0.12, Color.WHITE, 0.0, 0.0, 0.0, 0.35, 0.9), head,
		Vector3(0, 0.265, -0.24), Vector3(1.05, 0.1, 0.85), Vector3(-0.12, 0, 0))
	Cute._mi(ArtKit.squircle(0.075, 2.6), gold, head, Vector3(0, 0.4, -0.365), Vector3(1, 1.15, 0.45), Vector3(-0.3, 0, 0))
	var lhand := _hand(pivot, Vector3(-0.78, 0.78, -0.15), brown, 0.14)
	var radio := Cute._joint(lhand, Vector3(0.02, 0.07, -0.12))
	Cute._mi(ArtKit.squircle(0.07, 4.0), dark, radio, Vector3.ZERO, Vector3(0.8, 1.6, 0.65))
	Cute._mi(Cute.cyl(0.01, 0.12), dark, radio, Vector3(0.025, 0.16, 0))
	Cute._mi(Cute.csphere(0.014), Cute.eye_mat(Color(0.4, 1.0, 0.5), 3.0), radio, Vector3(-0.02, 0.07, -0.045))
	var rhand := _hand(pivot, Vector3(0.78, 0.88, -0.2), brown, 0.14)
	for h: Node3D in [lhand, rhand]:                 # navy sleeve cuffs with a gold ring
		Cute._mi(Cute.torus(0.075, 0.145), uni, h, Vector3(0, 0, 0.075), Vector3.ONE, Vector3(PI / 2, 0, 0))
		Cute._mi(Cute.torus(0.11, 0.15), gold, h, Vector3(0, 0, 0.05), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_torch(rhand)
	c["head"] = head
	c["lhand"] = lhand
	c["rhand"] = rhand
	c["radio"] = radio
	c["donut"] = radio
	_feet(c, c["model"], Color(0.11, 0.11, 0.14), [-0.25, 0.25], -0.06, Vector3(1.3, 0.7, 1.6))
	c["kind"] = "chief"
	return c


# ---------------------------------------------------------------- Lamp Drone

static func _drone() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var shell := Cute.satin(Color(0.92, 0.93, 0.96), 0.25, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.8)
	var dark := Cute.satin(Color(0.14, 0.15, 0.2), 0.3)
	var body := Cute._joint(pivot, Vector3(0, 2.1, 0))
	Cute._mi(Cute.csphere(0.42), shell, body, Vector3.ZERO, Vector3(1.2, 0.45, 1.2))
	Cute._mi(Cute.cyl(0.47, 0.06), dark, body, Vector3(0, -0.02, 0))
	# security livery: a navy lid, a reflective ring, a gold shield, a stubby aerial
	var br := Vector3(0.504, 0.189, 0.504)
	Cute._mi(zone(br, 0.62, 0.9999, 0.014), Cute.satin(Color(0.16, 0.22, 0.45), 0.4), body, Vector3.ZERO)
	Cute._mi(zone(br, 0.5, 0.63, 0.02), Cute.satin(Color(0.82, 0.86, 0.9), 0.25, Color.WHITE, 0.0, 0.0, 0.12, 0.4, 0.8), body, Vector3.ZERO)
	Cute._mi(ArtKit.squircle(0.09, 2.6), Cute.pbr(Color(1.0, 0.78, 0.3), 0.28, 0.85), body, Vector3(0, 0.185, -0.1), Vector3(0.9, 0.3, 1.05), Vector3(-0.1, 0, 0))
	# the face: a dark visor with two glowing eyes
	var head := Cute._joint(body, Vector3(0, 0.05, -0.3))
	Cute._mi(Cute.csphere(0.2), dark, head, Vector3.ZERO, Vector3(1.5, 0.7, 0.6))
	var eyes: Array = []
	var lids: Array = []
	var eye_m: Material = Cute.eye_mat(Color(0.4, 0.9, 1.0), 3.0)
	if Art.new_look():
		eye_m = Cute.threat_mats()[0]
		c["threat"] = [eye_m]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
	for x in [-0.1, 0.1]:
		var e := Cute._joint(head, Vector3(x, 0.01, -0.1))
		var pill := Cute._joint(e, Vector3.ZERO)
		if Art.new_look():
			Cute._mi(Cute.capsule(0.03, 0.11), eye_m, pill, Vector3.ZERO, Vector3(1, 1, 0.4), Vector3(0, 0, PI / 2))
			c["pills"].append(pill)
		else:
			Cute._mi(Cute.csphere(0.04), eye_m, pill, Vector3.ZERO, Vector3(1, 0.8, 0.5))
		eyes.append(e)
		lids.append(Cute._mi(Cute.csphere(0.01), dark, head, Vector3(x, 0.2, 0)))
	c["eyes"] = eyes
	c["lids"] = lids
	# four arms with rotors
	var rotors: Array = []
	for i in 4:
		var a := PI / 4.0 + PI / 2.0 * i
		var arm_end := Vector3(cos(a) * 0.62, 0.05, sin(a) * 0.62)
		var arm := Cute._mi(Cute.cyl(0.03, 0.5), dark, body, arm_end * 0.55, Vector3.ONE, Vector3(0, -a, PI / 2))
		arm.rotation = Vector3(0, -a, PI / 2)
		Cute._mi(Cute.cyl(0.07, 0.08), dark, body, arm_end)
		Cute._mi(Cute.torus(0.225, 0.262), shell, body, arm_end + Vector3(0, 0.05, 0), Vector3(1, 1.5, 1))    # prop guards: a toy, not a blender
		var rot := Cute._joint(body, arm_end + Vector3(0, 0.07, 0))
		for k in 2:
			Cute._mi(Cute.box(Vector3(0.42, 0.012, 0.06)), Cute.satin(Color(0.3, 0.3, 0.36, 1.0), 0.4), rot, Vector3.ZERO, Vector3.ONE, Vector3(0, k * PI / 2, 0))
		rotors.append(rot)
	c["rotors"] = rotors
	# the lamp under it, aimed ahead and down
	var lamp := Cute._joint(body, Vector3(0, -0.22, -0.05))
	Cute._mi(Cute.cyl(0.1, 0.12, 0.06), dark, lamp, Vector3.ZERO)
	Cute._mi(Cute.cyl(0.085, 0.01), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 5.0), lamp, Vector3(0, -0.065, 0))
	c["head"] = head
	c["body"] = body
	c["lamp"] = lamp
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(body, Vector3(-0.3, 0, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	c["feet"] = [Cute._joint(body, Vector3(-0.1, -0.2, 0)), Cute._joint(body, Vector3(0.1, -0.2, 0))]
	c["kind"] = "drone"
	return c


# ---------------------------------------------------------------- Night Owl

static func _owl() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var brown := Cute.satin(Color(0.5, 0.36, 0.24), 0.7, Color.WHITE, 0.0, 0.0, 0.06, 0.3, 0.35, 0.0, 0.4)
	var deep := Cute.satin(Color(0.37, 0.26, 0.17), 0.65)
	var cream := Color(0.93, 0.85, 0.7)
	var chest := Cute.satin(cream, 0.7, Color(0.78, 0.63, 0.47), 7.0)
	var disc := Cute.satin(Color(0.95, 0.89, 0.77), 0.7, Color.WHITE, 0.0, 0.0, 0.06, 0.3, 0.3)
	var horn := Cute.satin(Color(0.98, 0.72, 0.25), 0.35)
	var navy := Cute.satin(Color(0.15, 0.2, 0.42), 0.6, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.45)
	var gold := Cute.pbr(Color(1.0, 0.78, 0.3), 0.28, 0.85)
	# a tall egg of feathers, a barred cream front
	var br := Vector3(0.551, 0.783, 0.522)
	var bc := Vector3(0, 0.95, 0)
	Cute._mi(Cute.csphere(0.58), brown, pivot, bc, br / 0.58)
	Cute._mi(patch(br, Vector3(0, -0.3, -1), 0.72, 0.85, 0.02), chest, pivot, bc)
	# the night-shift cape: navy round the shoulders, a gold hem and clasp
	Cute._mi(zone(br, 0.34, 0.9, 0.045), navy, pivot, bc)
	Cute._mi(zone(br, 0.31, 0.37, 0.058), gold, pivot, bc)
	Cute._mi(ArtKit.squircle(0.075, 2.6), gold, pivot, bc + on(br, Vector3(0, 0.62, -1), 0.05), Vector3(0.95, 1.1, 0.45), Vector3(0.4, 0, 0))
	# folded wings on a shoulder joint each (they lift when it is startled), three feather tips
	var wings: Array = []
	for x in [-1.0, 1.0]:
		var wing := Cute._joint(pivot, Vector3(x * 0.5, 1.17, 0.04))
		Cute._mi(Cute.csphere(0.32), deep, wing, Vector3(x * 0.035, -0.27, 0.0), Vector3(0.34, 1.08, 0.82))
		for k in 3:
			Cute._mi(Cute.csphere(0.12), brown if k == 1 else deep, wing, Vector3(x * 0.05, -0.55 + k * 0.035, 0.02 + (k - 1) * 0.13),
				Vector3(0.4, 1.0, 0.62), Vector3((k - 1) * 0.2, 0, 0))
		wings.append(wing)
	c["wings"] = wings
	var head := Cute._joint(pivot, Vector3(0, 1.78, -0.02))
	var hr := Vector3(0.506, 0.396, 0.44)
	Cute._mi(Cute.csphere(0.44), brown, head, Vector3.ZERO, hr / 0.44)
	# a heart-shaped facial disc (one round per eye) + huge eyes
	for x in [-0.38, 0.38]:
		Cute._mi(patch(hr, Vector3(x, -0.04, -1), 0.44, 0.5, 0.028), disc, head, Vector3.ZERO)
	# toy look: pale lemon irises (amber is the "curious" threat colour, ART_BIBLE.md)
	_eyes(c, head, [-0.18, 0.18], 0.0, -0.43, 0.095, Color(0.5, 0.36, 0.24),
		Color(0.98, 0.92, 0.52) if Art.new_look() else Color(1.0, 0.68, 0.12))
	if Art.new_look():
		Cute.threat_band(c, head, Vector3(0, 0.235, -0.375), 0.46, null, 0.42)
		Cute._mi(zone(hr, 0.53, 0.66, 0.014), Cute.satin(Color(0.08, 0.085, 0.1), 0.5), head, Vector3.ZERO)
	Cute._mi(Cute.csphere(0.062), horn, head, Vector3(0, -0.12, -0.485), Vector3(0.8, 1.35, 0.9), Vector3(0.25, 0, 0))
	# ear tufts
	for x in [-0.31, 0.31]:
		Cute._mi(Cute.cyl(0.012, 0.27, 0.1), brown, head, Vector3(x, 0.38, 0), Vector3(1, 1, 0.7), Vector3(0, 0, -signf(x) * 0.45))
	# the light: a narrow beam from between the eyes (a long stare)
	var rhand := Cute._joint(head, Vector3(0, 0.0, -0.4))
	c["head"] = head
	c["rhand"] = rhand
	c["lhand"] = Cute._joint(pivot, Vector3(-0.5, 0.8, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	_feet(c, c["model"], Color(0.98, 0.72, 0.25), [-0.18, 0.18], -0.1, Vector3(0.8, 0.45, 1.1))
	for f: Node3D in c["feet"]:                       # three toes
		for k in 3:
			Cute._mi(Cute.csphere(0.05), horn, f, Vector3((k - 1) * 0.07, -0.01, -0.13 - (0.02 if k == 1 else 0.0)), Vector3(0.8, 0.75, 1.3))
	c["kind"] = "watcher"
	return c


# ---------------------------------------------------------------- Night Cat

## The night cat twist (twists.gd): a soft round kitten, not a hunter. Smoky blue with a white
## bib, muzzle and socks; the silhouette is the pointed ears and the tall curled tail (nothing
## else in the building has either). Same joints as the pup (tail, nose, ears, back feet).
static func _cat() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var fur := Cute.satin(Color(0.38, 0.42, 0.56), 0.62, Color.WHITE, 0.0, 0.0, 0.07)
	var white := Cute.satin(Color(0.97, 0.96, 0.98), 0.6)
	var pink := Cute.satin(Color(1.0, 0.62, 0.72), 0.5)
	var navy := Cute.satin(Color(0.16, 0.22, 0.45), 0.45)
	var gold := Cute.pbr(Color(1.0, 0.8, 0.32), 0.28, 0.85)
	# body: a small upright loaf, white bib
	Cute._mi(Cute.csphere(0.36), fur, pivot, Vector3(0, 0.46, 0.12), Vector3(0.88, 0.9, 1.15))
	Cute._mi(patch(Vector3(0.317, 0.324, 0.414), Vector3(0, 0.1, -1), 0.55, 0.8), white, pivot, Vector3(0, 0.46, 0.12))
	# the tall question-mark tail (two segments, a white tip)
	var tail := Cute._joint(pivot, Vector3(0, 0.5, 0.48))
	Cute._mi(Cute.capsule(0.06, 0.5), fur, tail, Vector3(0, 0.26, 0.05), Vector3.ONE, Vector3(0.2, 0, 0))
	var tip := Cute._joint(tail, Vector3(0, 0.5, 0.1))
	Cute._mi(Cute.capsule(0.06, 0.26), fur, tip, Vector3(0, 0.05, -0.08), Vector3.ONE, Vector3(-1.1, 0, 0))
	Cute._mi(Cute.csphere(0.07), white, tip, Vector3(0, 0.12, -0.17))
	c["tail"] = tail
	c["tail_tip"] = tip
	# a big round head, white muzzle, pink nose, whiskers
	var head := Cute._joint(pivot, Vector3(0, 0.98, -0.18))
	Cute._mi(Cute.csphere(0.38), fur, head, Vector3.ZERO, Vector3(1.12, 0.92, 0.95))
	Cute._mi(Cute.csphere(0.17), white, head, Vector3(-0.07, -0.13, -0.28), Vector3(1.0, 0.75, 0.75))
	Cute._mi(Cute.csphere(0.17), white, head, Vector3(0.07, -0.13, -0.28), Vector3(1.0, 0.75, 0.75))
	var nose := Cute._joint(head, Vector3(0, -0.06, -0.39))
	Cute._mi(Cute.csphere(0.04), pink, nose, Vector3.ZERO, Vector3(1.3, 0.8, 0.8))
	c["nose"] = nose
	var wh := Cute.satin(Color(0.98, 0.98, 1.0), 0.4)
	for x in [-1.0, 1.0]:
		for k in 2:
			Cute._mi(Cute.cyl(0.006, 0.26), wh, head, Vector3(x * 0.2, -0.1 - k * 0.04, -0.3), Vector3.ONE,
				Vector3(0, 0, x * (PI / 2 - 0.12 + k * 0.22)))
	for x in [-0.24, 0.24]:
		Cute._mi(Cute.csphere(0.06), Cute.satin(Color(1.0, 0.6, 0.7), 0.6), head, Vector3(x, -0.1, -0.29), Vector3(1, 0.6, 0.4))
	# pointed ears: cones with a pink inside
	var ears: Array = []
	for x in [-0.22, 0.22]:
		var ear := Cute._joint(head, Vector3(x, 0.26, 0.0))
		ear.rotation.z = -signf(x) * 0.32
		Cute._mi(Cute.cyl(0.018, 0.25, 0.14), fur, ear, Vector3(0, 0.1, 0), Vector3(1, 1, 0.6))
		Cute._mi(Cute.cyl(0.01, 0.17, 0.09), pink, ear, Vector3(0, 0.08, -0.045), Vector3(1, 1, 0.55))
		ears.append(ear)
	c["ears"] = ears
	# big lime eyes (slit pupils come from the ink pupil squashed thin)
	_eyes(c, head, [-0.14, 0.14], 0.04, -0.3, 0.07, Color(0.38, 0.42, 0.56), Color(0.72, 0.95, 0.45))
	# a little navy guard cap between the ears, gold badge, the siren bulb on top
	var cap := Cute._joint(head, Vector3(0, 0.3, 0.04))
	cap.rotation.x = -0.1
	Cute._mi(Cute.cyl(0.13, 0.08, 0.16), navy, cap, Vector3(0, 0.02, 0))
	Cute._mi(Cute.cyl(0.16, 0.02), navy, cap, Vector3(0, -0.02, -0.06), Vector3(1, 1, 0.9))
	Cute._mi(Cute.csphere(0.035), gold, cap, Vector3(0, 0.03, -0.14), Vector3(1, 1.1, 0.4))
	var bulb_mat: Material = Heist3D.glow_mat(Color(1.0, 0.85, 0.4), 2.0)
	if Art.new_look():
		var tm := Cute.threat_mats()
		c["threat"] = [tm[0], tm[1]]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
		bulb_mat = tm[1]
	Cute._mi(Cute.csphere(0.04), bulb_mat, cap, Vector3(0, 0.11, 0))
	c["cap"] = cap
	# a red collar with a gold bell; the lamp hangs under the chin
	Cute._mi(Cute.torus(0.17, 0.22), Cute.satin(Color(0.92, 0.3, 0.3), 0.4), pivot, Vector3(0, 0.74, -0.12), Vector3.ONE, Vector3(1.35, 0, 0))
	Cute._mi(Cute.csphere(0.055), gold, pivot, Vector3(0, 0.64, -0.3))
	var lamp := Cute._joint(pivot, Vector3(0, 0.62, -0.34))
	Cute._mi(Cute.csphere(0.03), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 3.0), lamp, Vector3(0, -0.04, -0.02))
	c["head"] = head
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(pivot, Vector3(-0.28, 0.5, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	# white socks: the front pair animate as "feet", the back pair copy them
	_feet(c, c["model"], Color(0.97, 0.96, 0.98), [-0.15, 0.15], -0.2, Vector3(0.75, 0.6, 0.95))
	var back: Array = []
	for x in [-0.17, 0.17]:
		var f := Cute._joint(c["model"], Vector3(x, 0.07, 0.36))
		Cute._mi(Cute.csphere(0.13), white, f, Vector3(0, 0.01, 0), Vector3(0.8, 0.6, 1.0))
		back.append(f)
	c["back_feet"] = back
	c["kind"] = "cat"
	return c


# ---------------------------------------------------------------- animation

## Each type's walk: [metres per step, foot swing, foot lift, hop, roll] (model space).
##   Snoozer shuffles, the Chief waddles, the Owl takes prim little steps, the dogs trot, the
##   cat pads along without a bounce.
const GAIT := {
	"sleepy": [0.5, 0.13, 0.03, 0.025, 0.09],
	"hound": [0.42, 0.15, 0.09, 0.05, 0.03],
	"pup": [0.36, 0.13, 0.1, 0.075, 0.05],
	"chief": [0.66, 0.17, 0.07, 0.03, 0.12],
	"drone": [1.0, 0.0, 0.0, 0.0, 0.0],
	"watcher": [0.42, 0.11, 0.06, 0.03, 0.06],
	"cat": [0.38, 0.14, 0.06, 0.012, 0.02],
}


## Walk cycle, eyelids and each type's body language (visual only). out: darted, napping
## or EMP'd; walking: moved this frame; sus: 0..1 (alarm: 1).
static func animate(n: Dictionary, g: Dictionary, delta: float, t: float, sus: float, out: bool, walking: bool) -> void:
	var k := minf(1.0, delta * 8.0)
	var head: Node3D = n["head"]
	var pivot: Node3D = n["pivot"]
	var kind := String(n.get("kind", ""))
	if not n.has("rest"):
		var feet0: Array = []
		for f in n["feet"]:
			feet0.append((f as Node3D).position)
		n["rest"] = {"head": head.position, "feet": feet0}
	var rest: Dictionary = n["rest"]
	# the steps come from the ground actually covered, so a planted foot stays planted
	var ga: Array = GAIT.get(kind, GAIT["sleepy"])
	var amp := Cute.gait(n, delta, ga[0], out)
	var ph: float = n["phase"]
	var s := absf(sin(ph))
	var roll := sin(ph) * float(ga[4]) * amp
	if kind != "drone":
		# up over the standing leg, a small squash as each foot lands; standing still it breathes
		var br := 0.012 * sin(t * 1.7 + float(n.get("seed", 0.0)) * 5.0) * (1.0 - amp)
		var sy := 1.0 + amp * (0.025 * s - 0.04 * pow(1.0 - s, 5.0)) + br
		pivot.position = Vector3(-roll * 0.35, float(ga[3]) * pow(s, 0.8) * amp, 0.0)
		pivot.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
		pivot.rotation.z = roll
		pivot.rotation.x = lerpf(pivot.rotation.x, -0.035 * amp, k)
	var feet: Array = n["feet"]
	for i in feet.size():
		Cute.step_foot(feet[i], rest["feet"][i], ph + PI * i, ga[1], ga[2], amp)
	# eyelids: droopy at rest, wide when suspicious, shut when out; a blink now and then
	var open := clampf(sus * 1.5, 0.0, 1.0)
	var blink := fposmod(t * 1.0 + float(n.get("seed", 0.0)), 4.3) < 0.12
	var ly: float = n.get("lid_y", 0.0)
	var lr: float = n.get("lid_r", 0.05)
	for l in n["lids"]:
		var lift := 0.0 if (out or blink) else lr * (0.85 + 0.75 * open)
		(l as Node3D).position.y = ly + lift
	for e in n["eyes"]:
		(e as Node3D).scale = Vector3.ONE * (1.0 + 0.2 * open)
	head.position = (rest["head"] as Vector3) + Vector3(0, 0.08 * open, 0)
	# the head stays level while the body rolls under it
	head.rotation = Vector3(0.06 * open, sin(t * 0.5) * 0.25 * (1.0 - open), -roll * 0.7)
	var st := int(g.get("state", 0))
	match kind:
		"sleepy":
			var cap: Node3D = n["cap"]
			cap.rotation.z = -0.5 + 0.08 * sin(t * 1.3) + 0.16 * amp * sin(ph - 0.9)      # flops a beat behind the shuffle
			# nodding off on its feet: the head sinks slowly, then jerks back up
			var nod := fposmod(t + float(n.get("seed", 0.0)) * 9.0, 9.0) - 6.2
			if nod > 0.0 and open < 0.05 and not out:
				var dip := smoothstep(0.0, 1.9, nod) * (1.0 - smoothstep(2.0, 2.15, nod))
				var jerk := Cute._bump(nod - 2.0, 0.45)
				head.rotation.x -= 0.34 * dip - 0.16 * jerk
				head.rotation.z += 0.12 * dip
				head.position.y -= 0.045 * dip - 0.02 * jerk
				cap.rotation.z -= 0.22 * dip - 0.3 * jerk
				for l in n["lids"]:
					(l as Node3D).position.y = minf((l as Node3D).position.y, ly + lr * lerpf(0.85, 0.05, dip) + lr * jerk)
			if out:
				# sound asleep: slumped, head nodding, cap drooping over
				pivot.rotation.x = 0.16
				head.rotation = Vector3(0.35 + 0.08 * sin(t * 1.6), 0, 0.25)
				head.position.y -= 0.06
				pivot.scale = Vector3.ONE * (1.0 + 0.035 * sin(t * 1.6))
				cap.rotation.z = -0.95
		"hound", "pup":
			var back: Array = n["back_feet"]
			_back_feet(n, back, ph, ga, amp)
			(n["tail"] as Node3D).rotation.y = sin(t * (16.0 if st == GuardTypes.G_TRACK else 4.0)) * 0.5
			var sniff := st in [GuardTypes.G_TRACK, Level.G_LOOK]
			if sniff:
				head.position.y = (rest["head"] as Vector3).y - 0.25
				head.rotation.x = -0.45
				head.rotation.y = sin(t * 9.0) * 0.25
				(n["nose"] as Node3D).scale = Vector3.ONE * (1.0 + 0.18 * absf(sin(t * 18.0)))
			# the ears flap on the trot, a beat behind it, and lift when it hears something
			for i in 2:
				var e: Node3D = n["ears"][i]
				var x := signf(e.position.x)
				var flap := amp * absf(sin(ph - 0.6)) * 0.45 + 0.05 * sin(t * 1.9 + i)
				e.rotation.x = 0.22 * amp * sin(ph * 2.0 - 0.8)
				e.rotation.z = x * ((0.5 if kind == "hound" else 0.1) + flap + 0.3 * open)
			if kind == "pup" and not out:
				# a happy pup: the tail goes like mad, the tongue bobs, a hop while trotting
				(n["tail"] as Node3D).rotation.y = sin(t * (20.0 if st == GuardTypes.G_TRACK else 9.0)) * 0.65
				(n["tongue"] as Node3D).position.y = -0.24 + 0.015 * sin(t * 12.0)
				if not sniff:
					head.rotation.z = sin(t * 2.2) * 0.08
			if out:
				pivot.rotation.z = 1.25           # flopped over on its side
				pivot.position.y = 0.12
		"chief":
			var calling := int(g.get("call_t", 0)) > 0 or int(g.get("radio_t", 0)) > 0
			(n["blink"] as Node3D).visible = fmod(t, 1.2) < 0.2 or (calling and fmod(t, 0.25) < 0.12)
			var lh: Node3D = n["lhand"]
			lh.position = lh.position.lerp(Vector3(-0.34, 1.36, -0.42) if calling
				else Vector3(-0.78, 0.78 + 0.03 * s * amp, -0.15 + 0.16 * sin(ph) * amp), minf(1.0, k * 1.5))
			if calling:
				head.rotation.z = 0.15
		"drone":
			var body: Node3D = n["body"]
			var emp := int(g.get("emp_t", 0)) > 0
			body.position.y = lerpf(body.position.y, 0.4 if emp else 2.1 + 0.07 * sin(t * 2.2), k * (0.5 if emp else 1.0))
			body.rotation.z = sin(t * 1.7) * 0.06 + (0.35 if emp else 0.0)
			# nose down into its own thrust, the lamp on a gimbal (its pool of light stays put)
			body.rotation.x = lerpf(body.rotation.x, -0.2 * amp, k * 0.6)
			(n["lamp"] as Node3D).rotation.x = -body.rotation.x
			for r in n["rotors"]:
				(r as Node3D).rotation.y += delta * (1.5 if emp else 45.0)
			for e in n["eyes"]:
				(e as Node3D).visible = not emp or fmod(t * 7.0, 1.0) < 0.2
		"cat":
			var back: Array = n["back_feet"]
			_back_feet(n, back, ph, ga, amp)
			var tail: Node3D = n["tail"]
			var pounce := st == GuardTypes.G_POUNCE
			var groom := pounce and int(g.get("groom_t", 0)) > 0
			if groom:
				# sat down licking a paw: eyes shut, head dipped to one side, tail curled round
				pivot.rotation.x = -0.12
				pivot.position.y = -0.04
				head.rotation = Vector3(0.35, 0.3, 0.3 + 0.06 * sin(t * 9.0))
				tail.rotation = Vector3(-0.9, 0.9, 0)
				for l in n["lids"]:
					(l as Node3D).position.y = float(n.get("lid_y", 0.0))
			elif pounce:
				# chasing the dot: low crouch, wide eyes, the bottom wiggle, tail lashing
				pivot.rotation.x = 0.18
				pivot.position.y = 0.0 if walking else -0.05
				head.rotation = Vector3(0.12, sin(t * 11.0) * 0.12, 0.0)
				pivot.rotation.z = sin(t * 18.0) * 0.07 if not walking else pivot.rotation.z
				tail.rotation = Vector3(0.25, sin(t * 14.0) * 0.6, 0)
				for e in n["eyes"]:
					(e as Node3D).scale = Vector3.ONE * 1.35
			elif GuardTypes.sniffing(g):
				# bumped into someone standing still: nose down, sniffing, ears forward
				head.rotation = Vector3(0.42, sin(t * 7.0) * 0.18, 0.0)
				pivot.rotation.x = 0.1
				tail.rotation = Vector3(0.1, sin(t * 3.0) * 0.2, 0)
			else:
				# strolling: the tail sways slowly, its tip curls
				tail.rotation = Vector3(-0.1 + 0.05 * sin(t * 1.3), sin(t * 1.7) * 0.3, 0)
			(n["tail_tip"] as Node3D).rotation.y = sin(t * 2.3) * 0.4
			for e in n["ears"]:
				(e as Node3D).rotation.x = 0.15 * sin(t * 0.9 + (1.0 if sus > 0.3 else 0.0)) - (0.3 if sus > 0.3 else 0.0)
			if out:
				pivot.rotation.z = 1.25           # flopped over on its side, fast asleep
				pivot.position.y = 0.12
		"watcher":
			# an owl's head: it holds dead still, then snaps to the next heading (and tilts at it)
			var beat := (t + float(n.get("seed", 0.0)) * 7.0) / 1.6
			var from := _owl_look(int(beat) - 1)
			var to := _owl_look(int(beat))
			var snap := smoothstep(0.0, 0.09, fposmod(beat, 1.0))
			head.rotation.y = lerpf(from.x, to.x, snap) * (1.0 - open)
			head.rotation.z += lerpf(from.y, to.y, snap) * (1.0 - open)
			head.position.y -= pivot.position.y * 0.8
			# the wings lift off its sides with alarm, and flap once or twice as it starts
			var lift_t := move_toward(float(n.get("wing", 0.0)), open, delta * 6.0)
			n["wing"] = lift_t
			var fl := 0.18 * lift_t * sin(t * 24.0) * float(lift_t < open or open >= 1.0 and fposmod(t, 1.4) < 0.4)
			for w: Node3D in n["wings"]:
				w.rotation.z = signf(w.position.x) * (0.04 + 0.05 * amp * s + 0.55 * lift_t + fl)
			if int(g.get("odd_t", 0)) > 0:
				head.rotation.z = sin(t * 30.0) * 0.12              # a double-take
				for e in n["eyes"]:
					(e as Node3D).scale = Vector3.ONE * 1.4
			if out:
				head.rotation = Vector3(0.3, 0, 0.3)
	# toy look: the visor pills and siren bulb carry the threat colour (ART_BIBLE.md "Guards")
	Cute.threat_update(n, delta, t, sus >= 0.999, 0.0 if out else sus, blink or out)
	if int(g.get("stuck_t", 0)) > 0:
		pivot.rotation.z = sin(t * 22.0) * 0.08                    # wriggling in the goo
	if st == Level.G_SUSPICIOUS:
		head.rotation.z = 0.22
	elif st == Level.G_LOOK and kind != "hound" and kind != "pup":
		head.rotation.y = sin(t * 5.0) * 0.6


## Where the owl looks on beat `i`: (yaw, tilt), a fixed little sequence.
static func _owl_look(i: int) -> Vector2:
	return [Vector2(0.0, 0.0), Vector2(0.25, 0.0), Vector2(0.25, 0.22), Vector2(-0.1, 0.0),
		Vector2(-0.25, 0.0), Vector2(-0.25, -0.24), Vector2(0.05, 0.0)][posmod(i, 7)]


## The back pair of a four-legged guard: the diagonal of the front pair (a trot).
static func _back_feet(n: Dictionary, back: Array, ph: float, ga: Array, amp: float) -> void:
	if not n.has("rest_back"):
		n["rest_back"] = [(back[0] as Node3D).position, (back[1] as Node3D).position]
	for i in 2:
		Cute.step_foot(back[i], n["rest_back"][i], ph + PI * (i + 1), ga[1], ga[2], amp)


## A short line over the guard's head for what the archetype is doing ("" = the usual lines).
## Non-verbal where it fits: these are not people.
static func bark(g: Dictionary, level: Level, t: float) -> String:
	if int(g.get("sleep_t", 0)) > 0:
		return ["z", "zZ", "zZz", "zZzZ"][int(t * 2.0) % 4]
	if int(g.get("stuck_t", 0)) > 0:
		return "Mmf! Stuck!"
	var kind := GuardTypes.type_of(g)
	var st := int(g.get("state", 0))
	match kind:
		"sleepy":
			if GuardTypes.napping(level, g):
				return ["z", "zZ", "zZz", "zZzZ"][int(t * 2.0) % 4]
			if int(g.get("wake_t", 0)) > 0:
				return "Wha-? I'm up! I'm up!"
		"hound":
			if st == GuardTypes.G_TRACK:
				return ["*sniff sniff*", "*snrf*", "Arf!"][int(t * 1.5) % 3]
			if st == Level.G_LOOK:
				return "*sniff...?*"
			if st in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
				return "Wuf?"
			if fmod(t, 6.0) < 1.5:
				return "*pant pant*"
			return " "
		"pup":
			if st == GuardTypes.G_TRACK:
				return ["*sniff sniff*", "Arf! Arf!", "*wag wag*"][int(t * 1.5) % 3]
			if st == Level.G_LOOK:
				return "*sniff...?*"
			if st in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
				return "Yip?!"
			if fmod(t, 7.0) < 1.2:
				return "*happy panting*"
			return " "
		"chief":
			if int(g.get("call_t", 0)) > 0:
				if level.gear != null and level.gear.jammed(g["pos"]):
					return "*kzzzt* ...Hello? HELLO?"
				return "All units, converge on me!"
		"drone":
			if int(g.get("emp_t", 0)) > 0:
				return "*bzzt* ..."
			return "beep" if fmod(t, 5.0) < 0.6 else " "
		"cat":
			if st == GuardTypes.G_POUNCE:
				if int(g.get("groom_t", 0)) > 0:
					return "*lick lick*"
				return ["*wiggle wiggle*", "Mrrrow!", "*pounce!*"][int(t * 1.5) % 3]
			if GuardTypes.sniffing(g):
				return "Sniff sniff?"      # it walked into someone standing still (GuardTypes._sniff)
			if g.get("sus", 0.0) > 0.0:
				return "Mrrp...?"
			return "*purr*" if fmod(t, 9.0) < 1.0 else " "
		"watcher":
			if int(g.get("odd_t", 0)) > 0:
				return "Hoo?! Two of you?!"
			if g.get("sus", 0.0) > 0.0:
				return "Hoo...?"
			return "hoo" if fmod(t, 8.0) < 1.0 else " "
	return ""
