class_name GadgetSfx
extends RefCounted
## Synthesised sounds for the gadgets and the guard archetypes (called from Sfx._build).


static func build(x) -> void:
	var b: PackedFloat32Array
	# gadgets
	b = x._buf(0.5); x._note(b, 0, 0.45, 90, 2200, "saw", 0.1, 0.002, 0.6); x._noise(b, 0, 0.5, 0.3, 0.6, 0.2, 1.2)
	x._note(b, 0.05, 0.4, 1800, 300, "square", 0.06, 0.002, 1.2)
	x._streams["emp"] = x._wav(b)          # a zap and a fizzle
	b = x._buf(0.18); x._noise(b, 0, 0.05, 0.4, 0.95, 0.95, 3.0); x._note(b, 0.01, 0.15, 1600, 900, "sine", 0.18, 0.002, 2.0)
	x._streams["dart"] = x._wav(b)         # pfft!
	b = x._buf(1.2); x._note(b, 0, 0.55, 140, 110, "tri", 0.18, 0.2, 0.4); x._noise(b, 0, 0.55, 0.05, 0.05, 0.05, 0.4)
	x._note(b, 0.6, 0.55, 200, 260, "tri", 0.12, 0.2, 0.4)
	x._streams["snore"] = x._wav(b)        # zzzz... hnk
	b = x._buf(0.45); x._note(b, 0, 0.08, 900, 900, "square", 0.1); x._noise(b, 0.05, 0.4, 0.25, 0.4, 0.05, 1.0)
	x._note(b, 0.05, 0.35, 600, 1100, "sine", 0.12, 0.01, 1.0)
	x._streams["grapple"] = x._wav(b)      # clack, then the line whizzes
	b = x._buf(0.35); x._noise(b, 0, 0.08, 0.8, 0.9, 0.5, 2.0); x._note(b, 0, 0.3, 160, 60, "square", 0.3, 0.001, 2.0)
	x._streams["bang"] = x._wav(b)         # a loud bump-key whack
	b = x._buf(0.3)
	for i in 3:
		x._noise(b, i * 0.08, 0.05, 0.25, 0.6, 0.6, 2.0)
	x._note(b, 0.05, 0.2, 700, 900, "sine", 0.12)
	x._streams["skates"] = x._wav(b)       # click-click-click, wheels spin up
	b = x._buf(0.35); x._noise(b, 0, 0.3, 0.3, 0.08, 0.02, 1.5); x._note(b, 0, 0.2, 120, 90, "tri", 0.2)
	x._streams["box"] = x._wav(b)          # cardboard rustle
	b = x._buf(0.9); x._note(b, 0, 0.8, 220, 110, "sine", 0.25, 0.01, 0.8); x._note(b, 0, 0.8, 330, 165, "sine", 0.12, 0.01, 0.8)
	x._note(b, 0.02, 0.6, 1760, 880, "tri", 0.05, 0.01, 1.5)
	x._streams["anchor"] = x._wav(b)       # a deep, slowed-down clang
	b = x._buf(0.8)
	for i in 5:
		x._note(b, i * 0.09, 0.4, 880 + i * 220, 1100 + i * 220, "sine", 0.06, 0.05, 1.0)
	x._streams["veil"] = x._wav(b)         # a glassy shimmer up
	b = x._buf(0.4); x._note(b, 0, 0.35, 60, 240, "saw", 0.12, 0.01, 0.8); x._note(b, 0.25, 0.1, 1200, 1200, "sine", 0.1)
	x._streams["magnet"] = x._wav(b)       # vwomp... ting
	b = x._buf(0.6); x._noise(b, 0, 0.6, 0.18, 0.95, 0.95, 0.5)
	for i in 4:
		x._note(b, i * 0.15, 0.06, 2000, 2000, "square", 0.05, 0.002, 1.0)
	x._streams["jam"] = x._wav(b)          # static + beeps
	b = x._buf(0.35); x._noise(b, 0, 0.3, 0.25, 0.9, 0.9, 1.0)
	x._streams["static"] = x._wav(b)       # a radio full of static
	b = x._buf(0.4); x._noise(b, 0, 0.12, 0.45, 0.1, 0.05, 2.0); x._note(b, 0.02, 0.3, 260, 120, "sine", 0.3, 0.005, 1.5)
	x._streams["goo"] = x._wav(b)          # splort
	b = x._buf(0.16); x._note(b, 0, 0.07, 2300, 2800, "sine", 0.22, 0.002, 1.0); x._note(b, 0.08, 0.07, 2600, 3100, "sine", 0.18, 0.002, 1.0)
	x._streams["chirp"] = x._wav(b)        # the decoy egg: cheep-cheep
	# guards
	b = x._buf(0.4)
	for i in 4:
		x._noise(b, i * 0.08, 0.05, 0.35, 0.25, 0.1, 2.0)
	x._streams["sniff"] = x._wav(b)        # sniff-sniff-sniff
	b = x._buf(0.6); x._note(b, 0, 0.22, 420, 380, "sine", 0.3, 0.03, 0.6); x._note(b, 0.28, 0.3, 400, 330, "sine", 0.3, 0.03, 0.8)
	x._streams["hoot"] = x._wav(b)         # the Night Owl: hoo-hoo
	b = x._buf(0.3); x._note(b, 0, 0.12, 1200, 1500, "square", 0.08); x._note(b, 0.14, 0.12, 900, 900, "square", 0.08)
	x._streams["drone_beep"] = x._wav(b)
