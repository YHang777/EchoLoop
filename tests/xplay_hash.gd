extends SceneTree
## Desktop half of the cross-play check (docs/WEB_ONLINE.md): runs the same scenarios as the
## browser's ?selftest=hash (scripts/web_selftest.gd) and writes the digest lines to a file;
## tools/web/xplay_check.mjs runs the browser half and compares them line by line.
##   godot --headless --path . -s res://tests/xplay_hash.gd -- --no-save [out=build/xplay_desktop.txt]

var game


func _initialize() -> void:
	DemoMode.forced = 1                 # the browser build is the demo (gating only; the sim is the same)
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = false               # start like the browser does (the self-test switches it on, as there)
	root.add_child(game)
	_go.call_deferred()


func _go() -> void:
	var out := "res://build/xplay_desktop.txt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
	var st: Node = load("res://scripts/web_selftest.gd").new()
	st.game = game
	st.params = {"selftest": "hash"}
	root.add_child(st)
	while not st.lines.size() or not String(st.lines[st.lines.size() - 1]).begins_with("SELFTEST"):
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out).get_base_dir())
	var f := FileAccess.open(out, FileAccess.WRITE)
	for l in st.lines:
		f.store_line(l)
	f.close()
	print("wrote %d lines to %s" % [st.lines.size(), out])
	quit(0)
