class_name Palette
extends RefCounted
## The colour-blind palettes (Settings > Comfort > Colour-blind mode), in one place.
##
## Every gameplay-critical colour that carries meaning lives here, per mode: the crew's
## colours (players, their echoes, echo marks and pings), danger / safe, the guards' vision
## cones and threat ramp, lasers, loot, interactables, the suspicion sign's middle step and
## the noise rings. apply() copies the chosen set into the shared Gfx / Art variables the
## renderer and HUD already read, so the whole game switches at once.
##
## Render-only, on this PC only: the simulation never reads any of these (sim_hash_test).
## Colour is never the only cue: each crew seat has its own shape (Gfx.SHAPE), pings carry
## a glyph and a word, guard signs read "?" / "!", lasers are beams and loot has its halo.

const MODES := ["Off", "Deuteranopia", "Protanopia", "Tritanopia"]

## One set per mode, keys:
##   PLAYER      crew seats A-D (players, echoes, pings, echo marks)
##   DANGER      danger / alarm / cuffs          GOOD      safe / done / exit
##   CONE_CALM / CONE_ALERT                      the vision cone's calm .. alert fill
##   THREAT      [calm, curious, alarm]          guard visors, cones, signs (toy look)
##   WARN        the suspicion sign's middle step ("?" warming up)
##   LASER       laser beams and their glow      LOOT      the loot's halo
##   INTERACT    co-op devices and plates        NOISE     noise (clatter) rings (white in the
##               colour-blind modes: apart from loot and the threat ramp)
const SETS := [
	# Off: the shipped colours
	{"PLAYER": {"A": Color(0.36, 0.64, 0.95), "B": Color(0.95, 0.6, 0.3), "C": Color(0.35, 0.85, 0.55), "D": Color(0.92, 0.42, 0.75), "E": Color(0.9, 0.88, 0.82), "F": Color(0.63, 0.5, 0.96)},
		"DANGER": Color(0.94, 0.3, 0.3), "GOOD": Color(0.38, 0.86, 0.6),
		"CONE_CALM": Color(1, 0.85, 0.3), "CONE_ALERT": Color(1, 0.15, 0.1),
		"THREAT": [Color(0.62, 0.86, 1.0), Color(1.0, 0.68, 0.18), Color(1.0, 0.2, 0.22)],
		"WARN": Color(1.0, 0.55, 0.2), "LASER": Color(1.0, 0.08, 0.08), "LOOT": Color(1.0, 0.78, 0.3),
		"INTERACT": Color(0.42, 1.0, 0.82), "NOISE": Color(0.96, 0.74, 0.32)},
	# Deuteranopia (green-weak, the most common): Okabe-Ito blue vs orange instead of green vs
	# red; lasers go magenta (red beams turn a dull olive), loot a pale yellow apart from danger
	{"PLAYER": {"A": Color(0.34, 0.71, 0.91), "B": Color(0.9, 0.62, 0.0), "C": Color(0.94, 0.89, 0.26), "D": Color(0.8, 0.47, 0.65), "E": Color(0.92, 0.92, 0.92), "F": Color(0.0, 0.62, 0.45)},
		"DANGER": Color(0.95, 0.45, 0.05), "GOOD": Color(0.3, 0.62, 1.0),
		"CONE_CALM": Color(0.55, 0.82, 1.0), "CONE_ALERT": Color(1.0, 0.45, 0.0),
		"THREAT": [Color(0.55, 0.82, 1.0), Color(0.94, 0.89, 0.26), Color(1.0, 0.45, 0.0)],
		"WARN": Color(0.97, 0.78, 0.2), "LASER": Color(1.0, 0.25, 0.85), "LOOT": Color(1.0, 0.94, 0.55),
		"INTERACT": Color(0.35, 0.92, 1.0), "NOISE": Color(0.94, 0.94, 0.96)},
	# Protanopia (red-blind: reds look dark): the same blue / yellow axis, but danger is a
	# bright orange-yellow and lasers a light pink-violet so neither sinks into the shadows
	{"PLAYER": {"A": Color(0.3, 0.62, 1.0), "B": Color(1.0, 0.72, 0.1), "C": Color(0.92, 0.92, 0.92), "D": Color(0.72, 0.5, 0.95), "E": Color(0.2, 0.85, 0.8), "F": Color(0.95, 0.45, 0.4)},
		"DANGER": Color(1.0, 0.62, 0.0), "GOOD": Color(0.35, 0.68, 1.0),
		"CONE_CALM": Color(0.6, 0.85, 1.0), "CONE_ALERT": Color(1.0, 0.62, 0.0),
		"THREAT": [Color(0.6, 0.85, 1.0), Color(0.98, 0.95, 0.55), Color(1.0, 0.62, 0.0)],
		"WARN": Color(0.98, 0.9, 0.4), "LASER": Color(1.0, 0.5, 1.0), "LOOT": Color(1.0, 0.97, 0.75),
		"INTERACT": Color(0.4, 0.95, 1.0), "NOISE": Color(0.94, 0.94, 0.96)},
	# Tritanopia (blue-yellow): red / cyan / white / magenta; no blue vs yellow pairs
	{"PLAYER": {"A": Color(0.3, 0.82, 0.9), "B": Color(0.95, 0.38, 0.32), "C": Color(0.9, 0.9, 0.9), "D": Color(0.88, 0.3, 0.75), "E": Color(0.45, 0.8, 0.4), "F": Color(0.95, 0.72, 0.5)},
		"DANGER": Color(0.95, 0.2, 0.25), "GOOD": Color(0.3, 0.85, 0.9),
		"CONE_CALM": Color(1.0, 0.86, 0.9), "CONE_ALERT": Color(1.0, 0.12, 0.2),
		"THREAT": [Color(0.9, 0.92, 0.95), Color(1.0, 0.55, 0.78), Color(1.0, 0.12, 0.2)],
		"WARN": Color(1.0, 0.55, 0.78), "LASER": Color(1.0, 0.1, 0.25), "LOOT": Color(1.0, 0.78, 0.3),
		"INTERACT": Color(0.35, 1.0, 0.95), "NOISE": Color(0.94, 0.94, 0.96)},
]

