class_name WebProf
## Browser perf probe (?stats): average CPU ms per frame of the main per-frame steps,
## printed with the [stats] lines. Off (one bool test per call) unless --web-stats.

static var on := false
static var _acc := {}
static var _n := {}
static var _mark := 0
static var _fr := {}      # this frame's times (FrameProbe prints them for a long frame)


static func add(key: String, usec: int) -> void:
	_acc[key] = int(_acc.get(key, 0)) + usec
	_n[key] = int(_n.get(key, 0)) + 1
	_fr[key] = int(_fr.get(key, 0)) + usec


## The frame's biggest entries ("key ms"), then a fresh frame.
static func frame_top(n: int) -> String:
	var keys := _fr.keys()
	keys.sort_custom(func(a, b): return _fr[a] > _fr[b])
	var out := PackedStringArray()
	for k in keys.slice(0, n):
		out.append("%s %.1f" % [k, _fr[k] / 1000.0])
	return "  ".join(out)


static func frame_reset() -> void:
	_fr.clear()


## Sub-step probes: mark() starts a run of laps, lap(key) files the time since the last mark or
## lap under `key`. One bool test each when the probe is off.
static func mark() -> void:
	if on:
		_mark = Time.get_ticks_usec()


static func lap(key: String) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	add(key, now - _mark)
	_mark = now


static func dump(frames: int) -> String:
	var keys := _acc.keys()
	keys.sort_custom(func(a, b): return _acc[a] > _acc[b])
	var out := PackedStringArray()
	for k in keys:
		out.append("%s %.2f" % [k, _acc[k] / 1000.0 / maxf(frames, 1)])
	_acc.clear()
	_n.clear()
	return "  ".join(out)
