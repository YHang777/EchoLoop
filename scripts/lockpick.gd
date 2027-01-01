class_name Lockpick
extends RefCounted
## Safe-cracking mini-game. A pick sweeps back and forth along each pin's track;
## press USE while it's inside the gold sweet spot to set the pin. Each pin is
## faster with a smaller sweet spot. A miss drops the last pin you set.
## Purely local UI: only the result ("cracked") goes into the simulation.

const PINS := 4

var pin := 0
var needle := 0.0
var dir := 1.0
var zone := 0.5
var width := 0.24
var speed := 0.8
var shake := 0.0
var flash := 0.0
var done := false
var done_at := 0.0
var blind := true     # no crewmate at the security terminal: the sweet spot is hidden
# progression tools (set by Progression.tune_lockpick right after creation)
var width_mult := 1.0   # Tension Wrench Set: sweet spot +20%
var blind_speed := 0.8  # Contact Mic: 0.65 (slower needle when cracking blind)
var mic := false        # Contact Mic: an audible tick while the needle is in the sweet spot
var ticked := false     # mic: true on the frame the needle enters the sweet spot (read + cleared by the listener)
var _was_in := false
var _rng := RandomNumberGenerator.new()


var _zones: Array = []


func _init() -> void:
	_rng.randomize()
	for i in PINS:
		var w := lerpf(0.24, 0.11, float(i) / float(PINS - 1))
		_zones.append(_rng.randf_range(w / 2.0 + 0.06, 1.0 - w / 2.0 - 0.06))
	_new_pin()


func _new_pin() -> void:
	var k := float(pin) / float(PINS - 1)
	width = lerpf(0.24, 0.11, k) * width_mult
	speed = lerpf(0.75, 1.55, k) * speed_mult
	zone = _zones[pin] if pin < _zones.size() else 0.5


func update(delta: float) -> void:
	if done:
		return
	needle += dir * speed * (blind_speed if blind else 1.0) * delta
	if needle > 1.0:
		needle = 1.0
		dir = -1.0
	elif needle < 0.0:
		needle = 0.0
		dir = 1.0
	shake = maxf(0.0, shake - delta * 3.0)
	flash = maxf(0.0, flash - delta * 3.0)
	var inside := in_zone()
	if mic and inside and not _was_in:
		ticked = true
	_was_in = inside


var steady := false             # Steady Rig: the next miss keeps the pin (once per safe)


## Partial Combination: start with the first n pins already set.
func start_at(n: int) -> void:
	pin = clampi(n, 0, PINS - 1)
	_new_pin()


## Applies the crack tools: width multiplier and blind needle speed.
func tune(wmult: float, bspeed: float, has_mic: bool) -> void:
	width_mult = wmult
	blind_speed = bspeed
	mic = has_mic
	_new_pin()


var speed_mult := 1.0


## The first training heist's safe: wider sweet spots and a slower pick.
func gentle() -> void:
	width_mult *= 1.4
	speed_mult = 0.7
	_new_pin()


## Returns "hit", "miss" or "done".
func in_zone() -> bool:
	return absf(needle - zone) <= width / 2.0


func press() -> String:
	if done:
		return "done"
	if absf(needle - zone) <= width / 2.0:
		pin += 1
		flash = 1.0
		if pin >= PINS:
			done = true
			done_at = Gfx.now()
			return "done"
		_new_pin()
		return "hit"
	shake = 1.0
	if steady:
		steady = false           # Steady Rig: the first miss per safe doesn't drop a pin
		return "miss"
	pin = maxi(0, pin - 1)
	_new_pin()
	return "miss"
