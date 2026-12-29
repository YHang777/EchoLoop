class_name GuardModels
extends RefCounted
## 3D figures for the guard archetypes (guard_types.gd), in the designer-toy style of
## cute.gd: satin vinyl, glossy eyes, no humans. Each model returns the same keys as
## Cute.guard() (root, model, pivot, head, lids, eyes, feet, rhand, lhand, radio, phase)
## so Cute.animate_guard and Heist3D._guard_pose drive it, plus "kind" and "lamp" (where
## its light hangs). animate() adds each one's own body language on top. Visual only.
##   sleepy   SNOOZER: a lavender dormouse-blob in a striped nightcap, droopy lids, a lantern
##   hound    SNIFFER: a low teal robot pup, big black nose, floppy ears, collar lamp
##   pup      GUARD PUP (heist twist): a round honey pup in a little navy guard cap, floppy
##            ears, a pink tongue, a wagging tail and a collar lamp
##   chief    RADIO CHIEF: a stout walrus in a gold-braided cap, tusks, a backpack radio
##   drone    LAMP DRONE: a hovering saucer on four rotors, a lamp hanging underneath
##   watcher  NIGHT OWL: a tall round owl with huge amber eyes and ear tufts
##   cat      NIGHT CAT (heist twist): a smoky-blue tuxedo kitten, big lime eyes, pointy ears,
##            a tall question-mark tail, a little navy guard cap with a siren bulb, a bell collar

const S := Cute.GUARD_SCALE


static func has_model(t: String) -> bool:
	return t in ["sleepy", "hound", "pup", "chief", "drone", "watcher", "cat"]


static func make(t: String) -> Dictionary:
	match t:
		"sleepy": return _sleepy()
		"hound": return _hound()
		"pup": return _pup()
		"chief": return _chief()
		"drone": return _drone()
		"watcher": return _owl()
		"cat": return _cat()
	return Cute.guard()


static func _base() -> Dictionary:
	var root := Node3D.new()
	var model := Cute._joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * S
	var pivot := Cute._joint(model, Vector3.ZERO)
	return {"root": root, "model": model, "pivot": pivot, "phase": 0.0}


static func _eyes(c: Dictionary, head: Node3D, xs: Array, y: float, z: float, r: float, lid_col: Color, iris := Color(0, 0, 0, 0)) -> void:
	var ink := Cute.satin(Cute.INK, 0.08, Color.WHITE, 0.0, 0.0, 0.0, 0.15, 0.8)
	var eyes: Array = []
	var lids: Array = []
	for x in xs:
		var eye := Cute._joint(head, Vector3(x, y, z))
		if iris.a > 0.0:
			Cute._mi(Cute.csphere(r * 1.25), Cute.satin(iris, 0.2), eye, Vector3(0, 0, 0.005), Vector3(1, 1, 0.45))
		Cute._mi(Cute.csphere(r), ink, eye, Vector3(0, 0, -0.01), Vector3(0.9, 1.1, 0.5))
		Cute._mi(Cute.csphere(r * 0.26), Cute.eye_mat(Color.WHITE, 2.2), eye, Vector3(r * 0.3, r * 0.4, -r * 0.45))
		eyes.append(eye)
		lids.append(Cute._mi(Cute.csphere(r * 1.25), Cute.satin(lid_col, 0.55), head, Vector3(x, y + r * 1.0, z - r * 0.15), Vector3(1.15, 0.62, 0.62)))
	c["eyes"] = eyes
	c["lids"] = lids
	c["lid_y"] = y
	c["lid_r"] = r


static func _feet(c: Dictionary, parent: Node3D, col: Color, xs := [-0.2, 0.2], z := -0.04, scl := Vector3(1, 0.6, 1.4)) -> void:
	var feet: Array = []
	for x in xs:
		var f := Cute._joint(parent, Vector3(x, 0.07, z))
		Cute._mi(Cute.csphere(0.13), Cute.satin(col, 0.4), f, Vector3(0, 0.01, 0), scl)
		feet.append(f)
	c["feet"] = feet


static func _hand(parent: Node3D, pos: Vector3, col: Color, r := 0.11) -> Node3D:
	var h := Cute._joint(parent, pos)
	Cute._mi(Cute.csphere(r), Cute.satin(col, 0.5), h, Vector3.ZERO)
	return h


static func _torch(hand: Node3D) -> void:
	var dark := Cute.satin(Color(0.11, 0.11, 0.14), 0.32)
	Cute._mi(Cute.cyl(0.05, 0.3), dark, hand, Vector3(0, 0, -0.12), Vector3.ONE, Vector3(PI / 2, 0, 0))
	Cute._mi(Cute.cyl(0.052, 0.01), Heist3D.glow_mat(Color(1.0, 0.95, 0.8), 4.0), hand, Vector3(0, 0, -0.272), Vector3.ONE, Vector3(PI / 2, 0, 0))


# ---------------------------------------------------------------- Snoozer

