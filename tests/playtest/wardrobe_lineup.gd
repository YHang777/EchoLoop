extends SceneTree
## Character review: a lineup of differently dressed crew + a ghost, front and 3/4.
## Run:  godot --path . --script res://tests/playtest/wardrobe_lineup.gd   (writes tests/playtest/shots/w_*.png)

const OUTFITS := [
	{},
	{"hat": "cat_beanie", "mask": "domino", "body": "dots", "mitt": "mitt_lemon", "back": "jetpack", "trail": "trail_rose"},
	{"hat": "headphones", "mask": "visor", "body": "solid", "mitt": "mitt_jet", "back": "duffel", "trail": "trail_lime"},
	{"hat": "bucket_hat", "mask": "bandana", "body": "camo", "mitt": "mitt_knit", "trail": "trail_amber"},
	{"hat": "beret", "mask": "band", "body": "pinstripe", "mitt": "mitt_classic", "trail": "trail_violet"},
	{"hat": "cap", "mask": "domino", "body": "stripes", "back": "duffel"},
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 700)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.08, 0.085, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.52, 0.6)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	w.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, -2.4, 0)
	fill.light_energy = 0.5
	fill.light_color = Color(0.7, 0.8, 1.0)
	w.add_child(fill)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 10)
	floor.mesh = pm
	floor.material_override = Cute.pbr(Color(0.16, 0.16, 0.19), 0.8)
	w.add_child(floor)
	var cam := Camera3D.new()
	cam.fov = 30
	w.add_child(cam)
	var cols := [Gfx.PLAYER["A"], Gfx.PLAYER["B"], Gfx.PLAYER["C"], Gfx.PLAYER["D"], Gfx.PLAYER["A"], Gfx.PLAYER["B"]]
	var figs: Array = []
	for i in OUTFITS.size():
		var look: Dictionary = Cosmetics.outfit_look(OUTFITS[i]) if not OUTFITS[i].is_empty() else {}
		var c := Cute.thief(cols[i], false, look)
		w.add_child(c["root"])
		c["root"].position = Vector3((i - 3) * 1.25, 0, 0)
		figs.append(c)
	# a ghost of outfit 1
	var g := Cute.thief(cols[1], true, Cosmetics.outfit_look(OUTFITS[1]))
	w.add_child(g["root"])
	g["root"].position = Vector3(3.75, 0, 0)
	figs.append(g)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/playtest/shots"))
	for shot in [["front", PI], ["34", PI - 0.6], ["back", 0.5]]:
		for f in figs:
			f["root"].rotation.y = shot[1]
		cam.position = Vector3(0, 1.9, 8.6)
		cam.look_at(Vector3(0, 0.6, 0))
		for k in 8:
			for f in figs:
				Cute.animate_thief(f, 1.0 / 30.0, 1.0 + k / 30.0, false, false, false)
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://tests/playtest/shots/w_lineup_%s.png" % shot[0])
		print("shot ", shot[0])
	quit()
