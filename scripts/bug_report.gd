class_name BugReport
extends RefCounted
## The plain-text bug report Settings > Gameplay > Help > Copy bug report shows, then copies
## when the player presses Copy (scripts/bug_report_ui.gd). Short enough for a chat message:
## the build, the device, the graphics settings, the recent frame rate, where in the game it
## was, online or not, and the last lines the game logged (scripts/bug_log.gd).
##
## PRIVACY (docs/PRIVACY.md): no player or crew names, no room codes, no IP addresses, no email
## addresses and no user folder names (C:\Users\<name>\..., /home/<name>/...). Names and codes
## seen this session are replaced in every line ("<name>", "<room>"), and the patterns are
## taken out of the whole text (scrub()). Nothing is sent anywhere: the player pastes it.
## Presentation only: the simulation never reads any of it.

const DEMO_URL := "https://yhang777.github.io/TakeItBack/"
const FEED_LINES := 8          # the heist's own feed lines ("B grabbed the money bag")

static var _re: Array = []     # [RegEx, replacement], built once


## The whole report for the running game `g` (null: the menus without a game).
static func build(g) -> String:
	BugLog.remember_secrets(g)
	var out := PackedStringArray()
	out.append("Take It Back bug report")
	out.append("Version: %s" % version_line())
	out.append("Platform: %s" % platform_line())
	out.append("Renderer: %s" % renderer_line())
	out.append("Screen: %s" % screen_line())
	out.append("Graphics: %s" % graphics_line())
	out.append("Frame rate: %s" % fps_line())
	out.append("Where: %s" % _names_out(where_line(g)))
	out.append("Online: %s" % online_line(g))
	out.append("Time: %s UTC" % Time.get_datetime_string_from_system(true, true))
	var feed := feed_lines(g)
	if not feed.is_empty():
		out.append("")
		out.append("Heist feed (newest last):")
		for l in feed:
			out.append("  " + _names_out(l))
	var logl := BugLog.lines()
	out.append("")
	out.append("Log (last %d lines):" % logl.size())
	for l in logl:
		out.append("  " + _names_out(l))
	out.append("")
	out.append("What happened? (write it here)")
	return scrub("\n".join(out))


## "0.1.3 · build 1a2b3c4 · desktop" (the build's commit: res://build_commit.txt, written into
## every export by addons/echo_web_export/export_plugin.gd; "from source" in the editor).
static func version_line() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "0"))
	var sha := ""
	if FileAccess.file_exists("res://build_commit.txt"):
		sha = FileAccess.get_file_as_string("res://build_commit.txt").strip_edges().left(12)
	var kind := "web demo" if OS.has_feature("web") else ("demo" if _demo() else "desktop")
	if OS.is_debug_build() and not OS.has_feature("template"):
		kind += ", from source"
	return "%s · build %s · %s" % [v, sha if sha != "" else "unknown", kind]


## Desktop: "Windows 10.0.22631, touch: no". Web: "Web, Chrome 131 on Android, touch: yes".
static func platform_line() -> String:
	var touch := "touch: %s" % ("yes" if Touch.on else "no")
	if OS.has_feature("web"):
		var ua := ""
		var r = JavaScriptBridge.eval("navigator.userAgent", true)
		if r != null:
			ua = String(r)
		return "Web, %s, %s" % [browser_family(ua), touch]
	return "%s %s, %s, %d CPU threads, %s" % [OS.get_name(), OS.get_version(), OS.get_processor_name().strip_edges(),
		OS.get_processor_count(), touch]


## A user agent cut to the browser and the system ("Chrome 131 on Android"): the family only.
static func browser_family(ua: String) -> String:
	var b := "Unknown browser"
	for pair in [["Edg/", "Edge"], ["OPR/", "Opera"], ["SamsungBrowser/", "Samsung Internet"], ["Firefox/", "Firefox"],
			["FxiOS/", "Firefox"], ["CriOS/", "Chrome"], ["Chrome/", "Chrome"], ["Version/", "Safari"]]:
		var i := ua.find(pair[0])
		if i >= 0:
			var ver := ua.substr(i + String(pair[0]).length()).get_slice(".", 0).get_slice(" ", 0)
			b = "%s %s" % [pair[1], ver] if ver.is_valid_int() else String(pair[1])
			break
	var os := "an unknown system"
	if ua.contains("iPhone") or ua.contains("iPad") or ua.contains("iPod"):
		os = "iOS"
	elif ua.contains("Android"):
		os = "Android"
	elif ua.contains("CrOS"):
		os = "ChromeOS"
	elif ua.contains("Windows"):
		os = "Windows"
	elif ua.contains("Mac OS X") or ua.contains("Macintosh"):
		os = "macOS"
	elif ua.contains("Linux"):
		os = "Linux"
	return "%s on %s" % [b, os]


