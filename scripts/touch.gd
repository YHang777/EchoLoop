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
	"p1_gadget1": "KIT 1", "p1_gadget2": "KIT 2", "p1_gadget3": "KIT 3"}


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
