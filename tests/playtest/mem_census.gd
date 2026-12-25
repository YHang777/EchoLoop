extends SceneTree
## Phone memory census: loads every resource under res://assets and res://scripts one at a
## time and prints what each one adds to Godot's CPU-side memory (the browser's WebAssembly
## heap), the biggest first, with totals per kind. Read-only; the save is never touched.
##   godot --path . --rendering-driver opengl3 --audio-driver Dummy --script res://tests/playtest/mem_census.gd

var rows: Array = []
var kinds := {}
var keep: Array = []


func _initialize() -> void:
	_walk("res://assets")
	_walk("res://scripts")
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for i in mini(40, rows.size()):
		print("CENSUS %7.2f MB  %s" % [rows[i][0] / 1048576.0, rows[i][1]])
	for k in kinds:
		print("CENSUS-KIND %-6s %7.2f MB  (%d files)" % [k, kinds[k][0] / 1048576.0, kinds[k][1]])
	print("CENSUS DONE")
	quit()


func _walk(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		_walk(dir + "/" + sub)
	for f in d.get_files():
		var ext := f.get_extension().to_lower()
		if not ext in ["ogg", "wav", "png", "jpg", "glb", "gltf", "tscn", "tres", "res", "ttf", "otf", "gd"]:
			continue
		var p := dir + "/" + f
		var m0 := OS.get_static_memory_usage()
		var r = load(p)
		if r == null:
			continue
		keep.append(r)
		var dm := OS.get_static_memory_usage() - m0
		rows.append([dm, p])
		var e: Array = kinds.get(ext, [0, 0])
		kinds[ext] = [e[0] + dm, e[1] + 1]
