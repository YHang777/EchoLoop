extends "res://tests/playtest/crew_reactions.gd"
## Loot review at gameplay distance (docs/ART_BIBLE.md "Props"): the pickups (gold bar, gem,
## loot bag), the safe and the gold pile with its cash bundles, seen from a first-person eye
## height at 2.5 m, 5 m and 9 m. Needs a GPU; never writes the save:
##   godot --path . --script res://tests/playtest/loot_shots.gd -- --no-save [tag=a] [art=old]
## Writes shots/art_loot_<tag>.png (three rows: near, mid, far).

const DISTS := [2.5, 5.0, 9.0]


func _run() -> void:
	var tag := "a"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	var sheet := Image.create(1920, H * DISTS.size(), false, Image.FORMAT_RGBA8)
	for di in DISTS.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(1920, H)
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var w := _world(vp)
		var cam: Camera3D = w.get_children().filter(func(n): return n is Camera3D)[0]
		cam.fov = 70           # the game's first-person field of view
		var d: float = DISTS[di]
		cam.look_at_from_position(Vector3(0, 1.25, d), Vector3(0, 0.55, 0))
		var parts := [["gold_bar", 0.5], ["gem", 0.5], ["loot_bag", 0.35]]
		var x := -1.9
		for p in parts:
			var n := Node3D.new()
			w.add_child(n)
			n.position = Vector3(x, float(p[1]), 0)
			n.rotation.y = 0.5
			PropParts.attach(n, PropParts.get_part(String(p[0])))
			if Art.new_look():
				ArtKit.loot_glow(n, 1.25 if p[0] != "loot_bag" else 1.7, 0.15)
			x += 0.95
		var safe := Node3D.new()
		w.add_child(safe)
		safe.position = Vector3(1.15, 0, -0.2)
		safe.scale = Vector3.ONE * 0.8
		safe.rotation.y = -0.4
		PropParts.attach(safe, PropParts.get_part("safe"))
		var lid := Node3D.new()
		lid.position = Vector3(0, 0.85, -0.48)
		safe.add_child(lid)
		PropParts.attach(lid, PropParts.get_part("safe_lid"))
		var pile := Node3D.new()
		w.add_child(pile)
		pile.position = Vector3(2.6, 0, -0.6)
		pile.rotation.y = -0.6
		PropParts.attach(pile, PropLib.get_prop("gold"))
		for f in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(im, Rect2i(0, 0, 1920, H), Vector2i(0, H * di))
		vp.queue_free()
	sheet.save_png("res://shots/art_loot_%s.png" % tag)
	print("shot loot ", tag)
	quit()
