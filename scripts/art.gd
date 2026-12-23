class_name Art
## Art-direction switch (docs/ART_BIBLE.md), render side only: nothing here is read by the
## simulation. The "toy-heist diorama" look is being rolled out district by district; until
## it is approved it sits behind this switch so before / after shots use the same build:
##   godot --path . -- art=new        (or --art=new; art=old forces the shipped look)
## Tests can call Art.force(true / false). Default: the shipped look.

static var _on := -1


static func new_look() -> bool:
	if _on < 0:
		_on = 0
		for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
			if a == "art=new" or a == "--art=new":
				_on = 1
			elif a == "art=old" or a == "--art=old":
				_on = 0
	return _on == 1


static func force(on: bool) -> void:
	_on = 1 if on else 0


static var _variant := "?"


## Which palette direction of the converted districts: "" (A, moonlit) or "warm" (B,
## sodium night): artvar=warm on the command line. Only for the Phase 1 review.
static func variant() -> String:
	if _variant == "?":
		_variant = ""
		for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
			if a.begins_with("artvar=") or a.begins_with("--artvar="):
				_variant = a.get_slice("=", 1)
	return _variant


## Districts already converted to the new look (the Phase 1 vertical slice: the docks).
const DISTRICTS := ["docks"]


static func district(theme_id: String) -> bool:
	return new_look() and theme_id in DISTRICTS


# ---------------------------------------------------------------- global tokens (ART_BIBLE.md)
## Threat: guards' visors, cones and alarms ramp calm -> curious -> alarm.
const THREAT_CALM := Color(0.62, 0.86, 1.0)
const THREAT_CURIOUS := Color(1.0, 0.68, 0.18)
const THREAT_ALARM := Color(1.0, 0.2, 0.22)
## Loot: warm gold, always the brightest warm thing in a room.
const LOOT := Color(1.0, 0.78, 0.3)
## Interactables: the cool mint accent of the co-op devices.
const INTERACT := Color(0.42, 1.0, 0.82)
## The crew's heist kit: graphite gloves and soles.
const GRAPHITE := Color(0.16, 0.165, 0.19)


static func threat(sus: float, alarm: bool) -> Color:
	if alarm:
		return THREAT_ALARM
	if sus < 0.5:
		return THREAT_CALM.lerp(THREAT_CURIOUS, smoothstep(0.05, 0.5, sus))
	return THREAT_CURIOUS.lerp(THREAT_ALARM, smoothstep(0.6, 1.0, sus))
