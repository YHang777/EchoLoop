class_name WebProf
## Browser perf probe (?stats): average CPU ms per frame of the main per-frame steps,
## printed with the [stats] lines. Off (one bool test per call) unless --web-stats.

static var on := false
static var _acc := {}
static var _n := {}


static func add(key: String, usec: int) -> void:
	_acc[key] = int(_acc.get(key, 0)) + usec
	_n[key] = int(_n.get(key, 0)) + 1


static func dump(frames: int) -> String:
	var keys := _acc.keys()
	keys.sort_custom(func(a, b): return _acc[a] > _acc[b])
	var out := PackedStringArray()
	for k in keys:
		out.append("%s %.2f" % [k, _acc[k] / 1000.0 / maxf(frames, 1)])
	_acc.clear()
	_n.clear()
	return "  ".join(out)
