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


## The title's shader warm-up's progress (0..1) for the page's start-up bar (shell.html "first load").
static func progress(f: float) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.echoBoot && window.echoBoot('warm', %.3f)" % clampf(f, 0.0, 1.0), true)


# ---------------------------------------------------------------- the heist music pack
# The heist themes' stems and ambience beds ship in a second pack (<exe>.music.pck, built by
# addons/echo_web_export; docs/WEB_DEMO.md "First load"), downloaded by the page after the main
# pack while the game starts. poll_music() mounts it once the page has handed it over; until then
# a heist's music files don't exist yet (Sfx doesn't remember them as missing, and joins them in
# once they arrive: Sfx.music_pack_loaded()).

static var _music := ""        # "" not asked yet, "pending", "loaded", "none" (no pack: all in the main pack)
static var _music_poll := 0


## True while the music pack is still on its way (a missing heist music file may yet appear).
static func music_pending() -> bool:
	if not OS.has_feature("web"):
		return false
	if _music == "":
		poll_music()
	return _music == "pending"


## The music pack's download (0..1), for the load curtain's caption; -1 unknown.
static func music_progress() -> float:
	if not OS.has_feature("web"):
		return -1.0
	var v = JavaScriptBridge.eval("window.echoPack && window.echoPack.total > 0 ? window.echoPack.got / window.echoPack.total : -1", true)
	return float(v) if v != null else -1.0


## Checks (at most every 250 ms) whether the page has the music pack ready, and mounts it when
## `now_ok` (copying it in and mounting it is one 0.1-0.4 s frame: game.gd asks behind the start
## screen or a load curtain, or at once when a heist is already playing without it). True on the
## call that mounted it (the caller tells Sfx).
static func poll_music(now_ok := true) -> bool:
	if not OS.has_feature("web") or _music == "loaded" or _music == "none":
		return false
	var now := Time.get_ticks_msec()
	if _music != "" and now - _music_poll < 250:
		return false
	_music_poll = now
	var st = JavaScriptBridge.eval("window.echoPack ? window.echoPack.music : 'none'", true)
	match str(st):
		"ready":
			_music = "pending"
			if not now_ok:
				return false
			var path = JavaScriptBridge.eval("(window.echoPack.give && window.echoPack.give()) || ''", true)
			var ok := path != null and str(path) != "" and ProjectSettings.load_resource_pack(str(path), false)
			_music = "loaded" if ok else "none"
			print("[pack] music pack %s (%d ms after start-up)" % ["mounted" if ok else "COULD NOT BE MOUNTED", now])
			if ok:
				JavaScriptBridge.eval("window.echoPack.music = 'mounted'", true)
			return ok
		"none", "failed", "mounted":
			_music = "none"
			if str(st) == "failed":
				print("[pack] the music pack didn't download: heists play without their own music")
		_:
			_music = "pending"
	return false
