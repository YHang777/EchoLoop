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
	width = lerpf(0.24, 0.11, k)
	speed = lerpf(0.75, 1.55, k)
	zone = _zones[pin] if pin < _zones.size() else 0.5


func update(delta: float) -> void:
	if done:
		return
	needle += dir * speed * (0.8 if blind else 1.0) * delta
	if needle > 1.0:
		needle = 1.0
		dir = -1.0
	elif needle < 0.0:
		needle = 0.0
		dir = 1.0
	shake = maxf(0.0, shake - delta * 3.0)
	flash = maxf(0.0, flash - delta * 3.0)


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
	pin = maxi(0, pin - 1)
	_new_pin()
	return "miss"