static func _sleepy() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var fur := Cute.satin(Color(0.7, 0.62, 0.9), 0.65, Color.WHITE, 0.0, 0.0, 0.07)
	var belly := Cute.satin(Color(0.95, 0.9, 1.0), 0.6)
	Cute._mi(Cute.csphere(0.6), fur, pivot, Vector3(0, 0.72, 0), Vector3(1.05, 1.0, 0.95))
	Cute._mi(Cute.csphere(0.42), belly, pivot, Vector3(0, 0.62, -0.22), Vector3(1, 1.05, 0.7))
	var head := Cute._joint(pivot, Vector3(0, 1.38, -0.02))
	Cute._mi(Cute.csphere(0.4), fur, head, Vector3.ZERO, Vector3(1.08, 0.95, 1))
	for x in [-0.32, 0.32]:
		Cute._mi(Cute.csphere(0.16), fur, head, Vector3(x, 0.3, 0.02), Vector3(1, 1, 0.5))
		Cute._mi(Cute.csphere(0.1), Cute.satin(Color(1.0, 0.75, 0.85), 0.5), head, Vector3(x, 0.3, -0.04), Vector3(1, 1, 0.4))
	_eyes(c, head, [-0.14, 0.14], 0.02, -0.34, 0.06, Color(0.62, 0.55, 0.82))
	Cute._mi(Cute.csphere(0.06), Cute.satin(Color(1.0, 0.6, 0.72), 0.4), head, Vector3(0, -0.09, -0.38))
	for x in [-0.21, 0.21]:
		Cute._mi(Cute.csphere(0.07), Cute.satin(Color(1.0, 0.6, 0.7, 1.0), 0.6), head, Vector3(x, -0.1, -0.3), Vector3(1, 0.6, 0.4))
	# nightcap: striped cone flopping to one side, pompom
	var cap := Cute._joint(head, Vector3(0.05, 0.28, 0.02))
	cap.rotation = Vector3(0.15, 0, -0.5)
	var capm := Cute.satin(Color(0.3, 0.42, 0.85), 0.55, Color(0.95, 0.95, 1.0), 6.0)
	Cute._mi(Cute.cyl(0.02, 0.5, 0.33), capm, cap, Vector3(0, 0.22, 0))
	var pom_mat: Material = Cute.satin(Color(0.98, 0.98, 1.0), 0.7)
	if Art.new_look():
		pom_mat = Cute.threat_mats()[1]        # the pompom is its siren bulb
		Cute.threat_band(c, head, Vector3(0, 0.19, -0.31), 0.42, pom_mat)   # a sleep mask pushed up
	Cute._mi(Cute.csphere(0.09), pom_mat, cap, Vector3(0, 0.49, 0))
	c["cap"] = cap
	var lhand := _hand(pivot, Vector3(-0.58, 0.72, -0.15), Color(0.7, 0.62, 0.9))
	var rhand := _hand(pivot, Vector3(0.58, 0.82, -0.2), Color(0.7, 0.62, 0.9))
	# a little lantern (the light hangs off rhand like the flashlight)
	var gold := Cute.pbr(Color(0.95, 0.75, 0.3), 0.3, 0.8)
	Cute._mi(Cute.cyl(0.07, 0.16), Cute.pbr(Color(1.0, 0.92, 0.6), 0.2), rhand, Vector3(0, -0.02, -0.15))
	Cute._mi(Cute.cyl(0.08, 0.025), gold, rhand, Vector3(0, 0.07, -0.15))
	Cute._mi(Cute.csphere(0.05), Heist3D.glow_mat(Color(1.0, 0.85, 0.5), 3.0), rhand, Vector3(0, -0.02, -0.15))
	c["head"] = head
	c["lhand"] = lhand
	c["rhand"] = rhand
	c["radio"] = lhand
	c["donut"] = lhand
	_feet(c, c["model"], Color(0.55, 0.48, 0.75))
	c["kind"] = "sleepy"
	return c


# ---------------------------------------------------------------- Sniffer

