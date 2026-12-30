extends SceneTree
## Builds every prop in the library (scripts/props/) and checks each is a sane mesh:
## surfaces, no degenerate output, triangle budget. Headless:
##   godot --headless --path . -s res://tests/props_test.gd -- --no-save

const WALL := ["plant", "painting", "museum_painting", "sign_plate", "bench", "water", "crate", "barrel", "lockers",
	"vending", "pedestal", "exhibit", "gold", "sconce", "filing", "atm", "extinguisher", "clock", "slot", "pallet",
	"cylinders", "toolboard", "radiator", "cabinet"]


func _initialize() -> void:
	var fails := 0
	var total := 0
	for k in WALL:
		for v in 3:
			var p: Dictionary = PropLib.get_prop(k, v)
			fails += _check("%s/%d" % [k, v], p, 9000)
			total += int(p.get("tris", 0))
	for th in ["bank", "museum", "casino", "docks"]:
		for kind in ["column", "plinth", "cubicle", "slots", "counter", "rack", "containers"]:
			for n in [1, 2, 4]:
				fails += _check("%s/%s/%d" % [th, kind, n], PropLib.furniture(kind, th, n), 60000)
		for v in 4:
			fails += _check("%s/plinth/v%d" % [th, v], PropLib.furniture("plinth", th, 1, v), 60000)
		fails += _check("lamp/" + th, PropLib.ceiling_lamp(th, Color(1, 0.9, 0.8)), 4000)
	for th in ["bank", "museum", "casino", "docks"]:
		for v in 4:
			var fa := FloorArt.piece(th, v)
			fails += _check("floor/%s/%d" % [th, v], fa, 1200)
			if (fa["main"] as ArrayMesh).get_aabb().end.y > FloorArt.TOP + 0.001:
				print("FAIL floor/%s/%d: not flat" % [th, v])
				fails += 1
	fails += _check("vent", PropLib.ceiling_vent(), 4000)
	for k in PropParts.KINDS:
		if PropParts.has(k):
			fails += _check("part/" + k, PropParts.get_part(k), 30000)
	print("props: %d wall-prop tris over %d variants; %s" % [total, WALL.size() * 3, "OK" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails > 0 else 0)


func _check(name: String, p: Dictionary, budget: int) -> int:
	if p.is_empty() or (p.get("main") == null and p.get("detail") == null):
		print("FAIL %s: empty" % name)
		return 1
	var tris := int(p.get("tris", 0))
	if tris <= 0 or tris > budget:
		print("FAIL %s: %d tris (budget %d)" % [name, tris, budget])
		return 1
	for key in ["main", "detail"]:
		var m: ArrayMesh = p.get(key)
		if m == null:
			continue
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
				if not v.is_finite() or v.length() > 30.0:
					print("FAIL %s: bad vertex %s" % [name, v])
					return 1
	return 0
