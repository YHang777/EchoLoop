extends "res://tests/progression_shots.gd"
## Every page of the wardrobe (colour, outfits, hats, face, paws, back, trail). GPU.
## Writes shots/prog_w_<slot>.png. A phone: --touch --web-dpr=2, --resolution 844x390.


func _shots() -> void:
	await _wait(5)
	var prog: Progression = game.prog
	prog.persist = false
	_demo_wallet(prog)
	prog.personal = 560
	for id in ["cone", "shades", "suit", "cape", "boxing"]:
		prog.wardrobe[id] = true
	prog.outfit = Cosmetics.sanitize({"color": "color_pink"})
	prog.refresh_outfits()
	var h = prog.hideout
	var hold_p := [V(2, 13)]
	h.open(6)
	var pick := {"color": 9, "body": 12, "hat": 10, "mask": 5, "mitt": 4, "back": 4, "trail": 2}
	for i in Cosmetics.SLOTS.size():
		h.lounge.wslot = i
		h.sel[6] = Cosmetics.SLOTS.size() + int(pick[Cosmetics.SLOTS[i]])
		h.lounge.preview_yaw = PI - 0.3
		await _snap("w_" + Cosmetics.SLOTS[i], 20)
