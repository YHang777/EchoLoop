extends "res://tests/shots_gadgets.gd"
## Gadget look review: every gadget deployed, held (first and third person), mid-effect,
## and its icons, under museum / bank / casino / docks lighting -> shots/<prefix>_*.png
## Run (GPU):  godot --path . --script res://tests/shots_gadget_look.gd -- --no-save [prefix] [names,...]
##   prefix: gadget_before / gadget_after (default gadget_after); names: deployed,held,tp,action,icons,lineup

const THEMES := ["museum", "bank", "casino", "docks"]
var prefix := "gadget_after"


func _kit_room_t(theme: String, slots: Array, guards: Array = []) -> void:
	game.run_cmd("loadout", 0)
	var sl: Array = []
	for s in slots:
		sl.append([Gadgets.gid(s[0]), int(s[1])])
	while sl.size() < 3:
		sl.append([0, 0])
	var kit: int = Gear.encode_kit(0, sl, 0)
	game.run_cmd("kit", kit)
	_room(HALL, 2, {"guards": guards, "theme": theme})
	game.prog.synced_kit = [kit, 0, 0, 0]
	game.level.gear = Gear.new(0, game.prog.synced_kit)
	game.prog.prepare_loop(game)
	game.show_paths = false


func _use(a: Actor, c: Vector2i, yaw: float, slot: int, then := 1) -> void:
	_at(a, c)
	_ticks2(1, func(_i): return [_face(yaw, slot), N] if a == game.lives[0] else [N, _face(yaw, slot)])
	if then > 0:
		_ticks2(then, func(_i): return [_face(yaw), N])


