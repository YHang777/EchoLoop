extends "res://tests/playtest/playtest.gd"
## Headless: a ghost that is cuffed for 2 s and then freed - where does it end up?
func _main() -> void:
	game.test_mode = true
	begin(0, 1)
	var sts := start()
	run([[V(2, 9), V(28, 9), V(28, 13), V(25, 13)]], sts, 99999)
	var p: PackedVector2Array = game.recordings[0]["path"]
	print("recorded end cell ", Level.cell_of(p[p.size() - 1]))
	sts = start()
	var g: Actor = game.ghosts[0]
	for i in 2095:
		if not game.is_playing():
			break
		if game.tick == 240: g.cuffed = true     # caught at 4 s on its way to plate q
		if game.tick == 360: g.cuffed = false    # freed 2 s later
		game.sim_tick([Actor.NEUTRAL])
	print("ghost A1 end cell after 2 s in cuffs: ", g.cell(), "  plate q is (25,13); plate held: ", game.level.plates.any(func(pl): return pl.get("on", false)) if "plates" in game.level else "?")
	quit()
