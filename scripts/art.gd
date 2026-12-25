class_name Art
## Art-direction switch (docs/ART_BIBLE.md), render side only: nothing here is read by the
## simulation. The "toy-heist diorama" look is the default and is being rolled out district by
## district (DISTRICTS); until the rollout ends the previous look stays reachable for
## before / after shots:
##   godot --path . -- art=old        (or --art=old; art=new is the default)
## Tests can call Art.force(true / false).

static var _on := -1


static func new_look() -> bool:
	if _on < 0:
		_on = 1
		for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
			if a == "art=new" or a == "--art=new":
				_on = 1
			elif a == "art=old" or a == "--art=old":
				_on = 0
	return _on == 1


static func force(on: bool) -> void:
	_on = 1 if on else 0



## Districts already converted to the new look (ArtKit.THEMES); the rest keep the previous
## kit until their pass.
const DISTRICTS := ["docks", "bank", "museum", "casino"]


static func district(theme_id: String) -> bool:
	return new_look() and (theme_id in DISTRICTS or theme_id in _preview())


static var _prev = null


## Work in progress: artdistrict=bank,museum turns a district's new kit on before it ships
## (review shots only).
static func _preview() -> Array:
	if _prev == null:
		_prev = []
		for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
			if a.begins_with("artdistrict="):
				_prev = Array(a.get_slice("=", 1).split(","))
	return _prev


# ---------------------------------------------------------------- global tokens (ART_BIBLE.md)
## Threat: guards' visors, cones and alarms ramp calm -> curious -> alarm.
const THREAT_CALM := Color(0.62, 0.86, 1.0)
const THREAT_CURIOUS := Color(1.0, 0.68, 0.18)
const THREAT_ALARM := Color(1.0, 0.2, 0.22)
## Loot: warm gold, always the brightest warm thing in a room (Palette swaps it: colour-blind modes).
static var LOOT := Color(1.0, 0.78, 0.3)
## Interactables: the cool mint accent of the co-op devices (Palette swaps it too).
static var INTERACT := Color(0.42, 1.0, 0.82)
## The crew's heist kit: graphite gloves and soles.
const GRAPHITE := Color(0.16, 0.165, 0.19)


## The threat ramp of the current colour-blind palette (Gfx.THREAT: calm, curious, alarm).
static func threat(sus: float, alarm: bool) -> Color:
	var r: Array = Gfx.THREAT
	if alarm:
		return r[2]
	if sus < 0.5:
		return (r[0] as Color).lerp(r[1], smoothstep(0.05, 0.5, sus))
	return (r[1] as Color).lerp(r[2], smoothstep(0.6, 1.0, sus))
