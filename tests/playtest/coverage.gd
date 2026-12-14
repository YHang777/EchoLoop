extends SceneTree
## Prints each heist's map with how often (0-9 tenths of the time) a guard or camera sees each cell.
## Run: godot --headless --path . --script res://tests/playtest/coverage.gd -- <level> <crew>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var li := int(args[0]) if args.size() > 0 else 0
	var crew := int(args[1]) if args.size() > 1 else 2
	var lv := Level.new()
	lv.crew_size = crew
	lv.load_level(Levels.all()[li])
	var counts := {}
	var n := 600
	for t in n:
		lv.tick = t
		lv._update_world([])
		for y in lv.h:
			for x in lv.w:
				var c := Vector2i(x, y)
				if lv.tile_at(c) != Level.FLOOR:
					continue
				var p := Level.center(c)
				for g in lv.guards:
					if lv._sees(g["pos"], (g["dir"] as Vector2).angle(), g["fov"], g["range"], p):
						counts[c] = counts.get(c, 0) + 1
						break
				for cm in lv.cams:
					if cm["on"] and lv._sees(cm["pos"], cm["angle"], cm["fov"], cm["range"], p):
						counts[c] = counts.get(c, 0) + 1
						break
	var rows: Array = Levels.all()[li]["map"]
	var hdr := "   "
	for x in lv.w:
		hdr += str(x % 10)
	print(hdr)
	for y in lv.h:
		var s := "%2d " % y
		for x in lv.w:
			var c := Vector2i(x, y)
			if counts.has(c):
				s += str(mini(9, int(10.0 * counts[c] / n)))
			else:
				s += String(rows[y])[x] if x < String(rows[y]).length() else "#"
		print(s)
	lv.free()
	quit()
