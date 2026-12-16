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
		h._add(h._box(Vector3(0.46, 0.4, 0.16)), steel, root, Vector3(0, BEAM_Y, 0.06))
		h._add(h._box(Vector3(0.5, 0.06, 0.2)), trim, root, Vector3(0, BEAM_Y + 0.22, 0.06))
		var lens := h._add(Cute.cyl(0.12, 0.14), h.glow_mat(cd, 3.0), root, Vector3(0, BEAM_Y, 0.17))
		lens.rotation.x = PI / 2
		var ring := h._add(Cute.torus(0.12, 0.16), dark, root, Vector3(0, BEAM_Y, 0.22))
		ring.rotation.x = PI / 2
		# a warning chevron strip under the lens
		h._add(h._box(Vector3(0.42, 0.05, 0.02)), Cute.toon(Color(0.95, 0.8, 0.1), Color(0.06, 0.06, 0.06), 10.0, 0.5), root,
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
		h._add(h._box(Vector3(1.3, 0.78, 0.07)), frame_m, pivot)
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.86, 0.93, 1.0)
		glass.metallic = 0.9
		glass.roughness = 0.04
		glass.emission_enabled = true
		glass.emission = Color(0.72, 0.86, 1.0)
		glass.emission_energy_multiplier = 0.7
		var shine := h.glow_mat(Color(1, 1, 1), 1.6)
		for side in [1.0, -1.0]:
			h._add(h._box(Vector3(1.18, 0.66, 0.01)), glass, pivot, Vector3(0, 0, 0.04 * side))
			for k in 2:     # two diagonal glints: it reads as a mirror, not a screen
				var gl := h._add(h._box(Vector3(0.05 + k * 0.05, 0.62, 0.004)), shine, pivot, Vector3(-0.3 + k * 0.16, 0, 0.047 * side))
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
			h._add(h._box(Vector3(0.5, 0.5, 0.1)), steel, n, Vector3(0, BEAM_Y, 0.05))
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
				var c := h._add(h._box(Vector3(1, 0.026, 0.026)), core, seg)
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var g := h._add(h._box(Vector3(1, 0.09, 0.09)), halo, seg)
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
			h._add(h._box(Vector3(0.52, 0.7, 0.07)), steel, n, Vector3(0, 1.05, 0.035))
			h._add(h._box(Vector3(0.4, 0.5, 0.02)), dark, n, Vector3(0, 1.03, 0.075))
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
			var line := h._add(h._box(Vector3(0.36, 0.012, 0.005)), _lamp(Color(0.35, 0.8, 1.0), 2.0), n, Vector3(0, 1.0, 0.09))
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
			h._add(h._box(Vector3(0.3, 0.46, 0.08)), steel, n, Vector3(0, 1.05, 0.04))
			h._add(h._box(Vector3(0.22, 0.03, 0.03)), dark, n, Vector3(0, 1.17, 0.085))     # the slot
			h._add(h._box(Vector3(0.18, 0.12, 0.012)), _lamp(Color(0.2, 0.55, 0.95), 0.6), n, Vector3(0, 1.0, 0.085))
			h._add(h._box(Vector3(0.1, 0.02, 0.014)), dark, n, Vector3(0, 1.02, 0.09))
			var led := _lamp(Gfx.DANGER, 2.0)
			h._add(Cute.sphere(0.028), led, n, Vector3(0.09, 1.24, 0.085))
			leds.append(led)
			var bar := h._add(h._box(Vector3(0.22, 0.025, 0.012)), _lamp(Gfx.GOOD, 2.5), n, Vector3(0, 0.88, 0.085))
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
			h._add(h._box(Vector3(0.66, 0.56, 0.16)), steel, n, Vector3(0, 1.1, 0.08))
			h._add(h._box(Vector3(0.7, 0.05, 0.18)), trim, n, Vector3(0, 1.4, 0.08))
			var sm := _lamp(Color(0.25, 0.45, 0.7), 0.7)
			h._add(h._box(Vector3(0.4, 0.22, 0.01)), sm, n, Vector3(-0.06, 1.2, 0.165))
			screens.append(sm)
			var l := h._label("", 32, Color(1, 1, 1), n, Vector3(-0.06, 1.2, 0.172), false)
			l.pixel_size = 0.0022
			labels.append(l)
			for x in [-0.14, 0.04]:
				var reel := Node3D.new()
				reel.position = Vector3(x, 0.98, 0.17)
				n.add_child(reel)
				var disc := h._add(Cute.cyl(0.07, 0.015), dark, reel)
				disc.rotation.x = PI / 2
				for k in 3:
					var sp := h._add(h._box(Vector3(0.012, 0.11, 0.02)), trim, reel)
					sp.rotation.z = k * PI / 3
				reels.append(reel)
			var bar := h._add(h._box(Vector3(0.42, 0.025, 0.01)), _lamp(Gfx.GOLD, 2.5), n, Vector3(-0.06, 0.87, 0.165))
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
			h._add(h._box(Vector3(0.42, 0.62, 0.12)), Cute.toon(Color(0.55, 0.57, 0.6), Color.WHITE, 0.0, 0.7), n, Vector3(0, 1.0, 0.06))
			h._add(h._box(Vector3(0.44, 0.04, 0.14)), Cute.toon(Color(0.95, 0.8, 0.1), Color(0.06, 0.06, 0.06), 10.0, 0.5), n,
				Vector3(0, 1.33, 0.06))
			h._add(h._box(Vector3(0.14, 0.3, 0.04)), dark, n, Vector3(0, 0.98, 0.13))
			var pivot := Node3D.new()
			pivot.position = Vector3(0, 0.98, 0.15)
			n.add_child(pivot)
			h._add(h._box(Vector3(0.06, 0.16, 0.05)), trim, pivot, Vector3(0, 0.08, 0.02))
			h._add(h._box(Vector3(0.1, 0.05, 0.07)), Cute.toon(Color(0.12, 0.12, 0.14)), pivot, Vector3(0, 0.16, 0.03))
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
			h._add(h._box(Vector3(0.8, 0.56, 0.05)), Cute.toon(Color(0.93, 0.92, 0.86), Color.WHITE, 0.0, 0.3), n, Vector3(0, 1.15, 0.025))
			h._add(h._box(Vector3(0.84, 0.04, 0.06)), steel, n, Vector3(0, 1.44, 0.03))
			# a little floor plan sketch: the hall and the box, in ink lines
			var ink := Cute.toon(Color(0.2, 0.25, 0.35))
			h._add(h._box(Vector3(0.6, 0.012, 0.006)), ink, n, Vector3(0, 1.32, 0.053))
			h._add(h._box(Vector3(0.012, 0.16, 0.006)), ink, n, Vector3(-0.3, 1.24, 0.053))
			h._add(h._box(Vector3(0.012, 0.16, 0.006)), ink, n, Vector3(0.3, 1.24, 0.053))
			var set: Array = []
			var cnt := group_fuses.size()
			for i in cnt:
				var x := (i - (cnt - 1) / 2.0) * 0.14
				h._add(h._box(Vector3(0.1, 0.16, 0.006)), Cute.toon(Color(0.7, 0.72, 0.75)), n, Vector3(x, 1.04, 0.052))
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
			h._add(h._box(Vector3(0.4, 0.5, 0.08)), steel, n, Vector3(0, 1.0, 0.04))
			var ring_m := _lamp(Gfx.GOLD, 0.2)
			var ring := h._add(Cute.torus(0.1, 0.135), ring_m, n, Vector3(0, 0.98, 0.09))
			ring.rotation.x = PI / 2
			rings.append(ring_m)
			var cap := h._add(Cute.cyl(0.095, 0.06), Cute.toon(Color(0.9, 0.3, 0.25), Color.WHITE, 0.0, 0.8), n, Vector3(0, 0.98, 0.1))
			cap.rotation.x = PI / 2
			caps.append(cap)
			# the step number as pips above the button (no digits: count the dots)
			var o: int = rl["order"]
			for i in o:
				h._add(Cute.sphere(0.022), trim, n, Vector3((i - (o - 1) / 2.0) * 0.06, 1.18, 0.085))
			h._icon(rl["ch"], n, Vector3(0, 0.78, 0.05), Vector3(PI / 2, 0, 0), 0.12)
		var r: Dictionary = rl
		h._coop.append(func(delta):
			var cn: Dictionary = dev.chains[r["ch"]]
			var lit: bool = bool(cn["done"]) or int(cn["timer"]) > 0
			var armed: bool = int(cn["stage"]) >= int(r["order"])
			var since: int = lv.tick - int(cn["last"])
			var left := 1.0 - float(since) / maxf(float(dev._gap_of(r["ch"], int(cn["stage"]) + 1)), 1.0)
			for m in rings:
				m.emission = Gfx.GOOD if lit else Gfx.GOLD
				m.emission_energy_multiplier = 3.0 if lit else ((1.0 + 2.5 * maxf(left, 0.0)) if armed else 0.2)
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
			h._add(h._box(Vector3(0.9, 0.06, 0.6)), Cute.toon(Color(0.55, 0.38, 0.24), Color.WHITE, 0.0, 0.5), root, Vector3(0, 0.62, 0))
			for x in [-0.38, 0.38]:
				for z in [-0.24, 0.24]:
					h._add(Cute.cyl(0.03, 0.62), Cute.toon(Color(0.4, 0.27, 0.17)), root, Vector3(x, 0.31, z))
			y0 = 0.65
		var body := Node3D.new()
		body.position = Vector3(0, y0, 0)
		root.add_child(body)
		h._add(h._box(Vector3(0.66, 0.34, 0.2)), Cute.toon(Color(0.95, 0.55, 0.62), Color.WHITE, 0.0, 0.6), body, Vector3(0, 0.17, 0))
		h._add(h._box(Vector3(0.2, 0.08, 0.012)), _lamp(Color(0.5, 0.9, 1.0), 0.8), body, Vector3(0, 0.27, 0.105))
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
			h._add(h._box(Vector3(0.012, 0.12, 0.012)), nm, nn, Vector3(0.04, 0.06, 0))
			h._add(h._box(Vector3(0.05, 0.012, 0.012)), nm, nn, Vector3(0.06, 0.12, 0)).rotation.z = -0.4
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
