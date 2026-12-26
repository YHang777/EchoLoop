class_name StaticMerge
extends Node3D
## Web (Compatibility renderer): the heist's static geometry merged into one mesh per
## material per map chunk, so the view draws one call per material per chunk instead of one
## per mesh surface (each draw costs CPU in wasm, in the browser's WebGL layer and in ANGLE;
## a mid-range phone pays several times what a laptop does). Render only: nothing here reads
## or writes the simulation.
##
## Automatic and safe by construction: a mesh is merged only if it held still and stayed
## visible from the build until the merge (SETTLE frames later), every surface of it can be
## merged (opaque material that doesn't depend on the object's own transform: no vertex()
## code, no local triplanar, no billboard), it has a uniform scale and no script of its own.
## A merged original stays in the tree, only hidden in the RenderingServer, and watched
## (scripts/static_watch.gd): the moment it or a parent moves, shows or hides, or it leaves
## the tree or its mesh changes, it is taken back out of its merged mesh for good and draws on
## its own again (the merged mesh is rebuilt that frame). Material, layer and transparency
## changes send no notification: a few originals a frame are compared with what they were.
## Subtrees with the meta "no_merge" (guards, door slabs, loot...) are never considered.

const WATCH := preload("res://scripts/static_watch.gd")
const CHUNK := 18.0           # m; a merged mesh is frustum-culled as one box
const SMALL_VERTS := 12000    # a material's pieces under this many vertices in all: one mesh for the whole map
const SETTLE := 20            # frames between the snapshot and the merge
const BUDGET_USEC := 3000     # merge work per frame (spread over frames: no hitch)
const CHECK_PER_FRAME := 24   # originals re-checked per frame for property changes
const INDEXED := 1 << 12

var _root: Node3D
var _frame := 0
var _snap := {}               # instance id -> [node, transform] (candidates)
var _groups := {}             # key -> {"mat", "members": Array of [node, surface, instance xf or null], "mi", "metas"}
var _of := {}                 # node instance id -> {"node", "keys", "xf", "mesh", "mat", "layers"}
var _todo: Array = []         # group keys still to build (the first merge)
var _dirty := {}              # group keys to rebuild (a member left)
var _live := false            # the first merge is done: the merged meshes draw, the originals don't
var _check_i := 0
var _closing := false
var _flushing := false
var _fmt_cache := {}          # [mesh id, surface] -> format bits (-1: can't merge)
var _snapped := {}            # (stats: report) ids that were merge candidates at the snapshot
var merged_nodes := 0         # (stats)
var merged_draws := 0


func setup(root: Node3D) -> void:
	_root = root
	name = "StaticMerge"


## The heist is being torn down (Heist3D.build frees everything): stop listening.
func close() -> void:
	_closing = true
	for e in _of.values():
		_unwatch(e)
		if e["mesh"] != null and (e["mesh"] as Mesh).changed.is_connected(_mesh_changed):
			(e["mesh"] as Mesh).changed.disconnect(_mesh_changed)
	_of.clear()
	_groups.clear()
	_todo.clear()
	_dirty.clear()
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE and not _closing:
		close()     # (the heist is going: its children leave after this node, the last one)


func _process(_delta: float) -> void:
	if _closing:
		return
	if _frame == 0 and ShaderWarm.busy():
		return     # (the shader warm-up parks meshes on layer 0 and brings them back a few a frame)
	_frame += 1
	if _frame == 2:
		_snapshot()
	elif _frame == 2 + SETTLE:
		_plan()
	if not _todo.is_empty():
		var t0 := Time.get_ticks_usec()
		while not _todo.is_empty() and Time.get_ticks_usec() - t0 < BUDGET_USEC:
			_build_group(_todo.pop_back())
		if _todo.is_empty():
			_go_live()
	if _live:
		_check_some()


# ---------------------------------------------------------------- candidates

func _rel(g: Node3D) -> Transform3D:
	return global_transform.affine_inverse() * g.global_transform


