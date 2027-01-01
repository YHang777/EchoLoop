extends "res://tests/run_tests.gd"
## Adaptive music tension, reactive menus and the loading tips (all presentation only).
##  - The score's tension level rises with the guards' suspicion, eases back down after,
##    maxes out on the alarm, and the director never writes the sim (or the music volume).
##  - The loading curtain's tips rotate, start with a capital and speak touch on a phone.
##  - Menu hover bounce / press squish, and the crew peeking in on the title: off or still
##    under Reduce motion, never over a button, gone when a menu opens over the title.
## Run:  godot --headless --path . -s res://tests/menus_music_test.gd -- --no-save


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_go.call_deferred()


func _go() -> void:
	_tension_rules()
	_tension_live()
	_tips()
	_menus()
	_peek()
	print("\nmenus_music_test: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _tension_rules() -> void:
	_ok("tension: calm with nobody suspicious", Sfx.tension_target({"sus": 0.0}) == 0.0)
	var half := Sfx.tension_target({"sus": 0.5})
	var more := Sfx.tension_target({"sus": 0.9})
	_ok("tension: follows the suspicion meter", half > 0.3 and more > half and more < 1.0, "%.2f %.2f" % [half, more])
	_ok("tension: a guard on alert holds it up", Sfx.tension_target({"sus": 0.1, "alerted": 1}) >= 0.55)
	_ok("tension: a spot maxes it", Sfx.tension_target({"sus": 0.0, "spotted": true}) == 1.0)
	_ok("tension: the alarm / police section maxes it", Sfx.tension_target({"section": 2}) == 1.0)
	var t := 0.0
	for i in 60:
		t = Sfx.tension_ease(t, 0.9, 1.0 / 60.0)
	_ok("tension: rises within a second", t >= 0.89, "%.2f" % t)
	_ok("tension: a spot jumps straight to the top", Sfx.tension_ease(0.2, 1.0, 1.0 / 60.0) == 1.0)
	for i in 60:
		t = Sfx.tension_ease(t, 0.0, 1.0 / 60.0)
	_ok("tension: eases down slowly (a second later still most of the way up)", t > 0.55 and t < 0.85, "%.2f" % t)
	for i in 360:
		t = Sfx.tension_ease(t, 0.0, 1.0 / 60.0)
	_ok("tension: settles back to calm", t == 0.0, "%.2f" % t)


func _tension_live() -> void:
	var sfx := Sfx.new()
	game.add_child(sfx)
	game.sfx = sfx
	game.set_players(1)
	game.load_level(1)
	game.start_turn()
	game.state = game.State.PLAYING
	game.views[0].active = true      # (headless: no layout pass sets the local view)
	var run := func(frames: int) -> void:
		for i in frames:
			sfx._process(1.0 / 60.0)
	var me: Actor = game.lives[0]
	var lv = game.level
	var saved: Array = []
	for g in lv.guards:
		saved.append([g["pos"], g["sus"], g["state"]])
		g["pos"] = me.position + Vector2(32 * 40, 0)
		g["sus"] = 0.0
	for c in lv.cams:
		c["sus"] = 0.0
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	var h0: int = game.world_hash()
	run.call(30)
	_ok("live: calm at the start of the loop", sfx.tension < 0.05 and sfx._layer_to[1] < 0.05,
		"tension %.2f, tension stem %.2f" % [sfx.tension, sfx._layer_to[1]])
	var g0: Dictionary = lv.guards[0]
	g0["sus"] = 0.8
	run.call(60)
	var up: float = sfx.tension
	_ok("live: a filling \"?\" raises the tension and the tension stem", up > 0.6 and sfx._layer_to[1] > 0.5,
		"tension %.2f, tension stem %.2f" % [up, sfx._layer_to[1]])
	g0["sus"] = 0.0
	g0["state"] = Level.G_PATROL
	run.call(30)
	_ok("live: when it fades the music eases down, not at once", sfx.tension > 0.35 and sfx.tension < up,
		"%.2f -> %.2f" % [up, sfx.tension])
	run.call(60 * 8)
	_ok("live: back to calm a few seconds later", sfx.tension < 0.05 and sfx._layer_to[1] < 0.1,
		"tension %.2f, tension stem %.2f" % [sfx.tension, sfx._layer_to[1]])
	# a spot (the "!": forgiven, so no alarm): the urgent layer comes in before any chase
	g0["alert_t"] = 90
	run.call(40)
	_ok("live: a spot jumps to full tension and brings in the urgent layer", sfx.tension >= 0.99 and sfx._intensity < 2
		and sfx._layer_to[2] > 0.3, "tension %.2f, section %d, chase %.2f" % [sfx.tension, sfx._intensity, sfx._layer_to[2]])
	g0["alert_t"] = 0
	run.call(60 * 7)
	_ok("live: ... and it eases away once the guard lets it go", sfx.tension < 0.05 and sfx._layer_to[2] < 0.05,
		"tension %.2f, chase %.2f" % [sfx.tension, sfx._layer_to[2]])
	lv.alarm = true
	run.call(20)
	_ok("live: the alarm maxes the tension at once", sfx.tension >= 0.99, "%.2f" % sfx.tension)
	run.call(220)
	_ok("live: ... and the chase section follows", sfx._intensity == 2 and sfx._layer_to[2] > 0.5,
		"section %d, chase %.2f" % [sfx._intensity, sfx._layer_to[2]])
	_ok("live: the score is a touch louder under tension (small lift)", sfx._tension_db > 1.0 and sfx._tension_db <= 1.5,
		"%.2f dB" % sfx._tension_db)
	lv.alarm = false
	# Dynamic music off: no lift
	GameSettings.inst().set_value("dyn_music", false, false)
	run.call(120)
	_ok("Dynamic music off: no tension lift on the score", sfx._tension_db < 0.05, "%.2f dB" % sfx._tension_db)
	GameSettings.inst().set_value("dyn_music", true, false)
	_ok("the music director never writes the sim (world hash unchanged)", game.world_hash() == h0)
	_ok("... nor the player's music volume", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) == music_db)
	for i in lv.guards.size():
		lv.guards[i]["pos"] = saved[i][0]
		lv.guards[i]["sus"] = saved[i][1]
		lv.guards[i]["state"] = saved[i][2]
	game.state = game.State.TITLE
	run.call(300)
	_ok("off the heist the tension goes back to zero", sfx.tension < 0.01, "%.2f" % sfx.tension)
	game.views[0].active = false
	game.sfx = null
	sfx.queue_free()


