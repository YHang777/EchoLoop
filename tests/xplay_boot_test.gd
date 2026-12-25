extends SceneTree
## Cross-play guard (docs/WEB_ONLINE.md "Cross-play"): the hash self-test must give the same
## lines however the game started. The desktop loads the title's map in game._ready with
## test_mode off; the browser loads it two frames later (game._web_first_level), after the
## self-test has switched test_mode on. Any state that leaks from start-up into the sim
## (it did: prog.synced_kit, hashed by Gear.hash_state) makes every browser line differ from
## the desktop's although both simulate the same. This plays a few scenarios both ways in one
## process and compares; tools/web/xplay_check.mjs is still the real desktop <-> wasm check.
##   godot --headless --path . -s res://tests/xplay_boot_test.gd -- --no-save

const ONLY := "H1 crew 2,job tier 1 crew 4,demo casing crew 1"


func _initialize() -> void:
	DemoMode.forced = 1                 # as tests/xplay_hash.gd: the browser build is the demo
	_go.call_deferred()


func _run(desktop_boot: bool) -> PackedStringArray:
	var game = load("res://scenes/main.tscn").instantiate()
	# desktop: title map built in _ready with test_mode off; web-like: built in test mode
	game.test_mode = not desktop_boot
	root.add_child(game)
	await process_frame
	await process_frame
	var st: Node = load("res://scripts/web_selftest.gd").new()
	st.game = game
	st.params = {"selftest": "hash", "only": ONLY}
	root.add_child(st)
	while not st.lines.size() or not String(st.lines[st.lines.size() - 1]).begins_with("SELFTEST"):
		await process_frame
	var out: PackedStringArray = []
	for l in st.lines:
		if String(l).begins_with("XP|"):
			out.append(l)
	st.queue_free()
	game.queue_free()
	await process_frame
	await process_frame
	return out


func _go() -> void:
	var a: PackedStringArray = await _run(true)
	var b: PackedStringArray = await _run(false)
	var ok := a.size() > 3 and a.size() == b.size()
	var first := -1
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			first = i
			ok = false
			break
	if ok:
		print("XPLAY BOOT OK: %d lines identical (desktop-style and browser-style start-up)" % a.size())
	else:
		print("XPLAY BOOT FAIL: %d vs %d lines, first difference at %d" % [a.size(), b.size(), first])
		if first >= 0:
			print("  desktop boot: ", a[first])
			print("  web-like boot:", b[first])
	quit(0 if ok else 1)
