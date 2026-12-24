extends "res://tests/playtest/crew_reactions.gd"
## Wardrobe in first person (docs/ART_BIBLE.md "Crew"): the first-person mitts and belly hint
## for each mitten and body pattern, beside the figure wearing the same outfit, so what a
## player bought reads where they see it most. Needs a GPU; never writes the save:
##   godot --path . --script res://tests/playtest/fp_wardrobe.gd -- --no-save [tag=a] [old]
## old: the first-person parts built without the look (the "before": every outfit the same).
## Writes shots/art_fpw_<tag>.png.

const OUTFITS := [{}, {"mitt": "mitt_knit"}, {"mitt": "mitt_jet"}, {"mitt": "mitt_lemon"},
	{"body": "dots", "mitt": "mitt_knit"}, {"body": "camo", "mitt": "mitt_jet"}]


func _run() -> void:
	var tag := "a"
	var before := "old" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	var vp := SubViewport.new()
	vp.size = Vector2i(1920, H)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := _world(vp)
	var cam: Camera3D = w.get_children().filter(func(n): return n is Camera3D)[0]
	cam.fov = 30
	cam.look_at_from_position(Vector3(0, 1.0, 9.0), Vector3(0, 0.6, 0))
	var col: Color = COLS[0]
	var n := OUTFITS.size()
	for i in n:
		var o: Dictionary = OUTFITS[i]
		var look: Dictionary = {} if o.is_empty() else Cosmetics.outfit_look(o)
		var x := (i - (n - 1) * 0.5) * 1.55
		var fig := Cute.thief(col, false, look)
		w.add_child(fig["root"])
		(fig["root"] as Node3D).position = Vector3(x, 0, -0.6)
		(fig["root"] as Node3D).rotation.y = PI + 0.25
		var fl := {} if before else look
		for side in [-1.0, 1.0]:
			var m := Cute.fp_mitt(col, side, fl)
			m.scale = Vector3.ONE * 1.6
			m.position = Vector3(x + 0.24 * side, 0.5, 0.9)
			m.rotation = Vector3(-0.3, 0.0, 0.25 * side)
			w.add_child(m)
		var belly := Cute.fp_belly(col, fl)
		belly.scale = Vector3(1.5, 0.75, 1.0) * 0.45
		belly.position = Vector3(x, 0.12, 1.0)
		w.add_child(belly)
	for f in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	im.save_png("res://shots/art_fpw_%s.png" % tag)
	print("shot fpw ", tag)
	quit()
