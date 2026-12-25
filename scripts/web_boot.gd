class_name WebBoot
## Browser demo start-up reporting (packaging/web/shell.html). The page keeps its loading screen up
## until the game says its first frame is drawn, and logs how long each start-up step took
## (`[boot] step 1234 ms` in the browser console), so slow steps are easy to find.
## Does nothing outside the web build.

static var _t0 := -1
static var _last := 0


## Marks a start-up step: logs the time since the previous one and tells the page.
static func step(name: String) -> void:
	if not OS.has_feature("web"):
		if "--boot-mem" in OS.get_cmdline_user_args():     # (a desktop memory probe: tests/playtest/mem_probe.gd)
			print("[boot] %s static %.1f MB  textures %.1f MB" % [name, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])
		return
	var now := Time.get_ticks_msec()
	if _t0 < 0:
		_t0 = now
		_last = now
	# the WebAssembly heap so far, where the page exposes it (tools/web/phone_check.mjs)
	var heap = JavaScriptBridge.eval("window.__wasmMem ? window.__wasmMem.buffer.byteLength : 0", true)
	var mb := (" heap %d MB" % roundi(float(heap) / 1048576.0)) if heap != null and float(heap) > 0.0 else ""
	print("[boot] %s +%d ms (total %d ms)%s" % [name, now - _last, now - _t0, mb])
	_last = now
	JavaScriptBridge.eval("window.echoBoot && window.echoBoot(%s)" % JSON.stringify(name), true)
