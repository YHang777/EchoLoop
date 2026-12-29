class_name ShaderWarm
extends Node
## Browser only (render only, never the simulation): spreads the first-draw shader compiles of a
## freshly built 3D scene over many frames.
##
## In the browser every shader variant is compiled and linked synchronously through Chrome's GPU
## process (ANGLE -> Direct3D on Windows, where Direct3D's compiler takes 50-250 ms a lit program
## on a laptop CPU): a material's base variants when it is created, and one more per light setup
## the first time a mesh with it is drawn. ~550 programs for the title, ~45 s of compiling in
## all; drawn in one frame that froze the page for 10-20 s and Chrome offered "Page
## unresponsive". Instead every mesh under the root starts on render layer 0 (drawn by no camera)
## and goes back to its own layers a few at a time: a mesh with a material not drawn yet weighs
## FRESH, one with known materials 1 (its light setup may still be new). The weight a frame
## follows the last frame's length (tools/web/boot_check.mjs), at least one mesh a frame.
## The load curtain and the page's start screen stay up while it runs (busy()). Several warm-ups
## take turns (the first one queued runs first), and one waits while its scene isn't being drawn
## (`gate`), so its meshes never come back unseen and all compile later in one frame.
##
## With the page's shader prelink (packaging/web/shell.html, window.echoPrelink; docs/WEB_DEMO.md
## "Shader first use") a warm-up for a `group` first waits, every mesh held, until the page has
## linked that part of its list ahead (at most PRELINK_MAX_S): the curtain's frames stay short
## while Chrome's worker threads compile. The game's own links are then cache hits (~10-20 ms
## each instead of 50-250), so more new materials go back a frame and the frame budget is lower.

const FRAME_HI_MS := 350.0     # a frame longer than this: half the weight in the next one
const FRAME_LO_MS := 120.0     # shorter: a little more
const MAX_W := 48
const FRESH := 4               # weight of each material not drawn yet
const MAX_S := 40.0            # never longer than this: whatever is left goes back at once
const PRELINK_MAX_S := 20.0    # the longest wait for the page's prelink
const PRE_HI_MS := 110.0       # prelinked: the frame budget (links are cache hits)
const PRE_LO_MS := 55.0
const HOLD_MAX_S := 45.0       # a scene's own pass (hold()) counts as busy this long at most

static var _live: Array = []      # queued warm-ups, the first one runs
static var holding := false        # a multi-step warm-up (the film's shots) between two steps: still busy
static var _holds := {}            # owner key -> when it was taken (ms): a scene's own warm-up pass after this one (hold())
static var _w := 4                 # weight allowed a frame (learnt, kept between warm-ups)

var _items: Array = []         # [GeometryInstance3D, its layers]
var total := 0                 # meshes held at the start (progress: left() of total)
var _seen := {}
var _stats := "--web-stats" in OS.get_cmdline_user_args()
var _gate := Callable()        # true while the scene is drawn this frame (unset: always)
var _last_us := 0
var _t0 := 0
var _frames := 0
var _group := ""
var _pre_wait := true          # waiting for the page's prelink of _group
var _pre := false              # prelinked: cheap links
var _base_ms := 1e9            # the shortest frame of this warm-up (its frames' cost without new draws)


## True while any warm-up runs (the curtain and the boot screen wait for it).
static func busy() -> bool:
	if holding:
		return true
	for k in _holds:
		if Time.get_ticks_msec() - int(_holds[k]) < HOLD_MAX_S * 1000.0:
			return true      # (a hold its owner never let go of stops counting: the curtain can't stick)
	for w in _live:
		if is_instance_valid(w) and not w._items.is_empty():
			return true
	return false


## On the web: moves every drawn mesh under `root` to layer 0 and returns them a few materials a
## frame. Elsewhere it does nothing (the desktop compiles fast and has its own pipeline caches).
## `seen`: materials already compiled by an earlier warm-up of the same world (shared, filled in).
## `gate`: returns true while the scene is being drawn (otherwise the warm-up waits).
static func stagger(root: Node, seen = null, gate := Callable(), group := "") -> ShaderWarm:
	if not OS.has_feature("web") or root == null or not root.is_inside_tree():
		return null
	var w := ShaderWarm.new()
	w._group = group
	w._pre_wait = group != ""
	w.name = "ShaderWarm"
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		# (hidden ones too: the title's plinth is built hidden and shown the next frame, and its
		# materials then compiled all at once; they go back once shown, see _process)
		if gi.layers != 0:
			w._items.append([gi, gi.layers])
			gi.layers = 0
	if w._items.is_empty():
		w.free()
		return null
	w.total = w._items.size()
	w._gate = gate
	if seen is Dictionary:
		w._seen = seen
	w.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(w)
	_live.append(w)
	w._t0 = Time.get_ticks_msec()
	w._last_us = Time.get_ticks_usec()
	return w


## Keeps busy() true (the curtain up) while `key` is held: a scene's own pass after the
## meshes are back (the walkable hideout's tour of viewpoints, scripts/hideout_world.gd).
static func hold(key: String, on: bool) -> void:
	if on:
		_holds[key] = Time.get_ticks_msec()
	else:
		_holds.erase(key)


