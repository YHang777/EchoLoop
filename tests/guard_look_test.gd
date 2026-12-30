extends SceneTree
## Guards' figures (docs/ART_BIBLE.md section 8): merging a figure's parts keeps its shape and
## saves draws, the walk follows the ground covered (no marching on the spot, planted feet
## stay planted), and fitted clothes sit outside the body they are cut from.
## Run: godot --headless --path . --script res://tests/guard_look_test.gd

const KINDS := ["guard", "sleepy", "hound", "pup", "chief", "drone", "watcher", "cat"]
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(what: String, good: bool) -> void:
	print("  %s  %s" % ["ok  " if good else "FAIL", what])
	fails += 0 if good else 1


func _make(k: String) -> Dictionary:
	return GuardModels.make(k) if GuardModels.has_model(k) else Cute.watchman()


func _shape(c: Dictionary) -> Array:
	var box := AABB()
	var n := 0
	for m: MeshInstance3D in c["root"].find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (m.global_transform) * m.mesh.get_aabb()
		box = b if n == 0 else box.merge(b)
		n += 1
	return [box, n]


func _animate(c: Dictionary, k: String, dt: float, t: float) -> void:
	if GuardModels.has_model(k):
		GuardModels.animate(c, {}, dt, t, 0.0, false, true)
	else:
		Cute.animate_guard(c, dt, t, false, 0.0)


func _run() -> void:
	for k: String in KINDS:
		var c := _make(k)
		root.add_child(c["root"])
		var a := _shape(c)
		GuardModels.bake(c, k)
		var b := _shape(c)
		# (a rotated part's box is looser than the merged mesh's, so only growth is an error)
		_ok("%s: merged %d parts into %d draws, same size" % [k, a[1], b[1]], b[1] < a[1]
			and (a[0] as AABB).grow(0.01).encloses(b[0]) and (b[0] as AABB).size.y > (a[0] as AABB).size.y * 0.8)
		var again := _make(k)
		root.add_child(again["root"])
		GuardModels.bake(again, k)
		_ok("%s: a second one is the same (cached)" % k, _shape(again)[1] == b[1] and (_shape(again)[0] as AABB).is_equal_approx(b[0]))
		again["root"].free()
		if k == "drone":
			c["root"].free()
			continue
		# standing: the feet don't move
		var dt := 1.0 / 60.0
		var t := 0.0
		for i in 60:
			t += dt
			_animate(c, k, dt, t)
		var f: Node3D = c["feet"][0]
		var still := f.position
		var moved := 0.0
		for i in 60:
			t += dt
			_animate(c, k, dt, t)
			moved = maxf(moved, f.position.distance_to(still))
		_ok("%s: stands still when it isn't going anywhere" % k, moved < 0.001)
		# walking: both feet are never in the air, and it does step
		var hi := 0.0
		var both := false
		for i in 120:
			t += dt
			c["root"].position.z -= 1.5 * dt
			_animate(c, k, dt, t)
			var y0: float = c["feet"][0].position.y - still.y
			var y1: float = c["feet"][1].position.y - still.y
			hi = maxf(hi, maxf(y0, y1))
			both = both or (y0 > 0.012 and y1 > 0.012)
		_ok("%s: walks with one foot down (lift %.3f)" % [k, hi], hi > 0.02 and not both)
		c["root"].free()
	# clothes: every vertex past the hem lies outside the body
	var rad := Vector3(0.7, 0.6, 0.5)
	for m: ArrayMesh in [GuardModels.zone(rad, -0.5, 0.5, 0.03), GuardModels.patch(rad, Vector3(0, 0.2, -1), 0.5, 0.5, 0.03)]:
		var out := 0
		var vs: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var faces_out := 0
		for i in vs.size():
			out += int((vs[i] / rad).length() > 1.0)
			faces_out += int(ns[i].dot(vs[i]) > 0.0)
		_ok("fitted cloth sits proud of the body and faces out (%d / %d, %d)" % [out, vs.size(), faces_out],
			out > vs.size() * 0.6 and faces_out > vs.size() * 0.9)
	print("guard_look_test: %s" % ("PASSED" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