func _tips() -> void:
	var n := LoadCurtain.TIPS.size()
	for i in LoadCurtain.RUSH_TIPS.size():      # (the Rush has no loops and no echoes)
		for touch in [false, true]:
			var rt := LoadCurtain.tip_text(i, touch, true).to_lower()
			_ok("the Rush's tip %d: no loops, no echoes, no raw names" % i, not "loop" in rt and not "echo" in rt and not "{" in rt)
	_ok("tips: at least ten", n >= 10, str(n))
	var bad: Array = []
	var differ := 0
	for i in n:
		for touch in [false, true]:
			var s := LoadCurtain.tip_text(i, touch)
			if s == "" or s.contains("{") or s[0] != s[0].to_upper() or s[0] == s[0].to_lower():
				bad.append(s)
			if touch and (s.contains("Press ") or s.contains("press ")):
				bad.append("(touch) " + s)
		if LoadCurtain.tip_text(i, true) != LoadCurtain.tip_text(i, false):
			differ += 1
	_ok("tips: start with a capital, every key filled in, no \"Press\" on a phone", bad.is_empty(), str(bad))
	_ok("tips: several say it the touch way on a phone (%d)" % differ, differ >= 4)
	var ping_i := -1
	for i in n:
		if LoadCurtain.tip_text(i, false).begins_with("Ping"):
			ping_i = i
	var pc := LoadCurtain.tip_text(ping_i, false) if ping_i >= 0 else ""
	var ph := LoadCurtain.tip_text(ping_i, true) if ping_i >= 0 else ""
	var key := GameSettings.inst().hint("p1_ping")
	_ok("tips: the ping tip names the key on PC and taps the button on a phone", pc.contains(key) and ph.begins_with("Tap PING"),
		"%s | %s" % [pc, ph])
	# rotation: each load the next tip; a long wait rotates them on the card
	var c := LoadCurtain.new()
	root.add_child(c)
	var seen := {}
	for i in 3:
		seen[c._next_tip()] = true
	_ok("tips: one load after another, a new tip each time", seen.size() == 3)
	c._wait = true
	c._panel_on = true
	c._rect.visible = true
	c._wait_t = 0.0
	c._tip = c._next_tip()
	var first: String = c._tip
	var mid := -1.0
	for i in 150:          # 7.5 s at the 0.05 s step cap
		c._process(0.05)
		if i == 60:
			mid = c._tip_alpha()
	_ok("tips: a long deal rotates to the next tip (fading across)", c._tip != first and mid == 1.0, "%s / %.2f" % [c._tip, mid])
	c._wait = false
	c.queue_free()