## "Vulkan Forward+ · NVIDIA GeForce GTX 1660 Ti (NVIDIA)".
static func renderer_line() -> String:
	var drv := String(RenderingServer.get_current_rendering_driver_name())
	var m := String(RenderingServer.get_current_rendering_method())
	var d: String = {"vulkan": "Vulkan", "d3d12": "Direct3D 12", "opengl3": "OpenGL", "opengl3_es": "OpenGL ES",
		"metal": "Metal"}.get(drv, drv.capitalize())
	var mm: String = {"forward_plus": "Forward+", "mobile": "Mobile", "gl_compatibility": "Compatibility"}.get(m, m)
	var gpu := String(RenderingServer.get_video_adapter_name()).strip_edges()
	var vendor := String(RenderingServer.get_video_adapter_vendor()).strip_edges()
	if vendor != "" and not gpu.to_lower().contains(vendor.to_lower()):
		gpu += " (%s)" % vendor
	return "%s %s · %s" % [d if d != "" else "Headless", mm, gpu if gpu != "" else "unknown GPU"]


## "1920×1080 at scale 1.0, window 1600×900, UI 1152×648".
static func screen_line() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var win := DisplayServer.window_get_size()
	var scr := DisplayServer.screen_get_size()
	var ui := Vector2(1152, 648)
	if tree != null and tree.root != null:
		ui = tree.root.get_visible_rect().size
	var s := "%d×%d at scale %s, window %d×%d, UI %d×%d" % [scr.x, scr.y, str(snappedf(DisplayServer.screen_get_scale(), 0.01)), win.x, win.y,
		roundi(ui.x), roundi(ui.y)]
	if OS.has_feature("web"):
		var dpr = JavaScriptBridge.eval("window.devicePixelRatio", true)
		if dpr != null:
			s += ", pixel ratio %s" % str(snappedf(float(dpr), 0.01))
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz > 0.0:
		s += ", %d Hz" % roundi(hz)
	return s


## Every row of Settings > Graphics as it is now: "Quality preset Medium, Shadow quality Low, …".
static func graphics_line() -> String:
	var gs = GameSettings.inst()
	if gs == null:
		return "unknown"
	var out := PackedStringArray()
	for r in gs.rows_in(0):
		if String(r["type"]) in ["choice", "list", "slider", "toggle"]:
			out.append("%s %s" % [r["label"], gs.value_text(r["id"])])
	return ", ".join(out)


static func fps_line() -> String:
	var f := BugLog.fps()
	var now := "now %d fps" % Engine.get_frames_per_second()
	if f.is_empty():
		return now
	return "%d fps average, 1%% low %d fps (last %d s), %s" % [roundi(f["avg"]), roundi(f["low"]), roundi(f["secs"]), now]


## "PLAYING · Heist 2 The Gallery (job 1) · seed 12345 · loop 3 · tick 812".
static func where_line(g) -> String:
	if g == null or not is_instance_valid(g):
		return "no game running"
	var out := PackedStringArray()
	out.append(String(g.state_name()) if g.has_method("state_name") else "?")
	var lv = g.get("level")
	if lv != null and is_instance_valid(lv) and lv.get("def") is Dictionary:
		out.append("%s (job %d)" % [String(lv.def.get("name", "?")), int(g.level_index)])
		out.append("seed %d" % int(g.level_seed))
		out.append("loop %d, tick %d, crew %d" % [int(g.loop_no), int(g.tick), (g.players as Array).size()])
	var ex := PackedStringArray()
	for k in ["settings_open", "pause_open", "tablet_up", "keypad_open"]:
		if g.get(k) == true:
			ex.append(k.replace("_", " "))
	var hw = g.get("hideout_world")
	if hw != null and is_instance_valid(hw) and hw.get("active") == true:
		ex.append("walkable hideout")
	if not ex.is_empty():
		out.append(", ".join(ex))
	return " · ".join(out)


