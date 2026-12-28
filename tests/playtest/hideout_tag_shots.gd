extends "res://tests/playtest/ui_shots.gd"
## The walkable hideout's station tags on a phone keep clear of the touch buttons (Use, Run,
## Tabs, Emote, View: touch_controls.gd), as of the crew corner and the corner Menu button.
## Turns round at a few places in the room and checks every frame's tags (hideout_world.gd
## tag_rects) against the buttons (touch_button_rects), then shoots a pose with the Echo Lab
## tag top right.
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/hideout_tag_shots.gd -- --no-save --touch --web-dpr=2 tags 1688x780 1136x640
## -> shots/ui_<tag>_tags_<size>.png; prints "TAG OVERLAPS n" per size. The save is never written.


func _shots() -> void:
	sizes = [Vector2i(1688, 780), Vector2i(1136, 640)]
	tag = "tags"
	_uarg()
	await _wait(5)
	game.show_paths = false
	var bad_all := 0
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		var hw: HideoutWorld = game.hideout_world
		await _enter()
		var bad := 0
		var frames := 0
		var lab_best := -1.0
		var lab_pose := []
		var btn: Array = hw.touch_button_rects()
		print("buttons ", btn.size(), " ", btn)
		for at in [Vector2(8.0, 8.4), Vector2(10.5, 5.0), Vector2(9.0, 3.0), Vector2(11.0, 6.5)]:
			if not hw.walking():
				await _enter()     # (the title moved on meanwhile: back in)
			for k in 30:
				hw.pos = at
				hw.yaw = -PI + k * TAU / 30.0
				hw.pitch = -0.15
				await _wait(8)     # (the third-person camera settles)
				frames += 1
				if not hw.walking():
					print("not walking at %s %d active %s mode %s state %s menu %s esc %s" % [at, k, hw.active, hw.mode, game.state, game.prog.hideout.visible, game.esc_menu_open()])
					continue
				btn = hw.touch_button_rects()
				for t in hw.tag_rects:
					var r: Rect2 = t[1]
					for b: Rect2 in btn:
						if r.intersects(b):
							bad += 1
							print("OVERLAP %s %s at %s yaw %.2f: tag %s button %s" % [cur, t[0], at, hw.yaw, r, b])
					if t[0] == "lab" and r.end.x > lab_best and r.end.x <= hw._view.size.x:     # (all of it on the screen)
						lab_best = r.end.x
						lab_pose = [at, hw.yaw]
		print("TAG OVERLAPS %s %d (%d poses; Echo Lab tag furthest right at x %.0f)" % [cur, bad, frames, lab_best])
		bad_all += bad
		# the shot: near the intel desk facing the boards, the Echo Lab tag top right (where it sat
		# under View / Emote, pushed down below the wallet)
		lab_pose = [Vector2(10.5, 5.0), -0.21]
		if not lab_pose.is_empty():
			if not hw.walking():
				await _enter()
			hw.pos = lab_pose[0]
			hw.yaw = lab_pose[1]
			await _u("tags", 20)
		hw.leave()
		await _wait(10)
	print("TAG SHOTS DONE ", "PASS" if bad_all == 0 else "FAIL")
	quit()


func _enter() -> void:
	var prog = game.prog
	_wallet(prog)
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	hw.visited = true
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	GameSettings.inst().set_value("hideout_mode", 0, false)
	prog.open_hideout(-1)
	hw.mode = "walk"
	await _wait(30)
	while game.curtain != null and game.curtain.is_up():
		await process_frame
