extends SceneTree
## No two HUD plates on top of each other. Walks a body up to every usable thing in hand-made,
## dealt and Rush heists with the worst case on screen (stamina bar, a tip card, something in the
## hands, feed lines), on a desktop and a phone, and asks every plate the HUD draws for its box
## (Gfx.audit). Plates of the same function may nest; two functions' plates may not meet.
##   godot --headless --path . --script res://tests/hud_overlap_test.gd -- --no-save [list]

## Plates that float over things in the world (they pass each other as you turn), and screens
## that cover the HUD on purpose.
const FLOATING := ["gd:draw",      # (hud_fx: a "+$400" chip on its way to the haul)
	"_bubble", "_here", "draw_caught_marks", "_draw_briefing", "_draw_tablet", "_draw_pause", "_draw_rewind",
	"_draw_go_banner", "_draw_go_count", "_draw_transition", "_draw_draft", "_draw_end"]
const NESTED := ["hud.gd:_bar_plate", "hud.gd:_draw_crew_row"]      # (the crew badges sit in the top bar)
var game
var hits := {}
var frames := 0
var size_tag := ""


func _initialize() -> void:
	_main.call_deferred()


func _redraw(n: Node) -> void:
	if n is CanvasItem:
		n.queue_redraw()
	for c in n.get_children():
		_redraw(c)


func _look_at(where: String) -> void:
	Gfx.audit = null
	_redraw(game)
	await process_frame
	Gfx.audit = []
	_redraw(game)
	await process_frame
	var all: Array = Gfx.audit
	Gfx.audit = null
	frames += 1
	var plates: Array = all.filter(func(p): return not FLOATING.any(func(f): return String(p[1]).ends_with(f if ":" in f else ":" + f)))
	for i in plates.size():
		for j in range(i + 1, plates.size()):
			var a: Array = plates[i]
			var b: Array = plates[j]
			if a[1] == b[1]:
				continue
			var x: Rect2 = (a[2] as Rect2).intersection(b[2])
			if x.size.x < 3.0 or x.size.y < 2.0:
				continue
			var ks := [a[1], b[1]]
			ks.sort()
			if ks == NESTED:
				continue
			var key := "%s  %s x %s" % [size_tag, ks[0], ks[1]]
			if not hits.has(key):
				hits[key] = "%s: %s | %s" % [where, a[2], b[2]]


func _stress(a: Actor) -> void:
	a.stamina = Actor.STAMINA_MAX / 3
	var d = game.design_hud
	d._sight_kind = "plate"
	d._sight_at = Gfx.now() - 1.0


func _tour(job: int, seed: int) -> void:
	game.set_players(1)
	game.run_cmd("level", job | (seed << 8))
	game.rush_pick = "magnet"
	game.start_turn()
	game.freeze_ticks = 0
	for i in 3:
		game.sim_tick([Actor.NEUTRAL])
	var lv: Level = game.level
	var a: Actor = game.lives[0]
	var seen := {}
	var home := a.position
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.tile_at(c) != Level.FLOOR:
				continue
			a.position = Level.center(c)
			a.prev_position = a.position
			var info: Dictionary = lv.interact_info(a)
			var kind := String(info.get("icon", ""))
			for d in VaultEntry.DIRS if info.is_empty() else [Vector2i.ZERO]:
				var yaw := Vector2(d).angle()
				var k := kind
				if not info.is_empty():
					var at: Vector2 = Level.center(info["cell"]) if info.has("cell") else info["pos"]
					yaw = (at - a.position).angle()
				else:
					var st: Dictionary = VaultEntry.door_ahead(lv, lv.fog, a, yaw)
					if st.is_empty():
						continue
					k = "door " + String(st["next"]["kind"])
				if int(seen.get(k, 0)) >= 2:
					continue
				seen[k] = int(seen.get(k, 0)) + 1
				var v = game.local_view()
				v.yaw = yaw
				v.pitch = -0.1 - 0.35 * (seen[k] - 1)
				_stress(a)
				await _look_at("job %d %s at %s" % [job, k, c])
	a.position = home
	a.prev_position = home
	# something heavy in the hands, feed lines, an echo combo
	for it in lv.items:
		if String(it["kind"]) in ["gold", "loot", "bag"] and not it["locked"]:
			it["carrier"] = a
			a.held = it
			break
	for s in ["Echo A1 grabbed the gold bar", "Player A flattened a guard with a long name", "Alarm: Grab what you can and run"]:
		game.feed.push_front({"text": s, "color": Gfx.GOLD, "time": Gfx.now()})
	game.hud.fx.fire("combo", "Relay: Echo A1 opened it, you walked through")
	_stress(a)
	await _look_at("job %d hands full" % job)
	a.down = 60
	await _look_at("job %d knocked down" % job)
	a.down = 0
	if not lv.rush:
		a.cuffed = true
		await _look_at("job %d cuffed" % job)


func _main() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true      # (test mode draws no tip cards)
	root.add_child(game)
	for i in 5:
		await process_frame
	game.prog.persist = false
	for phone in [false, true]:
		size_tag = "phone" if phone else "desktop"
		Touch.on = phone
		Touch.last = phone
		Ui.compact = phone
		root.size = Vector2i(1688, 780) if phone else Vector2i(1280, 720)
		for i in 4:
			await process_frame
		print("%s canvas %d x %d, compact %s" % [size_tag, Hud.W, Hud.H, Ui.compact])
		for job in [[0, 1], [1, 1], [3, 1], [5, 7], [Rush.JOB, 1], [Rush.JOB, (1 << Rush.SEED_BITS) | 1], [Rush.JOB, Rush.base(3) | 1], [Rush.JOB, Rush.base(4) | 1]]:
			await _tour(job[0], job[1])
	for k in hits:
		print("FAIL  ", k, "   ", hits[k])
	print("hud_overlap_test: %d failures, %d screens looked at" % [hits.size(), frames])
	quit(1 if not hits.is_empty() else 0)
