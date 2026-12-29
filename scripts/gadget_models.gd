class_name GadgetModels
extends RefCounted
## The crew's gadgets as 3D models, and the shared effect materials their VFX draw with.
## Presentation only: nothing here reads or writes the simulation.
##
## Design language: rounded, toy-like housings in matte-gloss charcoal (BODY), a crew-gold
## trim on every one (rings, bezels, screws: Gfx.GOLD), rubber grips, and one per-gadget
## ACCENT colour for its glow parts (LEDs, cores, screens) and the colour of its effects,
## icon details and HUD sweep. Built from PropMesh primitives (bevelled boxes, lathes,
## tori) into the shared PropMesh slot materials (gloss, gold, matte, brushed, glass,
## glow:<accent>), so every model is one ArrayMesh of a few surfaces (< 3k triangles,
## gadgets_test checks), cached, and batches with the props.
##
## Units: metres, ~0.2 m long (the crew's mitten is ~0.19 m), standing on y = 0, the
## business end towards -Z. Heist3D.PROP_K is not applied here: callers scale.
##
## FX materials (shared, one ShaderMaterial per kind; per-instance colour / age / size go
## through instance uniforms, so a hundred effects never duplicate a material):
##   burst  billboard particle cloud (sparks, sparkles, motes, pull-in), animated on the GPU
##   ring   soft floor ring / disc / dashes / ripples (range indicators, shockwaves, sound rings)
##   holo   fresnel + scanlines (domes, beams, holo screens, shimmer)
##   arc    jittering electric ribbon (EMP / jammer arcs, magnet field lines, dart streaks)
##   cable  sagging, humming rope (grapple line)
##   smoke  billowing lit-edge smoke puffs (gear_fx.gd)

const BODY := Color(0.2, 0.205, 0.235)       # charcoal-slate toy plastic
const BODY_HI := Color(0.32, 0.33, 0.37)
const RUBBER := Color(0.07, 0.07, 0.075)
const STEEL := Color(0.72, 0.74, 0.78)
const EGG := Color(0.97, 0.92, 0.8)
const KRAFT := Color(0.7, 0.53, 0.33)

## Per-gadget accent (glow parts, effects, icon detail, HUD sweep).
const ACCENT := {
	"smoke_charge": Color(0.62, 0.76, 0.95),
	"door_wedge": Color(1.0, 0.6, 0.22),
	"decoy_egg": Color(1.0, 0.84, 0.3),
	"emp_puck": Color(0.35, 0.72, 1.0),
	"tranq_dart": Color(0.4, 1.0, 0.72),
	"grapple_line": Color(1.0, 0.45, 0.32),
	"bump_key": Color(1.0, 0.72, 0.25),
	"sticky_cam": Color(1.0, 0.3, 0.32),
	"speed_skates": Color(0.3, 0.95, 1.0),
	"cardboard_box": Color(0.95, 0.75, 0.45),
	"echo_anchor": Color(0.7, 0.55, 1.0),
	"ghost_veil": Color(0.78, 0.68, 1.0),
	"magnet_glove": Color(1.0, 0.32, 0.38),
	"signal_jammer": Color(1.0, 0.55, 0.25),
	"sticky_goo": Color(0.5, 1.0, 0.35),
	"laser_pointer": Color(1.0, 0.25, 0.3),
}
## fx entry kind (gear.fx "k") -> gadget id
const FX_ID := {"decoy": "decoy_egg", "emp": "emp_puck", "dart": "tranq_dart", "line": "grapple_line",
	"cam": "sticky_cam", "anchor": "echo_anchor", "veil": "ghost_veil", "magnet": "magnet_glove",
	"jam": "signal_jammer", "goo": "sticky_goo", "dot": "laser_pointer"}
## Thrown / aimed gadgets: hold the key to aim (arc, landing ring), release to use.
const AIMED := ["smoke_charge", "decoy_egg", "emp_puck", "tranq_dart", "grapple_line", "sticky_cam", "magnet_glove"]
const THROWN := ["smoke_charge", "decoy_egg", "emp_puck"]
const TRI_BUDGET := 3000

static var _meshes := {}
static var _shaders := {}
static var _mats := {}
static var _burst_meshes := {}


static func accent(id: String) -> Color:
	return ACCENT.get(id.trim_suffix("_mk2"), Gfx.GOLD)


static func _glow(c: Color, e := 2.6) -> String:
	return "glow:%s:%.1f" % [c.to_html(false), e]


# ================================================================ models

## The cached model mesh of a gadget (null for unknown ids).
static func mesh(id: String) -> ArrayMesh:
	if _meshes.has(id):
		return _meshes[id]
	var m := PropMesh.new()
	var a := accent(id)
	match id:
		"smoke_charge": _smoke(m, a)
		"door_wedge": _wedge(m, a)
		"decoy_egg": _decoy(m, a)
		"emp_puck": _emp(m, a)
		"tranq_dart": _dart(m, a)
		"grapple_line": _grapple(m, a)
		"bump_key": _bump(m, a)
		"sticky_cam": _cam(m, a)
		"speed_skates": _skate(m, a)
		"cardboard_box": _box(m, a)
		"echo_anchor": _anchor(m, a)
		"ghost_veil": _veil(m, a)
		"magnet_glove": _magnet(m, a)
		"signal_jammer": _jammer(m, a)
		"sticky_goo": _goo(m, a)
		"laser_pointer": _pointer(m, a)
		"hook": _hook(m, a)
		"dart_shot": _dart_shot(m, a)
		_:
			return null
	var out := m.commit()
	out.set_meta("tris", m.tri_count())
	_meshes[id] = out
	return out


static func tris(id: String) -> int:
	var me := mesh(id)
	return int(me.get_meta("tris", 0)) if me else 0


