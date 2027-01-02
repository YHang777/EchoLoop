class_name Devices3D
extends RefCounted
## The 3D props of the unlock devices (scripts/devices.gd, docs/DEVICES.md), built into a
## Heist3D. Visual only: every prop reads the sim state each frame and never writes it.
## Each device registers a per-frame updater in Heist3D._coop.

const BEAM_Y := 0.78        # m: height of the light beams (and the mirror panels / lenses)

var h: Heist3D
var lv: Level
var dev: Devices


static func build(heist: Heist3D, level: Level) -> void:
	if level.dev == null or level.dev.cells().is_empty():
		return
	var b := Devices3D.new()
	b.h = heist
	b.lv = level
	b.dev = level.dev
	b._build()


func _use_key() -> String:
	return GameSettings.inst().hint("p1_use")


func _lamp(col: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.08, 0.09)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _build() -> void:
	var steel := Cute.toon(Color(0.22, 0.23, 0.27), Color.WHITE, 0.0, 0.75)
	var dark := Cute.toon(Color(0.11, 0.12, 0.14), Color.WHITE, 0.0, 0.6)
	var trim := Cute.toon(Color(0.82, 0.84, 0.88), Color.WHITE, 0.0, 0.85)
	_build_beams(steel, dark, trim)
	_build_twins(steel, dark)
	_build_readers(steel, dark)
	_build_tapes(steel, dark, trim)
	_build_fuses(steel, dark, trim)
	_build_relays(steel, dark, trim)
	_build_radios(dark, trim)
	_build_belts(steel, dark, trim)
	_build_rings(steel, dark, trim)
	_build_scales(steel, dark, trim)


# ---------------------------------------------------------------- mirror relay

