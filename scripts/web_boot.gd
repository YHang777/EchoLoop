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
		return
	var now := Time.get_ticks_msec()
	if _t0 < 0:
		_t0 = now
		_last = now
	print("[boot] %s +%d ms (total %d ms)" % [name, now - _last, now - _t0])
	_last = now
	JavaScriptBridge.eval("window.echoBoot && window.echoBoot(%s)" % JSON.stringify(name), true)
