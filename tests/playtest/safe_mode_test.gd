extends SceneTree
## Crash-safe launch logic (Gfx.boot), on scratch files. Run:
## godot --headless --path . --script res://tests/playtest/safe_mode_test.gd


func _initialize() -> void:
	Gfx.OVERRIDE_PATH = "user://test_engine_override.cfg"
	Gfx.LAUNCH_PATH = "user://test_launch_state.cfg"
	Gfx.allow_restart = false
	var fails := 0
	for p in [Gfx.OVERRIDE_PATH, Gfx.LAUNCH_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	# 1. a clean first launch: no safe mode
	Gfx._booted = false
	Gfx.boot(self)
	fails += _ok("clean launch: no safe mode", not Gfx.safe_mode_active() and Gfx.renderer_choice() == "auto")
	Gfx.mark_clean_exit()
	# 2. clean exit, launch again: still fine
	Gfx._booted = false
	Gfx.boot(self)
	fails += _ok("after a clean exit: no safe mode", not Gfx.safe_mode_active())
	# 3. that session crashed early (never marked stable): safe mode + OpenGL next launch
	Gfx._booted = false
	Gfx.boot(self)
	fails += _ok("early crash -> safe mode, Compatibility renderer", Gfx.safe_mode_active() and Gfx.renderer_choice() == "opengl",
		Gfx.safe_mode_reason())
	var cf := ConfigFile.new()
	cf.load(Gfx.OVERRIDE_PATH)
	fails += _ok("override file sets rendering_method", cf.get_value("rendering", "renderer/rendering_method", "") == "gl_compatibility")
	# 4. the player turns it off
	Gfx.clear_safe_mode()
	fails += _ok("clear_safe_mode: back to auto", not Gfx.safe_mode_active() and Gfx.renderer_choice() == "auto"
		and not FileAccess.file_exists(Gfx.OVERRIDE_PATH))
	# 5. a late crash once is tolerated, twice in a row is not
	Gfx._mark_stable()
	Gfx._booted = false
	Gfx.boot(self)
	fails += _ok("one late crash: no safe mode yet", not Gfx.safe_mode_active())
	Gfx._mark_stable()
	var st := ConfigFile.new()
	st.load(Gfx.LAUNCH_PATH)
	st.set_value("launch", "crashes", 1)
	st.save(Gfx.LAUNCH_PATH)
	Gfx._booted = false
	Gfx.boot(self)
	fails += _ok("second crash in a row: safe mode", Gfx.safe_mode_active())
	Gfx.clear_safe_mode()
	fails += _ok("set_renderer d3d12 / vulkan round trip",
		_rt("d3d12") and _rt("vulkan") and _rt("opengl") and _rt("auto"))
	for p in [Gfx.OVERRIDE_PATH, Gfx.LAUNCH_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("SAFE MODE TESTS: %s" % ("ALL PASSED" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)


func _rt(r: String) -> bool:
	Gfx.set_renderer(r)
	return Gfx.renderer_choice() == r


func _ok(name: String, cond: bool, info := "") -> int:
	print("%s  %s  %s" % ["PASS" if cond else "FAIL", name, info])
	return 0 if cond else 1
