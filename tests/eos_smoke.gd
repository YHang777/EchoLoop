extends "res://tests/net_test.gd"
## Room-code smoke test over Epic Online Services: the same 2-player lockstep run as
## net_test.gd (offline record, then replay online, hashes must match), but the session is
## found by a room code and runs over EOS P2P instead of ENet to 127.0.0.1.
## Needs eos_credentials.cfg (docs/EOS_PLAN.md); without it, it prints SKIP and passes.
##   powershell -ExecutionPolicy Bypass -File tests\eos_smoke.ps1
## or by hand, two copies on one PC (or on two PCs: copy the code file across):
##   godot --headless --path . --script res://tests/eos_smoke.gd -- host --no-save
##   godot --headless --path . --script res://tests/eos_smoke.gd -- join --no-save
## The host writes its room code to %TEMP%/echoloop_eos_code.txt; the joiner reads it.
## Two copies on one PC share the EOS device id (= the same player), so there each copy signs
## in through the EOS SDK's Dev Auth Tool instead: add "--eos-devauth=localhost:4545/Player1"
## (host) and ".../Player2" (joiner). On two PCs no extra argument is needed.

var _tr: Node


static func code_file() -> String:
	return OS.get_environment("TEMP").path_join("echoloop_eos_code.txt")


func _initialize() -> void:
	if not RoomCode.available():
		print("SKIP eos_smoke: ", RoomCode.unavailable_reason())
		print("PASS (skipped)")
		quit(0)
		return
	super._initialize()


func _connect() -> String:
	_tr = load("res://scripts/eos_transport.gd").new()
	root.add_child(_tr)
	_tr.status.connect(func(s: String) -> void: print("  [%s] %s" % [role, s]))
	game.net.leave()
	if role == "host":
		var r: Dictionary = await _tr.host_room("Smoke host")
		if r["err"] != "":
			return r["err"]
		var f := FileAccess.open(code_file(), FileAccess.WRITE)
		f.store_string(r["code"])
		f.close()
		print("  [host] room code ", RoomCode.pretty(r["code"]))
		return game.net.host_with(r["peer"], "eos", _tr.close_room)
	var t0 := Time.get_ticks_msec()
	var code := ""
	while Time.get_ticks_msec() - t0 < 90000:
		if FileAccess.file_exists(code_file()):
			code = RoomCode.normalize(FileAccess.get_file_as_string(code_file()))
			if RoomCode.is_valid(code):
				break
		await process_frame
	if code == "":
		return "no room code from the host in 90 s"
	var r: Dictionary = {}
	for attempt in 5:             # a new lobby can take a moment to show up in searches
		r = await _tr.join_room(code, "Smoke join")
		if r["err"] == "" or not String(r["err"]).contains("not found"):
			break
		await create_timer(2.0).timeout
	if r["err"] != "":
		return r["err"]
	return game.net.join_with(r["peer"], "eos", _tr.close_room)