## "no (protocol 11)" or "yes, client in seat B, 3 of 6 seats, room code link (protocol 11)".
static func online_line(g) -> String:
	var proto: int = load("res://scripts/net.gd").PROTOCOL
	var n = g.get("net") if g != null and is_instance_valid(g) else null
	if n == null or not n.active:
		return "no (protocol %d)" % proto
	var link: String = {"enet": "direct IP", "eos": "room code", "webrtc": "room code (browser)"}.get(String(n.transport), String(n.transport))
	var role := "host" if n.is_host else "client in seat %s" % "ABCD"[clampi(int(n.local_idx), 0, 3)]
	var s := "yes, %s, %d of %d seats, %s link" % [role, int(n.seat_count()), Net.MAX_SEATS, link]
	if n.desynced:
		s += ", OUT OF SYNC"
	return s + " (protocol %d)" % proto


## The heist feed's last lines, oldest first.
static func feed_lines(g) -> Array:
	if g == null or not is_instance_valid(g) or not (g.get("feed") is Array):
		return []
	var out: Array = []
	for e in (g.feed as Array).slice(0, FEED_LINES):
		if e is Dictionary:
			out.push_front(String(e.get("text", "")))
	return out


## Takes the session's names and room codes out of one line: whole words only (a crewmate
## called "Al" must not turn "false" into "f<name>se"), any case. A name under 3 characters is
## too common a word to hunt for in free text: it goes only where a name stands by itself (the
## whole line, or a feed line's subject: "Al joined", "Al: ...").
static func _names_out(s: String) -> String:
	var sec: Dictionary = BugLog.secrets()
	var keys: Array = sec.keys()
	keys.sort_custom(func(a, b): return String(a).length() > String(b).length())     # (longest first)
	for k in keys:
		var key := String(k)
		var tag := String(sec[k])
		if key.strip_edges() == "":
			continue
		if s.strip_edges().to_lower() == key.to_lower():
			return tag
		var re := RegEx.new()
		var pat := _re_escape(key)
		if key.length() < 3:
			pat = "^(\\s*)" + pat + "(?=[\\s:,])"
			if re.compile("(?i)" + pat) == OK:
				s = re.sub(s, "$1" + tag, false)
			continue
		if re.compile("(?i)(?<![\\w])" + pat + "(?![\\w])") == OK:
			s = re.sub(s, tag, true)
	return s


## `s` as a literal inside a regex.
static func _re_escape(s: String) -> String:
	var out := ""
	for ch in s:
		out += ("\\" + ch) if "\\^$.|?*+()[]{}-/#".contains(ch) else ch
	return out


## The patterns no report may carry: user folders, email addresses, IP addresses (v4 and v6)
## and anything shaped like a room code ("K7Q-4MX").
static func scrub(s: String) -> String:
	if _re.is_empty():
		for p in [
				["(?i)\\b([a-z]:[\\\\/]+(?:users|documents and settings)[\\\\/]+)[^\\\\/\\r\\n\"'<>|:*?]+", "$1<user>"],
				["(/(?:home|Users)/)[^/\\s\"']+", "$1<user>"],
				["[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<email>"],
				["(?<![\\d.])(?:\\d{1,3}\\.){3}\\d{1,3}(?![\\d.])", "<ip>"],
				["(?<![\\w:])(?:[0-9A-Fa-f]{0,4}:){3,7}[0-9A-Fa-f]{0,4}(?![\\w:])", "<ip>"],
				["\\b[0-9A-HJKMNP-TV-Z]{3}-[0-9A-HJKMNP-TV-Z]{3}\\b", "<room>"]]:
			var re := RegEx.new()
			re.compile(p[0])
			_re.append([re, p[1]])
	for e in _re:
		s = (e[0] as RegEx).sub(s, e[1], true)
	return s


static func _demo() -> bool:
	return load("res://scripts/demo_mode.gd").active()