static func _hound() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var teal := Cute.satin(Color(0.2, 0.72, 0.72), 0.35, Color.WHITE, 0.0, 0.0, 0.06)
	var cream := Cute.satin(Color(0.96, 0.93, 0.85), 0.45)
	var dark := Cute.satin(Color(0.12, 0.13, 0.16), 0.3)
	# body: a long rounded bean, low to the ground
	Cute._mi(Cute.csphere(0.42), teal, pivot, Vector3(0, 0.55, 0.12), Vector3(0.85, 0.75, 1.35))
	Cute._mi(Cute.csphere(0.3), cream, pivot, Vector3(0, 0.45, -0.05), Vector3(0.8, 0.6, 1.1))
	# antenna tail with a blinking tip
	var tail := Cute._joint(pivot, Vector3(0, 0.7, 0.62))
	Cute._mi(Cute.cyl(0.02, 0.35), dark, tail, Vector3(0, 0.15, 0.05), Vector3.ONE, Vector3(-0.5, 0, 0))
	var tip: Material = Heist3D.glow_mat(Color(1.0, 0.4, 0.3), 3.0)
	if Art.new_look():
		tip = Cute.threat_mats()[1]
	Cute._mi(Cute.csphere(0.05), tip, tail, Vector3(0, 0.31, 0.14))
	c["tail"] = tail
	var head := Cute._joint(pivot, Vector3(0, 0.85, -0.48))
	Cute._mi(Cute.csphere(0.32), teal, head, Vector3.ZERO, Vector3(1.0, 0.9, 1.0))
	Cute._mi(Cute.csphere(0.2), cream, head, Vector3(0, -0.08, -0.25), Vector3(1.0, 0.8, 1.1))
	var nose := Cute._joint(head, Vector3(0, -0.02, -0.47))
	Cute._mi(Cute.csphere(0.085), Cute.satin(Cute.INK, 0.1, Color.WHITE, 0.0, 0.0, 0.0, 0.3, 0.9), nose, Vector3.ZERO, Vector3(1.2, 0.9, 1))
	c["nose"] = nose
	var ears: Array = []
	for x in [-0.27, 0.27]:
		var ear := Cute._joint(head, Vector3(x, 0.18, 0.02))
		Cute._mi(Cute.csphere(0.14), dark, ear, Vector3(signf(x) * 0.05, -0.12, 0), Vector3(0.45, 1.2, 0.8))
		ear.rotation.z = signf(x) * 0.5
		ears.append(ear)
	c["ears"] = ears
	_eyes(c, head, [-0.13, 0.13], 0.08, -0.27, 0.055, Color(0.2, 0.72, 0.72))
	if Art.new_look():
		Cute.threat_band(c, head, Vector3(0, 0.25, -0.22), 0.34, tip)
	# collar with the lamp
	Cute._mi(Cute.torus(0.2, 0.26), Cute.satin(Color(0.95, 0.35, 0.3), 0.4), pivot, Vector3(0, 0.72, -0.35), Vector3(1, 1, 1), Vector3(1.2, 0, 0))
	var lamp := Cute._joint(pivot, Vector3(0, 0.66, -0.58))
	Cute._mi(Cute.csphere(0.06), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 3.0), lamp, Vector3.ZERO)
	c["head"] = head
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(pivot, Vector3(-0.3, 0.6, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	# four stubby legs: the front pair animate as "feet", the back pair copy them
	_feet(c, c["model"], Color(0.12, 0.13, 0.16), [-0.2, 0.2], -0.35, Vector3(0.8, 0.7, 1.0))
	var back: Array = []
	for x in [-0.2, 0.2]:
		var f := Cute._joint(c["model"], Vector3(x, 0.07, 0.5))
		Cute._mi(Cute.csphere(0.13), dark, f, Vector3(0, 0.01, 0), Vector3(0.8, 0.7, 1.0))
		back.append(f)
	c["back_feet"] = back
	c["kind"] = "hound"
	return c


# ---------------------------------------------------------------- Guard Pup

## The guard dog twist (twists.gd): a cartoon pup, round and soft like the crew, never
## snarling. Same joints as the Sniffer (tail, nose, ears, back feet) so it animates alike.
static func _pup() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var fur := Cute.satin(Color(0.96, 0.72, 0.42), 0.62, Color.WHITE, 0.0, 0.0, 0.07)
	var cream := Cute.satin(Color(1.0, 0.94, 0.84), 0.6)
	var brown := Cute.satin(Color(0.78, 0.5, 0.3), 0.62, Color.WHITE, 0.0, 0.0, 0.05)
	var navy := Cute.satin(Color(0.16, 0.22, 0.45), 0.45)
	var gold := Cute.pbr(Color(1.0, 0.8, 0.32), 0.28, 0.85)
	# body: a short round loaf, cream tummy
	Cute._mi(Cute.csphere(0.4), fur, pivot, Vector3(0, 0.5, 0.1), Vector3(0.9, 0.82, 1.2))
	Cute._mi(Cute.csphere(0.3), cream, pivot, Vector3(0, 0.42, -0.08), Vector3(0.82, 0.66, 1.0))
	# a fluffy tail held high (wags)
	var tail := Cute._joint(pivot, Vector3(0, 0.66, 0.52))
	Cute._mi(Cute.csphere(0.1), fur, tail, Vector3(0, 0.1, 0.04), Vector3(0.8, 1.5, 0.8), Vector3(-0.45, 0, 0))
	Cute._mi(Cute.csphere(0.075), cream, tail, Vector3(0, 0.25, 0.1))
	c["tail"] = tail
	# a big round head (cartoon proportions), cream muzzle and cheeks
	var head := Cute._joint(pivot, Vector3(0, 0.98, -0.34))
	Cute._mi(Cute.csphere(0.4), fur, head, Vector3.ZERO, Vector3(1.05, 0.95, 0.95))
	Cute._mi(Cute.csphere(0.2), cream, head, Vector3(0, -0.13, -0.3), Vector3(1.15, 0.78, 0.8))
	for x in [-0.25, 0.25]:
		Cute._mi(Cute.csphere(0.07), Cute.satin(Color(1.0, 0.62, 0.62), 0.6), head, Vector3(x, -0.08, -0.31), Vector3(1, 0.65, 0.4))
	var nose := Cute._joint(head, Vector3(0, -0.06, -0.47))
	Cute._mi(Cute.csphere(0.07), Cute.satin(Cute.INK, 0.1, Color.WHITE, 0.0, 0.0, 0.0, 0.3, 0.9), nose, Vector3.ZERO, Vector3(1.3, 0.9, 1))
	Cute._mi(Cute.csphere(0.018), Cute.eye_mat(Color.WHITE, 1.4), nose, Vector3(-0.025, 0.03, -0.05))
	c["nose"] = nose
	# a little pink tongue (happy pant)
	var tongue := Cute._joint(head, Vector3(0.03, -0.24, -0.36))
	Cute._mi(Cute.csphere(0.06), Cute.satin(Color(1.0, 0.5, 0.58), 0.4), tongue, Vector3(0, -0.03, 0), Vector3(0.85, 1.15, 0.45))
	c["tongue"] = tongue
	# big floppy ears hanging by the cheeks
	var ears: Array = []
	for x in [-0.33, 0.33]:
		var ear := Cute._joint(head, Vector3(x, 0.16, 0.05))
		Cute._mi(Cute.csphere(0.15), brown, ear, Vector3(signf(x) * 0.02, -0.19, 0), Vector3(0.36, 1.2, 0.75))
		ear.rotation.z = signf(x) * 0.1
		ears.append(ear)
	c["ears"] = ears
	_eyes(c, head, [-0.15, 0.15], 0.05, -0.33, 0.07, Color(0.96, 0.72, 0.42))
	# a small navy guard cap with a gold badge; the siren bulb on top carries the threat colour
	var cap := Cute._joint(head, Vector3(0, 0.3, 0.0))
	cap.rotation.x = -0.12
	Cute._mi(Cute.cyl(0.2, 0.13, 0.24), navy, cap, Vector3(0, 0.04, 0))
	Cute._mi(Cute.cyl(0.25, 0.025), navy, cap, Vector3(0, -0.02, -0.08), Vector3(1, 1, 0.9))
	Cute._mi(Cute.csphere(0.05), gold, cap, Vector3(0, 0.05, -0.21), Vector3(1, 1.1, 0.4))
	var bulb_mat: Material = Heist3D.glow_mat(Color(1.0, 0.85, 0.4), 2.0)
	if Art.new_look():
		var tm := Cute.threat_mats()
		c["threat"] = [tm[0], tm[1]]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
		bulb_mat = tm[1]
	Cute._mi(Cute.csphere(0.055), bulb_mat, cap, Vector3(0, 0.15, 0))
	c["cap"] = cap
	# a red collar with a gold tag; the lamp hangs under the chin
	Cute._mi(Cute.torus(0.19, 0.24), Cute.satin(Color(0.92, 0.3, 0.3), 0.4), pivot, Vector3(0, 0.74, -0.28), Vector3.ONE, Vector3(1.25, 0, 0))
	Cute._mi(Cute.csphere(0.05), gold, pivot, Vector3(0, 0.62, -0.47), Vector3(1, 1, 0.5))
	var lamp := Cute._joint(pivot, Vector3(0, 0.6, -0.5))
	Cute._mi(Cute.csphere(0.035), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 3.0), lamp, Vector3(0, -0.04, -0.02))
	c["head"] = head
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(pivot, Vector3(-0.3, 0.6, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	# four round paws: the front pair animate as "feet", the back pair copy them
	_feet(c, c["model"], Color(1.0, 0.94, 0.84), [-0.18, 0.18], -0.28, Vector3(0.85, 0.7, 1.0))
	var back: Array = []
	for x in [-0.18, 0.18]:
		var f := Cute._joint(c["model"], Vector3(x, 0.07, 0.42))
		Cute._mi(Cute.csphere(0.13), cream, f, Vector3(0, 0.01, 0), Vector3(0.85, 0.7, 1.0))
		back.append(f)
	c["back_feet"] = back
	c["kind"] = "pup"
	return c


# ---------------------------------------------------------------- Radio Chief

static func _chief() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var hide := Cute.satin(Color(0.62, 0.45, 0.36), 0.6, Color.WHITE, 0.0, 0.0, 0.06)
	var uni := Cute.satin(Color(0.18, 0.22, 0.42), 0.5)
	var gold := Cute.pbr(Color(1.0, 0.78, 0.3), 0.28, 0.85)
	var ivory := Cute.satin(Color(0.98, 0.95, 0.86), 0.3)
	Cute._mi(Cute.csphere(0.66), hide, pivot, Vector3(0, 0.78, 0), Vector3(1.12, 1.05, 1.0))
	Cute._mi(Cute.csphere(0.62), uni, pivot, Vector3(0, 0.72, 0.02), Vector3(1.14, 0.8, 1.02))
	for i in 3:
		Cute._mi(Cute.csphere(0.04), gold, pivot, Vector3(0, 0.92 - i * 0.16, -0.62), Vector3(1, 1, 0.5))
	# gold epaulettes
	for x in [-0.6, 0.6]:
		Cute._mi(Cute.csphere(0.13), gold, pivot, Vector3(x, 1.12, 0), Vector3(1.2, 0.5, 1))
	# backpack radio with a whip antenna
	var pack := Cute._joint(pivot, Vector3(0, 0.95, 0.6))
	Cute._mi(Cute.box(Vector3(0.5, 0.55, 0.25)), Cute.satin(Color(0.24, 0.3, 0.22), 0.5), pack, Vector3.ZERO)
	Cute._mi(Cute.cyl(0.012, 0.9), Cute.satin(Color(0.1, 0.1, 0.12), 0.3), pack, Vector3(0.17, 0.7, 0.05))
	var blink_mat: Material = Heist3D.glow_mat(Color(1.0, 0.3, 0.25), 4.0)
	if Art.new_look():
		blink_mat = Cute.threat_mats()[1]
	var blink := Cute._mi(Cute.csphere(0.04), blink_mat, pack, Vector3(0.17, 1.15, 0.05))
	c["blink"] = blink
	var head := Cute._joint(pivot, Vector3(0, 1.48, -0.04))
	Cute._mi(Cute.csphere(0.4), hide, head, Vector3.ZERO, Vector3(1.1, 0.95, 1.0))
	# muzzle, big moustache, tusks
	Cute._mi(Cute.csphere(0.2), Cute.satin(Color(0.72, 0.55, 0.45), 0.6), head, Vector3(-0.1, -0.12, -0.32), Vector3(1, 0.8, 0.8))
	Cute._mi(Cute.csphere(0.2), Cute.satin(Color(0.72, 0.55, 0.45), 0.6), head, Vector3(0.1, -0.12, -0.32), Vector3(1, 0.8, 0.8))
	Cute._mi(Cute.csphere(0.06), Cute.satin(Cute.INK, 0.2), head, Vector3(0, -0.02, -0.44))
	for x in [-0.1, 0.1]:
		Cute._mi(Cute.cyl(0.03, 0.26, 0.012), ivory, head, Vector3(x, -0.32, -0.38), Vector3.ONE, Vector3(0.15, 0, 0))
	_eyes(c, head, [-0.15, 0.15], 0.1, -0.34, 0.055, Color(0.62, 0.45, 0.36))
	if Art.new_look():
		Cute.threat_band(c, head, Vector3(0, 0.2, -0.35), 0.4, blink_mat)
	# peaked cap with gold braid
	Cute._mi(Cute.cyl(0.33, 0.22, 0.36), uni, head, Vector3(0, 0.33, 0))
	Cute._mi(Cute.cyl(0.37, 0.05), gold, head, Vector3(0, 0.24, 0))
	Cute._mi(Cute.cyl(0.38, 0.025), Cute.satin(Color(0.08, 0.08, 0.1), 0.3), head, Vector3(0, 0.22, -0.08), Vector3(1, 1, 1.2))
	Cute._mi(Cute.csphere(0.07), gold, head, Vector3(0, 0.37, -0.35), Vector3(1, 1.1, 0.4))
	var lhand := _hand(pivot, Vector3(-0.66, 0.78, -0.15), Color(0.62, 0.45, 0.36), 0.13)
	var radio := Cute._joint(lhand, Vector3(0.02, 0.07, -0.1))
	Cute._mi(Cute.capsule(0.045, 0.2), Cute.satin(Color(0.1, 0.1, 0.12), 0.3), radio, Vector3.ZERO, Vector3(1.1, 1, 0.75))
	Cute._mi(Cute.csphere(0.014), Cute.eye_mat(Color(0.4, 1.0, 0.5), 3.0), radio, Vector3(-0.02, 0.07, -0.035))
	var rhand := _hand(pivot, Vector3(0.66, 0.88, -0.2), Color(0.62, 0.45, 0.36), 0.13)
	_torch(rhand)
	c["head"] = head
	c["lhand"] = lhand
	c["rhand"] = rhand
	c["radio"] = radio
	c["donut"] = radio
	_feet(c, c["model"], Color(0.11, 0.11, 0.14), [-0.25, 0.25], -0.04, Vector3(1.2, 0.6, 1.5))
	c["kind"] = "chief"
	return c


# ---------------------------------------------------------------- Lamp Drone

static func _drone() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var shell := Cute.satin(Color(0.92, 0.93, 0.96), 0.25, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.8)
	var dark := Cute.satin(Color(0.14, 0.15, 0.2), 0.3)
	var body := Cute._joint(pivot, Vector3(0, 2.1, 0))
	Cute._mi(Cute.csphere(0.42), shell, body, Vector3.ZERO, Vector3(1.2, 0.45, 1.2))
	Cute._mi(Cute.cyl(0.47, 0.06), dark, body, Vector3(0, -0.02, 0))
	# the face: a dark visor with two glowing eyes
	var head := Cute._joint(body, Vector3(0, 0.05, -0.3))
	Cute._mi(Cute.csphere(0.2), dark, head, Vector3.ZERO, Vector3(1.5, 0.7, 0.6))
	var eyes: Array = []
	var lids: Array = []
	var eye_m: Material = Cute.eye_mat(Color(0.4, 0.9, 1.0), 3.0)
	if Art.new_look():
		eye_m = Cute.threat_mats()[0]
		c["threat"] = [eye_m]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
	for x in [-0.1, 0.1]:
		var e := Cute._joint(head, Vector3(x, 0.01, -0.1))
		var pill := Cute._joint(e, Vector3.ZERO)
		if Art.new_look():
			Cute._mi(Cute.capsule(0.03, 0.11), eye_m, pill, Vector3.ZERO, Vector3(1, 1, 0.4), Vector3(0, 0, PI / 2))
			c["pills"].append(pill)
		else:
			Cute._mi(Cute.csphere(0.04), eye_m, pill, Vector3.ZERO, Vector3(1, 0.8, 0.5))
		eyes.append(e)
		lids.append(Cute._mi(Cute.csphere(0.01), dark, head, Vector3(x, 0.2, 0)))
	c["eyes"] = eyes
	c["lids"] = lids
	# four arms with rotors
	var rotors: Array = []
	for i in 4:
		var a := PI / 4.0 + PI / 2.0 * i
		var arm_end := Vector3(cos(a) * 0.62, 0.05, sin(a) * 0.62)
		var arm := Cute._mi(Cute.cyl(0.03, 0.5), dark, body, arm_end * 0.55, Vector3.ONE, Vector3(0, -a, PI / 2))
		arm.rotation = Vector3(0, -a, PI / 2)
		Cute._mi(Cute.cyl(0.07, 0.08), dark, body, arm_end)
		var rot := Cute._joint(body, arm_end + Vector3(0, 0.07, 0))
		for k in 2:
			Cute._mi(Cute.box(Vector3(0.42, 0.012, 0.06)), Cute.satin(Color(0.3, 0.3, 0.36, 1.0), 0.4), rot, Vector3.ZERO, Vector3.ONE, Vector3(0, k * PI / 2, 0))
		rotors.append(rot)
	c["rotors"] = rotors
	# the lamp under it, aimed ahead and down
	var lamp := Cute._joint(body, Vector3(0, -0.22, -0.05))
	Cute._mi(Cute.cyl(0.1, 0.12, 0.06), dark, lamp, Vector3.ZERO)
	Cute._mi(Cute.cyl(0.085, 0.01), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 5.0), lamp, Vector3(0, -0.065, 0))
	c["head"] = head
	c["body"] = body
	c["lamp"] = lamp
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(body, Vector3(-0.3, 0, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	c["feet"] = [Cute._joint(body, Vector3(-0.1, -0.2, 0)), Cute._joint(body, Vector3(0.1, -0.2, 0))]
	c["kind"] = "drone"
	return c


# ---------------------------------------------------------------- Night Owl

static func _owl() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var brown := Cute.satin(Color(0.5, 0.36, 0.24), 0.65, Color.WHITE, 0.0, 0.0, 0.06)
	var chest := Cute.satin(Color(0.93, 0.85, 0.7), 0.6, Color(0.75, 0.6, 0.45), 7.0)
	var horn := Cute.satin(Color(0.98, 0.72, 0.25), 0.35)
	Cute._mi(Cute.csphere(0.58), brown, pivot, Vector3(0, 0.95, 0), Vector3(0.95, 1.35, 0.9))
	Cute._mi(Cute.csphere(0.44), chest, pivot, Vector3(0, 0.82, -0.2), Vector3(0.9, 1.25, 0.65))
	# folded wings
	for x in [-0.5, 0.5]:
		Cute._mi(Cute.csphere(0.32), Cute.satin(Color(0.42, 0.3, 0.2), 0.6), pivot, Vector3(x, 0.95, 0.05), Vector3(0.35, 1.2, 0.85))
	var head := Cute._joint(pivot, Vector3(0, 1.78, -0.02))
	Cute._mi(Cute.csphere(0.44), brown, head, Vector3.ZERO, Vector3(1.15, 0.9, 1.0))
	# facial disc + huge eyes
	Cute._mi(Cute.csphere(0.36), Cute.satin(Color(0.9, 0.82, 0.68), 0.6), head, Vector3(0, -0.02, -0.18), Vector3(1.25, 0.95, 0.6))
	# toy look: pale lemon irises (amber is the "curious" threat colour, ART_BIBLE.md)
	_eyes(c, head, [-0.17, 0.17], 0.02, -0.38, 0.09, Color(0.5, 0.36, 0.24),
		Color(0.98, 0.92, 0.52) if Art.new_look() else Color(1.0, 0.68, 0.12))
	if Art.new_look():
		Cute.threat_band(c, head, Vector3(0, 0.25, -0.34), 0.46)
	Cute._mi(Cute.cyl(0.0, 0.14, 0.06), horn, head, Vector3(0, -0.13, -0.44), Vector3.ONE, Vector3(PI * 0.9, 0, 0))
	# ear tufts
	for x in [-0.3, 0.3]:
		Cute._mi(Cute.cyl(0.0, 0.26, 0.09), brown, head, Vector3(x, 0.38, 0), Vector3.ONE, Vector3(0, 0, -signf(x) * 0.35))
	# the light: a narrow beam from between the eyes (a long stare)
	var rhand := Cute._joint(head, Vector3(0, 0.0, -0.4))
	c["head"] = head
	c["rhand"] = rhand
	c["lhand"] = Cute._joint(pivot, Vector3(-0.5, 0.8, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	_feet(c, c["model"], Color(0.98, 0.72, 0.25), [-0.18, 0.18], -0.1, Vector3(1.0, 0.45, 1.3))
	c["kind"] = "watcher"
	return c


# ---------------------------------------------------------------- Night Cat

## The night cat twist (twists.gd): a soft round kitten, not a hunter. Smoky blue with a white
## bib, muzzle and socks; the silhouette is the pointed ears and the tall curled tail (nothing
## else in the building has either). Same joints as the pup (tail, nose, ears, back feet).
static func _cat() -> Dictionary:
	var c := _base()
	var pivot: Node3D = c["pivot"]
	var fur := Cute.satin(Color(0.38, 0.42, 0.56), 0.62, Color.WHITE, 0.0, 0.0, 0.07)
	var white := Cute.satin(Color(0.97, 0.96, 0.98), 0.6)
	var pink := Cute.satin(Color(1.0, 0.62, 0.72), 0.5)
	var navy := Cute.satin(Color(0.16, 0.22, 0.45), 0.45)
	var gold := Cute.pbr(Color(1.0, 0.8, 0.32), 0.28, 0.85)
	# body: a small upright loaf, white bib
	Cute._mi(Cute.csphere(0.36), fur, pivot, Vector3(0, 0.46, 0.12), Vector3(0.88, 0.9, 1.15))
	Cute._mi(Cute.csphere(0.26), white, pivot, Vector3(0, 0.46, -0.12), Vector3(0.8, 0.95, 0.75))
	# the tall question-mark tail (two segments, a white tip)
	var tail := Cute._joint(pivot, Vector3(0, 0.5, 0.48))
	Cute._mi(Cute.capsule(0.06, 0.5), fur, tail, Vector3(0, 0.26, 0.05), Vector3.ONE, Vector3(-0.2, 0, 0))
	var tip := Cute._joint(tail, Vector3(0, 0.5, 0.1))
	Cute._mi(Cute.capsule(0.06, 0.26), fur, tip, Vector3(0, 0.08, -0.06), Vector3.ONE, Vector3(-1.1, 0, 0))
	Cute._mi(Cute.csphere(0.07), white, tip, Vector3(0, 0.12, -0.17))
	c["tail"] = tail
	c["tail_tip"] = tip
	# a big round head, white muzzle, pink nose, whiskers
	var head := Cute._joint(pivot, Vector3(0, 0.98, -0.18))
	Cute._mi(Cute.csphere(0.38), fur, head, Vector3.ZERO, Vector3(1.12, 0.92, 0.95))
	Cute._mi(Cute.csphere(0.17), white, head, Vector3(-0.07, -0.13, -0.28), Vector3(1.0, 0.75, 0.75))
	Cute._mi(Cute.csphere(0.17), white, head, Vector3(0.07, -0.13, -0.28), Vector3(1.0, 0.75, 0.75))
	var nose := Cute._joint(head, Vector3(0, -0.06, -0.39))
	Cute._mi(Cute.csphere(0.04), pink, nose, Vector3.ZERO, Vector3(1.3, 0.8, 0.8))
	c["nose"] = nose
	var wh := Cute.satin(Color(0.98, 0.98, 1.0), 0.4)
	for x in [-1.0, 1.0]:
		for k in 2:
			Cute._mi(Cute.cyl(0.006, 0.26), wh, head, Vector3(x * 0.2, -0.1 - k * 0.04, -0.3), Vector3.ONE,
				Vector3(0, 0, x * (PI / 2 - 0.12 + k * 0.22)))
	for x in [-0.24, 0.24]:
		Cute._mi(Cute.csphere(0.06), Cute.satin(Color(1.0, 0.6, 0.7), 0.6), head, Vector3(x, -0.1, -0.29), Vector3(1, 0.6, 0.4))
	# pointed ears: cones with a pink inside
	var ears: Array = []
	for x in [-0.22, 0.22]:
		var ear := Cute._joint(head, Vector3(x, 0.26, 0.0))
		ear.rotation.z = -signf(x) * 0.32
		Cute._mi(Cute.cyl(0.0, 0.13, 0.24), fur, ear, Vector3(0, 0.1, 0))
		Cute._mi(Cute.cyl(0.0, 0.08, 0.16), pink, ear, Vector3(0, 0.08, -0.06), Vector3(1, 1, 0.5))
		ears.append(ear)
	c["ears"] = ears
	# big lime eyes (slit pupils come from the ink pupil squashed thin)
	_eyes(c, head, [-0.14, 0.14], 0.04, -0.3, 0.07, Color(0.38, 0.42, 0.56), Color(0.72, 0.95, 0.45))
	# a little navy guard cap between the ears, gold badge, the siren bulb on top
	var cap := Cute._joint(head, Vector3(0, 0.3, 0.04))
	cap.rotation.x = -0.1
	Cute._mi(Cute.cyl(0.13, 0.08, 0.16), navy, cap, Vector3(0, 0.02, 0))
	Cute._mi(Cute.cyl(0.16, 0.02), navy, cap, Vector3(0, -0.02, -0.06), Vector3(1, 1, 0.9))
	Cute._mi(Cute.csphere(0.035), gold, cap, Vector3(0, 0.03, -0.14), Vector3(1, 1.1, 0.4))
	var bulb_mat: Material = Heist3D.glow_mat(Color(1.0, 0.85, 0.4), 2.0)
	if Art.new_look():
		var tm := Cute.threat_mats()
		c["threat"] = [tm[0], tm[1]]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
		bulb_mat = tm[1]
	Cute._mi(Cute.csphere(0.04), bulb_mat, cap, Vector3(0, 0.11, 0))
	c["cap"] = cap
	# a red collar with a gold bell; the lamp hangs under the chin
	Cute._mi(Cute.torus(0.17, 0.22), Cute.satin(Color(0.92, 0.3, 0.3), 0.4), pivot, Vector3(0, 0.74, -0.12), Vector3.ONE, Vector3(1.35, 0, 0))
	Cute._mi(Cute.csphere(0.055), gold, pivot, Vector3(0, 0.64, -0.3))
	var lamp := Cute._joint(pivot, Vector3(0, 0.62, -0.34))
	Cute._mi(Cute.csphere(0.03), Heist3D.glow_mat(Color(1.0, 0.95, 0.75), 3.0), lamp, Vector3(0, -0.04, -0.02))
	c["head"] = head
	c["rhand"] = lamp
	c["lhand"] = Cute._joint(pivot, Vector3(-0.28, 0.5, 0))
	c["radio"] = c["lhand"]
	c["donut"] = c["lhand"]
	# white socks: the front pair animate as "feet", the back pair copy them
	_feet(c, c["model"], Color(0.97, 0.96, 0.98), [-0.15, 0.15], -0.2, Vector3(0.75, 0.6, 0.95))
	var back: Array = []
	for x in [-0.17, 0.17]:
		var f := Cute._joint(c["model"], Vector3(x, 0.07, 0.36))
		Cute._mi(Cute.csphere(0.13), white, f, Vector3(0, 0.01, 0), Vector3(0.8, 0.6, 1.0))
		back.append(f)
	c["back_feet"] = back
	c["kind"] = "cat"
	return c


# ---------------------------------------------------------------- animation

## Walk cycle, eyelids and each type's body language (visual only). out: darted, napping
## or EMP'd; walking: moved this frame; sus: 0..1 (alarm: 1).
static func animate(n: Dictionary, g: Dictionary, delta: float, t: float, sus: float, out: bool, walking: bool) -> void:
	var k := minf(1.0, delta * 8.0)
	var head: Node3D = n["head"]
	var pivot: Node3D = n["pivot"]
	var kind := String(n.get("kind", ""))
	if not n.has("rest"):
		var feet0: Array = []
		for f in n["feet"]:
			feet0.append((f as Node3D).position)
		n["rest"] = {"head": head.position, "feet": feet0}
	var rest: Dictionary = n["rest"]
	if walking and not out:
		n["phase"] = float(n["phase"]) + delta * 8.0
	var ph: float = n["phase"]
	var s := absf(sin(ph)) if walking and not out else 0.0
	if kind != "drone":
		var sy := 1.0 + 0.025 * s
		pivot.position.y = 0.045 * pow(s, 0.8)
		pivot.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
		pivot.rotation.z = sin(ph) * 0.05 if walking and not out else lerpf(pivot.rotation.z, 0.0, k)
		pivot.rotation.x = lerpf(pivot.rotation.x, 0.0, k)
	var feet: Array = n["feet"]
	for i in feet.size():
		var sw := sin(ph) * (1.0 if i == 0 else -1.0) if walking and not out else 0.0
		var p0: Vector3 = rest["feet"][i]
		(feet[i] as Node3D).position = p0 + Vector3(0, maxf(0.0, sw) * 0.05, sw * 0.13)
	# eyelids: droopy at rest, wide when suspicious, shut when out; a blink now and then
	var open := clampf(sus * 1.5, 0.0, 1.0)
	var blink := fposmod(t * 1.0 + float(n.get("seed", 0.0)), 4.3) < 0.12
	var ly: float = n.get("lid_y", 0.0)
	var lr: float = n.get("lid_r", 0.05)
	for l in n["lids"]:
		var lift := 0.0 if (out or blink) else lr * (0.85 + 0.75 * open)
		(l as Node3D).position.y = ly + lift
	for e in n["eyes"]:
		(e as Node3D).scale = Vector3.ONE * (1.0 + 0.2 * open)
	head.position = (rest["head"] as Vector3) + Vector3(0, 0.08 * open, 0)
	head.rotation = Vector3(0.06 * open, sin(t * 0.5) * 0.25 * (1.0 - open), 0.0)
	var st := int(g.get("state", 0))
	match kind:
		"sleepy":
			var cap: Node3D = n["cap"]
			cap.rotation.z = -0.5 + 0.08 * sin(t * 1.3)
			if out:
				# sound asleep: slumped, head nodding, cap drooping over
				pivot.rotation.x = 0.16
				head.rotation = Vector3(0.35 + 0.08 * sin(t * 1.6), 0, 0.25)
				head.position.y -= 0.06
				pivot.scale = Vector3.ONE * (1.0 + 0.035 * sin(t * 1.6))
				cap.rotation.z = -0.95
		"hound", "pup":
			var back: Array = n["back_feet"]
			for i in 2:
				var sw := sin(ph) * (-1.0 if i == 0 else 1.0) if walking and not out else 0.0
				(back[i] as Node3D).position = Vector3((back[i] as Node3D).position.x, 0.07 + maxf(0.0, sw) * 0.05, 0.5 + sw * 0.13)
			(n["tail"] as Node3D).rotation.y = sin(t * (16.0 if st == GuardTypes.G_TRACK else 4.0)) * 0.5
			var sniff := st in [GuardTypes.G_TRACK, Level.G_LOOK]
			if sniff:
				head.position.y = (rest["head"] as Vector3).y - 0.25
				head.rotation.x = -0.45
				head.rotation.y = sin(t * 9.0) * 0.25
				(n["nose"] as Node3D).scale = Vector3.ONE * (1.0 + 0.18 * absf(sin(t * 18.0)))
			for e in n["ears"]:
				(e as Node3D).rotation.x = 0.25 * sin(t * 7.0 + (1.0 if walking else 0.0))
			if kind == "pup" and not out:
				# a happy pup: the tail goes like mad, the tongue bobs, a hop while trotting
				(n["tail"] as Node3D).rotation.y = sin(t * (20.0 if st == GuardTypes.G_TRACK else 9.0)) * 0.65
				(n["tongue"] as Node3D).position.y = -0.24 + 0.015 * sin(t * 12.0)
				if not sniff:
					head.rotation.z = sin(t * 2.2) * 0.08
			if out:
				pivot.rotation.z = 1.25           # flopped over on its side
				pivot.position.y = 0.12
		"chief":
			var calling := int(g.get("call_t", 0)) > 0 or int(g.get("radio_t", 0)) > 0
			(n["blink"] as Node3D).visible = fmod(t, 1.2) < 0.2 or (calling and fmod(t, 0.25) < 0.12)
			var lh: Node3D = n["lhand"]
			lh.position = lh.position.lerp(Vector3(-0.34, 1.36, -0.42) if calling else Vector3(-0.66, 0.78, -0.15), k * 1.5)
			if calling:
				head.rotation.z = 0.15
		"drone":
			var body: Node3D = n["body"]
			var emp := int(g.get("emp_t", 0)) > 0
			body.position.y = lerpf(body.position.y, 0.4 if emp else 2.1 + 0.07 * sin(t * 2.2), k * (0.5 if emp else 1.0))
			body.rotation.z = sin(t * 1.7) * 0.06 + (0.35 if emp else 0.0)
			body.rotation.x = 0.12 if walking else 0.04
			for r in n["rotors"]:
				(r as Node3D).rotation.y += delta * (1.5 if emp else 45.0)
			for e in n["eyes"]:
				(e as Node3D).visible = not emp or fmod(t * 7.0, 1.0) < 0.2
		"cat":
			var back: Array = n["back_feet"]
			for i in 2:
				var sw := sin(ph) * (-1.0 if i == 0 else 1.0) if walking and not out else 0.0
				(back[i] as Node3D).position = Vector3((back[i] as Node3D).position.x, 0.07 + maxf(0.0, sw) * 0.05, 0.36 + sw * 0.11)
			var tail: Node3D = n["tail"]
			var pounce := st == GuardTypes.G_POUNCE
			var groom := pounce and int(g.get("groom_t", 0)) > 0
			if groom:
				# sat down licking a paw: eyes shut, head dipped to one side, tail curled round
				pivot.rotation.x = -0.12
				pivot.position.y = -0.04
				head.rotation = Vector3(0.35, 0.3, 0.3 + 0.06 * sin(t * 9.0))
				tail.rotation = Vector3(-0.9, 0.9, 0)
				for l in n["lids"]:
					(l as Node3D).position.y = float(n.get("lid_y", 0.0))
			elif pounce:
				# chasing the dot: low crouch, wide eyes, the bottom wiggle, tail lashing
				pivot.rotation.x = 0.18
				pivot.position.y = 0.0 if walking else -0.05
				head.rotation = Vector3(0.12, sin(t * 11.0) * 0.12, 0.0)
				pivot.rotation.z = sin(t * 18.0) * 0.07 if not walking else pivot.rotation.z
				tail.rotation = Vector3(0.25, sin(t * 14.0) * 0.6, 0)
				for e in n["eyes"]:
					(e as Node3D).scale = Vector3.ONE * 1.35
			elif GuardTypes.sniffing(g):
				# bumped into someone standing still: nose down, sniffing, ears forward
				head.rotation = Vector3(0.42, sin(t * 7.0) * 0.18, 0.0)
				pivot.rotation.x = 0.1
				tail.rotation = Vector3(0.1, sin(t * 3.0) * 0.2, 0)
			else:
				# strolling: the tail sways slowly, its tip curls
				tail.rotation = Vector3(-0.1 + 0.05 * sin(t * 1.3), sin(t * 1.7) * 0.3, 0)
			(n["tail_tip"] as Node3D).rotation.y = sin(t * 2.3) * 0.4
			for e in n["ears"]:
				(e as Node3D).rotation.x = 0.15 * sin(t * 0.9 + (1.0 if sus > 0.3 else 0.0)) - (0.3 if sus > 0.3 else 0.0)
			if out:
				pivot.rotation.z = 1.25           # flopped over on its side, fast asleep
				pivot.position.y = 0.12
		"watcher":
			if int(g.get("odd_t", 0)) > 0:
				head.rotation.z = sin(t * 30.0) * 0.12              # a double-take
				for e in n["eyes"]:
					(e as Node3D).scale = Vector3.ONE * 1.4
			if out:
				head.rotation = Vector3(0.3, 0, 0.3)
	# toy look: the visor pills and siren bulb carry the threat colour (ART_BIBLE.md "Guards")
	Cute.threat_update(n, delta, t, sus >= 0.999, 0.0 if out else sus, blink or out)
	if int(g.get("stuck_t", 0)) > 0:
		pivot.rotation.z = sin(t * 22.0) * 0.08                    # wriggling in the goo
	if st == Level.G_SUSPICIOUS:
		head.rotation.z = 0.22
	elif st == Level.G_LOOK and kind != "hound" and kind != "pup":
		head.rotation.y = sin(t * 5.0) * 0.6


## A short line over the guard's head for what the archetype is doing ("" = the usual lines).
## Non-verbal where it fits: these are not people.
static func bark(g: Dictionary, level: Level, t: float) -> String:
	if int(g.get("sleep_t", 0)) > 0:
		return ["z", "zZ", "zZz", "zZzZ"][int(t * 2.0) % 4]
	if int(g.get("stuck_t", 0)) > 0:
		return "Mmf! Stuck!"
	var kind := GuardTypes.type_of(g)
	var st := int(g.get("state", 0))
	match kind:
		"sleepy":
			if GuardTypes.napping(level, g):
				return ["z", "zZ", "zZz", "zZzZ"][int(t * 2.0) % 4]
			if int(g.get("wake_t", 0)) > 0:
				return "Wha-? I'm up! I'm up!"
		"hound":
			if st == GuardTypes.G_TRACK:
				return ["*sniff sniff*", "*snrf*", "Arf!"][int(t * 1.5) % 3]
			if st == Level.G_LOOK:
				return "*sniff...?*"
			if st in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
				return "Wuf?"
			if fmod(t, 6.0) < 1.5:
				return "*pant pant*"
			return " "
		"pup":
			if st == GuardTypes.G_TRACK:
				return ["*sniff sniff*", "Arf! Arf!", "*wag wag*"][int(t * 1.5) % 3]
			if st == Level.G_LOOK:
				return "*sniff...?*"
			if st in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
				return "Yip?!"
			if fmod(t, 7.0) < 1.2:
				return "*happy panting*"
			return " "
		"chief":
			if int(g.get("call_t", 0)) > 0:
				if level.gear != null and level.gear.jammed(g["pos"]):
					return "*kzzzt* ...Hello? HELLO?"
				return "All units, converge on me!"
		"drone":
			if int(g.get("emp_t", 0)) > 0:
				return "*bzzt* ..."
			return "beep" if fmod(t, 5.0) < 0.6 else " "
		"cat":
			if st == GuardTypes.G_POUNCE:
				if int(g.get("groom_t", 0)) > 0:
					return "*lick lick*"
				return ["*wiggle wiggle*", "Mrrrow!", "*pounce!*"][int(t * 1.5) % 3]
			if GuardTypes.sniffing(g):
				return "Sniff sniff?"      # it walked into someone standing still (GuardTypes._sniff)
			if g.get("sus", 0.0) > 0.0:
				return "Mrrp...?"
			return "*purr*" if fmod(t, 9.0) < 1.0 else " "
		"watcher":
			if int(g.get("odd_t", 0)) > 0:
				return "Hoo?! Two of you?!"
			if g.get("sus", 0.0) > 0.0:
				return "Hoo...?"
			return "hoo" if fmod(t, 8.0) < 1.0 else " "
	return ""
