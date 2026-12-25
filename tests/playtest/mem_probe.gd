extends SceneTree
## Phone memory probe (docs/WEB_DEMO.md): the game's own CPU-side memory (Godot's static
## allocations, what the browser's WebAssembly heap holds) at the title, in the first heist and
## after a few loops, with the touch mode on like a phone. Never writes the save.
##   godot --path . --rendering-driver opengl3 --audio-driver Dummy --script res://tests/playtest/mem_probe.gd -- --no-save --touch --web-dpr=2
## (opengl3: the browser's renderer. A debug / editor build: release templates don't count memory.)

var game


func _initialize() -> void:
	_mb("boot")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run.call_deferred()


func _mb(tag: String) -> void:
	print("MEM %-14s static %6.1f MB  peak %6.1f MB  textures %6.1f  buffers %6.1f  objects %d  resources %d" % [tag,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _wait(120)
	_mb("title")
	game.set_players(1)
	game.load_level(0)
	game._show_briefing()
	await _wait(60)
	_mb("briefing")
	game.start_turn() if game.has_method("start_turn") else null
	await _wait(240)
	_mb("heist")
	game.load_level(1)
	game._show_briefing()
	await _wait(120)
	_mb("level 2")
	print("MEM DONE")
	quit()
