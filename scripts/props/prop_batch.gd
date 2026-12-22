class_name PropBatch
extends RefCounted
## Collects static prop instances (mesh + transform) and builds them as MultiMeshes, one
## per mesh per CHUNK x CHUNK m square of the map: a whole level's set dressing is a few
## dozen draw calls, frustum culling still works per chunk, and the small-detail meshes
## (paper, keyboards, cables) stop drawing beyond DETAIL_RANGE.

const CHUNK := 28.0
const DETAIL_RANGE := 26.0

var _groups := {}     # [mesh id, chunk, detail] -> {mesh, xf: Array, detail}


func add(mesh: Mesh, t: Transform3D, detail := false) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var ck := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
	var key := [mesh.get_instance_id(), ck, detail]
	if not _groups.has(key):
		_groups[key] = {"mesh": mesh, "xf": [], "detail": detail}
	_groups[key]["xf"].append(t)


## Adds a prop from PropLib (its {"main", "detail"} meshes) at transform t.
func add_prop(p: Dictionary, t: Transform3D) -> void:
	add(p.get("main"), t, false)
	add(p.get("detail"), t, true)


func size() -> int:
	var n := 0
	for g in _groups.values():
		n += g["xf"].size()
	return n


## A mesh with only a few instances in the whole level gains nothing from per-chunk culling:
## its chunks are merged into one MultiMesh (one draw instead of one per chunk).
const MERGE_BELOW := 24


func build(parent: Node3D, shadows := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Props"
	parent.add_child(root)
	var total := {}
	for key in _groups:
		var mk := [key[0], key[2]]
		total[mk] = int(total.get(mk, 0)) + (_groups[key]["xf"] as Array).size()
	var merged := {}
	for key in _groups.keys():
		var mk := [key[0], key[2]]
		if int(total[mk]) >= MERGE_BELOW:
			continue
		var g: Dictionary = _groups[key]
		if not merged.has(mk):
			merged[mk] = {"mesh": g["mesh"], "xf": [], "detail": g["detail"]}
		merged[mk]["xf"].append_array(g["xf"])
		_groups.erase(key)
	for mk in merged:
		_groups[mk] = merged[mk]
	for g in _groups.values():
		var xs: Array = g["xf"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if g["detail"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = DETAIL_RANGE
			mi.visibility_range_end_margin = 2.0
		root.add_child(mi)
	_groups.clear()
	return root