static var mode := 0


static func clamp_mode(m: int) -> int:
	return clampi(m, 0, SETS.size() - 1)


## The set for mode m (a copy: callers may keep it).
static func set_for(m: int) -> Dictionary:
	return (SETS[clamp_mode(m)] as Dictionary).duplicate(true)


## A colour by key in the current mode ("LASER", "LOOT", ...).
static func col(key: String) -> Color:
	return SETS[mode].get(key, Color.WHITE)


## Switches the whole game's palette to mode m (Settings > Comfort > Colour-blind mode).
static func apply(m: int) -> void:
	mode = clamp_mode(m)
	var p: Dictionary = SETS[mode]
	Gfx.PLAYER = (p["PLAYER"] as Dictionary).duplicate()
	Gfx.DANGER = p["DANGER"]
	Gfx.GOOD = p["GOOD"]
	Gfx.CONE_CALM = p["CONE_CALM"]
	Gfx.CONE_ALERT = p["CONE_ALERT"]
	Gfx.THREAT = (p["THREAT"] as Array).duplicate()
	Gfx.WARN = p["WARN"]
	Gfx.LASER = p["LASER"]
	Gfx.NOISE = p["NOISE"]
	Art.LOOT = p["LOOT"]
	Art.INTERACT = p["INTERACT"]
	# (by path, not class name, and only once it is loaded: Settings applies the palette at engine
	# start, which must not compile the whole game's scripts, scripts/web_loader.gd; until ArtKit
	# is loaded it has no halo material to recolour)
	if ResourceLoader.has_cached("res://scripts/cosmetics.gd"):
		load("res://scripts/cosmetics.gd").apply_colours()      # (a colour a player chose stays theirs)
	if ResourceLoader.has_cached("res://scripts/art_kit.gd"):
		load("res://scripts/art_kit.gd").recolour()