func _snapshot() -> void:
	var stack: Array = [_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == self or n.has_meta("no_merge") or (n != _root and n.get_script() != null):
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D or (n is MultiMeshInstance3D and n.get_parent() != null and n.get_parent().has_meta("prop_batch")):
			var g: GeometryInstance3D = n
			if _node_ok(g):
				_snap[g.get_instance_id()] = [g, _rel(g)]
				_snapped[g.get_instance_id()] = true


func _node_ok(g: GeometryInstance3D) -> bool:
	if g.layers == 0 or g.transparency > 0.0 or g.material_overlay != null or not g.is_visible_in_tree() or g.get_script() != null:
		return false
	var m: Mesh = _mesh_of(g)
	if not (m is ArrayMesh or m is PrimitiveMesh) or m.get_surface_count() == 0:
		return false     # (an ImmediateMesh is redrawn by its owner)
	if m is ArrayMesh and (m as ArrayMesh).get_blend_shape_count() > 0:
		return false
	if g is MeshInstance3D and (g as MeshInstance3D).skin != null:
		return false
	if g is MultiMeshInstance3D:
		var mm: MultiMesh = (g as MultiMeshInstance3D).multimesh
		if mm.use_colors or mm.use_custom_data or mm.transform_format != MultiMesh.TRANSFORM_3D or mm.visible_instance_count >= 0:
			return false
	return _uniform(g.global_transform.basis)


static func _uniform(b: Basis) -> bool:
	var s := b.get_scale().abs()
	if s.x < 0.001 or absf(s.x - s.y) > s.x * 0.01 or absf(s.x - s.z) > s.x * 0.01 or b.determinant() <= 0.0:
		return false
	var o := b.orthonormalized()
	var bs := Basis(b.x / s.x, b.y / s.y, b.z / s.z)
	return bs.x.distance_to(o.x) < 0.01 and bs.y.distance_to(o.y) < 0.01 and bs.z.distance_to(o.z) < 0.01


static func _mesh_of(g: GeometryInstance3D) -> Mesh:
	if g is MeshInstance3D:
		return (g as MeshInstance3D).mesh
	if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		return (g as MultiMeshInstance3D).multimesh.mesh
	return null


static func _mat_of(g: GeometryInstance3D, s: int) -> Material:
	if g.material_override != null:
		return g.material_override
	if g is MeshInstance3D:
		var o := (g as MeshInstance3D).get_surface_override_material(s)
		if o != null:
			return o
	var m := _mesh_of(g)
	return m.surface_get_material(s) if m != null else null


## A material that looks the same when its mesh is baked into the merged mesh's space and
## drawn with other meshes: opaque, nothing per object.
static func _mat_ok(mat: Material) -> bool:
	if mat == null:
		return true
	if mat.next_pass != null:
		return false
	if mat is BaseMaterial3D:
		var b := mat as BaseMaterial3D
		return b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and b.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
			and (not b.uv1_triplanar or b.uv1_world_triplanar) and (not b.uv2_triplanar or b.uv2_world_triplanar) \
			and not b.use_point_size and not b.fixed_size and b.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED \
			and not b.proximity_fade_enabled and b.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and b.grow_amount == 0.0
	if mat is ShaderMaterial:
		var sh: Shader = (mat as ShaderMaterial).shader
		if sh == null:
			return false
		var code := sh.code
		if not code.contains("shader_type spatial"):
			return false
		for bad in ["void vertex", "MODEL_", "NODE_POSITION", "INSTANCE_", "instance uniform", "ALPHA", "blend_"]:
			if code.contains(bad):
				return false
		return true
	return false


## The vertex format of a surface (one merged surface never mixes formats), -1 if it can't
## be merged (not triangles, bones, custom channels).
func _fmt(m: Mesh, s: int) -> int:
	return _fmt_n(m, s)[0]


## [format, vertex count] of a surface.
func _fmt_n(m: Mesh, s: int) -> Array:
	var key := [m.get_instance_id(), s]
	if _fmt_cache.has(key):
		return _fmt_cache[key]
	var f := -1
	var nv := 0
	var prim := (m as ArrayMesh).surface_get_primitive_type(s) if m is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
	if prim == Mesh.PRIMITIVE_TRIANGLES:
		var a := m.surface_get_arrays(s)
		f = 0
		for i in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if a[i] != null and a[i].size() > 0:
				f |= 1 << i
		if a[Mesh.ARRAY_INDEX] != null and a[Mesh.ARRAY_INDEX].size() > 0:
			f |= INDEXED
		for i in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if a[i] != null and a[i].size() > 0:
				f = -1
		if a[Mesh.ARRAY_VERTEX] == null or (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 0:
			f = -1
		else:
			nv = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	_fmt_cache[key] = [f, nv]
	return _fmt_cache[key]


# ---------------------------------------------------------------- merging

## The candidates that held still since the snapshot, grouped per material, format, layers,
## visibility range and chunk. A group of one gains nothing; a node goes in only if all of
## its surfaces (all its instances) do.
func _plan() -> void:
	var by_node := {}     # id -> Array of [key, member]
	var base_verts := {}  # key without the chunk -> vertices
	var keys := {}        # key -> {"mat", "metas", "n"}
	for id in _snap:
		var e: Array = _snap[id]
		var g: GeometryInstance3D = e[0]
		if not is_instance_valid(g) or not g.is_inside_tree() or not _node_ok(g) or not _rel(g).is_equal_approx(e[1]):
			continue
		var m := _mesh_of(g)
		var xs: Array = [null]
		if g is MultiMeshInstance3D:
			var mm: MultiMesh = (g as MultiMeshInstance3D).multimesh
			xs = []
			for i in mm.instance_count:
				xs.append(mm.get_instance_transform(i))
		var rel: Transform3D = e[1]
		var metas := [g.has_meta("detail_range"), g.has_meta("web_merged"), g.has_meta("web_decor") or g.get_parent().name == "Props"]
		var verts := 0
		var mine: Array = []
		var ok := true
		for s in m.get_surface_count():
			var mat := _mat_of(g, s)
			var fn := _fmt_n(m, s)
			var f: int = fn[0]
			verts = fn[1]
			if f < 0 or not _mat_ok(mat):
				ok = false
				break
			for x in xs:
				var p: Vector3 = (rel * (x as Transform3D)).origin if x != null else rel.origin
				var base := [mat.get_instance_id() if mat != null else 0, f, g.layers, g.cast_shadow, g.visibility_range_end, g.visibility_range_end_margin, metas]
				base_verts[base] = int(base_verts.get(base, 0)) + verts
				mine.append([base, Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK)), [g, s, x], mat])
		if not ok:
			continue
		by_node[id] = mine
	_snap.clear()
	# chunked only where it's a lot of vertices (small pieces: one mesh for the map, culling them
	# costs more than drawing them)
	for id in by_node:
		var mine: Array = by_node[id]
		for i in mine.size():
			var km: Array = mine[i]
			var key: Array = km[0].duplicate()
			# (a fade distance is measured from the merged mesh's centre: those stay in chunks)
			var whole: bool = int(base_verts[km[0]]) <= SMALL_VERTS and float(key[4]) <= 0.0 and not key[6][2]
			key.append(Vector2i(-999, -999) if whole else km[1])
			mine[i] = [key, km[2]]
			if not keys.has(key):
				keys[key] = {"mat": km[3], "metas": key[6], "nodes": {}}
			keys[key]["nodes"][id] = true
	# drop groups of one node, and the nodes that had a surface in one, until nothing changes
	var changed := true
	while changed:
		changed = false
		for key in keys.keys():
			var nodes: Dictionary = keys[key]["nodes"]
			if nodes.size() >= 2:
				continue
			for id in nodes.keys():
				if by_node.has(id):
					for km in by_node[id]:
						if keys.has(km[0]):
							keys[km[0]]["nodes"].erase(id)
					by_node.erase(id)
			keys.erase(key)
			changed = true
	for id in by_node:
		var mine: Array = by_node[id]
		var g: GeometryInstance3D = mine[0][1][0]
		var ks := {}
		for km in mine:
			var key: Array = km[0]
			if not _groups.has(key):
				_groups[key] = {"mat": keys[key]["mat"], "metas": keys[key]["metas"], "members": [], "mi": null}
				_todo.append(key)
			_groups[key]["members"].append(km[1])
			ks[key] = true
		_of[id] = {"node": g, "keys": ks.keys(), "xf": _rel(g), "mesh": _mesh_of(g), "mat": g.material_override, "layers": g.layers}
	merged_nodes = _of.size()
	if _todo.is_empty():
		_live = true


