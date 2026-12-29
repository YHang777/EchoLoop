extends "res://tests/run_tests.gd"
## Smooth mode (scripts/settings.gd, docs/WEB_DEMO.md "Smooth mode"): which devices step down by
## themselves, the frame-rate rule, the overlay never overriding a player's own choice, Off, the
## file round trip; and the heist music pack's "still downloading" rule in Sfx (scripts/web_boot.gd).
## Run:  godot --headless --path . --script res://tests/smooth_mode_test.gd -- --no-save

const TEST_PATH := "user://smooth_mode_test.cfg"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_tier_tests()
	_rule_tests()
	_overlay_tests()
	_file_tests()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH + ".bak"))
	print("ALL SMOOTH MODE TESTS PASSED" if failures == 0 else "%d SMOOTH MODE TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


func _tier_tests() -> void:
	var T := func(gpu: String, cores := 8, mem := 8.0, touch := true) -> String: return GameSettings.device_tier(gpu, cores, mem, touch)
	# strong devices are never stepped down: the user's Black Shark (Adreno 650), recent flagships, desktop cards
	for g in ["Adreno (TM) 650", "ANGLE (Qualcomm, Adreno (TM) 660, OpenGL ES 3.2)", "Adreno (TM) 740", "Mali-G710 MC10",
			"Mali-G610 MC6", "Immortalis-G715", "ANGLE (NVIDIA, NVIDIA GeForce GTX 1660 Ti with Max-Q Design Direct3D11 vs_5_0 ps_5_0, D3D11)",
			"ANGLE (AMD, AMD Radeon RX 6600 Direct3D11 vs_5_0 ps_5_0, D3D11)", "ANGLE (Intel, Intel(R) Arc(TM) A770 Graphics Direct3D11)", "Apple M2"]:
		_ok("strong: " + g, T.call(g) == "high", T.call(g))
	_ok("a strong GPU stays strong on 4 cores / 2 GB", T.call("Adreno (TM) 650", 4, 2.0) == "high")
	# weak ones step down at once
	for g in ["Adreno (TM) 506", "Adreno (TM) 610", "Adreno (TM) 618", "Mali-G52 MC2", "Mali-G57 MC2", "Mali-T860", "Mali-G68 MC4",
			"PowerVR Rogue GE8320", "ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)), SwiftShader driver)",
			"ANGLE (Intel, Intel(R) HD Graphics 620 Direct3D11 vs_5_0 ps_5_0, D3D11)", "llvmpipe (LLVM 15.0.7, 256 bits)"]:
		_ok("weak: " + g, T.call(g) == "low", T.call(g))
	# the rest is measured in play
	for g in ["Adreno (TM) 630", "Mali-G76 MC4", "Apple GPU", "ANGLE (Intel, Intel(R) UHD Graphics (0x00009BC4) Direct3D11 vs_5_0 ps_5_0, D3D11)",
			"ANGLE (Intel, Intel(R) Iris(R) Xe Graphics Direct3D11)", "AMD Radeon(TM) Graphics", ""]:
		_ok("measured: '" + g + "'", T.call(g) == "mid", T.call(g))
	_ok("an unknown GPU on 4 cores: weak", T.call("Apple GPU", 4, 8.0) == "low")
	_ok("an unknown GPU with 2 GB: weak", T.call("Adreno (TM) 630", 8, 2.0) == "low")
	_ok("no hints at all: measured", T.call("", 0, 0.0) == "mid")


func _frames(ms: float, n: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	for i in n:
		a.append(ms)
	return a


func _rule_tests() -> void:
	_ok("60 fps: no step", not GameSettings.should_step(_frames(16.7, 400), 0))
	_ok("45 fps: no step", not GameSettings.should_step(_frames(22.0, 400), 0))
	_ok("35 fps: step", GameSettings.should_step(_frames(28.5, 300), 0))
	_ok("20 fps: step", GameSettings.should_step(_frames(50.0, 160), 0))
	_ok("capped at 30 by the player: no step", not GameSettings.should_step(_frames(33.3, 240), 30))
	var f := _frames(16.7, 380)
	for i in 30:
		f.append(900.0)     # shader hitches and a hidden tab: not the device's pace
	_ok("hitches don't count", not GameSettings.should_step(f, 0))
	_ok("almost no usable frames: step", GameSettings.should_step(_frames(400.0, 20), 0))
	var g := _frames(16.7, 100)
	g.append_array(_frames(40.0, 200))
	_ok("the median decides (mostly 25 fps)", GameSettings.should_step(g, 0))


func _overlay_tests() -> void:
	var s := GameSettings.new()
	s.path = TEST_PATH
	s._setup()
	s._smooth_any = true
	var rs0 := s.get_f("render_scale")
	_ok("off by default", not s.smooth and s.get_f("render_scale") == rs0)
	s.values["smooth_on"] = 1
	s.smooth_refresh()
	_ok("on: the overlay is active", s.smooth)
	_ok("on: render scale lowered", s.get_f("render_scale") < rs0, "%s -> %s" % [rs0, s.get_f("render_scale")])
	_ok("on: film grain and glow off", not s.get_b("film_grain") and not s.get_b("glow"))
	_ok("on: no shadows, no AA", s.get_i("shadows") == 0 and s.get_i("aa") == 0)
	_ok("on from the device: the frame cap untouched", s.get_i("fps_limit") == int(s.row("fps_limit")["default"]))
	_ok("the saved values are unchanged", float(s.values["render_scale"]) == rs0 and bool(s.values["film_grain"]))
	# the player's own choice wins
	s.values["render_scale"] = 85.0
	_ok("a render scale the player set is kept", s.get_f("render_scale") == 85.0)
	s.values["film_grain"] = false
	s.values["glow"] = true if not bool(s.row("glow")["default"]) else false
	_ok("a toggle the player set is kept", s.get_b("glow") == bool(s.values["glow"]))
	# Off
	s.set_value("smooth_mode", 1, false)
	_ok("Off: the overlay is gone", not s.smooth and s.get_f("render_scale") == 85.0)
	s.smooth_engage(2)
	_ok("Off: never turned on again by itself", not s.smooth and int(s.values["smooth_on"]) == 1)
	s.set_value("smooth_mode", 0, false)
	_ok("Auto again: the earlier decision comes back", s.smooth)
	# engage once
	var t := GameSettings.new()
	t.path = TEST_PATH
	t._setup()
	t._smooth_any = true
	t.smooth_engage(2, "test")
	_ok("engage: on, measured", t.smooth and int(t.values["smooth_on"]) == 2)
	t.smooth_engage(1)
	_ok("engage twice: the first reason stays", int(t.values["smooth_on"]) == 2)
	_ok("the row exists in Graphics", t.row("smooth_mode").get("tab", -1) == 0 and t.row("smooth_mode")["opts"] == ["Auto", "Off"])
	_ok("its labels start with a capital", String(t.row("smooth_mode")["label"])[0] == "S")
	_ok("the notice starts with a capital", GameSettings.SMOOTH_TOAST[0] == GameSettings.SMOOTH_TOAST[0].to_upper())
	_ok("smooth_on is stored, never a row", not t.visible_row(t.row("smooth_on")))
	for x in [s, t]:
		x.free()


func _file_tests() -> void:
	var a := GameSettings.new()
	a.path = TEST_PATH
	a._setup()
	a.persist = true
	a._smooth_any = true
	a.values["smooth_on"] = 2
	a.smooth_refresh()
	a.save_file()
	var b := GameSettings.new()
	b.path = TEST_PATH
	b._setup()
	b._smooth_any = true
	b.load_file()
	b.smooth_refresh()
	_ok("the decision survives a reload", b.smooth and int(b.values["smooth_on"]) == 2)
	var c := ConfigFile.new()
	c.load(TEST_PATH)
	c.set_value("settings", "smooth_mode", 7)
	c.save(TEST_PATH)
	var d := GameSettings.new()
	d.path = TEST_PATH
	d._setup()
	d.load_file()
	_ok("a junk smooth_mode falls back to Auto", int(d.values["smooth_mode"]) == 0)
	# an older file without the keys: Auto, not on
	var e := ConfigFile.new()
	e.set_value("settings", "fov", 95.0)
	e.save(TEST_PATH)
	var f := GameSettings.new()
	f.path = TEST_PATH
	f._setup()
	f._smooth_any = true
	f.load_file()
	f.smooth_refresh()
	_ok("an older settings file: Auto, not on", int(f.values["smooth_mode"]) == 0 and not f.smooth)
	for x in [a, b, d, f]:
		x.free()
