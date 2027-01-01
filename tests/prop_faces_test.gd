extends SceneTree
## Every face of every procedural prop looks outwards: the side that is drawn is the side its
## normals point to (a pot drawn inside out showed the floor through its front).
## godot --headless --path . --script res://tests/prop_faces_test.gd -- --no-save

var fails := 0


func _init() -> void:
	_go.call_deferred()


## [triangles whose drawn side disagrees with their normals, all of them]
static func bad(m: Mesh) -> Array:
	var wrong := 0
	var all := 0
	for s in m.get_surface_count():
		if m is ArrayMesh and (m as ArrayMesh).surface_get_name(s) == "model":      # (a scanned model: its own faces)
			continue
		var mt := m.surface_get_material(s) as BaseMaterial3D
		if mt != null and mt.cull_mode == BaseMaterial3D.CULL_DISABLED:
			continue
		var arr := m.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ix = arr[Mesh.ARRAY_INDEX]
		var cnt: int = ix.size() if ix is PackedInt32Array and not ix.is_empty() else v.size()
		for i in range(0, cnt - 2, 3):
			var t := [i, i + 1, i + 2] if cnt == v.size() and not (ix is PackedInt32Array and not ix.is_empty()) else [ix[i], ix[i + 1], ix[i + 2]]
			var g := (v[t[1]] - v[t[0]]).cross(v[t[2]] - v[t[0]])
			if g.length() < 1e-9:
				continue
			all += 1
			if g.normalized().dot((n[t[0]] + n[t[1]] + n[t[2]]).normalized()) > 0.2:      # (clockwise is the front)
				wrong += 1
	return [wrong, all]


func _check(name: String, m: Mesh) -> void:
	if m == null:
		return
	var b := bad(m)
	if b[0] > 0:
		fails += 1
		print("FAIL  %s: %d of %d faces are inside out" % [name, b[0], b[1]])


func _go() -> void:
	for how in ["lathe", "cyl", "sphere", "box", "pipe", "cone"]:
		var p := PropMesh.new()
		match how:
			"lathe": p.lathe("matte", [Vector2(0.1, 0), Vector2(0.2, 0.4)], Vector3.ZERO, 12, 40.0, Vector3.ZERO, false)
			"cyl": p.cyl("matte", 0.2, 0.4)
			"sphere": p.sphere("matte", 0.2)
			"box": p.box("matte", Vector3(0.3, 0.3, 0.3), Vector3.ZERO)
			"pipe": p.pipe("matte", [Vector3.ZERO, Vector3(0, 1, 0), Vector3(1, 1, 0)], 0.05)
			"cone": p.cyl("matte", 0.2, 0.4, Vector3.ZERO, 12, Vector3.ZERO, 0.05)
		print("%s %s" % [how, str(bad(p.commit()))])
		_check(how, p.commit())
	for kind in ["plant", "painting", "museum_painting", "sign_plate", "bench", "water", "crate", "barrel", "lockers", "vending", "filing", "atm", "clock", "extinguisher",
			"radiator", "exhibit", "pedestal", "cabinet", "slot", "sign"]:
		for v in 3:
			var d: Dictionary = PropLib.get_prop(kind, v)
			if d != null and not d.is_empty():
				_check("%s %d" % [kind, v], d.get("main"))
				_check("%s %d detail" % [kind, v], d.get("detail"))
	_check("wall rail", ArtKit.rail_mesh(2.06, 0.075, 0.06))
	_check("squircle", ArtKit.squircle(0.3))
	print("prop_faces_test: %d failures" % fails)
	quit(mini(fails, 1))
