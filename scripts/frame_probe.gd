class_name FrameProbe
extends Node
## Browser perf probe (?stats only): where a whole frame's time goes, phase by phase, averaged
## into WebProf ("f_*" keys in the [stats] cpu ms/frame line). Marks, in frame order:
##   physics_frame signal -> first / last _physics_process (the sim and every node's) ->
##   process_frame signal -> first / last _process (every node's) -> RenderingServer
##   frame_pre_draw -> frame_post_draw -> the next frame's first mark (browser, idle, audio).
## f_ph_cb: all physics callbacks, f_ph_srv: the physics server step / sync around them,
## f_pr_cb: all _process callbacks, f_tree: timers, tweens, transform / message flushes after
## them (and RenderingServer.sync), f_draw: RenderingServer.draw (every viewport's render, the
## GL calls), f_out: from the end of the draw to the next frame (the browser, idle wait).
## Created by game.gd when WebProf turns on; desktop never makes one.

const EARLY := -1000000
const LATE := 1000000

var _late: Node
var _t_end := 0      # the last mark of the frame before (post draw)
var _t_pz := 0       # the last physics callback's end
var _t_pf := 0
var _t_a := 0
var _t_z := 0
var _t_pre := 0
var _in_phys := false


class Late extends Node:
	var probe: FrameProbe

	func _process(_d: float) -> void:
		probe._late_process()

	func _physics_process(_d: float) -> void:
		probe._late_physics()


func _ready() -> void:
	process_priority = EARLY
	process_physics_priority = EARLY
	_late = Late.new()
	_late.probe = self
	_late.process_priority = LATE
	_late.process_physics_priority = LATE
	add_child(_late)
	get_tree().physics_frame.connect(_on_physics_frame)
	get_tree().process_frame.connect(_on_process_frame)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)


## A frame longer than LONG_US prints its phases and biggest probes ("[stats] long frame"):
## what each hitch was, not only the averages.
const LONG_US := 50000
var _t_first := 0     # this frame's first mark


func _frame_start(now: int) -> void:
	if _t_end > 0:
		WebProf.add("f_out", now - _t_end)
		_t_end = 0
		if _t_first > 0 and now - _t_first > LONG_US:
			var g := get_parent()
			print("[stats] long frame %.0f ms (%s, frame %d): %s" % [(now - _t_first) / 1000.0,
				g.call("state_name") if g != null and g.has_method("state_name") else "?", Engine.get_process_frames(), WebProf.frame_top(9)])
		WebProf.frame_reset()
		_t_first = now
	elif _t_first == 0:
		_t_first = now


func _on_physics_frame() -> void:
	var now := Time.get_ticks_usec()
	_frame_start(now)
	if _t_pz > 0:      # a second physics step in this frame: the server step between them
		WebProf.add("f_ph_srv", now - _t_pz)
		_t_pz = 0
	_in_phys = true


func _physics_process(_d: float) -> void:
	_t_a = Time.get_ticks_usec()


func _late_physics() -> void:
	_t_pz = Time.get_ticks_usec()
	WebProf.add("f_ph_cb", _t_pz - _t_a)


func _on_process_frame() -> void:
	var now := Time.get_ticks_usec()
	_frame_start(now)
	if _t_pz > 0:
		WebProf.add("f_ph_srv", now - _t_pz)
		_t_pz = 0
	_t_pf = now


func _process(_d: float) -> void:
	_t_a = Time.get_ticks_usec()
	_t_mark = _t_a
	WebProf.add("f_pr_sig", _t_a - _t_pf)


## ?stats&hide=split (measurement only): every processing node gets its own process priority, in
## the order they already ran (priority, then tree order), with a marker after each that files
## the time since the one before under "n_<script or class>". The order of play is unchanged; a
## node made later runs at priority 0 (first).
var _t_mark := 0


class Mark extends Node:
	var probe: FrameProbe
	var key := ""

	func _process(_d: float) -> void:
		var now := Time.get_ticks_usec()
		WebProf.add(key, now - probe._t_mark)
		probe._t_mark = now


func split() -> void:
	var nodes: Array[Node] = []
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		if n.is_processing() and n != self and n != _late and not n is Mark:
			nodes.append(n)
	nodes.sort_custom(func(a: Node, b: Node) -> bool:
		return a.process_priority < b.process_priority if a.process_priority != b.process_priority else b.is_greater_than(a))
	var i := 0
	for n in nodes:
		var s: Script = n.get_script()
		n.process_priority = 10 + i * 2
		var m := Mark.new()
		m.probe = self
		m.key = "n_" + (s.resource_path.get_file().get_basename() if s != null else n.get_class())
		m.process_priority = 11 + i * 2
		add_child(m)
		i += 1


func _late_process() -> void:
	_t_z = Time.get_ticks_usec()
	WebProf.add("f_pr_cb", _t_z - _t_a)


func _on_pre_draw() -> void:
	_t_pre = Time.get_ticks_usec()
	if _t_z > 0:
		WebProf.add("f_tree", _t_pre - _t_z)
		_t_z = 0


func _on_post_draw() -> void:
	_t_end = Time.get_ticks_usec()
	WebProf.add("f_draw", _t_end - _t_pre)


## A count of what runs every frame in the tree: nodes processing (by class / script), physics
## objects, animation, sound, text. Printed once a heist plays.
static func census(root: Node) -> String:
	var proc := {}
	var phys := {}
	var kinds := {}
	var total := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		total += 1
		var s: Script = n.get_script()
		var key := s.resource_path.get_file() if s != null else n.get_class()
		if n.is_processing():
			proc[key] = int(proc.get(key, 0)) + 1
		if n.is_physics_processing():
			phys[key] = int(phys.get(key, 0)) + 1
		if n.is_processing_internal() or n.is_physics_processing_internal():
			var k2 := "internal " + n.get_class()
			kinds[k2] = int(kinds.get(k2, 0)) + 1
		for c in ["CollisionObject3D", "CollisionObject2D", "AnimationMixer", "AudioStreamPlayer3D", "AudioStreamPlayer2D", "AudioStreamPlayer",
				"Label3D", "Label", "RichTextLabel", "GPUParticles3D", "CPUParticles3D", "GPUParticles2D", "CPUParticles2D",
				"Light3D", "SubViewport", "Timer", "NavigationAgent3D", "VisibleOnScreenNotifier3D", "Control", "CanvasItem", "Node3D"]:
			if n.is_class(c):
				kinds[c] = int(kinds.get(c, 0)) + 1
		if n is AudioStreamPlayer3D and (n as AudioStreamPlayer3D).playing:
			kinds["playing 3D sounds"] = int(kinds.get("playing 3D sounds", 0)) + 1
		if n is AudioStreamPlayer2D and (n as AudioStreamPlayer2D).playing:
			kinds["playing 2D sounds"] = int(kinds.get("playing 2D sounds", 0)) + 1
		if n is AudioStreamPlayer and (n as AudioStreamPlayer).playing:
			kinds["playing sounds"] = int(kinds.get("playing sounds", 0)) + 1
	var tw := root.get_tree().get_processed_tweens().size()
	return "nodes %d, tweens %d | _process: %s | _physics_process: %s | %s" % [total, tw, _sorted(proc), _sorted(phys), _sorted(kinds)]


static func _sorted(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort_custom(func(a, b): return d[a] > d[b])
	var out := PackedStringArray()
	for k in keys:
		out.append("%s %d" % [k, d[k]])
	return ", ".join(out)