func _build_beams(steel: Material, dark: Material, trim: Material) -> void:
	var cd := Gfx.DANGER.lerp(Color(1.0, 0.3, 0.6), 0.4)     # the beam: a hot pink-red
	for e in dev.emitters:
		var d: Vector2i = e["dir"]
		var root := Node3D.new()
		root.position = Heist3D.c3(e["cell"]) + Vector3(d.x, 0, d.y) * (1.0 if lv.mounted.has(e["cell"]) else 0.0)
		root.rotation.y = atan2(float(d.x), float(d.y))
		h.add_child(root)
		if not lv.mounted.has(e["cell"]):
			h._add(Cute.cyl(0.22, BEAM_Y, 0.3), steel, root, Vector3(0, BEAM_Y / 2.0, 0))
		h._add(PropLib.bevel_box(Vector3(0.46, 0.4, 0.16)), steel, root, Vector3(0, BEAM_Y, 0.06))
		h._add(PropLib.bevel_box(Vector3(0.5, 0.06, 0.2)), trim, root, Vector3(0, BEAM_Y + 0.22, 0.06))
		var lens := h._add(Cute.cyl(0.12, 0.14), h.glow_mat(cd, 3.0), root, Vector3(0, BEAM_Y, 0.17))
		lens.rotation.x = PI / 2
		var ring := h._add(Cute.torus(0.12, 0.16), dark, root, Vector3(0, BEAM_Y, 0.22))
		ring.rotation.x = PI / 2
		# a warning chevron strip under the lens
		h._add(PropLib.bevel_box(Vector3(0.42, 0.05, 0.02)), Cute.toon(Color(0.95, 0.8, 0.1), Color(0.06, 0.06, 0.06), 10.0, 0.5), root,
			Vector3(0, BEAM_Y - 0.15, 0.15))
	for m in dev.mirrors:
		var root := Node3D.new()
		root.position = Heist3D.c3(m["cell"])
		h.add_child(root)
		# a round base and a short column, the panel on a pivot above
		h._add(Cute.cyl(0.42, 0.12, 0.48), dark, root, Vector3(0, 0.06, 0))
		h._add(Cute.cyl(0.07, BEAM_Y - 0.3), steel, root, Vector3(0, 0.12 + (BEAM_Y - 0.3) / 2.0, 0))
		var pivot := Node3D.new()
		pivot.position = Vector3(0, BEAM_Y, 0)
		root.add_child(pivot)
		var frame_m: Material = Cute.toon(Gfx.GOLD.darkened(0.15), Color.WHITE, 0.0, 0.95) if not m["fixed"] else steel
		h._add(PropLib.bevel_box(Vector3(1.3, 0.78, 0.07)), frame_m, pivot)
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.86, 0.93, 1.0)
		glass.metallic = 0.9
		glass.roughness = 0.04
		glass.emission_enabled = true
		glass.emission = Color(0.72, 0.86, 1.0)
		glass.emission_energy_multiplier = 0.7
		var shine := h.glow_mat(Color(1, 1, 1), 1.6)
		for side in [1.0, -1.0]:
			h._add(PropLib.bevel_box(Vector3(1.18, 0.66, 0.01)), glass, pivot, Vector3(0, 0, 0.04 * side))
			for k in 2:     # two diagonal glints: it reads as a mirror, not a screen
				var gl := h._add(PropLib.bevel_box(Vector3(0.05 + k * 0.05, 0.62, 0.004)), shine, pivot, Vector3(-0.3 + k * 0.16, 0, 0.047 * side))
				gl.rotation.z = 0.6
		if m["fixed"]:
			for x in [-0.6, 0.6]:
				for y in [-0.36, 0.36]:
					h._add(Cute.sphere(0.035), dark, pivot, Vector3(x, y, 0.05))
		else:
			# a springy crank on top: hold E to turn the pane
			h._add(Cute.cyl(0.03, 0.22), steel, pivot, Vector3(0, 0.54, 0))
			var knob := h._add(Cute.sphere(0.09), Cute.toon(Gfx.GOLD, Color.WHITE, 0.0, 0.9), pivot, Vector3(0, 0.68, 0))
			knob.scale = Vector3(1, 0.8, 1)
			for i in 3:
				h._add(Cute.torus(0.05, 0.08), steel, root, Vector3(0, 0.2 + i * 0.07, 0))
		var md: Dictionary = m
		pivot.rotation.y = _mirror_yaw(Devices.face(md))
		h._coop.append(func(delta):
			pivot.rotation.y = lerp_angle(pivot.rotation.y, _mirror_yaw(Devices.face(md)), minf(1.0, delta * 14.0)))
		if not m["fixed"]:
			h._hint(h, Heist3D.c3(m["cell"], 1.75), Gfx.TEXT, func():
				return ("TURN  [%s hold]" if md["spring"] else "FLIP  [%s]") % _use_key())
	for r in dev.receivers:
		for n in h._face_nodes(r["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.5, 0.5, 0.1)), steel, n, Vector3(0, BEAM_Y, 0.05))
			var ring := h._add(Cute.torus(0.13, 0.2), trim, n, Vector3(0, BEAM_Y, 0.11))
			ring.rotation.x = PI / 2
			var gem_m := _lamp(h._ch_color(r["ch"]), 0.3)
			var gem := h._add(Cute.sphere(0.12), gem_m, n, Vector3(0, BEAM_Y, 0.12))
			gem.scale = Vector3(1, 1, 0.6)
			h._icon(r["ch"], n, Vector3(0, BEAM_Y - 0.36, 0.06), Vector3(PI / 2, 0, 0), 0.14)
			var rd: Dictionary = r
			var col := h._ch_color(r["ch"])
			h._coop.append(func(_delta):
				gem_m.emission = cd if rd["lit"] else col
				gem_m.emission_energy_multiplier = (3.5 + sin(h._t * 12.0) * 0.6) if rd["lit"] else 0.3)
	# the beams themselves: a pool of glowing segments per emitter, rebuilt when the path changes
	var core := h.glow_mat(Color(1.0, 0.85, 0.9), 5.0)
	var halo := StandardMaterial3D.new()
	halo.albedo_color = Color(cd, 0.35)
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var root := Node3D.new()
	h.add_child(root)
	var pools: Array = []
	var sigs: Array = []
	var hits: Array = []
	for i in dev.emitters.size():
		pools.append([])
		sigs.append("")
		var hl := h._light(root, Vector3.ZERO, cd, 0.0, 2.2)
		hl.shadow_enabled = false
		hits.append(hl)
	h._coop.append(func(_delta):
		for i in mini(dev.beams.size(), pools.size()):
			var bm: Dictionary = dev.beams[i]
			var sig := "%s|%s" % [str(bm["cells"]), bm["stop"]]
			if sig == sigs[i]:
				continue
			sigs[i] = sig
			var pts := _beam_points(bm)
			var pool: Array = pools[i]
			while pool.size() < maxi(pts.size() - 1, 0):
				var seg := Node3D.new()
				root.add_child(seg)
				var c := h._add(PropLib.bevel_box(Vector3(1, 0.026, 0.026)), core, seg)
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var g := h._add(PropLib.bevel_box(Vector3(1, 0.09, 0.09)), halo, seg)
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pool.append(seg)
			for k in pool.size():
				var seg: Node3D = pool[k]
				seg.visible = k < pts.size() - 1
				if not seg.visible:
					continue
				var a: Vector3 = pts[k]
				var b: Vector3 = pts[k + 1]
				seg.position = (a + b) / 2.0
				seg.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
				seg.scale = Vector3(maxf(a.distance_to(b), 0.01), 1, 1)
			var hl: OmniLight3D = hits[i]
			hl.position = pts[-1] if pts.size() > 1 else Vector3(0, -10, 0)
			hl.light_energy = 0.9 if pts.size() > 1 else 0.0)


static func _mirror_yaw(o: String) -> float:
	match o:
		"/": return PI / 4
		"\\": return -PI / 4
		"o": return PI / 2
	return 0.0


## The beam as 3D points: the emitter lens, every mirror it turns at, and where it stops.
func _beam_points(bm: Dictionary) -> Array:
	var d: Vector2i = bm["dir"]
	var from: Vector2i = bm["from"]
	var start := Heist3D.c3(from, BEAM_Y) + Vector3(d.x, 0, d.y) * (1.0 if lv.mounted.has(from) else 0.3)
	var pts: Array = [start]
	var cells: Array = bm["cells"]
	if cells.is_empty():
		return pts
	for c in cells:
		var m = dev._mirror_at(c)
		if m != null:
			pts.append(Heist3D.c3(c, BEAM_Y))
			d = Devices.reflect(d, Devices.face(m))
			if d == Vector2i.ZERO:
				return pts
	var last: Vector2i = cells[-1]
	var stop: String = bm["stop"]
	var end := Heist3D.c3(last, BEAM_Y)
	match stop:
		"receiver":
			end -= Vector3(d.x, 0, d.y) * 0.85
		"wall":
			end += Vector3(d.x, 0, d.y) * 1.0
		"crate":
			end -= Vector3(d.x, 0, d.y) * 0.6
		"body":
			end -= Vector3(d.x, 0, d.y) * 0.3
	if dev._mirror_at(last) == null:
		pts.append(end)
	return pts


# ---------------------------------------------------------------- twin palm scanner

func _build_twins(steel: Material, dark: Material) -> void:
	for tw in dev.twins:
		var pads: Array = []
		var lamps: Array = []
		for n in h._face_nodes(tw["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.52, 0.7, 0.07)), steel, n, Vector3(0, 1.05, 0.035))
			h._add(PropLib.bevel_box(Vector3(0.4, 0.5, 0.02)), dark, n, Vector3(0, 1.03, 0.075))
			var pm := _lamp(Color(0.35, 0.8, 1.0), 0.5)
			var hand := Node3D.new()
			hand.position = Vector3(0, 0.97, 0.088)
			n.add_child(hand)
			h._add(Cute.sphere(0.085), pm, hand, Vector3.ZERO, Vector3(1, 1.1, 0.12))
			for i in 4:
				var f := h._add(Cute.capsule(0.022, 0.12 - absf(i - 1.5) * 0.02), pm, hand,
					Vector3(-0.06 + i * 0.04, 0.13 - absf(i - 1.5) * 0.012, 0))
				f.scale = Vector3(1, 1, 0.3)
				f.rotation.z = (i - 1.5) * -0.1
			var th := h._add(Cute.capsule(0.022, 0.09), pm, hand, Vector3(0.1, 0.0, 0))
			th.rotation.z = -0.9
			th.scale = Vector3(1, 1, 0.3)
			# a scan line that sweeps the glass while the panel waits for a palm
			var line := h._add(PropLib.bevel_box(Vector3(0.36, 0.012, 0.005)), _lamp(Color(0.35, 0.8, 1.0), 2.0), n, Vector3(0, 1.0, 0.09))
			pads.append([pm, line])
			var lm := _lamp(Gfx.GOLD, 0.2)
			h._add(Cute.sphere(0.035), lm, n, Vector3(0.19, 1.34, 0.08))
			lamps.append(lm)
			h._icon(tw["ch"], n, Vector3(0, 0.62, 0.07), Vector3(PI / 2, 0, 0), 0.14)
		var t: Dictionary = tw
		h._coop.append(func(_delta):
			var done: bool = lv.latched.has(t["ch"])
			var since: int = lv.tick - int(t["last"])
			var fresh := since >= 0 and since <= int(t["window"]) and String(t["who"]) != ""
			var col: Color = Gfx.GOOD if done else (Gfx.PLAYER.get(String(t["who"]), Gfx.TEXT) if fresh else Color(0.35, 0.8, 1.0))
			var k := 1.0 - float(since) / maxf(float(t["window"]), 1.0) if fresh else 0.0
			for p in pads:
				var pm: StandardMaterial3D = p[0]
				pm.emission = col
				pm.emission_energy_multiplier = 2.5 if done else (0.6 + 3.0 * k if fresh else 0.45 + 0.2 * sin(h._t * 3.0))
				var line: MeshInstance3D = p[1]
				line.visible = not done and not fresh
				line.position.y = 0.82 + 0.4 * (0.5 + 0.5 * sin(h._t * 2.4))
			for lm in lamps:
				lm.emission = Gfx.GOOD if done else Gfx.GOLD
				lm.emission_energy_multiplier = 3.0 if done else (3.0 * k if fresh else 0.2))
		h._hint(h, Heist3D.c3(tw["cell"], 1.75), h._ch_color(tw["ch"]), func():
			return "" if lv.latched.has(t["ch"]) else "PALM  [%s]" % _use_key())


# ---------------------------------------------------------------- keycard reader

func _build_readers(steel: Material, dark: Material) -> void:
	for r in dev.readers:
		var leds: Array = []
		var bars: Array = []
		for n in h._face_nodes(r["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.3, 0.46, 0.08)), steel, n, Vector3(0, 1.05, 0.04))
			h._add(PropLib.bevel_box(Vector3(0.22, 0.03, 0.03)), dark, n, Vector3(0, 1.17, 0.085))     # the slot
			h._add(PropLib.bevel_box(Vector3(0.18, 0.12, 0.012)), _lamp(Color(0.2, 0.55, 0.95), 0.6), n, Vector3(0, 1.0, 0.085))
			h._add(PropLib.bevel_box(Vector3(0.1, 0.02, 0.014)), dark, n, Vector3(0, 1.02, 0.09))
			var led := _lamp(Gfx.DANGER, 2.0)
			h._add(Cute.sphere(0.028), led, n, Vector3(0.09, 1.24, 0.085))
			leds.append(led)
			var bar := h._add(PropLib.bevel_box(Vector3(0.22, 0.025, 0.012)), _lamp(Gfx.GOOD, 2.5), n, Vector3(0, 0.88, 0.085))
			bars.append(bar)
			h._icon(r["ch"], n, Vector3(0, 0.72, 0.05), Vector3(PI / 2, 0, 0), 0.12)
		var rd: Dictionary = r
		h._coop.append(func(_delta):
			var on: bool = rd["on"]
			var k := float(rd["timer"]) / maxf(float(rd["hold"]), 1.0) if int(rd["timer"]) > 0 else (1.0 if on else 0.0)
			for led in leds:
				led.emission = Gfx.GOOD if on else Gfx.DANGER
				led.emission_energy_multiplier = 3.0 if on else 1.2 + 0.8 * sin(h._t * 3.0)
			for bar in bars:
				bar.visible = k > 0.0
				bar.scale.x = maxf(k, 0.01))
		h._hint(h, Heist3D.c3(r["cell"], 1.75), h._ch_color(r["ch"]), func():
			return "KEYCARD  [%s]" % _use_key())


## The keycard item (Heist3D._make_item calls this): a blue card with a chip and a stripe.
static func make_card(h3: Heist3D, spin: Node3D, root: Node3D) -> void:
	var card := h3._add(h3._box(Vector3(0.3, 0.19, 0.018)), Cute.toon(Color(0.22, 0.55, 0.95), Color.WHITE, 0.0, 0.7), spin)
	card.rotation.x = -0.2
	h3._add(h3._box(Vector3(0.3, 0.035, 0.022)), Cute.toon(Color(0.08, 0.09, 0.12)), card, Vector3(0, 0.05, 0))
	h3._add(h3._box(Vector3(0.06, 0.045, 0.024)), Cute.toon(Gfx.GOLD, Color.WHITE, 0.0, 0.95), card, Vector3(-0.08, -0.03, 0))
	h3._add(h3._box(Vector3(0.1, 0.012, 0.024)), Cute.toon(Color(0.9, 0.95, 1.0)), card, Vector3(0.06, -0.04, 0))
	# the clip on the guard's belt
	h3._add(Cute.torus(0.012, 0.03), Cute.toon(Color(0.75, 0.76, 0.8), Color.WHITE, 0.0, 0.9), card, Vector3(0, 0.1, 0)).rotation.x = PI / 2
	var l := h3._light(root, Vector3.ZERO, Color(0.3, 0.6, 1.0), 0.35, 1.2)
	l.shadow_enabled = false


# ---------------------------------------------------------------- tape loop terminal

func _build_tapes(steel: Material, dark: Material, trim: Material) -> void:
	for tp in dev.tapes:
		var reels: Array = []
		var screens: Array = []
		var bars: Array = []
		var labels: Array = []
		for n in h._face_nodes(tp["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.66, 0.56, 0.16)), steel, n, Vector3(0, 1.1, 0.08))
			h._add(PropLib.bevel_box(Vector3(0.7, 0.05, 0.18)), trim, n, Vector3(0, 1.4, 0.08))
			var sm := _lamp(Color(0.25, 0.45, 0.7), 0.7)
			h._add(PropLib.bevel_box(Vector3(0.4, 0.22, 0.01)), sm, n, Vector3(-0.06, 1.2, 0.165))
			screens.append(sm)
			var l := h._label("", 32, Color(1, 1, 1), n, Vector3(-0.06, 1.2, 0.172), false)
			l.pixel_size = 0.0034
			l.modulate = Color(0.06, 0.06, 0.08)     # dark ink on the lit screen (white / gold on gold read ~1.5:1)
			labels.append(l)
			for x in [-0.14, 0.04]:
				var reel := Node3D.new()
				reel.position = Vector3(x, 0.98, 0.17)
				n.add_child(reel)
				var disc := h._add(Cute.cyl(0.07, 0.015), dark, reel)
				disc.rotation.x = PI / 2
				for k in 3:
					var sp := h._add(PropLib.bevel_box(Vector3(0.012, 0.11, 0.02)), trim, reel)
					sp.rotation.z = k * PI / 3
				reels.append(reel)
			var bar := h._add(PropLib.bevel_box(Vector3(0.42, 0.025, 0.01)), _lamp(Gfx.GOLD, 2.5), n, Vector3(-0.06, 0.87, 0.165))
			bars.append(bar)
			h._add(Cute.sphere(0.03), _lamp(Gfx.DANGER, 1.5), n, Vector3(0.24, 1.26, 0.165))
		var t: Dictionary = tp
		h._coop.append(func(delta):
			var looping: bool = int(t["timer"]) > 0
			var hack: float = float(t["progress"]) / maxf(float(t["hack"]), 1.0)
			for reel in reels:
				reel.rotation.z -= delta * (9.0 if looping else (3.0 if hack > 0.0 else 0.4))
			for sm in screens:
				sm.emission = Gfx.GOOD if looping else (Gfx.GOLD if hack > 0.0 else Color(0.25, 0.45, 0.7))
				sm.emission_energy_multiplier = 1.4 if looping else 0.8
			for l in labels:
				if looping:
					l.text = "LOOP %d" % ceili(float(t["timer"]) / 60.0)
				elif hack > 0.0:
					l.text = "%d%%" % int(hack * 100.0)
				else:
					l.text = "REC"
			for bar in bars:
				var k := hack if hack > 0.0 else (float(t["timer"]) / maxf(float(t["loop"]), 1.0) if looping else 0.0)
				bar.visible = k > 0.0
				bar.scale.x = maxf(k, 0.01))
		h._hint(h, Heist3D.c3(tp["cell"], 1.75), h._ch_color(tp["ch"]), func():
			return "" if int(t["timer"]) > 0 else "LOOP TAPES  [%s hold]" % _use_key())


# ---------------------------------------------------------------- breaker: fuses + fuse map

func _build_fuses(steel: Material, dark: Material, trim: Material) -> void:
	for f in dev.fuses:
		var levers: Array = []
		var lamps: Array = []
		for n in h._face_nodes(f["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.42, 0.62, 0.12)), Cute.toon(Color(0.55, 0.57, 0.6), Color.WHITE, 0.0, 0.7), n, Vector3(0, 1.0, 0.06))
			h._add(PropLib.bevel_box(Vector3(0.44, 0.04, 0.14)), Cute.toon(Color(0.95, 0.8, 0.1), Color(0.06, 0.06, 0.06), 10.0, 0.5), n,
				Vector3(0, 1.33, 0.06))
			h._add(PropLib.bevel_box(Vector3(0.14, 0.3, 0.04)), dark, n, Vector3(0, 0.98, 0.13))
			var pivot := Node3D.new()
			pivot.position = Vector3(0, 0.98, 0.15)
			n.add_child(pivot)
			h._add(PropLib.bevel_box(Vector3(0.06, 0.16, 0.05)), trim, pivot, Vector3(0, 0.08, 0.02))
			h._add(PropLib.bevel_box(Vector3(0.1, 0.05, 0.07)), Cute.toon(Color(0.12, 0.12, 0.14)), pivot, Vector3(0, 0.16, 0.03))
			levers.append(pivot)
			var lm := _lamp(Gfx.GOLD, 0.2)
			h._add(Cute.sphere(0.03), lm, n, Vector3(0, 1.22, 0.125))
			lamps.append(lm)
			# the slot number as pips (the fuse map counts left to right the same way)
			for i in int(f["k"]) + 1:
				h._add(Cute.sphere(0.014), dark, n, Vector3(-0.15 + i * 0.04, 0.74, 0.125))
		var fd: Dictionary = f
		var grp: String = f["group"]
		h._coop.append(func(delta):
			var cut: bool = int(dev.breakers[grp]["timer"]) > 0
			var up: bool = fd["up"]
			for p in levers:
				p.rotation.x = lerp_angle(p.rotation.x, -0.4 if up else -2.7, minf(1.0, delta * 16.0))
			for lm in lamps:
				lm.emission = Gfx.DANGER if cut else Gfx.GOLD
				lm.emission_energy_multiplier = (2.0 if fmod(h._t, 0.8) < 0.4 else 0.1) if cut else (2.5 if up else 0.1))
		h._hint(h, Heist3D.c3(f["cell"], 1.75), Gfx.TEXT, func(): return "FUSE  [%s]" % _use_key())
	for fm in dev.fusemaps:
		var grp: String = fm["group"]
		var group_fuses: Array = dev.fuses.filter(func(x): return x["group"] == grp)
		group_fuses.sort_custom(func(a, b): return int(a["k"]) < int(b["k"]))
		var lamp_sets: Array = []
		for n in h._face_nodes(fm["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.8, 0.56, 0.05)), Cute.toon(Color(0.93, 0.92, 0.86), Color.WHITE, 0.0, 0.3), n, Vector3(0, 1.15, 0.025))
			h._add(PropLib.bevel_box(Vector3(0.84, 0.04, 0.06)), steel, n, Vector3(0, 1.44, 0.03))
			# a little floor plan sketch: the hall and the box, in ink lines
			var ink := Cute.toon(Color(0.2, 0.25, 0.35))
			h._add(PropLib.bevel_box(Vector3(0.6, 0.012, 0.006)), ink, n, Vector3(0, 1.32, 0.053))
			h._add(PropLib.bevel_box(Vector3(0.012, 0.16, 0.006)), ink, n, Vector3(-0.3, 1.24, 0.053))
			h._add(PropLib.bevel_box(Vector3(0.012, 0.16, 0.006)), ink, n, Vector3(0.3, 1.24, 0.053))
			var set: Array = []
			var cnt := group_fuses.size()
			for i in cnt:
				var x := (i - (cnt - 1) / 2.0) * 0.14
				h._add(PropLib.bevel_box(Vector3(0.1, 0.16, 0.006)), Cute.toon(Color(0.7, 0.72, 0.75)), n, Vector3(x, 1.04, 0.052))
				var lm := _lamp(Gfx.GOLD, 0.1)
				h._add(Cute.sphere(0.03), lm, n, Vector3(x, 1.08, 0.06))
				set.append(lm)
			lamp_sets.append(set)
		var cell: Vector2i = fm["cell"]
		h._coop.append(func(_delta):
			var close := h._viewer_reads(cell)     # the pattern is readable only up close (per viewer)
			for set in lamp_sets:
				for i in mini(set.size(), group_fuses.size()):
					var lm: StandardMaterial3D = set[i]
					var want: bool = group_fuses[i]["want"]
					lm.emission = Gfx.GOLD
					lm.emission_energy_multiplier = (3.0 if want else 0.05) if close else 0.25)


# ---------------------------------------------------------------- relay chain

func _build_relays(steel: Material, dark: Material, trim: Material) -> void:
	for rl in dev.relays:
		var rings: Array = []
		var caps: Array = []
		for n in h._face_nodes(rl["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.4, 0.5, 0.08)), steel, n, Vector3(0, 1.0, 0.04))
			var ring_m := _lamp(Gfx.GOLD, 1.0)
			var ring := h._add(Cute.torus(0.1, 0.135), ring_m, n, Vector3(0, 0.98, 0.09))
			ring.rotation.x = PI / 2
			rings.append(ring_m)
			var cap := h._add(Cute.cyl(0.095, 0.06), h._glow(Color(0.95, 0.28, 0.22), 1.1), n, Vector3(0, 0.98, 0.1))
			cap.rotation.x = PI / 2
			caps.append(cap)
			# the step number on a lit plate over the button (two small dots went unseen)
			h._add(PropLib.bevel_box(Vector3(0.3, 0.3, 0.05)), h._glow(Color(0.98, 0.8, 0.36), 0.9), n, Vector3(0, 1.42, 0.03))
			var num: Label3D = h._label(str(int(rl["order"])), 72, Color(0.1, 0.08, 0.06), n, Vector3(0, 1.42, 0.06), false)
			num.double_sided = false
			h._icon(rl["ch"], n, Vector3(0, 0.62, 0.02), Vector3(PI / 2, 0, 0), 0.2)
		var r: Dictionary = rl
		h._coop.append(func(delta):
			var cn: Dictionary = dev.chains[r["ch"]]
			var lit: bool = bool(cn["done"]) or int(cn["timer"]) > 0
			var armed: bool = int(cn["stage"]) >= int(r["order"])
			var since: int = lv.tick - int(cn["last"])
			var left := 1.0 - float(since) / maxf(float(dev._gap_of(r["ch"], int(cn["stage"]) + 1)), 1.0)
			for m in rings:
				m.emission = Gfx.GOOD if lit else Gfx.GOLD
				m.emission_energy_multiplier = 3.0 if lit else ((1.0 + 2.5 * maxf(left, 0.0)) if armed else 1.0)      # (findable in an unlit room)
			for cap in caps:
				cap.position.z = lerpf(cap.position.z, 0.085 if armed or lit else 0.1, minf(1.0, delta * 20.0)))
		h._hint(h, Heist3D.c3(rl["cell"], 1.75), h._ch_color(rl["ch"]), func(): return "SWITCH  [%s]" % _use_key())


# ---------------------------------------------------------------- radio

func _build_radios(dark: Material, trim: Material) -> void:
	for ro in dev.radios:
		var root := Node3D.new()
		var f: Vector2i = ro["front"] - ro["cell"]
		root.position = Heist3D.c3(ro["cell"]) + Vector3(f.x, 0, f.y) * (1.12 if lv.mounted.has(ro["cell"]) else 0.0)
		root.rotation.y = atan2(float(f.x), float(f.y))
		root.name = "radio_%d_%d" % [ro["cell"].x, ro["cell"].y]
		h.add_child(root)
		var y0 := 0.85 if lv.mounted.has(ro["cell"]) else 0.0
		if not lv.mounted.has(ro["cell"]):
			# a little side table
			h._add(PropLib.bevel_box(Vector3(0.9, 0.06, 0.6)), Cute.toon(Color(0.55, 0.38, 0.24), Color.WHITE, 0.0, 0.5), root, Vector3(0, 0.62, 0))
			for x in [-0.38, 0.38]:
				for z in [-0.24, 0.24]:
					h._add(Cute.cyl(0.03, 0.62), Cute.toon(Color(0.4, 0.27, 0.17)), root, Vector3(x, 0.31, z))
			y0 = 0.65
		var body := Node3D.new()
		body.position = Vector3(0, y0, 0)
		root.add_child(body)
		h._add(PropLib.bevel_box(Vector3(0.66, 0.34, 0.2)), Cute.toon(Color(0.95, 0.55, 0.62), Color.WHITE, 0.0, 0.6), body, Vector3(0, 0.17, 0))
		h._add(PropLib.bevel_box(Vector3(0.2, 0.08, 0.012)), _lamp(Color(0.5, 0.9, 1.0), 0.8), body, Vector3(0, 0.27, 0.105))
		var cones: Array = []
		for x in [-0.2, 0.2]:
			var cone := h._add(Cute.cyl(0.1, 0.03), dark, body, Vector3(x, 0.15, 0.1))
			cone.rotation.x = PI / 2
			h._add(Cute.sphere(0.035), trim, body, Vector3(x, 0.15, 0.12))
			cones.append(cone)
		var handle := h._add(Cute.torus(0.2, 0.235), trim, body, Vector3(0, 0.34, 0))
		handle.rotation.x = PI / 2
		handle.scale = Vector3(1.2, 1, 0.6)
		var ant := h._add(Cute.cyl(0.008, 0.4), trim, body, Vector3(0.26, 0.5, -0.05))
		ant.rotation.z = -0.35
		# music notes that float up while it plays
		var notes: Array = []
		var nm := h.glow_mat(Color(1.0, 0.75, 0.9), 2.5)
		for i in 3:
			var nn := Node3D.new()
			body.add_child(nn)
			h._add(Cute.sphere(0.04), nm, nn, Vector3.ZERO, Vector3(1.2, 0.9, 0.6))
			h._add(PropLib.bevel_box(Vector3(0.012, 0.12, 0.012)), nm, nn, Vector3(0.04, 0.06, 0))
			h._add(PropLib.bevel_box(Vector3(0.05, 0.012, 0.012)), nm, nn, Vector3(0.06, 0.12, 0)).rotation.z = -0.4
			notes.append(nn)
		var r: Dictionary = ro
		h._coop.append(func(_delta):
			var on: bool = r["on"]
			for i in notes.size():
				var nn: Node3D = notes[i]
				nn.visible = on
				if on:
					var k := fmod(h._t * 0.6 + i / 3.0, 1.0)
					nn.position = Vector3(sin(k * 6.0 + i) * 0.25, 0.45 + k * 0.9, 0.05)
					nn.scale = Vector3.ONE * (1.0 - absf(k - 0.5)) * 1.4
			for c in cones:
				c.scale = Vector3.ONE * ((1.0 + 0.15 * absf(sin(h._t * 14.0))) if on else 1.0))
		h._hint(h, Heist3D.c3(ro["cell"], 1.75), Gfx.TEXT, func():
			return ("RADIO OFF  [%s]" if r["on"] else "RADIO  [%s]") % _use_key())


# ---------------------------------------------------------------- mail belt

const BELT_Y := 0.16        # m: top of the belt
const SLATS := 4            # slats per cell


func _build_belts(steel: Material, dark: Material, trim: Material) -> void:
	if dev.belts.is_empty():
		return
	var rubber := Cute.toon(Color(0.13, 0.13, 0.15), Color.WHITE, 0.0, 0.2)
	var slat_m := Cute.toon(Color(0.42, 0.44, 0.5), Color.WHITE, 0.0, 0.6)
	var hazard := Cute.toon(Color(0.95, 0.8, 0.1), Color(0.06, 0.06, 0.06), 10.0, 0.5)
	var arrow_m := h.glow_mat(Color(0.55, 0.85, 1.0), 0.9)
	var movers: Array = []          # [slat, belt dict, base offset]
	for c in dev.belts:
		var b: Dictionary = dev.belts[c]
		var d: Vector2i = b["dir"]
		var root := Node3D.new()
		root.position = Heist3D.c3(c)
		root.rotation.y = atan2(float(d.x), float(d.y))     # local +z runs along the belt
		h.add_child(root)
		if b["slot"]:
			_belt_slot(c, b, dark, hazard)
			continue
		var prev_belt := dev.belts.has(c - d) or _feeds(c)
		var len := 2.0
		if b["end"]:
			# the drop tray: a shallow bin with a lip, open toward the incoming belt
			h._add(PropLib.bevel_box(Vector3(1.5, 0.06, 1.5)), steel, root, Vector3(0, 0.03, 0.1))
			for s in [-1.0, 1.0]:
				h._add(PropLib.bevel_box(Vector3(0.08, 0.26, 1.5)), trim, root, Vector3(0.75 * s, 0.13, 0.1))
			h._add(PropLib.bevel_box(Vector3(1.58, 0.3, 0.08)), trim, root, Vector3(0, 0.15, 0.86))
			h._add(PropLib.bevel_box(Vector3(1.58, 0.05, 0.1)), hazard, root, Vector3(0, 0.32, 0.86))
			# a little lamp on the back lip lights up while something waits in the tray
			var lm := _lamp(Gfx.GOLD, 0.2)
			h._add(Cute.sphere(0.07), lm, root, Vector3(0.55, 0.38, 0.86))
			var cc: Vector2i = c
			h._coop.append(func(_delta):
				var full := false
				for it in lv.items:
					if not it["gone"] and it["carrier"] == null and Level.cell_of(it["pos"]) == cc:
						full = true
				lm.emission_energy_multiplier = (2.5 + sin(h._t * 6.0)) if full else 0.2)
			if prev_belt:
				h._add(PropLib.bevel_box(Vector3(1.4, 0.1, 0.5)), rubber, root, Vector3(0, BELT_Y - 0.05, -0.75))
			continue
		# the bed: a rubber belt between two steel side rails, with rollers at the ends
		h._add(PropLib.bevel_box(Vector3(1.36, 0.1, len)), rubber, root, Vector3(0, BELT_Y - 0.05, 0))
		for s in [-1.0, 1.0]:
			h._add(PropLib.bevel_box(Vector3(0.12, 0.24, len)), steel, root, Vector3(0.74 * s, 0.12, 0))
			h._add(PropLib.bevel_box(Vector3(0.14, 0.03, len)), hazard, root, Vector3(0.74 * s, 0.25, 0))
		for z in [-0.95, 0.95]:
			var roller := h._add(Cute.cyl(0.06, 1.38), dark, root, Vector3(0, BELT_Y - 0.06, z))
			roller.rotation.z = PI / 2
		# a faint arrow painted on the rail top, pointing the way things ride
		for s in [-1.0, 1.0]:
			var ar := h._add(PropLib.bevel_box(Vector3(0.025, 0.012, 0.2)), arrow_m, root, Vector3(0.74 * s - 0.04, 0.27, 0.0))
			ar.rotation.y = 0.6
			var ar2 := h._add(PropLib.bevel_box(Vector3(0.025, 0.012, 0.2)), arrow_m, root, Vector3(0.74 * s + 0.04, 0.27, 0.0))
			ar2.rotation.y = -0.6
		for i in SLATS:
			var sl := h._add(PropLib.bevel_box(Vector3(1.3, 0.025, 0.12)), slat_m, root, Vector3(0, BELT_Y + 0.01, 0))
			sl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			movers.append([sl, b, float(i) / SLATS])
	if movers.is_empty():
		return
	h._coop.append(func(delta):
		for m in movers:
			var b: Dictionary = m[1]
			if not dev.belt_running(b):
				continue
			# slats travel at the belt's speed (px / tick -> m / s: x 60 / 16), wrapping every cell
			m[2] = fmod(float(m[2]) + delta * float(b["speed"]) * 60.0 / 16.0 / 2.0, 1.0)
			(m[0] as Node3D).position.z = -1.0 + float(m[2]) * 2.0)


## A belt cell that feeds this one from the side (a corner).
func _feeds(c: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if dev.belts.has(c + d) and dev.belts[c + d]["dir"] == -d:
			return true
	return false


## The slot where a belt goes through a wall: a dark hatch with rubber flaps on each side.
func _belt_slot(c: Vector2i, b: Dictionary, dark: Material, hazard: Material) -> void:
	var flap := Cute.toon(Color(0.08, 0.08, 0.09), Color.WHITE, 0.0, 0.15)
	var hole := StandardMaterial3D.new()
	hole.albedo_color = Color(0.01, 0.01, 0.012)
	hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var d: Vector2i = b["dir"]
	for side in [-d, d]:
		var n := Node3D.new()
		n.position = Heist3D.c3(c) + Vector3(side.x, 0, side.y) * 1.0
		n.rotation.y = atan2(float(side.x), float(side.y))
		h.add_child(n)
		h._add(PropLib.bevel_box(Vector3(1.4, 0.62, 0.02)), hole, n, Vector3(0, 0.36, 0.012))
		h._add(PropLib.bevel_box(Vector3(1.6, 0.09, 0.08)), hazard, n, Vector3(0, 0.72, 0.03))
		for s in [-1.0, 1.0]:
			h._add(PropLib.bevel_box(Vector3(0.09, 0.72, 0.08)), hazard, n, Vector3(0.76 * s, 0.36, 0.03))
		for i in 6:      # rubber flap strips
			var f := h._add(PropLib.bevel_box(Vector3(0.2, 0.5, 0.015)), flap, n, Vector3(-0.58 + i * 0.232, 0.42, 0.04))
			f.rotation.z = 0.02 * (i - 2.5)
		# the belt pokes out of the hatch to meet the floor belt
		h._add(PropLib.bevel_box(Vector3(1.36, 0.1, 0.3)), dark, n, Vector3(0, BELT_Y - 0.05, 0.12))


# ---------------------------------------------------------------- cryptex rings

## Notch glyph: notch 0 is a bar (rest), notch i is i pips. The sight glass uses the same.
func _notch_glyph(parent: Node3D, mat: Material, i: int, pos: Vector3, sz: float) -> void:
	if i == 0:
		h._add(PropLib.bevel_box(Vector3(sz * 2.2, sz * 0.7, 0.012)), mat, parent, pos)
		return
	for p in i:
		var x := (p - (i - 1) / 2.0) * sz * 1.25 if i <= 3 else ((p % 3) - (mini(i, 3) - 1) / 2.0) * sz * 1.25
		var y := 0.0 if i <= 3 else (sz * 0.65 if p < 3 else -sz * 0.65)
		h._add(Cute.sphere(sz * 0.5), mat, parent, pos + Vector3(x, y, 0), Vector3(1, 1, 0.4))


func _build_rings(steel: Material, dark: Material, trim: Material) -> void:
	var brass := Cute.toon(Color(0.86, 0.66, 0.28), Color(1, 0.92, 0.6), 0.0, 0.95)
	var ink := Cute.toon(Color(0.16, 0.12, 0.08))
	for r in dev.rings:
		var cx: Dictionary = dev.cryptexes[r["group"]]
		var nn: int = cx["notches"]
		var dials: Array = []
		var lamps: Array = []
		for n in h._face_nodes(r["cell"]):
			h._add(PropLib.bevel_box(Vector3(0.78, 0.86, 0.1)), steel, n, Vector3(0, 1.12, 0.05))
			h._add(PropLib.bevel_box(Vector3(0.82, 0.05, 0.12)), trim, n, Vector3(0, 1.57, 0.05))
			var face := h._add(Cute.cyl(0.33, 0.04), Cute.toon(Color(0.93, 0.9, 0.8), Color.WHITE, 0.0, 0.3), n, Vector3(0, 1.1, 0.11))
			face.rotation.x = PI / 2
			# the ring itself turns: notch glyphs round its rim, the current one under the pointer
			var dial := Node3D.new()
			dial.position = Vector3(0, 1.1, 0.14)
			n.add_child(dial)
			var rim := h._add(Cute.torus(0.25, 0.33), brass, dial)
			rim.rotation.x = PI / 2
			for i in nn:
				var a := TAU * i / nn
				var g := Node3D.new()
				g.position = Vector3(sin(a) * 0.2, cos(a) * 0.2, 0.0)
				g.rotation.z = -a
				dial.add_child(g)
				_notch_glyph(g, ink, i, Vector3.ZERO, 0.042)
			var hub := h._add(Cute.cyl(0.07, 0.06), brass, dial)
			hub.rotation.x = PI / 2
			# a knurled grip so it reads as something you turn
			for i in 8:
				var kn := h._add(PropLib.bevel_box(Vector3(0.03, 0.05, 0.05)), dark, dial, Vector3(sin(TAU * i / 8) * 0.34, cos(TAU * i / 8) * 0.34, 0))
				kn.rotation.z = -TAU * i / 8
			dials.append(dial)
			# the pointer (a red tab) at the top
			var ptr := h._add(PropLib.bevel_box(Vector3(0.07, 0.09, 0.05)), Cute.toon(Gfx.DANGER), n, Vector3(0, 1.49, 0.15))
			ptr.rotation.z = PI / 4
			# the spring lamp: lit while the ring is turned, fading as it creeps back
			var lm := _lamp(Gfx.GOLD, 0.2)
			h._add(Cute.sphere(0.04), lm, n, Vector3(0.3, 1.47, 0.12))
			lamps.append(lm)
			# which ring this is: pips under the panel (the sight glass counts the same way)
			for i in int(r["k"]) + 1:
				h._add(Cute.sphere(0.02), trim, n, Vector3((i - int(r["k"]) / 2.0) * 0.06, 0.74, 0.11))
			h._icon(r["ch"], n, Vector3(-0.28, 0.76, 0.1), Vector3(PI / 2, 0, 0), 0.1)
		var rd: Dictionary = r
		h._coop.append(func(delta):
			var target := -TAU * float(rd["pos"]) / float(nn)      # the current notch rolls up under the pointer
			for dial in dials:
				dial.rotation.z = lerp_angle(dial.rotation.z, -target, minf(1.0, delta * 12.0))
			var done: bool = cx["done"]
			var since := lv.tick - int(rd["last"])
			var k := 1.0 - float(since) / maxf(float(cx["back"]), 1.0) if int(rd["pos"]) != 0 else 0.0
			for lm in lamps:
				lm.emission = Gfx.GOOD if done else Gfx.GOLD
				lm.emission_energy_multiplier = 3.0 if done else (0.4 + 2.6 * clampf(k, 0.0, 1.0) if k > 0.0 else 0.15))
		h._hint(h, Heist3D.c3(r["cell"], 1.85), h._ch_color(r["ch"]), func():
			return "" if cx["done"] else "RING  [%s]" % _use_key())
	for s in dev.sights:
		var grp: String = s["group"]
		if not dev.cryptexes.has(grp):
			continue
		var cx: Dictionary = dev.cryptexes[grp]
		var nn: int = cx["notches"]
		var mine: Array = dev.rings.filter(func(x): return x["group"] == grp)
		mine.sort_custom(func(a, b): return int(a["k"]) < int(b["k"]))
		var glyph_sets: Array = []
		var fogs: Array = []
		for n in h._face_nodes(s["cell"]):
			# a brass porthole with a thick lens: the notches show only when you lean in close
			var w := 0.2 + 0.24 * mine.size()
			h._add(PropLib.bevel_box(Vector3(w + 0.16, 0.6, 0.1)), steel, n, Vector3(0, 1.1, 0.05))
			var frame := h._add(PropLib.bevel_box(Vector3(w, 0.42, 0.04)), brass, n, Vector3(0, 1.1, 0.11))
			frame.scale = Vector3.ONE
			h._add(PropLib.bevel_box(Vector3(w - 0.06, 0.34, 0.02)), Cute.toon(Color(0.93, 0.9, 0.8), Color.WHITE, 0.0, 0.3), n, Vector3(0, 1.1, 0.13))
			var set: Array = []
			for i in mine.size():
				var x := (i - (mine.size() - 1) / 2.0) * 0.24
				var g := Node3D.new()
				g.position = Vector3(x, 1.14, 0.145)
				n.add_child(g)
				_notch_glyph(g, ink, int(mine[i]["want"]), Vector3.ZERO, 0.03)
				set.append(g)
				var lens := h._add(Cute.torus(0.085, 0.1), brass, n, Vector3(x, 1.14, 0.14))     # each ring's little window
				lens.rotation.x = PI / 2
				for p in i + 1:     # ring number, as on the ring panels
					h._add(Cute.sphere(0.015), trim, n, Vector3(x + (p - i / 2.0) * 0.04, 0.98, 0.14))
			glyph_sets.append(set)
			var fog_m := StandardMaterial3D.new()
			fog_m.albedo_color = Color(0.75, 0.85, 0.95, 0.92)
			fog_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fog_m.emission_enabled = true
			fog_m.emission = Color(0.6, 0.75, 0.9)
			fog_m.emission_energy_multiplier = 0.25
			var fog := h._add(PropLib.bevel_box(Vector3(w - 0.06, 0.3, 0.01)), fog_m, n, Vector3(0, 1.14, 0.16))
			fogs.append(fog)
			# a little eye-cup on top: lean in here
			var cup := h._add(Cute.torus(0.04, 0.07), brass, n, Vector3(0, 1.45, 0.12))
			cup.rotation.x = PI / 2
		var cell: Vector2i = s["cell"]
		h._coop.append(func(_delta):
			var close := h._viewer_reads(cell)       # per viewer, like the fuse map and the notes
			for set in glyph_sets:
				for g in set:
					(g as Node3D).visible = close
			for f in fogs:
				(f as Node3D).visible = not close)


# ---------------------------------------------------------------- floor scale

func _build_scales(steel: Material, dark: Material, trim: Material) -> void:
	var plate_m := Cute.toon(Color(0.6, 0.63, 0.68), Color.WHITE, 0.0, 0.85)
	var tread := Cute.toon(Color(0.45, 0.48, 0.53), Color.WHITE, 0.0, 0.7)
	for grp in dev.scales:
		var sg: Dictionary = dev.scales[grp]
		var plates: Array = []
		var edge_m := _lamp(Color(0.35, 0.8, 1.0), 0.6)
		for c in sg["cells"]:
			var root := Node3D.new()
			root.position = Heist3D.c3(c)
			h.add_child(root)
			h._add(PropLib.bevel_box(Vector3(1.98, 0.04, 1.98)), dark, root, Vector3(0, 0.02, 0))
			var pl := Node3D.new()
			root.add_child(pl)
			h._add(PropLib.bevel_box(Vector3(1.84, 0.06, 1.84)), plate_m, pl, Vector3(0, 0.05, 0))
			for i in 3:          # diamond tread
				for j in 3:
					var tb := h._add(PropLib.bevel_box(Vector3(0.22, 0.02, 0.06)), tread, pl, Vector3(-0.6 + i * 0.6, 0.085, -0.6 + j * 0.6))
					tb.rotation.y = PI / 4 if (i + j) % 2 == 0 else -PI / 4
			# a glowing seam round each plate: blue when calm, amber when it strains, red when it tipped
			for s in [-1.0, 1.0]:
				h._add(PropLib.bevel_box(Vector3(1.9, 0.02, 0.03)), edge_m, root, Vector3(0, 0.05, 0.94 * s))
				h._add(PropLib.bevel_box(Vector3(0.03, 0.02, 1.9)), edge_m, root, Vector3(0.94 * s, 0.05, 0))
			plates.append(pl)
		# the gauge: on a wall next to the plates if there is one, else on a post
		var gauge := _gauge_node(sg["cells"], steel)
		var face := h._add(Cute.cyl(0.32, 0.04), Cute.toon(Color(0.96, 0.95, 0.9), Color.WHITE, 0.0, 0.3), gauge, Vector3(0, 0, 0.06))
		face.rotation.x = PI / 2
		var rim := h._add(Cute.torus(0.31, 0.36), trim, gauge, Vector3(0, 0, 0.06))
		rim.rotation.x = PI / 2
		# the scale's marks: a green arc up to the limit, red beyond it (one tick per weight unit)
		var top := int(sg["max"]) + 3
		for u in top + 1:
			var a := _gauge_angle(float(u), top)
			var col := Gfx.GOOD if u <= int(sg["max"]) else Gfx.DANGER
			var tk := h._add(PropLib.bevel_box(Vector3(0.03, 0.08 if u % 2 == 0 else 0.05, 0.01)), Cute.toon(col), gauge,
				Vector3(sin(a) * 0.24, cos(a) * 0.24, 0.09))
			tk.rotation.z = -a
		for u in range(int(sg["max"]) + 1, top + 1):
			var a := _gauge_angle(float(u) - 0.5, top)
			var zone := h._add(PropLib.bevel_box(Vector3(0.09, 0.04, 0.008)), Cute.toon(Gfx.DANGER.lerp(Color.WHITE, 0.3)), gauge,
				Vector3(sin(a) * 0.17, cos(a) * 0.17, 0.088))
			zone.rotation.z = -a
		# one loaf-shaped pip per body the scale takes before it strains (a body is 2)
		var loaves := maxi(1, int(sg["max"]) / Devices.BODY_W)
		for i in loaves:
			h._add(Cute.sphere(0.035), Cute.toon(Color(0.98, 0.95, 0.86)), gauge, Vector3((i - (loaves - 1) / 2.0) * 0.08, -0.13, 0.09), Vector3(1.05, 0.85, 0.5))
		var needle := Node3D.new()
		needle.position = Vector3(0, 0, 0.1)
		gauge.add_child(needle)
		h._add(PropLib.bevel_box(Vector3(0.025, 0.24, 0.012)), Cute.toon(Color(0.12, 0.12, 0.14)), needle, Vector3(0, 0.1, 0))
		h._add(Cute.sphere(0.035), Cute.toon(Color(0.12, 0.12, 0.14)), needle)
		var lamp := _lamp(Gfx.DANGER, 0.1)
		h._add(Cute.sphere(0.06), lamp, gauge, Vector3(0, 0.42, 0.04))
		var g: Dictionary = sg
		h._coop.append(func(delta):
			var wv := float(g["weight"])
			needle.rotation.z = lerp_angle(needle.rotation.z, -_gauge_angle(minf(wv, float(top)), top), minf(1.0, delta * 10.0))
			var strain: bool = int(g["over"]) > 0
			var tipped: bool = g["tripped"]
			edge_m.emission = Gfx.DANGER if tipped else (Gfx.GOLD if strain else Color(0.35, 0.8, 1.0))
			edge_m.emission_energy_multiplier = (1.5 + sin(h._t * 10.0)) if tipped else (2.5 if strain else 0.6 + 0.25 * minf(wv, 3.0))
			lamp.emission_energy_multiplier = (3.0 if fmod(h._t, 0.5) < 0.25 else 0.3) if tipped else (2.0 if strain else 0.1)
			for pl in plates:
				(pl as Node3D).position.y = lerpf((pl as Node3D).position.y, -0.035 * minf(wv, float(top)) / float(top), minf(1.0, delta * 8.0)))


## Gauge needle angle (radians from straight up) for a weight on a dial that reads 0..top.
static func _gauge_angle(wv: float, top: int) -> float:
	return lerpf(-2.2, 2.2, clampf(wv / maxf(float(top), 1.0), 0.0, 1.0))


func _gauge_node(cells: Array, steel: Material) -> Node3D:
	var n := Node3D.new()
	h.add_child(n)
	for c in cells:
		for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var wc: Vector2i = c + d
			if lv.tile_at(wc) == Level.WALL and not lv.mounted.has(wc) and not dev.belts.has(wc) and not lv._door_at.has(wc):
				n.position = Heist3D.c3(c) + Vector3(d.x, 0, d.y) * 1.0 + Vector3(0, 1.45, 0)
				n.rotation.y = atan2(float(-d.x), float(-d.y))
				h._add(PropLib.bevel_box(Vector3(0.84, 0.9, 0.06)), steel, n, Vector3(0, 0, 0.0))
				return n
	# no wall beside it: a post at the first plate's corner
	var c0: Vector2i = cells[0]
	n.position = Heist3D.c3(c0) + Vector3(-0.8, 1.45, -0.8)
	h._add(Cute.cyl(0.05, 1.45), steel, n, Vector3(0, -0.72, -0.05))
	return n