func _shots() -> void:
	await _wait(5)
	game.prog.gadgets_fx.set("hold_pops", true)
	var only: Array = []
	for x in OS.get_cmdline_user_args():
		var s := String(x)
		if s.begins_with("--"):
			continue
		if s.begins_with("gadget_"):
			prefix = s
		else:
			only = s.split(",")
	var want := func(n: String) -> bool: return only.is_empty() or only.has(n)
	var A: Actor
	var B: Actor
	var themes: Array = THEMES.filter(func(t): return only.has(t))
	if themes.is_empty():
		themes = THEMES
	for th in themes:
		# ---- deployed: the placed gadgets on the floor / wall, seen from a few tiles back
		if want.call("deployed"):
			_kit_room_t(th, [["decoy_egg", 1], ["emp_puck", 1], ["signal_jammer", 1]])
			A = game.lives[0]
			B = game.lives[1]
			_at(B, Vector2i(1, 1))
			_use(A, Vector2i(3, 6), 0.0, 0, 0)
			_use(A, Vector2i(4, 2), 0.0, 1, 0)
			_use(A, Vector2i(7, 3), 0.0, 2, 0)
			# a second kit for the rest: goo, anchor, cam
			game.level.gear.charges[A.tag] = [1, 1, 1]
			var g2: Array = [[Gadgets.gid("sticky_goo"), 1], [Gadgets.gid("echo_anchor"), 1], [Gadgets.gid("sticky_cam"), 1]]
			game.level.gear.kit[0] = g2
			_use(A, Vector2i(6, 6), 0.0, 0, 0)
			_use(A, Vector2i(9, 5), 0.0, 1, 0)
			_use(A, Vector2i(8, 1), -PI / 2, 2, 0)
			_ticks2(70, func(_i): return [_face(0.0), N])
			_at(A, Vector2i(3, 4))
			_ticks2(1, func(_i): return [_face(0.0), N])
			_tp(-0.05, -0.32)
			await _snap("%s_deployed_%s" % [prefix, th])
		# ---- held in first person: aiming the decoy (arc + landing ring), then the EMP
		if want.call("held"):
			_kit_room_t(th, [["emp_puck", 2], ["decoy_egg", 1], ["tranq_dart", 1]])
			A = game.lives[0]
			_at(game.lives[1], Vector2i(1, 7))
			_at(A, Vector2i(3, 3))
			_ticks2(2, func(_i): return [_face(0.0), N])
			_tp(0.0, -0.22)
			game.set("gadget_aim", {"slot": 0, "t0": Gfx.now() - 0.6, "view": 0})
			await _snap("%s_held_fp_%s" % [prefix, th])
			game.set("gadget_aim", {})
		# ---- third person: A with a gadget in the mitten, the use pop
		if want.call("tp"):
			_kit_room_t(th, [["signal_jammer", 1], ["emp_puck", 1]])
			A = game.lives[0]
			_at(game.lives[1], Vector2i(1, 7))
			_use(A, Vector2i(6, 3), PI / 2, 0, 8)
			game.third_person = true
			_look(-PI / 2 + 0.75, -0.3)
			await _snap("%s_held_tp_%s" % [prefix, th])
			game.third_person = false
	# ---- action: mid-effect shots (bank and docks)
	if want.call("action"):
		for th in ["bank", "docks"]:
			_kit_room_t(th, [["emp_puck", 1], ["smoke_charge", 1], ["decoy_egg", 1]], [{"type": "drone", "path": [[9, 3], [9, 5]], "speed": 0.6}])
			A = game.lives[0]
			_at(game.lives[1], Vector2i(1, 7))
			_use(A, Vector2i(6, 3), 0.0, 0, 0)
			_use(A, Vector2i(6, 6), 0.0, 2, 0)
			_use(A, Vector2i(3, 5), 0.0, 1, 18)
			_at(A, Vector2i(2, 4))
			_ticks2(1, func(_i): return [_face(0.0), N])
			_tp(0.05, -0.2)
			await _snap("%s_action_emp_smoke_%s" % [prefix, th])
		_kit_room_t("casino", [["grapple_line", 1], ["tranq_dart", 1]], [{"post": [12, 2], "face": -90.0, "range": 1.0}])
		A = game.lives[0]
		_at(game.lives[1], Vector2i(1, 7))
		_at(A, Vector2i(4, 2))
		_ticks2(1, func(_i): return [_face(0.0, 1), N])
		_ticks2(4, func(_i): return [_face(0.0), N])
		_at(A, Vector2i(5, 3))
		_ticks2(1, func(_i): return [_face(PI / 2, 0), N])
		_ticks2(5, func(_i): return [_face(PI / 2), N])
		game.third_person = true
		_look(PI * 0.15, -0.25)
		await _snap("%s_action_grapple_dart" % prefix)
		game.third_person = false
		_kit_room_t("museum", [["ghost_veil", 1], ["magnet_glove", 1], ["speed_skates", 1]])
		A = game.lives[0]
		_at(game.lives[1], Vector2i(1, 7))
		_use(A, Vector2i(5, 3), 0.0, 0, 2)
		_use(A, Vector2i(8, 5), 0.0, 2, 10)
		_tp(-0.35, -0.3)
		_at(A, Vector2i(3, 5))
		_ticks2(1, func(_i): return [_face(-0.35), N])
		await _snap("%s_action_veil_skates" % prefix)
	# ---- the gadget models side by side (big), under each lighting
	if want.call("lineup") and ClassDB.class_exists("Node") and ResourceLoader.exists("res://scripts/gadget_models.gd"):
		for th in themes:
			_kit_room_t(th, [])
			A = game.lives[0]
			_at(game.lives[1], Vector2i(1, 7))
			_at(A, Vector2i(3, 6))
			_ticks2(2, func(_i): return [_face(0.0), N])
			var row := Node3D.new()
			game.heist.add_child(row)
			var ids: Array = GadgetModels.ACCENT.keys()
			for i in ids.size():
				var mi := GadgetModels.node(ids[i])
				var col := i % 8
				var rw := i / 8
				mi.position = Heist3D.p3(Level.center(Vector2i(3, 6)), 0.0) + Vector3(0.85 + rw * 0.5, 0.0, (-0.98 + col * 0.28) * (1.0 + rw * 0.45))
				mi.scale = Vector3.ONE * 1.8
				mi.rotation.y = -PI / 2 + 0.6
				row.add_child(mi)
			_tp(0.0, -0.62)
			await _snap("%s_lineup_%s" % [prefix, th])
			row.queue_free()
	# ---- icons: every gadget at 24 and 48 px, plus the HUD kit strip
	if want.call("icons"):
		_kit_room_t("bank", [["emp_puck", 2], ["decoy_egg", 1], ["tranq_dart", 0]])
		A = game.lives[0]
		_at(game.lives[1], Vector2i(1, 7))
		_at(A, Vector2i(3, 3))
		_ticks2(2, func(_i): return [_face(0.0), N])
		_tp(0.0, -0.1)
		var layer := CanvasLayer.new()
		layer.layer = 50
		var sheet := Control.new()
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sheet.draw.connect(func():
			sheet.draw_rect(Rect2(40, 40, 1000, 330), Color(0.05, 0.055, 0.07, 0.94))
			var ids: Array = Gadgets.IDS.slice(1)
			for i in ids.size():
				var x := 80.0 + i * 62.0
				var acc: Color = GadgetModels.accent(ids[i]) if ResourceLoader.exists("res://scripts/gadget_models.gd") else Gfx.TEXT
				ItemIcons.draw(sheet, ids[i], Vector2(x, 90), 24, Gfx.TEXT)
				ItemIcons.draw(sheet, ids[i], Vector2(x, 160), 48, Gfx.TEXT)
				ItemIcons.draw(sheet, ids[i], Vector2(x, 240), 48, Gfx.GOLD)
				ItemIcons.draw(sheet, ids[i], Vector2(x, 310), 48, Color(Gfx.TEXT_DIM, 0.5))
		)
		layer.add_child(sheet)
		game.add_child(layer)
		await _snap("%s_icons" % prefix)
		layer.queue_free()
	quit()