func _build_group(key) -> void:
	var grp: Dictionary = _groups.get(key, {})
	if grp.is_empty():
		return
	var members: Array = grp["members"]
	var mi: MeshInstance3D = grp["mi"]
	var nodes := {}
	for mem in members:
		nodes[(mem[0] as Object).get_instance_id()] = true
	if nodes.size() < 2:
		# one node left: it draws on its own again (all of its surfaces)
		_groups.erase(key)
		if mi != null:
			mi.queue_free()
			merged_draws -= 1
		for id in nodes:
			_drop(id)
		return
	var st := SurfaceTool.new()
	for mem in members:
		var g: GeometryInstance3D = mem[0]
		var xf := _rel(g)
		if mem[2] != null:
			xf = xf * (mem[2] as Transform3D)
		st.append_from(_mesh_of(g), mem[1], xf)
	var am := st.commit()
	if grp["mat"] != null:
		am.surface_set_material(0, grp["mat"])
	if mi == null:
		mi = MeshInstance3D.new()
		var g0: GeometryInstance3D = members[0][0]
		mi.layers = g0.layers
		mi.cast_shadow = g0.cast_shadow
		mi.visibility_range_end = g0.visibility_range_end
		mi.visibility_range_end_margin = g0.visibility_range_end_margin
		var metas: Array = grp["metas"]
		if metas[0]:
			mi.set_meta("detail_range", true)
		if metas[1]:
			mi.set_meta("web_merged", true)
		if metas[2]:
			mi.set_meta("web_decor", true)     # (Heist3D._web_decor_range fades it like the props in it)
		mi.visible = _live
		add_child(mi)
		grp["mi"] = mi
		merged_draws += 1
	mi.mesh = am