## How far the running warm-ups are (0..1: meshes returned of those held; 1 when none runs).
static func progress() -> float:
	var n := 0
	var left := 0
	for w in _live:
		if is_instance_valid(w):
			n += (w as ShaderWarm).total
			left += (w as ShaderWarm)._items.size()
	return 1.0 if n == 0 else 1.0 - float(left) / float(n)


## Meshes not returned yet.
func left() -> int:
	return _items.size()


## This warm-up has returned every mesh (or was freed with its scene).
static func done(w) -> bool:
	return w == null or not is_instance_valid(w) or (w as ShaderWarm)._items.is_empty()


## The materials a mesh draws with, as ids (with its kind: instancing and skinning are variants).
static func _keys(g: GeometryInstance3D) -> Array:
	var out: Array = []
	var kind := g.get_class()
	if g.material_override != null:
		out.append(kind + str(g.material_override.get_instance_id()))
	elif g is MeshInstance3D:
		var mi := g as MeshInstance3D
		if mi.skin != null or mi.skeleton != NodePath(""):
			kind += "s"
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				out.append(kind + (str(m.get_instance_id()) if m != null else "-"))
	elif g is MultiMeshInstance3D:
		var mm := (g as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null:
			for i in mm.mesh.get_surface_count():
				var m := mm.mesh.surface_get_material(i)
				out.append(kind + (str(m.get_instance_id()) if m != null else "-"))
	if g.material_overlay != null:
		out.append("o" + str(g.material_overlay.get_instance_id()))
	if out.is_empty():
		out.append(kind)
	return out


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	while not _live.is_empty() and done(_live[0]):
		_live.pop_front()
	var all := Time.get_ticks_msec() - _t0 > MAX_S * 1000.0
	if not all and ((not _live.is_empty() and _live[0] != self) or (_gate.is_valid() and not _gate.call())):
		_frames = 0      # another warm-up's turn, or the scene isn't drawn this frame
		return
	if _pre_wait and not all:
		var left := WebBoot.prelink_left(_group)
		if left > 0 and Time.get_ticks_msec() - _t0 < PRELINK_MAX_S * 1000.0:
			return      # (every mesh held: the page's worker threads link this group's programs)
		_pre_wait = false
		_pre = WebBoot.prelinked()
		_frames = 0
		if _stats:
			print("[stats] warm %s: waited %d ms for the prelink (%d left; %s)" % [_group, Time.get_ticks_msec() - _t0, left, WebBoot.prelink_stats()])
	_frames += 1
	if _stats and ms > 1000.0:
		print("[stats] warm: last frame %d ms (%s, weight %d, %d left)" % [ms, get_parent().name, _w, _items.size()])
	# the budget is what the warm-up adds to a frame: on a slow CPU (a phone, 4x throttling) the
	# curtain's own frame is already near PRE_HI_MS, and an absolute budget left one mesh a frame
	# (a heist's warm-up ran ~26 s, into play). _base_ms: the shortest frame seen so far.
	if _frames > 2:
		_base_ms = minf(_base_ms, ms)
	var base := 0.0 if _base_ms > 1e8 else _base_ms
	var hi := (PRE_HI_MS if _pre else FRAME_HI_MS) + base
	if _frames > 1 and ms > hi * 3.0:
		_w = maxi(1, _w / 4)      # (a very long frame: far fewer next time, whatever was learnt before)
	elif _frames > 2:      # (the first frames carry the build itself)
		if ms > hi:
			_w = maxi(1, _w / 2)
		elif ms < (PRE_LO_MS if _pre else FRAME_LO_MS) + base:
			_w = mini(MAX_W, _w + 2)
	var added := 0
	var keep: Array = []
	var fresh_out := false
	var shown := 0
	for it in _items:
		var g = it[0]
		if is_instance_valid(g) and (g as Node).is_inside_tree() and (g as Node3D).is_visible_in_tree():
			shown += 1
	for it in _items:
		var g = it[0]
		if not is_instance_valid(g) or not (g as Node).is_inside_tree():
			continue
		if shown > 0 and not all and not (g as Node3D).is_visible_in_tree():
			keep.append(it)     # hidden: nothing to compile until it shows (the last ones go back together)
			continue
		var keys := _keys(g)
		var fresh := 0
		for k in keys:
			if not _seen.has(k):
				fresh += 1
		var wt := 1 + fresh * FRESH
		# one mesh with materials not drawn yet a frame: a new shader is 1-2 s of compiling on a
		# laptop's Intel GPU by itself (Direct3D), two in one frame froze the page past 2 s
		# (prelinked: new materials are cache hits, several go back a frame within the weight)
		if all or added == 0 or ((fresh == 0 or _pre) and (_pre or not fresh_out) and added + wt <= _w):
			fresh_out = fresh_out or fresh > 0
			if (g as GeometryInstance3D).layers == 0:     # (left alone if the game set its layers meanwhile)
				(g as GeometryInstance3D).layers = it[1]
			for k in keys:
				_seen[k] = true
			added += wt
			if fresh >= 4 and _stats:
				print("[stats] warm %s %s: %d new materials" % [(g as Node).get_class(), (g as Node).name, fresh])
		else:
			keep.append(it)
	_items = keep
	if _items.is_empty():
		_live.erase(self)
		if _stats:
			print("[stats] shader warm-up %d ms, %d frames, %d materials" % [Time.get_ticks_msec() - _t0, _frames, _seen.size()])
		queue_free()
