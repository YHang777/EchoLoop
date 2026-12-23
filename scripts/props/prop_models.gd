class_name PropModels
extends RefCounted
## Scanned / modelled props (CC0, Poly Haven: see docs/ASSETS.md) used as parts of PropLib
## props. A model is loaded once, flattened (every mesh of the glTF scene, node transforms
## baked) and normalised: centred on X/Z, standing on y = 0, +Z front. PropMesh.model()
## places it into a prop, so it ends up as extra surfaces of the same ArrayMesh and
## batches (MultiMesh) like every procedural part.
##
## Materials keep the model's own texture maps (colour, normal, roughness/metal) but are
## tinted / tuned to the game's palette and the shared PropMesh look (one material per
## model + tint, cached, shared by every prop that uses it).

const ROOT := "res://assets/models/polyhaven/%s/%s_1k.gltf"

static var _src := {}     # name -> {"surfs": [[arrays, Material]], "aabb": AABB, "tris": int}
static var _mats := {}    # "<material id>|<tint>|<rough>" -> Material


## Triangle budget per model when a prop doesn't ask for one (scans are dense; props are small
## on screen and batched by the hundred).
const BUDGET := 2500

## The flattened source model (empty if the file is missing), simplified (meshoptimizer, via
## ImporterMesh LODs) to at most about `budget` triangles.
static func source(name: String, budget := BUDGET) -> Dictionary:
	var ck := "%s@%d" % [name, budget]
	if _src.has(ck):
		return _src[ck]
	var full := _load(name)
	if full.is_empty() or int(full["tris"]) <= budget:
		_src[ck] = full
		return full
	var ratio := float(budget) / float(full["tris"])
	var surfs: Array = []
	var tris := 0
	for s in full["surfs"]:
		var arr: Array = (s[0] as Array).duplicate()
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
		im.generate_lods(25.0, 60.0, [])
		var best: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var want := int((best.size() / 3) * ratio)
		for l in im.get_surface_lod_count(0):
			var li := im.get_surface_lod_indices(0, l)
			best = li
			if li.size() / 3 <= want:
				break
		arr[Mesh.ARRAY_INDEX] = best
		tris += best.size() / 3
		surfs.append([arr, s[1]])
	var out := {"surfs": surfs, "aabb": full["aabb"], "tris": tris}
	_src[ck] = out
	return out


static func _load(name: String) -> Dictionary:
	if _src.has(name):
		return _src[name]
	var out := {}
	var path := ROOT % [name, name]
	var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if ps == null:
		push_warning("PropModels: missing model " + path)
		_src[name] = out
		return out
	var scene := ps.instantiate()
	var surfs: Array = []
	var box := AABB()
	var first := true
	var tris := 0
	for mi in _meshes(scene):
		var t := _xf_to_root(mi, scene)
		var mesh: Mesh = mi.mesh
		for i in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(i)
			var mat: Material = mi.get_surface_override_material(i)
			if mat == null:
				mat = mesh.surface_get_material(i)
			# bake the node transform
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nb := t.basis.inverse().transposed()
			for k in v.size():
				v[k] = t * v[k]
				if first:
					box = AABB(v[k], Vector3.ZERO)
					first = false
				else:
					box = box.expand(v[k])
			for k in n.size():
				n[k] = (nb * n[k]).normalized()
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = n
			var tg = arr[Mesh.ARRAY_TANGENT]
			if tg is PackedFloat32Array and not (tg as PackedFloat32Array).is_empty():
				var tt: PackedFloat32Array = tg
				for k in tt.size() / 4:
					var a := (t.basis * Vector3(tt[k * 4], tt[k * 4 + 1], tt[k * 4 + 2])).normalized()
					tt[k * 4] = a.x
					tt[k * 4 + 1] = a.y
					tt[k * 4 + 2] = a.z
				arr[Mesh.ARRAY_TANGENT] = tt
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += ((idx as PackedInt32Array).size() if idx is PackedInt32Array else v.size()) / 3
			surfs.append([arr, mat])
	scene.free()
	out = {"surfs": surfs, "aabb": box, "tris": tris}
	_src[name] = out
	return out


## Transform that puts the model's AABB centred on X/Z, bottom at y = 0, scaled so its
## height (fit "h"), width X ("w"), depth Z ("d") or largest side ("max") is `size` metres.
static func fit(src: Dictionary, size: float, how := "h") -> Transform3D:
	var b: AABB = src["aabb"]
	var ext: float = b.size.y
	match how:
		"w": ext = b.size.x
		"d": ext = b.size.z
		"max": ext = maxf(b.size.x, maxf(b.size.y, b.size.z))
	var k := size / maxf(ext, 0.0001)
	var c := b.get_center()
	return Transform3D(Basis().scaled(Vector3.ONE * k), Vector3(-c.x * k, -b.position.y * k, -c.z * k))


## The model's size (metres) once fitted with fit(size, how).
static func fitted(name: String, size: float, how := "h") -> Vector3:
	var src := source(name)
	if src.is_empty():
		return Vector3.ZERO
	return fit(src, size, how).basis.get_scale() * (src["aabb"] as AABB).size


## The model's material tinted (albedo multiplied by `tint`) and tuned to the prop look.
## rough < 0 keeps the model's own roughness.
static func material(src: Material, tint: Color, rough := -1.0) -> Material:
	var key := "%d|%s|%.2f" % [src.get_instance_id() if src else 0, tint.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D
	if src is StandardMaterial3D:
		m = (src as StandardMaterial3D).duplicate()
	else:
		m = StandardMaterial3D.new()
	m.albedo_color = m.albedo_color * tint
	if rough >= 0.0:
		m.roughness = rough
	if Art.new_look():
		_toy(m)
	# the game's props are lit by warm practicals in dark rooms: no transparency sorting,
	# no backface surprises from scans with open edges
	if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


## Toy look (docs/ART_BIBLE.md "Materials"): a scanned model keeps its shape and a softened
## normal map, but its photo albedo becomes one flat painted colour (the texture's average),
## so it sits with the hand-built kit instead of reading as a photo stuck on a toy set.
static func _toy(m: StandardMaterial3D) -> void:
	var tex := m.albedo_texture
	if tex != null:
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			img.resize(16, 16, Image.INTERPOLATE_BILINEAR)
			var acc := Color(0, 0, 0, 0)
			for y in 16:
				for x in 16:
					acc += img.get_pixel(x, y)
			acc /= 256.0
			# a touch more saturated and lighter than the photo average: painted, not grimy
			var avg := Color.from_hsv(acc.h, minf(1.0, acc.s * 1.25), minf(1.0, acc.v * 1.12))
			m.albedo_color = m.albedo_color * avg
		m.albedo_texture = null
	if m.normal_enabled:
		m.normal_scale *= 0.45
	m.roughness = clampf(m.roughness, 0.4, 0.75)
	m.roughness_texture = null


static func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


static func _xf_to_root(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