## The first merge is built: the merged meshes draw, the originals stop (their nodes stay).
func _go_live() -> void:
	_live = true
	for grp in _groups.values():
		if grp["mi"] != null:
			(grp["mi"] as Node3D).visible = true
	for id in _of.keys():
		var e: Dictionary = _of[id]
		var g: GeometryInstance3D = e["node"]
		if not is_instance_valid(g) or not g.is_inside_tree() or not _rel(g).is_equal_approx(e["xf"]) or not g.is_visible_in_tree():
			_drop(id)
			continue
		g.set_script(WATCH)
		g.set("merger", self)     # (a VisualInstance3D gets transform notifications already)
		var m: Mesh = e["mesh"]
		if not m.changed.is_connected(_mesh_changed):
			m.changed.connect(_mesh_changed.bind(m))
		e["hidden"] = true
		RenderingServer.instance_set_visible(g.get_instance(), false)
	_flush()


# ---------------------------------------------------------------- watching

func _unwatch(e: Dictionary) -> void:
	var g: GeometryInstance3D = e["node"]
	if is_instance_valid(g) and g.get_script() == WATCH:
		g.set("merger", null)


## A merged mesh resource was edited: every original using it draws on its own again.
func _mesh_changed(m: Mesh) -> void:
	if _closing:
		return
	for id in _of.keys():
		if _of.has(id) and _of[id]["mesh"] == m:
			_drop(id)
	_flush()


## A merged original moved, showed / hid, left the tree or its mesh changed (static_watch.gd).
func piece_changed(g: Node, moved: bool) -> void:
	if _closing:
		return
	var id := g.get_instance_id()
	if not _of.has(id):
		return
	if moved and g.is_inside_tree() and _rel(g).is_equal_approx(_of[id]["xf"]):
		return     # (set to where it was)
	_drop(id)
	_flush()


## Takes a node out of all its merged meshes (they rebuild in _flush) and lets it draw again.
func _drop(id: int) -> void:
	var e: Dictionary = _of.get(id, {})
	if e.is_empty():
		return
	_of.erase(id)
	_unwatch(e)
	var g: GeometryInstance3D = e["node"]
	for key in e["keys"]:
		var grp: Dictionary = _groups.get(key, {})
		if grp.is_empty():
			continue
		grp["members"] = (grp["members"] as Array).filter(func(mem): return mem[0] != g)
		_dirty[key] = true
		_todo.erase(key)
		if not _live:
			_todo.append(key)
			_dirty.erase(key)
	if e.get("hidden", false) and is_instance_valid(g) and g.is_inside_tree():
		RenderingServer.instance_set_visible(g.get_instance(), g.is_visible_in_tree())


