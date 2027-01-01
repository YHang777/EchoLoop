extends "res://tests/playtest/crew_reactions.gd"
## The crew as the game builds them (Cute.thief): moods and moves, and every outfit, hat, face,
## paw and back item of the wardrobe. Needs a GPU. Writes shots/loaf_<row>.png.
## Run: ... -- --no-save [only=<row>]

func _stage(size: Vector2i, fov: float) -> Array:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := _world(vp)
	for n in w.get_children():
		if n is WorldEnvironment:
			n.environment.background_color = Color(0.17, 0.2, 0.27)
			n.environment.ambient_light_color = Color(0.72, 0.76, 0.88)
			n.environment.ambient_light_energy = 0.5
			n.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		elif n is MeshInstance3D:
			n.material_override = Cute.pbr(Color(0.2, 0.23, 0.3), 0.9)
		elif n is DirectionalLight3D and n.shadow_enabled:
			n.light_color = Color(1.0, 0.93, 0.84)
			n.light_energy = 0.85
	var cam: Camera3D = w.get_children().filter(func(n): return n is Camera3D)[0]
	cam.fov = fov
	return [vp, w, cam]



## [item ids..., pose, turn]: a figure wearing them, animated for a moment in that pose.
func _fig(ids: Array, pose: String, seat: int) -> Dictionary:
	var o := Cosmetics.DEFAULT.duplicate()
	var col: Color = Gfx.PLAYER[Gfx.SEATS[seat % 6]]
	for id in ids:
		var it := Cosmetics.item(id)
		assert(not it.is_empty(), id)
		o[it["slot"]] = id
		if it["slot"] == "color" and it["kind"] == "color":
			col = it["col"]
	var c := Cute.thief(col, pose == "echo", Cosmetics.outfit_look(o))
	c["seed"] = 0.13 * seat
	return c


func _act(c: Dictionary, pose: String) -> void:
	var t := 0.6
	for i in 30:
		if i == 15:
			match pose:
				"wave", "flex", "party", "bonk", "twirl", "sideeye": Cute.emote(c, pose)
				"shove", "cheer": Cute.trigger(c, pose)
		t += 1.0 / 30.0
		Cute.animate_thief(c, 1.0 / 30.0, t, pose == "run", pose == "spotted", pose == "loot" or pose == "bag", pose == "hold", pose == "cuffed", pose == "use")
		if pose == "loot" and i == 2:
			Cute.trigger(c, "loot")
		if pose == "run" and i == 24:
			break
		if pose in ["loot", "shove", "cheer"] and i == (12 if pose == "loot" else 20):
			break


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	var rows := [
		[[[], "idle"], [["color_pink"], "run"], [["color_lime"], "spotted"], [["color_yellow"], "loot"], [["color_purple"], "cuffed"], [["color_red"], "hold"]],
		[[["color_teal"], "wave"], [["color_orange"], "flex"], [["color_green"], "party"], [["color_white"], "sideeye"], [["color_black"], "shove"], [["color_brown"], "echo"]],
		[[["pinstripe", "beret"], "idle"], [["dots", "hat_party"], "idle"], [["solid", "cap", "domino"], "idle"], [["camo", "hat_top", "bandana"], "idle"], [["hat_crown", "visor", "mitt_jet"], "idle"], [["solid", "headphones", "mitt_knit"], "idle"]],
		[[["holiday", "shades", "bucket_hat"], "idle"], [["suit", "shades", "hat_top"], "idle"], [["hivis", "cone"], "idle"], [["prison", "beanie_midnight"], "cuffed"], [["dungarees", "hat_propeller"], "idle"], [["pyjamas", "hat_halo"], "idle"]],
		[[["hero", "cape", "eyepatch"], "party"], [["banana"], "spotted"], [["shark"], "idle"], [["box", "pot"], "idle"], [["solid", "disguise", "bow"], "idle"], [["duck", "boxing", "hat_antenna"], "flex"]],
		[[["stripes"], "back"], [["hero", "cape"], "back"], [["duffel", "bandana"], "back"], [["jetpack", "cat_beanie"], "back"], [["hat_chef", "suit"], "side"], [["hat_flower", "domino_master"], "bag"]]]
	for k in rows.size():
		if only != "" and only != str(k):
			continue
		var s := _stage(Vector2i(2100, 440), 15)
		(s[2] as Camera3D).look_at_from_position(Vector3(0, 1.1, 6.3), Vector3(0, 0.53, 0))
		for i in 6:
			var a: Array = rows[k][i]
			var c := _fig(a[0], a[1], i)
			s[1].add_child(c["root"])
			c["root"].position = Vector3((i - 2.5) * 1.3, 0, 0)
			c["root"].rotation.y = PI + (2.7 if a[1] == "back" else -1.15 if a[1] in ["side", "bag"] else 0.5 if a[1] in ["run", "shove"] else 0.06 * (2.5 - i))
			_act(c, a[1])
		await _save(s[0], "loaf_%d" % k)
	print("loaf_shots done")
	quit()


func _save(vp: SubViewport, nm: String) -> void:
	for f in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/%s.png" % nm)
	vp.queue_free()