## A MeshInstance3D of the model (no shadow: they are small and often in a mitten).
static func node(id: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(id)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = id
	return mi


## A gold trim ring around Y.
static func _ring(m: PropMesh, R: float, y: float, r := 0.005, rot := Vector3.ZERO) -> void:
	m.col = Gfx.GOLD
	m.torus("gold", R, r, Vector3(0, y, 0), 22, 6, rot)


static func _led(m: PropMesh, a: Color, pos: Vector3, r := 0.008) -> void:
	m.col = Color.WHITE
	m.sphere(_glow(a, 3.2), r, pos, 8, 5)


static func _screw(m: PropMesh, pos: Vector3, rot := Vector3.ZERO) -> void:
	m.col = Gfx.GOLD
	m.cyl("gold", 0.006, 0.004, pos, 8, rot)


static func _smoke(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.lathe("gloss", [Vector2(0.03, 0.0), Vector2(0.044, 0.008), Vector2(0.047, 0.03), Vector2(0.047, 0.11),
		Vector2(0.04, 0.128), Vector2(0.024, 0.138)], Vector3.ZERO, 20, 40.0)
	m.col = a.darkened(0.15)
	m.cyl("gloss", 0.0485, 0.026, Vector3(0, 0.072, 0), 20)
	_ring(m, 0.047, 0.03)
	_ring(m, 0.047, 0.106)
	m.col = STEEL
	m.cyl("brushed", 0.02, 0.022, Vector3(0, 0.148, 0), 14, Vector3.ZERO, 0.017, Color(-1, 0, 0), 0.004)
	# spoon lever down the side and the pull ring
	m.box("brushed", Vector3(0.016, 0.09, 0.008), Vector3(0, 0.1, 0.05), 0.003, Vector3(-0.12, 0, 0))
	m.col = Gfx.GOLD
	m.torus("gold", 0.016, 0.0035, Vector3(0.024, 0.156, 0), 14, 6, Vector3(0, 0, PI / 2))
	# vent holes ringing the shoulder
	m.col = RUBBER
	for i in 6:
		var ang := TAU * i / 6.0
		m.sphere("matte", 0.006, Vector3(cos(ang) * 0.036, 0.126, sin(ang) * 0.036), 6, 4)
	_led(m, a, Vector3(0, 0.072, -0.049), 0.007)


static func _wedge(m: PropMesh, a: Color) -> void:
	m.col = a.darkened(0.05)
	var poly := PackedVector2Array([Vector2(-0.1, 0.0), Vector2(0.095, 0.0), Vector2(0.1, 0.006), Vector2(0.1, 0.02),
		Vector2(0.092, 0.026), Vector2(-0.098, 0.062), Vector2(-0.104, 0.056), Vector2(-0.104, 0.006)])
	m.extrude("matte", poly, 0.07, Vector3.ZERO, Vector3(0, PI / 2, 0))
	# charcoal grip ribs on the slope, gold side plates
	m.col = BODY
	for i in 4:
		var x := -0.06 + i * 0.035
		m.box("matte", Vector3(0.074, 0.006, 0.012), Vector3(0, 0.046 - i * 0.0068 + 0.003, x), 0.002, Vector3(-0.19, 0, 0))
	m.col = Gfx.GOLD
	m.box("gold", Vector3(0.002, 0.018, 0.04), Vector3(0.036, 0.022, 0.03), 0.0, Vector3.ZERO)
	m.box("gold", Vector3(0.002, 0.018, 0.04), Vector3(-0.036, 0.022, 0.03), 0.0, Vector3.ZERO)


static func _decoy(m: PropMesh, a: Color) -> void:
	var pr: Array = []
	for k in 13:
		var t := float(k) / 12.0
		var ang := -PI / 2.0 + PI * t
		var r := cos(ang) * 0.062 * (1.0 - 0.18 * t)
		pr.append(Vector2(r, 0.074 + sin(ang) * (0.074 if t < 0.5 else 0.092)))
	pr[0].x = 0.0
	pr[-1].x = 0.0
	m.col = EGG
	m.lathe("gloss", pr, Vector3.ZERO, 20, 80.0, Vector3.ZERO, false)
	# charcoal belly band with a gold seam, a speaker grille, the chirp LED crown
	m.col = BODY
	m.cyl("gloss", 0.0635, 0.03, Vector3(0, 0.05, 0), 20, Vector3.ZERO, 0.064)
	_ring(m, 0.064, 0.066, 0.0045)
	m.col = RUBBER
	for i in 3:
		m.torus("matte", 0.008 + i * 0.006, 0.0018, Vector3(0, 0.05, -0.062), 14, 4, Vector3(PI / 2, 0, 0))
	m.col = Color(0.55, 0.42, 0.3)
	for i in 7:
		var ang := TAU * i / 7.0 + 0.3
		var y := 0.1 + 0.02 * sin(i * 2.3)
		var rr := 0.055 * (1.0 - 0.1 * (y - 0.074) / 0.09)
		m.sphere("matte", 0.0055, Vector3(cos(ang) * rr, y, sin(ang) * rr), 6, 4, Color(-1, 0, 0), Vector3(1, 0.6, 1))
	m.col = Gfx.GOLD
	m.cyl("gold", 0.012, 0.008, Vector3(0, 0.164, 0), 12)
	_led(m, a, Vector3(0, 0.172, 0), 0.01)


static func _emp(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.lathe("gloss", [Vector2(0.06, 0.0), Vector2(0.074, 0.006), Vector2(0.078, 0.016), Vector2(0.074, 0.028),
		Vector2(0.056, 0.034)], Vector3.ZERO, 24, 50.0)
	_ring(m, 0.078, 0.016, 0.0045)
	m.col = Color.WHITE
	m.torus(_glow(a, 3.0), 0.042, 0.005, Vector3(0, 0.034, 0), 24, 6)
	m.col = BODY_HI
	m.cyl("gloss", 0.03, 0.01, Vector3(0, 0.036, 0), 18)
	m.col = Color(a.lightened(0.4), 1.0)
	m.sphere(_glow(a, 2.2), 0.018, Vector3(0, 0.04, 0), 12, 6, Color(-1, 0, 0), Vector3(1, 0.55, 1))
	m.col = STEEL
	for i in 4:
		var ang := TAU * i / 4.0 + PI / 4
		m.box("brushed", Vector3(0.014, 0.012, 0.01), Vector3(cos(ang) * 0.072, 0.017, sin(ang) * 0.072), 0.003,
			Vector3(0, -ang, 0))
	for i in 3:
		var ang := TAU * i / 3.0
		_screw(m, Vector3(cos(ang) * 0.05, 0.0315, sin(ang) * 0.05))


static func _dart(m: PropMesh, a: Color) -> void:
	# a stubby toy dart blaster: body, barrel, vial on top, rubber grip
	m.col = BODY
	m.box("gloss", Vector3(0.05, 0.052, 0.11), Vector3(0, 0.075, 0.01), 0.016)
	m.col = STEEL
	m.cyl("brushed", 0.014, 0.08, Vector3(0, 0.08, -0.08), 14, Vector3(PI / 2, 0, 0))
	m.col = Gfx.GOLD
	m.torus("gold", 0.016, 0.004, Vector3(0, 0.08, -0.12), 16, 6, Vector3(PI / 2, 0, 0))
	m.col = RUBBER
	m.box("matte", Vector3(0.036, 0.07, 0.04), Vector3(0, 0.032, 0.04), 0.012, Vector3(0.32, 0, 0))
	m.box("matte", Vector3(0.008, 0.026, 0.004), Vector3(0, 0.044, 0.002), 0.002, Vector3(0.3, 0, 0))
	# tranquilliser vial: glass with a glowing dose inside, gold caps
	m.col = Color(0.85, 0.95, 1.0, 0.35)
	m.cyl("glass", 0.014, 0.05, Vector3(0, 0.116, 0.015), 12, Vector3(PI / 2, 0, 0))
	m.col = Color.WHITE
	m.cyl(_glow(a, 2.4), 0.0095, 0.04, Vector3(0, 0.116, 0.015), 10, Vector3(PI / 2, 0, 0))
	m.col = Gfx.GOLD
	m.cyl("gold", 0.016, 0.006, Vector3(0, 0.116, -0.012), 12, Vector3(PI / 2, 0, 0))
	m.cyl("gold", 0.016, 0.006, Vector3(0, 0.116, 0.042), 12, Vector3(PI / 2, 0, 0))
	_led(m, a, Vector3(0.026, 0.085, 0.03), 0.006)


static func _pointer(m: PropMesh, a: Color) -> void:
	# a chunky toy laser pen: a rounded barrel, a gold collar, a ruby lens, a big thumb button
	m.col = BODY
	m.cyl("gloss", 0.022, 0.15, Vector3(0, 0.03, 0.0), 16, Vector3(PI / 2, 0, 0))
	m.sphere("gloss", 0.022, Vector3(0, 0.03, 0.075), 12, 6)
	m.col = RUBBER
	m.cyl("matte", 0.0235, 0.05, Vector3(0, 0.03, 0.035), 16, Vector3(PI / 2, 0, 0))
	m.col = Gfx.GOLD
	m.torus("gold", 0.024, 0.005, Vector3(0, 0.03, 0.062), 22, 6, Vector3(PI / 2, 0, 0))
	m.cyl("gold", 0.025, 0.018, Vector3(0, 0.03, -0.07), 16, Vector3(PI / 2, 0, 0), 0.02)
	m.col = Color.WHITE
	m.sphere(_glow(a, 3.4), 0.014, Vector3(0, 0.03, -0.082), 10, 6)
	m.col = a.darkened(0.25)
	m.box("gloss", Vector3(0.018, 0.012, 0.03), Vector3(0, 0.055, -0.02), 0.005)
	_led(m, a, Vector3(0, 0.05, 0.02), 0.005)
	m.col = Gfx.GOLD
	m.box("gold", Vector3(0.006, 0.012, 0.06), Vector3(0.024, 0.04, 0.03), 0.002)


static func _dart_shot(m: PropMesh, a: Color) -> void:
	m.col = STEEL
	m.cyl("brushed", 0.004, 0.06, Vector3(0, 0, -0.02), 8, Vector3(PI / 2, 0, 0), 0.001)
	m.col = Color.WHITE
	m.cyl(_glow(a, 3.0), 0.007, 0.03, Vector3(0, 0, 0.02), 8, Vector3(PI / 2, 0, 0))
	m.col = a
	for i in 3:
		m.box("matte", Vector3(0.002, 0.018, 0.022), Vector3(0, 0, 0.045), 0.0, Vector3(0, 0, TAU * i / 3.0))


static func _grapple(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.cyl("gloss", 0.028, 0.12, Vector3(0, 0.07, 0.0), 18, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.008)
	m.col = Gfx.GOLD
	m.torus("gold", 0.029, 0.0045, Vector3(0, 0.07, -0.06), 18, 6, Vector3(PI / 2, 0, 0))
	# side reel with a rope coil and a gold hub
	m.col = a.darkened(0.1)
	m.cyl("gloss", 0.03, 0.022, Vector3(0.04, 0.07, 0.025), 18, Vector3(0, 0, PI / 2))
	m.col = Color(0.86, 0.78, 0.6)
	m.cyl("matte", 0.024, 0.024, Vector3(0.04, 0.07, 0.025), 16, Vector3(0, 0, PI / 2))
	m.col = Gfx.GOLD
	m.cyl("gold", 0.01, 0.028, Vector3(0.04, 0.07, 0.025), 10, Vector3(0, 0, PI / 2))
	# three-prong claw on the nose
	m.col = STEEL
	m.cyl("brushed", 0.012, 0.03, Vector3(0, 0.07, -0.075), 12, Vector3(PI / 2, 0, 0))
	for i in 3:
		var ang := TAU * i / 3.0 + PI / 2
		var d := Vector3(cos(ang), sin(ang), 0)
		var base := Vector3(0, 0.07, -0.088)
		m.pipe("brushed", [base, base + d * 0.022 + Vector3(0, 0, -0.014), base + d * 0.028 + Vector3(0, 0, -0.03),
			base + d * 0.018 + Vector3(0, 0, -0.04)], 0.0042, 6)
	m.col = RUBBER
	m.box("matte", Vector3(0.03, 0.062, 0.034), Vector3(0, 0.028, 0.03), 0.01, Vector3(0.28, 0, 0))
	_led(m, a, Vector3(-0.029, 0.08, 0.02), 0.006)


static func _hook(m: PropMesh, a: Color) -> void:
	m.col = STEEL
	m.cyl("brushed", 0.014, 0.04, Vector3.ZERO, 12, Vector3(PI / 2, 0, 0))
	m.col = Gfx.GOLD
	m.torus("gold", 0.015, 0.004, Vector3(0, 0, 0.02), 14, 6, Vector3(PI / 2, 0, 0))
	m.col = STEEL
	for i in 3:
		var ang := TAU * i / 3.0 + PI / 2
		var d := Vector3(cos(ang), sin(ang), 0)
		var base := Vector3(0, 0, -0.018)
		m.pipe("brushed", [base, base + d * 0.03 + Vector3(0, 0, -0.016), base + d * 0.038 + Vector3(0, 0, -0.036),
			base + d * 0.024 + Vector3(0, 0, -0.05)], 0.0055, 6)
	_led(m, a, Vector3(0, 0.0, 0.026), 0.006)


static func _bump(m: PropMesh, a: Color) -> void:
	# key bow: a rubber disc with an accent LED and a gold ring; a gold blade with bumps
	m.col = RUBBER
	m.cyl("matte", 0.034, 0.014, Vector3(0, 0.034, 0.05), 20, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.004)
	m.col = BODY
	m.cyl("gloss", 0.022, 0.016, Vector3(0, 0.034, 0.05), 16, Vector3(PI / 2, 0, 0))
	m.col = Gfx.GOLD
	m.torus("gold", 0.034, 0.0045, Vector3(0, 0.034, 0.05), 20, 6, Vector3(PI / 2, 0, 0))
	m.box("gold", Vector3(0.016, 0.022, 0.1), Vector3(0, 0.034, -0.03), 0.003)
	for i in 4:
		m.box("gold", Vector3(0.012, 0.012, 0.012), Vector3(0, 0.02, -0.004 - i * 0.022), 0.003, Vector3(PI / 4, 0, 0))
	m.box("gold", Vector3(0.02, 0.026, 0.008), Vector3(0, 0.034, 0.016), 0.003)
	_led(m, a, Vector3(0, 0.034, 0.041), 0.009)


static func _cam(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.box("gloss", Vector3(0.07, 0.056, 0.064), Vector3(0, 0.05, 0), 0.02)
	m.col = STEEL
	m.cyl("brushed", 0.022, 0.024, Vector3(0, 0.05, -0.038), 16, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.004)
	m.col = Gfx.GOLD
	m.torus("gold", 0.022, 0.004, Vector3(0, 0.05, -0.05), 18, 6, Vector3(PI / 2, 0, 0))
	m.col = Color(0.05, 0.06, 0.08)
	m.cyl("gloss", 0.016, 0.004, Vector3(0, 0.05, -0.05), 16, Vector3(PI / 2, 0, 0))
	m.col = Color.WHITE
	m.sphere(_glow(a, 3.4), 0.007, Vector3(0, 0.05, -0.052), 10, 6)
	# a gooey suction pad at the back, an antenna, a status LED
	var goo: Color = ACCENT["sticky_goo"]
	m.col = goo.darkened(0.25)
	m.sphere("gloss", 0.03, Vector3(0, 0.05, 0.034), 14, 7, Color(-1, 0, 0), Vector3(1, 1, 0.35))
	m.col = STEEL
	m.tube("brushed", Vector3(0.022, 0.076, 0.01), Vector3(0.03, 0.115, 0.016), 0.0025, 6)
	_led(m, a, Vector3(0.03, 0.117, 0.016), 0.006)
	_led(m, a, Vector3(-0.024, 0.07, -0.033), 0.005)


static func _skate(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.box("gloss", Vector3(0.06, 0.05, 0.12), Vector3(0, 0.06, 0.008), 0.02)
	m.sphere("gloss", 0.032, Vector3(0, 0.054, -0.05), 14, 7, Color(-1, 0, 0), Vector3(0.95, 0.75, 1.1))
	m.col = Gfx.GOLD
	m.torus("gold", 0.029, 0.005, Vector3(0, 0.088, 0.025), 18, 6, Vector3.ZERO)
	m.col = a
	for i in 3:
		m.box("matte", Vector3(0.064, 0.005, 0.007), Vector3(0, 0.074, -0.02 + i * 0.016), 0.002)
	m.col = STEEL
	m.box("brushed", Vector3(0.026, 0.014, 0.12), Vector3(0, 0.028, 0.0), 0.004)
	for i in 3:
		var z := -0.042 + i * 0.042
		m.col = Color.WHITE
		m.cyl(_glow(a, 2.2), 0.018, 0.016, Vector3(0, 0.018, z), 16, Vector3(0, 0, PI / 2), -1.0, Color(-1, 0, 0), 0.004)
		m.col = Gfx.GOLD
		m.cyl("gold", 0.007, 0.02, Vector3(0, 0.018, z), 8, Vector3(0, 0, PI / 2))


static func _box(m: PropMesh, a: Color) -> void:
	m.col = KRAFT
	m.box("matte", Vector3(0.1, 0.075, 0.08), Vector3(0, 0.0375, 0), 0.006)
	m.col = KRAFT.darkened(0.08)
	m.box("matte", Vector3(0.1, 0.004, 0.04), Vector3(0, 0.085, -0.035), 0.001, Vector3(-0.6, 0, 0))
	m.box("matte", Vector3(0.1, 0.004, 0.04), Vector3(0, 0.085, 0.035), 0.001, Vector3(0.6, 0, 0))
	m.col = Gfx.GOLD
	m.box("gold", Vector3(0.102, 0.012, 0.082), Vector3(0, 0.05, 0), 0.002)
	m.col = BODY
	m.box("gloss", Vector3(0.034, 0.016, 0.084), Vector3(0, 0.077, 0), 0.006)
	m.col = RUBBER
	m.box("matte", Vector3(0.002, 0.018, 0.01), Vector3(0.051, 0.03, -0.02), 0.0)
	m.box("matte", Vector3(0.002, 0.008, 0.02), Vector3(0.051, 0.02, -0.02), 0.0)
	_led(m, a, Vector3(0.0, 0.086, -0.042), 0.005)


static func _anchor(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.cyl("gloss", 0.01, 0.12, Vector3(0, 0.08, 0), 12, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.003)
	m.box("gloss", Vector3(0.07, 0.012, 0.014), Vector3(0, 0.118, 0), 0.004)
	m.col = Gfx.GOLD
	m.torus("gold", 0.017, 0.0045, Vector3(0, 0.152, 0), 16, 6, Vector3(PI / 2, 0, 0))
	var arm := []
	for i in 9:
		var t := float(i) / 8.0
		var ang := PI * (0.06 + 0.88 * t)
		arm.append(Vector3(cos(ang) * 0.05, 0.065 - sin(ang) * 0.045, 0))
	m.pipe("gold", arm, 0.0065, 8)
	for sx in [-1.0, 1.0]:
		var tip: Vector3 = arm[0] if sx > 0 else arm[-1]
		m.box("gold", Vector3(0.016, 0.016, 0.01), tip + Vector3(0.004 * sx, 0.005, 0), 0.003, Vector3(0, 0, PI / 4))
	m.col = Color.WHITE
	m.sphere(_glow(a, 3.0), 0.014, Vector3(0, 0.02, 0), 12, 7)
	m.torus(_glow(a, 2.2), 0.024, 0.0035, Vector3(0, 0.08, 0), 18, 6)


static func _veil(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.lathe("gloss", [Vector2(0.05, 0.0), Vector2(0.056, 0.006), Vector2(0.054, 0.03), Vector2(0.044, 0.036)], Vector3.ZERO, 20, 50.0)
	_ring(m, 0.055, 0.02, 0.0045)
	m.col = Color.WHITE
	m.sphere(_glow(a, 2.8), 0.022, Vector3(0, 0.07, 0), 12, 7)
	m.col = Color(0.9, 0.88, 1.0, 0.28)
	m.sphere("glass", 0.042, Vector3(0, 0.072, 0), 16, 8, Color(-1, 0, 0), Vector3(1, 1.05, 1))
	m.col = Gfx.GOLD
	for i in 4:
		var ang := TAU * i / 4.0 + PI / 4
		var rib := []
		for k in 6:
			var t := float(k) / 5.0
			var e := PI * 0.5 * t
			rib.append(Vector3(cos(ang) * cos(e) * 0.045, 0.034 + sin(e) * 0.08, sin(ang) * cos(e) * 0.045))
		m.pipe("gold", rib, 0.0032, 5)
	m.col = BODY
	m.cyl("gloss", 0.014, 0.012, Vector3(0, 0.118, 0), 12)
	m.col = Gfx.GOLD
	m.torus("gold", 0.014, 0.0035, Vector3(0, 0.134, 0), 14, 5, Vector3(PI / 2, 0, 0))


static func _magnet(m: PropMesh, a: Color) -> void:
	# a horseshoe opening towards -Z, its bend in a charcoal grip at the back
	m.col = a
	var arc := []
	for i in 21:
		var ang := PI * float(i) / 20.0
		arc.append(Vector3(cos(ang) * 0.038, 0.07, 0.03 + sin(ang) * 0.04))
	m.pipe("gloss", arc, 0.014, 10)
	m.col = STEEL
	for sx in [-1.0, 1.0]:
		m.cyl("brushed", 0.0135, 0.04, Vector3(0.038 * sx, 0.07, 0.008), 12, Vector3(PI / 2, 0, 0))
		m.col = Color.WHITE
		m.cyl(_glow(a.lightened(0.3) if sx > 0 else Color(0.5, 0.8, 1.0), 2.0), 0.0138, 0.006, Vector3(0.038 * sx, 0.07, -0.014), 12, Vector3(PI / 2, 0, 0))
		m.col = STEEL
	m.col = BODY
	m.box("gloss", Vector3(0.05, 0.05, 0.04), Vector3(0, 0.07, 0.082), 0.016)
	m.col = RUBBER
	m.box("matte", Vector3(0.03, 0.07, 0.03), Vector3(0, 0.03, 0.09), 0.01, Vector3(0.2, 0, 0))
	m.col = Gfx.GOLD
	m.box("gold", Vector3(0.052, 0.01, 0.042), Vector3(0, 0.094, 0.082), 0.003)
	_led(m, a, Vector3(0.026, 0.074, 0.07), 0.006)


static func _jammer(m: PropMesh, a: Color) -> void:
	m.col = BODY
	m.box("gloss", Vector3(0.09, 0.07, 0.036), Vector3(0, 0.035, 0), 0.012)
	m.col = Gfx.GOLD
	m.box("gold", Vector3(0.064, 0.036, 0.004), Vector3(-0.006, 0.042, -0.0175), 0.002)
	m.col = Color.WHITE
	m.panel(_glow(a, 2.2), 0.056, 0.028, Vector3(-0.006, 0.042, -0.0198), Vector3(0, PI, 0))
	m.col = Gfx.GOLD
	m.cyl("gold", 0.01, 0.01, Vector3(0.033, 0.042, -0.02), 14, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.002)
	m.col = RUBBER
	for i in 3:
		m.box("matte", Vector3(0.05, 0.003, 0.002), Vector3(-0.006, 0.016 + i * 0.005, -0.0185), 0.0)
	m.box("matte", Vector3(0.094, 0.012, 0.04), Vector3(0, 0.006, 0), 0.004)
	m.col = STEEL
	m.tube("brushed", Vector3(-0.03, 0.07, 0.006), Vector3(-0.036, 0.15, 0.006), 0.0035, 8)
	m.tube("brushed", Vector3(0.028, 0.07, 0.006), Vector3(0.04, 0.125, 0.006), 0.003, 8)
	_led(m, a, Vector3(-0.036, 0.152, 0.006), 0.008)
	_led(m, a, Vector3(0.04, 0.127, 0.006), 0.006)
	_screw(m, Vector3(-0.038, 0.062, -0.018), Vector3(PI / 2, 0, 0))
	_screw(m, Vector3(0.038, 0.062, -0.018), Vector3(PI / 2, 0, 0))


static func _goo(m: PropMesh, a: Color) -> void:
	m.col = Color(0.85, 1.0, 0.85, 0.3)
	m.cyl("glass", 0.036, 0.09, Vector3(0, 0.055, 0), 18)
	m.col = Color.WHITE
	m.lathe(_glow(a, 1.3), [Vector2(0.031, 0.012), Vector2(0.032, 0.06), Vector2(0.024, 0.07), Vector2(0.0, 0.074)], Vector3.ZERO, 16, 50.0)
	m.col = BODY
	m.cyl("gloss", 0.039, 0.02, Vector3(0, 0.01, 0), 18, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.004)
	m.cyl("gloss", 0.039, 0.022, Vector3(0, 0.108, 0), 18, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.004)
	_ring(m, 0.04, 0.02, 0.004)
	_ring(m, 0.04, 0.098, 0.004)
	m.col = STEEL
	m.cyl("brushed", 0.01, 0.022, Vector3(0, 0.13, 0), 12, Vector3.ZERO, 0.006)
	m.col = a.darkened(0.2)
	m.sphere("gloss", 0.012, Vector3(0.03, 0.12, 0.0), 10, 6, Color(-1, 0, 0), Vector3(0.8, 1.3, 0.8))
	m.sphere("gloss", 0.009, Vector3(0.037, 0.098, 0.0), 8, 5, Color(-1, 0, 0), Vector3(0.7, 1.5, 0.7))


# ================================================================ effect materials

const BURST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 core : source_color = vec4(1.0);
instance uniform float age = 0.0;      // one-shot: 0..1 of its life; looped: any phase (time x rate)
instance uniform float speed = 1.0;    // metres a particle travels over its life
instance uniform float gravity = 0.0;  // metres of drop at the end of its life
instance uniform float size = 0.04;
instance uniform float mode = 0.0;     // 0 sparks (streaks), 1 sparkles (stars), 2 rising motes, 3 pull-in spiral
instance uniform float looped = 0.0;
instance uniform float spread = 1.0;   // 1 sphere, 0 an upward fountain
instance uniform float energy = 2.5;
varying vec2 v_c;
varying float v_a;
varying float v_hot;

void vertex() {
	vec4 s = COLOR;
	float t = looped > 0.5 ? fract(age + s.w) : clamp(age / (0.55 + 0.45 * s.w), 0.0, 1.0);
	vec3 dir = vec3(s.x * 2.0 - 1.0, mix(s.y * 0.9 + 0.1, s.y * 2.0 - 1.0, spread), s.z * 2.0 - 1.0);
	dir = normalize(dir + vec3(0.0, 0.001, 0.0));
	float sp = speed * (0.4 + 0.6 * fract(s.w * 7.13 + s.x));
	vec3 p = vec3(0.0);
	vec3 vel = vec3(0.0);
	float sz = size;
	if (mode < 0.5) {
		float e = 1.0 - (1.0 - t) * (1.0 - t);
		p = dir * sp * e - vec3(0.0, gravity * t * t, 0.0);
		vel = dir * sp * 2.0 * (1.0 - t) - vec3(0.0, 2.0 * gravity * t, 0.0);
		sz *= 1.0 - t * 0.7;
	} else if (mode < 1.5) {
		p = dir * sp * sqrt(t) + vec3(0.0, t * 0.1, 0.0);
		sz *= sin(t * 3.14159) * (0.6 + 0.4 * sin(TIME * 20.0 + s.x * 40.0));
	} else if (mode < 2.5) {
		vec2 ring = normalize(dir.xz + vec2(0.001)) * sp * (0.25 + 0.75 * s.y);
		p = vec3(ring.x + sin(t * 6.0 + s.x * 20.0) * 0.04, t * speed * 0.8, ring.y + cos(t * 5.0 + s.z * 20.0) * 0.04);
		sz *= sin(t * 3.14159);
	} else {
		float r = sp * (1.0 - t);
		float a = atan(dir.z, dir.x) + t * 2.5;
		p = vec3(cos(a) * r, dir.y * r * 0.35, sin(a) * r);
		vel = -vec3(cos(a), 0.0, sin(a)) * sp;
		sz *= 0.4 + 0.6 * t;
	}
	vec3 vc = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec2 c = UV * 2.0 - 1.0;
	if (mode < 0.5 || mode > 2.5) {
		vec2 d2 = (MODELVIEW_MATRIX * vec4(vel, 0.0)).xy;
		float L = length(d2);
		vec2 ax = L > 1e-4 ? d2 / L : vec2(0.0, 1.0);
		vec2 ay = vec2(-ax.y, ax.x);
		vc.xy += ax * c.y * (sz + L * 0.035) + ay * c.x * sz * 0.3;
	} else {
		vc.xy += c * sz;
	}
	VERTEX = vc;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_c = c;
	v_hot = 1.0 - t;
	v_a = (looped > 0.5 ? sin(t * 3.14159) : (1.0 - t * t)) * step(t, 0.999) * step(0.0001, age + looped);
}

void fragment() {
	float r = length(v_c);
	float a;
	if (mode < 0.5 || mode > 2.5) {
		a = (1.0 - smoothstep(0.1, 1.0, abs(v_c.x))) * (1.0 - smoothstep(0.4, 1.0, abs(v_c.y)));
	} else if (mode < 1.5) {
		float star = max(1.0 - smoothstep(0.0, 0.14, abs(v_c.x)), 1.0 - smoothstep(0.0, 0.14, abs(v_c.y))) * (1.0 - r);
		a = max(star, 1.0 - smoothstep(0.0, 0.4, r));
	} else {
		a = 1.0 - smoothstep(0.0, 1.0, r);
		a *= a;
	}
	ALBEDO = mix(tint.rgb, core.rgb, clamp((1.0 - r) * v_hot, 0.0, 1.0)) * energy;
	ALPHA = clamp(a * v_a * tint.a, 0.0, 1.0);
}
"""

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float width = 0.05;    // ring width, a fraction of the radius
instance uniform float fill = 0.0;      // inner disc strength (soft decal)
instance uniform float dashes = 0.0;    // > 0: dashed ring, this many dashes
instance uniform float phase = 0.0;     // dash spin / ripple travel
instance uniform float waves = 0.0;     // ripple bands inside the ring
instance uniform float energy = 1.6;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float w = max(width, 0.004);
	float ring = smoothstep(1.0 - w * 2.2, 1.0 - w * 0.6, r) * (1.0 - smoothstep(1.0 - w * 0.4, 1.0, r));
	if (dashes > 0.5) {
		float ang = atan(p.y, p.x) / 6.28318 + 0.5;
		float d = fract(ang * dashes + phase);
		ring *= smoothstep(0.0, 0.08, d) * (1.0 - smoothstep(0.5, 0.58, d));
	}
	float body = fill * (0.35 + 0.65 * r * r) * (1.0 - smoothstep(0.9, 1.0, r));
	float wv = 0.0;
	if (waves > 0.0) {
		wv = pow(0.5 + 0.5 * sin((r * waves - phase) * 6.28318), 8.0) * smoothstep(0.0, 0.4, r) * (1.0 - smoothstep(0.85, 1.0, r));
	}
	ALBEDO = tint.rgb * energy;
	float al = (ring + body + wv * 0.5) * tint.a;
	if (al < 0.004) discard;
	ALPHA = clamp(al, 0.0, 1.0);
}
"""

const HOLO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float lines = 28.0;    // scanlines per metre (world height)
instance uniform float rim = 2.2;
instance uniform float base = 0.12;     // alpha facing the camera
instance uniform float flicker = 0.0;
instance uniform float energy = 1.3;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fr = pow(clamp(f, 0.0, 1.0), rim);
	float scan = lines > 0.0 ? 0.6 + 0.4 * sin((wpos.y * lines - TIME * 2.5) * 6.28318) : 1.0;
	float band = smoothstep(0.95, 1.0, fract(wpos.y * 0.55 - TIME * 0.45));
	float fl = 1.0 - flicker * step(0.9, fract(sin(floor(TIME * 20.0) * 12.9898) * 43758.5453));
	ALBEDO = tint.rgb * energy;
	ALPHA = clamp(((fr * 0.85 + base) * scan + band * 0.3) * fl * tint.a, 0.0, 1.0);
}
"""

const ARC_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float seed = 0.0;
instance uniform float amp = 0.08;      // jitter (m)
instance uniform float rate = 14.0;     // re-strikes per second
instance uniform float wave = 0.0;      // > 0: a smooth travelling wave instead of jitter (field lines)
instance uniform float width = 1.0;
instance uniform float energy = 3.0;
varying float v_side;
varying float v_t;
float h(float n) { return fract(sin(n) * 43758.5453); }
void vertex() {
	float t = UV.x;
	float k = floor(TIME * rate + seed * 17.0);
	float seg = floor(t * 10.0 + 0.5);
	float env = sin(t * 3.14159);
	vec2 j;
	if (wave > 0.0) {
		j = vec2(sin(t * wave * 6.28318 - TIME * 9.0 + seed * 5.0), cos(t * wave * 6.28318 - TIME * 9.0 + seed * 5.0)) * 0.5;
	} else {
		j = vec2(h(seg * 1.7 + k * 3.1 + seed * 9.0), h(seg * 2.9 + k * 1.3 + seed * 5.0)) * 2.0 - 1.0;
	}
	VERTEX.xy = VERTEX.xy * width + j * amp * env;
	v_side = UV.y;
	v_t = t;
}
void fragment() {
	float k = floor(TIME * rate + seed * 17.0);
	float on = wave > 0.0 ? 1.0 : step(0.25, fract(sin(k * 7.77 + seed) * 4375.85));
	float a = pow(1.0 - abs(v_side), 1.6) * smoothstep(0.0, 0.06, v_t) * smoothstep(1.0, 0.94, v_t);
	ALBEDO = mix(tint.rgb, vec3(1.0), pow(1.0 - abs(v_side), 4.0) * 0.6) * energy;
	ALPHA = clamp(a * on * tint.a, 0.0, 1.0);
}
"""

const CABLE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
instance uniform vec4 tint : source_color = vec4(0.86, 0.78, 0.6, 1.0);
instance uniform float sag = 0.0;       // metres of droop at the middle
instance uniform float hum = 0.0;       // tension vibration (m)
instance uniform float len = 1.0;       // metres (rope twist frequency)
void vertex() {
	float t = UV.x;
	vec3 off = vec3(sin(t * 3.14159 * 3.0 + TIME * 55.0) * hum, -sag * 4.0 * t * (1.0 - t), 0.0) * sin(t * 3.14159);
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * off);
}
void fragment() {
	float tw = fract(UV.x * len * 22.0 + UV.y * 0.5);
	float stripe = smoothstep(0.35, 0.5, tw) * (1.0 - smoothstep(0.85, 1.0, tw));
	ALBEDO = tint.rgb * (0.78 + 0.22 * stripe);
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
"""

const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
instance uniform float age = 0.0;      // seconds since the cloud burst
instance uniform float life = 4.0;     // seconds it lasts
instance uniform float radius = 1.5;   // metres
instance uniform float alpha = 1.0;
instance uniform vec4 tint : source_color = vec4(0.66, 0.7, 0.77, 1.0);
instance uniform vec4 edge : source_color = vec4(1.0, 0.94, 0.82, 1.0);
varying vec2 v_c;
varying vec2 v_u;
varying float v_a;
varying float v_seed;
void vertex() {
	vec4 s = COLOR;
	float g = clamp(age / 0.5, 0.0, 1.0);
	g = 1.0 - (1.0 - g) * (1.0 - g) * (1.0 - g);
	float ang = s.x * 6.28318 + age * 0.22 * (s.y - 0.5);
	float rr = sqrt(s.z) * radius * 0.8 * g;
	float layer = s.y;
	vec3 c = vec3(cos(ang) * rr, 0.2 + layer * radius * 1.0 * (0.35 + 0.65 * g) + age * 0.08
		+ sin(age * 1.1 + s.w * 6.0) * 0.06, sin(ang) * rr);
	float sz = radius * (0.32 + 0.3 * fract(s.w * 3.7)) * (0.3 + 0.7 * g) * (1.0 + age * 0.06) * (1.0 - 0.35 * layer);
	vec3 vc = (MODELVIEW_MATRIX * vec4(c, 1.0)).xyz;
	vec2 q = UV * 2.0 - 1.0;
	float rot = s.w * 6.28318 + age * 0.25 * (s.x - 0.5);
	vec2 qr = vec2(q.x * cos(rot) - q.y * sin(rot), q.x * sin(rot) + q.y * cos(rot));
	vc.xy += q * sz;
	VERTEX = vc;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_c = q;
	v_u = qr * 0.5 + 0.5;
	v_seed = s.x + s.w;
	v_a = clamp((life - age) / 1.0, 0.0, 1.0) * smoothstep(0.0, 0.12, age) * (0.75 + 0.25 * (1.0 - layer));
}
void fragment() {
	float r = length(v_c);
	float n = texture(noise_tex, v_u * 0.6 + vec2(v_seed, v_seed * 0.7) + vec2(TIME * 0.02, 0.0)).r;
	if (r > 0.98) discard;
	float d = r + (n - 0.5) * 0.85;
	float a = 1.0 - smoothstep(0.2, 0.9, d);
	a *= a;
	if (a * v_a < 0.01) discard;
	// fake key light from above: the top of each puff is lit, the bottom in shade, a warm rim
	float up = clamp(v_c.y * 0.6 + 0.5, 0.0, 1.0);
	float rim = smoothstep(0.45, 0.85, d) * (1.0 - smoothstep(0.85, 0.98, d)) * clamp(v_c.y * 0.8 + 0.3, 0.0, 1.0);
	vec3 col = mix(tint.rgb * 0.5, tint.rgb * 1.0, up) * (0.8 + 0.35 * n) + edge.rgb * rim * 0.5;
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float scene = -sp.z / sp.w;
	float soft = clamp((scene + VERTEX.z) / 0.6, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = clamp(a * v_a * alpha * soft * 0.85, 0.0, 1.0);
}
"""


static func shader(kind: String) -> Shader:
	if not _shaders.has(kind):
		var s := Shader.new()
		s.code = {"burst": BURST_SHADER, "ring": RING_SHADER, "holo": HOLO_SHADER, "arc": ARC_SHADER,
			"cable": CABLE_SHADER, "smoke": SMOKE_SHADER,
			# a dome seen from inside: its inner faces only (one layer of overdraw either way)
			"holo_in": HOLO_SHADER.replace("cull_back", "cull_front")}[kind]
		_shaders[kind] = s
	return _shaders[kind]


## The one shared material of an effect kind (per-instance looks via instance uniforms).
static func fx_mat(kind: String) -> ShaderMaterial:
	if not _mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = shader(kind)
		if kind == "smoke":
			m.set_shader_parameter("noise_tex", _smoke_noise())
		_mats[kind] = m
	return _mats[kind]


static func _smoke_noise() -> Texture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 4
	var img := n.get_seamless_image(128, 128)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


const BUCKETS := [4, 6, 10, 16, 24, 32, 48]


## Particle count for a burst of `n` at the current Particle density setting (Low 35%,
## Medium 65%), snapped to a few prebuilt mesh sizes (BUCKETS, built in warm()).
static func density(n: int) -> int:
	var k := 1.0
	var gs = GameSettings.inst()
	if gs != null:
		k = [0.35, 0.65, 1.0][clampi(gs.get_i("particles"), 0, 2)]
	var want := n * k
	for b in BUCKETS:
		if want <= b * 1.2:
			return b
	return BUCKETS[-1]


## A cloud of `n` billboard quads (seeds in the vertex colour) for the burst / smoke shaders.
static func burst_mesh(n: int) -> ArrayMesh:
	if _burst_meshes.has(n):
		return _burst_meshes[n]
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7331 + n
	for i in n:
		var s := Color(rng.randf(), rng.randf(), rng.randf(), (float(i) + rng.randf() * 0.5) / float(n))
		var b := v.size()
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(Vector3.ZERO)
			uv.append(c)
			cl.append(s)
		idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = cl
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	_burst_meshes[n] = m
	return m


static var _strip: ArrayMesh
static var _tube: ArrayMesh
static var _plane: PlaneMesh


## A ribbon along +Z (0..1): two crossed quads strips, UV.x = along, UV.y = side (-1..1).
static func strip_mesh() -> ArrayMesh:
	if _strip != null:
		return _strip
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var segs := 10
	for axis in [Vector3(0.012, 0, 0), Vector3(0, 0.012, 0)]:
		var b := v.size()
		for i in segs + 1:
			var t := float(i) / segs
			v.append(Vector3(0, 0, -t) - axis)
			uv.append(Vector2(t, -1))
			v.append(Vector3(0, 0, -t) + axis)
			uv.append(Vector2(t, 1))
		for i in segs:
			var a := b + i * 2
			idx.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_strip = ArrayMesh.new()
	_strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_strip.custom_aabb = AABB(Vector3(-0.5, -0.5, -1.2), Vector3(1, 1, 1.4))
	return _strip


## A thin rope tube along -Z (0..1), UV.x = along, UV.y = around (0..1).
static func tube_mesh() -> ArrayMesh:
	if _tube != null:
		return _tube
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var segs := 16
	var sides := 6
	var r := 0.014
	for i in segs + 1:
		var t := float(i) / segs
		for k in sides + 1:
			var a := TAU * k / sides
			var d := Vector3(cos(a), sin(a), 0)
			v.append(d * r + Vector3(0, 0, -t))
			n.append(d)
			uv.append(Vector2(t, float(k) / sides))
	for i in segs:
		for k in sides:
			var a := i * (sides + 1) + k
			var b := a + sides + 1
			idx.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_tube = ArrayMesh.new()
	_tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_tube.custom_aabb = AABB(Vector3(-0.6, -1.0, -1.1), Vector3(1.2, 1.6, 1.2))
	return _tube


## A 2 x 2 m floor quad (UV 0..1 across it) for the ring shader: scale it by the radius.
static func plane() -> PlaneMesh:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2, 2)
	return _plane


static var _annuli := {}


## A flat ring band from `inner` to 1 (radius 1) with the plane's UVs (UV*2-1 = x, z), so
## the ring shader draws on it unchanged but thin rings no longer shade their whole disc.
static func annulus(inner: float) -> ArrayMesh:
	var key := snappedf(clampf(inner, 0.0, 0.98), 0.02)
	if _annuli.has(key):
		return _annuli[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var segs := 64
	for i in segs + 1:
		var a := TAU * i / segs
		for r in [key, 1.0]:
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			v.append(p)
			n.append(Vector3.UP)
			uv.append(Vector2(p.x, p.z) * 0.5 + Vector2(0.5, 0.5))
	for i in segs:
		var b := i * 2
		idx.append_array(PackedInt32Array([b, b + 2, b + 1, b + 1, b + 2, b + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_annuli[key] = m
	return m


## Draws every gadget model and effect material once, tiny, under `parent` (Heist3D's
## shader warm-up behind the briefing card), so no effect compiles a pipeline mid-heist.
static func warm(parent: Node3D) -> void:
	for b in BUCKETS:
		burst_mesh(b)
	plane()
	var x := 0.0
	for id in ACCENT.keys() + ["hook", "dart_shot"]:
		var mi := node(id)
		mi.position = Vector3(x, 0, 0)
		parent.add_child(mi)
		x += 0.05
	for kind in ["burst", "ring", "holo", "holo_in", "arc", "cable", "smoke"]:
		var mi := MeshInstance3D.new()
		match kind:
			"burst", "smoke":
				mi.mesh = burst_mesh(8)
			"ring":
				mi.mesh = plane()
			"holo", "holo_in":
				mi.mesh = Cute.sphere(0.2)
			"arc":
				mi.mesh = strip_mesh()
			"cable":
				mi.mesh = tube_mesh()
		mi.material_override = fx_mat(kind)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(x, 0.1, 0)
		if kind == "burst":
			mi.set_instance_shader_parameter("age", 0.3)
		parent.add_child(mi)
		x += 0.05
	var band := MeshInstance3D.new()
	band.mesh = annulus(0.9)
	band.material_override = fx_mat("ring")
	parent.add_child(band)
	var dim := MeshInstance3D.new()
	dim.mesh = Cute.sphere(0.05)
	dim.material_override = dim_mat()
	parent.add_child(dim)
	# the sticky cam's floor fan (vertex-coloured additive) and the aim dots (MultiMesh)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3.ZERO, Vector3(0.1, 0, 0), Vector3(0, 0, 0.1)]:
		im.surface_set_color(Color(1, 0.3, 0.3, 0.2))
		im.surface_add_vertex(v)
	im.surface_end()
	var fan := MeshInstance3D.new()
	fan.mesh = im
	fan.material_override = fan_mat()
	parent.add_child(fan)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Cute.sphere(0.022)
	mm.instance_count = 2
	var dots := MultiMeshInstance3D.new()
	dots.multimesh = mm
	dots.material_override = dot_mat()
	parent.add_child(dots)


static var _fan: StandardMaterial3D
static var _dot: StandardMaterial3D


## The sticky cam's floor fan: vertex-coloured, additive.
static func fan_mat() -> StandardMaterial3D:
	if _fan == null:
		_fan = StandardMaterial3D.new()
		_fan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fan.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fan.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_fan.cull_mode = BaseMaterial3D.CULL_DISABLED
		_fan.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_fan.vertex_color_use_as_albedo = true
	return _fan


## The aim preview's marching dots (MultiMesh instance colours).
static func dot_mat() -> StandardMaterial3D:
	if _dot == null:
		_dot = StandardMaterial3D.new()
		_dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dot.vertex_color_use_as_albedo = true
		_dot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dot.albedo_color = Color(1.2, 1.2, 1.2)
	return _dot


static var _dim: StandardMaterial3D


## Overlay for an empty / spent gadget: greys and darkens the model.
static func dim_mat() -> StandardMaterial3D:
	if _dim == null:
		_dim = StandardMaterial3D.new()
		_dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dim.albedo_color = Color(0.16, 0.16, 0.18, 0.62)
	return _dim