## Rebuilds the merged meshes that lost a member, now (before this frame is drawn: a moved
## original must not show twice).
func _flush() -> void:
	if _flushing:
		return
	_flushing = true
	while not _dirty.is_empty():
		var key = _dirty.keys()[0]
		_dirty.erase(key)
		_build_group(key)
	_flushing = false


## Material, layer and transparency changes send no notification: a few originals a frame
## are compared with what they were when merged.
var _ids: Array = []      # _of's keys, kept between frames (a new array of ~100 a frame cost more than the checks)


func _check_some() -> void:
	if _of.is_empty():
		return
	if _ids.size() != _of.size():     # (only ever shrinks once live: a drop)
		_ids = _of.keys()
	var ids := _ids
	var n := ids.size()
	for i in mini(CHECK_PER_FRAME, n):
		_check_i = (_check_i + 1) % n
		var id: int = ids[_check_i]
		var e: Dictionary = _of.get(id, {})
		if e.is_empty():
			continue
		var g: GeometryInstance3D = e["node"]
		if not is_instance_valid(g):
			_of.erase(id)
			continue
		if _mesh_of(g) != e["mesh"] or g.material_override != e["mat"] or g.layers != e["layers"] or g.transparency > 0.0:
			_drop(id)
	_flush()


## (?stats) Why the geometry still drawn on its own isn't merged: surfaces by reason (and an
## example name), for the [stats] merge line. Walks the whole heist once; measurement only.
func report() -> String:
	var why := {}
	var ex := {}
	var stack: Array = [[_root, "", ""]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var tag: String = it[1]
		var bld: String = it[2]
		if n == self:
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n.get_parent() == _root:
			bld = str(n.get_meta("b", n.name))
		if tag == "" and n != _root:
			if n.has_meta("no_merge"):
				tag = "no_merge " + String(n.name).rstrip("0123456789@").left(12)
			elif n.get_script() != null and n.get_script() != WATCH:
				tag = "script " + (n.get_script() as Script).resource_path.get_file()
		for c in n.get_children():
			stack.append([c, tag, bld])
		if not n is GeometryInstance3D:
			continue
		var g := n as GeometryInstance3D
		if g.layers == 0:
			continue
		if _of.has(g.get_instance_id()):
			continue     # merged
		var k := tag
		var surf := 1
		var m := _mesh_of(g)
		if m != null:
			surf = m.get_surface_count()
		if k == "":
			if g is Label3D:
				k = "label3d"
			elif g is MultiMeshInstance3D and not (g.get_parent() != null and g.get_parent().has_meta("prop_batch")):
				k = "multimesh"
			elif g is MeshInstance3D and (g as MeshInstance3D).mesh is ImmediateMesh:
				k = "immediate"
			elif g.transparency > 0.0 or g.material_overlay != null:
				k = "transparency/overlay"
			elif g is MeshInstance3D or g is MultiMeshInstance3D:
				k = "moved/alone"
				if m != null:
					for s in m.get_surface_count():
						var mat := _mat_of(g, s)
						if not _mat_ok(mat):
							k = "material " + (("shader " + (mat as ShaderMaterial).shader.resource_path.get_file()) if mat is ShaderMaterial
								else ("transparent" if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != 0 else mat.get_class()))
							break
						if _fmt(m, s) < 0:
							k = "format"
							break
				if k == "moved/alone" and not _uniform(g.global_transform.basis):
					k = "scale"
			else:
				k = g.get_class()
		if k == "moved/alone":
			k = "alone" if not _snapped.has(g.get_instance_id()) else "single/moved"
		k += " [" + bld + "]"
		why[k] = int(why.get(k, 0)) + surf
		if not ex.has(k):
			ex[k] = String(g.name).left(18) + "<" + String(g.get_parent().name).left(14) + ">"
	var keys := why.keys()
	keys.sort_custom(func(a, b): return why[a] > why[b])
	var out := PackedStringArray()
	for k in keys:
		out.append("%s %d (%s)" % [k, why[k], ex[k]])
	return ", ".join(out)