func _menus() -> void:
	Ui.calm_motion = false
	Ui._sel_at[["test_btn"]] = Gfx.now() - 0.08
	var hop := Ui.sel_bump(["test_btn"], true)
	_ok("menus: a button hops when it becomes selected", hop > 0.1, "%.2f" % hop)
	_ok("menus: a press squishes it", Ui.press_k(0.1) < 0.97 and Ui.hover_press(["test_btn2"], true, 0.1) < 0.97)
	Ui.calm_motion = true
	Ui._sel_at[["test_btn"]] = Gfx.now() - 0.08
	_ok("Reduce motion: no hover bounce", Ui.sel_bump(["test_btn"], true) == 0.0)
	_ok("Reduce motion: no press squish", Ui.press_k(0.1) == 1.0 and Ui.hover_press(["test_btn2"], true, 0.1) == 1.0)
	Ui.calm_motion = false
	_ok("menus: at rest a button is its own size", Ui.hover_press(["test_btn3"], false, 5.0) == 1.0)


func _peek() -> void:
	var p := MenuPeek.new()
	p.game = game
	root.add_child(p)
	game.load_level(0)
	game.state = game.State.TITLE
	game.settings_open = false
	game.confirm = {}
	_ok("peek: no surprise peeks in bot / test runs (only force())", not p.auto)
	var h0: int = game.world_hash()
	var bad: Array = []
	var picked := 0
	for edge in ["right", "top", "bottom"]:
		var s: Dictionary = p._pick(edge)
		if s.is_empty():
			continue
		picked += 1
		var r: Rect2 = p.rect_of(s)
		for k in p._keep_out():
			if r.intersects(k):
				bad.append([edge, r, k])
	_ok("peek: free spots exist on the title (%d edges)" % picked, picked >= 2)
	_ok("peek: a picked spot never covers a button or the wordmark", bad.is_empty(), str(bad))
	# a button along the whole right edge: no peek from the right
	var sz: Vector2 = p._size()
	game.hud._mhits["_test"] = [[Rect2(sz.x - 260, 0, 260, sz.y), 0]]
	_ok("peek: a button on the right edge blocks the right-side peek", not p.force("right"))
	_ok("peek: ... another edge is used instead", p.force() and p._spot["edge"] != "right", str(p._spot.get("edge")))
	game.hud._mhits.erase("_test")
	_ok("peek: on screen while it plays", p.showing())
	Ui.calm_motion = false
	var shown: Vector2 = p._spot["pos"]
	_ok("peek: it slides in from the edge and waves", (p.pose(0.1)[0] as Vector2).distance_to(shown) > 4.0 and p._wave(1.5) >= 0.0)
	Ui.calm_motion = true
	var cp: Array = p.pose(0.1)
	_ok("Reduce motion: no slide (a fade) and no wave", (cp[0] as Vector2) == shown and float(cp[1]) < 1.0 and p._wave(1.5) < 0.0)
	_ok("peek: it still blinks", p._blink(1.03) > 0.5)
	Ui.calm_motion = false
	game.settings_open = true
	p._process(1.0 / 60.0)
	_ok("peek: gone the moment a menu opens over the title", not p.showing())
	game.settings_open = false
	p.force()
	for i in 200:
		p._process(1.0 / 60.0)
	_ok("peek: it ducks back out after a few seconds", not p.showing())
	_ok("peek: never writes the sim", game.world_hash() == h0)
	p.queue_free()
