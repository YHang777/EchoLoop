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


## The scene about to be drawn ("title", "hideout", "heist", "intro"): the page's shader prelink
## (packaging/web/shell.html, window.echoPrelink) links that part of its list first, and the
## shader-list capture (tools/web/glprog.mjs) files each program under it.
static func scene(name: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__echoScene = %s; window.echoPrelink && window.echoPrelink.want(window.__echoScene)" % JSON.stringify(name), true)


## Programs of `group` (and the groups before it) the page is still linking ahead (0: done, or no prelink).
static func prelink_left(group: String) -> int:
	if not OS.has_feature("web"):
		return 0
	var n = JavaScriptBridge.eval("window.echoPrelink ? window.echoPrelink.left(%s) : 0" % JSON.stringify(group), true)
	return int(n) if n != null else 0


## True when the page linked the list ahead and the game's links are hitting it (cheap links:
## the shader warm-up may hand back more new materials a frame).
static func prelinked() -> bool:
	if not OS.has_feature("web"):
		return false
	var v = JavaScriptBridge.eval("window.echoPrelink ? (window.echoPrelink.hit > 0 && (window.echoPrelink.off === '' || window.echoPrelink.off === 'finished')) : false", true)
	return v == true


## The page's prelink numbers, for the [stats] lines.
static func prelink_stats() -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("window.echoPrelink ? window.echoPrelink.stats() : ''", true)
	return str(v) if v != null else ""
