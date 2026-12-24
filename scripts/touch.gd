class_name Touch
## Phones and tablets (docs/WEB_DEMO.md): the browser page (packaging/web/shell.html) passes
## "--web-touch" on a touch-first device; "--touch" turns the same mode on anywhere (desktop
## tests). The on-screen controls are scripts/touch_controls.gd; they press the same input
## actions as the keyboard, so the sim, echoes and cross-play never know the difference.

## The touch mode is on (on-screen controls, the phone graphics level, touch wording).
static var on := _detect()
## The last input was a finger (prompts say "Tap USE"); a key, mouse or pad clears it.
static var last := on


static func _detect() -> bool:
	var a := OS.get_cmdline_user_args()
	return (OS.has_feature("web") and "--web-touch" in a) or "--touch" in a


## On-screen button names, shown where a key would be ("Tap USE to open").
const LABELS := {"p1_use": "USE", "p1_throw": "THROW", "p1_ping": "PING", "p1_emote": "EMOTE",
	"p1_tablet": "TABLET", "p1_done": "DONE", "p1_sprint": "RUN", "p1_camera": "VIEW",
	"p1_note": "NOTE", "p1_gadget1": "KIT 1", "p1_gadget2": "KIT 2", "p1_gadget3": "KIT 3"}


## The button name for an action while touch is the last input, else "".
static func label(action: String) -> String:
	return LABELS.get(action, "") if on and last else ""


## Tracks the last device: a finger sets it, a real key, mouse or pad clears it. The mouse
## events a browser makes from a touch carry the emulation device id, and the keys menus send
## for a tap come right after it: both are ignored.
static func note(e: InputEvent) -> void:
	if not on:
		return
	var now := Time.get_ticks_msec()
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		last = true
		_touch_at = now
	elif e.device == InputEvent.DEVICE_ID_EMULATION or now - _touch_at < 400:
		return
	elif e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton:
		last = false


static var _touch_at := -100000


static var _insets: Array = []
static var _insets_at := -100000


## The screen's safe-area insets [left, top, right, bottom] in UI px (the notch, rounded
## corners): the page's env(safe-area-inset-*) (packaging/web/shell.html), or "--safe=l,t,r,b"
## for desktop tests. Read again at most twice a second (a phone turning round changes them).
static func insets() -> Array:
	var now := Time.get_ticks_msec()
	if not _insets.is_empty() and now - _insets_at < 500:
		return _insets
	_insets_at = now
	var v := [0.0, 0.0, 0.0, 0.0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--safe="):
			var parts := a.trim_prefix("--safe=").split(",")
			if parts.size() == 4:
				v = [parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float()]
	if OS.has_feature("web"):
		var js = JavaScriptBridge.eval("window.echoSafe ? window.echoSafe() : ''", true)
		var parts := String(js if js != null else "").split(",")
		if parts.size() == 4:
			v = [parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float()]
	for i in 4:
		v[i] = clampf(float(v[i]), 0.0, 80.0)
	_insets = v
	return _insets


## The phone's UI scale (Ui.compact): the UI canvas is 1 logical px per CSS px of the
## screen's height, so a 12 px label is 12 CSS px; the width follows the screen's
## aspect. The canvas's pixels per CSS px come from the page (--web-dpr; 1 elsewhere).
const CSS_K := 1.0


static func dpr() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--web-dpr="):
			return clampf(float(a.get_slice("=", 1)), 1.0, 4.0)
	return 1.0


## The compact UI canvas for a window of `px` pixels: [content_scale_size, logical size].
static func compact_size(px: Vector2i) -> Vector2i:
	var css := Vector2(px) / dpr()
	var h := maxf(css.y * CSS_K, 300.0)
	return Vector2i(roundi(h * css.x / maxf(css.y, 1.0)), roundi(h))
