extends Node
## Automated checks that run inside the real game, in a browser tab or a desktop process
## (docs/WEB_ONLINE.md). Added by game.gd only when asked for:
##   web:     ?selftest=hash                         (the page's URL; the shell passes it on as -- --selftest=hash)
##            ?selftest=net&role=host&crew=4&signal=ws://127.0.0.1:8787
##            ?selftest=net&role=join&crew=4&code=K7Q4MX&signal=ws://127.0.0.1:8787
##   desktop: -- --selftest=hash   (tests/xplay_hash.gd runs it headless)
## - hash: plays fixed scenarios (every hand-made heist and dealt jobs of every tier, crews
##   1 / 2 / 4, seeded wandering inputs) and prints a digest every 60 ticks: world_hash() (what
##   peers compare online) and the exact float state. tools/web/xplay_check.mjs compares the
##   browser's lines with the desktop's: lockstep cross-play needs them bit-identical.
## - net: the WebRTC lockstep test. Every tab first plays a pinned demo Casing job offline with
##   seeded inputs for each seat (two loops, each ended by everyone voting "I'm done"), then
##   the host opens a room on the local signalling server, the others join by code, and each
##   tab replays its own seat's inputs over WebRTC. Every tab must end with the offline result
##   and no desync (tools/web/net_web_test.mjs checks all tabs).
## Net mode only talks to a localhost signalling server (WebRTCTransport.signal_url), so it
## can't be pointed at real rooms. Results: printed, and in window.echoSelftest on the web.

const WebRTCT := preload("res://scripts/webrtc_transport.gd")
const CHECK_EVERY := 60
const LOOP_TICKS := 900            # net: each loop ends by vote after this many input ticks
const LOOPS := 2

var game
var mode := ""
var params := {}
var lines: PackedStringArray = []
var _gen: Array = []               # net: [loop][lane] -> PackedInt32Array of inputs
var _rtc: Node = null


static func requested() -> Dictionary:
	var p := {}
	for a in OS.get_cmdline_user_args():     # (the web page's shell passes the URL's ?selftest=... as these)
		for k in ["selftest", "role", "crew", "code"]:
			if a.begins_with("--%s=" % k):
				p[k] = a.get_slice("=", 1).left(64)
	return p if p.get("selftest", "") in ["hash", "net"] else {}


func _ready() -> void:
	mode = str(params.get("selftest", ""))
	_js("window.echoSelftest = {lines: [], done: false, ok: false, code: '', state: 'starting'}")
	game.test_mode = true               # the game's own loop stays out of the way (online it still runs)
	if game.intro != null:
		game.intro.queue_free()
		game.intro = null
	if mode == "hash":
		_hash_main.call_deferred()
	elif mode == "net":
		_net_main.call_deferred()


func _out(s: String) -> void:
	print(s)
	lines.append(s)
	_js("window.echoSelftest.lines.push(%s)" % JSON.stringify(s))


func _js(code: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(code, true)


func _finish(ok: bool, note := "") -> void:
	_out("SELFTEST %s %s %s" % [mode.to_upper(), "PASS" if ok else "FAIL", note])
	_js("window.echoSelftest.ok = %s; window.echoSelftest.done = true; window.echoSelftest.state = 'done'" % ("true" if ok else "false"))


func _state(s: String) -> void:
	_js("window.echoSelftest.state = %s" % JSON.stringify(s))


# ---------------------------------------------------------------- seeded inputs

## Wandering inputs for one lane: a new heading, speed and sneak/sprint every 20-80 ticks,
## E taps now and then. Independent of the game state, so every PC can rebuild them.
static func wander(rng: RandomNumberGenerator, ticks: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var f := Actor.NEUTRAL
	var left := 0
	for t in ticks:
		if left <= 0:
			left = rng.randi_range(20, 80)
			f = Actor.encode(rng.randi_range(-1, 1), rng.randi_range(-1, 1), rng.randi_range(0, 1023), false, false, false,
				rng.randf() < 0.25)
		left -= 1
		out.append(f | (Actor.INTERACT if rng.randf() < 0.03 else 0))
	return out


# ---------------------------------------------------------------- hash mode

func _deep() -> int:
	var v: Array = [game.tick, game.state_name(), game.level.tick, game.level.police_ticks]
	for a in game.ghosts + game.lives:
		v.append_array([a.position, a.prev_position, a.vel, a.push, a.facing, a.cuffed, a.climb, a.frame_i,
			a.sprinting, a.use_held, a.walking, a.shove_cd, a.alert])
	for arr in [game.level.guards, game.level.items, game.level.crates, game.level.cams]:
		for d in arr:
			var keys: Array = d.keys()
			keys.sort()
			for k in keys:
				if str(k).begins_with("_"):
					continue
				if typeof(d[k]) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_STRING]:
					v.append(k)
					v.append(d[k])
	v.append(game.level.events.size())
	return hash(v)


## Per-actor detail for the first checkpoint that differs (positions as exact floats).
func _detail() -> String:
	var parts: PackedStringArray = []
	for a in game.ghosts + game.lives:
		parts.append("%s:%s/%s" % [a.name, var_to_str(a.position), var_to_str(a.facing)])
	for g in game.level.guards:
		parts.append("g:%s/%s" % [var_to_str(g.get("pos")), var_to_str(g.get("dir", g.get("facing")))])
	return " ".join(parts)


func _hash_main() -> void:
	RenderingServer.render_loop_enabled = false     # nothing to look at: run the sim flat out
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var scenarios: Array = []
	for h in 4:
		for n in [1, 2, 4]:
			scenarios.append(["H%d crew %d" % [h + 1, n], h | ((1234 + h) << 8), n, {"vault": 0, "guards": 0, "cameras": 0}])
	for tier in LevelGen.TIER_COUNT:
		for n in [1, 2, 4]:
			scenarios.append(["job tier %d crew %d" % [tier, n], (LevelGen.JOB0 + tier) | ((777 + tier * 31 + n) << 8), n, {}])
	for n in [1, 2, 4]:
		scenarios.append(["demo casing crew %d" % n, LevelGen.JOB0 | (int(DemoMode.pinned_list(n)[0]) << 8), n, {}])
	if params.has("only"):     # tests/xplay_boot_test.gd: a few scenarios ("H1 crew 2,job tier 1 crew 4")
		var keep: PackedStringArray = str(params["only"]).split(",")
		scenarios = scenarios.filter(func(sc): return String(sc[0]) in keep)
	# The test plays with test_mode on, so each attempt's Gear is built from the synced
	# loadout / kits, not the saved one. Those must not depend on how the game started:
	# the desktop loads the title's map in _ready (test_mode off: the boot loadout's kits
	# land in prog.synced_kit), the browser two frames later (game._web_first_level, after
	# this node has switched test_mode on: they stay zero). Gear.hash_state hashes the kits,
	# so every world_hash differed by a constant. Online the host's "loadout" + "kit"
	# commands set both on every PC, so only this test saw it. Start from the empty loadout.
	game.prog.synced_code = 0
	game.prog.synced_kit = [0, 0, 0, 0]
	_out("XP|dmath|%d" % DMath.digest())      # the deterministic maths itself, bit for bit (scripts/dmath.gd)
	var digest := 0
	for sc in scenarios:
		_state("hash " + sc[0])
		game.variant_override = sc[3]
		game.set_players(sc[2])
		game.run_cmd("level", sc[1])
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(sc[0])
		_out("XP|%s|load|%d|%d" % [sc[0], game.world_hash(), _deep()])
		for loop in LOOPS:
			game.start_turn()
			game.freeze_ticks = 0
			var ins: Array = []
			for i in game.lives.size():
				ins.append(wander(rng, 1200))
			var k := 0
			while game.is_playing() and k < 1200:
				var fr: Array = []
				for i in ins.size():
					fr.append(ins[i][k])
				game.sim_tick(fr)
				k += 1
				if k % CHECK_EVERY == 0:
					_out("XP|%s|L%d t%d|%d|%d" % [sc[0], loop + 1, k, game.world_hash(), _deep()])
					if k % 600 == 0:
						_out("XD|%s|L%d t%d|%s" % [sc[0], loop + 1, k, _detail()])
			if game.is_playing():
				var e: Array = []
				for i in game.lives.size():
					e.append(Actor.NEUTRAL | Actor.END)
				game.sim_tick(e)
			_out("XP|%s|L%d end|%s|%d|%d" % [sc[0], loop + 1, game.state_name(), game.world_hash(), _deep()])
			if not game.state_name() in ["BRIEFING", "REWIND"]:
				break
			await get_tree().process_frame
		digest = hash([digest, lines[lines.size() - 1]])
	game.variant_override = {}
	RenderingServer.render_loop_enabled = true
	_finish(true, "%d scenarios, %d lines, digest %d, %d ms" % [scenarios.size(), lines.size(), digest, Time.get_ticks_msec() - t0])


# ---------------------------------------------------------------- net mode

func _bot(_v) -> int:
	var t: int = game.net._next_local
	var li: int = game.loop_no - 1
	if li < 0 or li >= _gen.size():
		return Actor.NEUTRAL
	var lane: int = game.players.find(Gfx.SEATS[game.net.local_idx])
	if lane < 0 or lane >= _gen[li].size():
		return Actor.NEUTRAL
	var frames: PackedInt32Array = _gen[li][lane]
	return frames[t] if t < frames.size() else Actor.NEUTRAL


func _net_main() -> void:
	var role := str(params.get("role", "host"))
	var crew := clampi(int(str(params.get("crew", "2"))), 2, 4)
	if not WebRTCT.signal_url().begins_with("ws://127.0.0.1:") and not WebRTCT.signal_url().begins_with("ws://localhost:"):
		_finish(false, "net self-test needs a local signalling server (signal=ws://127.0.0.1:PORT)")
		return
	Engine.physics_ticks_per_second = 240           # (the sim is tick-based: faster ticks, same result)
	Engine.max_physics_steps_per_frame = 16
	var full: int = DemoMode.pinned_list(crew)[0] if DemoMode.active() else DemoMode.PINNED_CREW[crew][0]
	var level_arg := LevelGen.JOB0 | (full << 8)
	# every seat's inputs: idle MAX_DELAY ticks (online the first `delay` ticks have none yet),
	# wander LOOP_TICKS, then everyone votes "I'm done" on the same tick
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + crew
	_gen.clear()
	for li in LOOPS:
		var lanes: Array = []
		for i in crew:
			var fr := PackedInt32Array()
			fr.resize(Net.MAX_DELAY)
			fr.fill(Actor.NEUTRAL)
			fr.append_array(wander(rng, LOOP_TICKS))
			fr.append(Actor.NEUTRAL | Actor.END)
			for k in 120:
				fr.append(Actor.NEUTRAL)
			lanes.append(fr)
		_gen.append(lanes)
	# 1. offline reference
	_state("offline")
	game.set_players(crew)
	# the loadout the host will sync online (prog.sync_gear), not whatever start-up left in
	# prog.synced_* (the browser's title map is built in test mode: see _hash_main)
	game.prog.synced_code = game.prog.local_code(crew)
	game.prog.synced_kit = game.prog.local_kits(crew)
	game.run_cmd("level", level_arg)
	for li in LOOPS:
		game.start_turn()
		var k := 0
		while game.is_playing() and k < _gen[li][0].size():
			var ins: Array = []
			for i in crew:
				ins.append(_gen[li][i][k])
			game.sim_tick(ins)
			k += 1
		if game.state_name() != "BRIEFING":
			break
	var want := "%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()]
	_out("OFFLINE " + want)
	# 2. online over WebRTC
	_state("connecting")
	game.input_override = _bot
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.net.my_name = "Tab " + role
	_rtc = WebRTCT.new()
	add_child(_rtc)
	var r: Dictionary
	if role == "host":
		r = await _rtc.host_room(game.net.my_name)
		if r["err"] == "":
			game.net.host_with(r["peer"], "webrtc", _rtc.close_room)
			_out("ROOM " + str(r["code"]))
			_js("window.echoSelftest.code = %s" % JSON.stringify(str(r["code"])))
	else:
		r = await _rtc.join_room(str(params.get("code", "")), game.net.my_name)
		if r["err"] == "":
			game.net.join_with(r["peer"], "webrtc", _rtc.close_room)
	if r["err"] != "":
		_finish(false, "room: " + str(r["err"]))
		return
	var t0 := Time.get_ticks_msec()
	if role == "host":
		game.state = game.State.LOBBY
		while game.net.seat_count() < crew and Time.get_ticks_msec() - t0 < 900000:     # (software-rendered tabs boot slowly)
			await get_tree().process_frame
		var tp := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tp < 1500:
			await get_tree().process_frame
	else:
		while not game.net.active and Time.get_ticks_msec() - t0 < 120000:
			await get_tree().process_frame
	if (role == "host" and game.net.seat_count() < crew) or not game.net.active:
		_finish(false, "no connection (%d seats)" % game.net.seat_count())
		return
	_out("CONNECTED seat %s crew %s transport %s" % [Gfx.SEATS[game.net.local_idx], str(game.net.occupied()), game.net.link_kind()])
	# (test_mode stays on, as in tests/net_test.gd: the HUD draws but not the 3D world, so four
	# software-rendered tabs on one CPU keep up; the lockstep and net.gd run exactly as for players)
	if game.net.local_idx >= 2:
		RenderingServer.render_loop_enabled = false     # seats C / D don't draw: four software-rendered tabs share one CPU
	_state("playing")
	if role == "host":
		game.net.request("level", level_arg)
	var started := 0
	var last := ""
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 600000:
		await get_tree().process_frame
		if not game.net.active:
			break
		var st: String = game.state_name()
		var now := "%s loop%d" % [st, game.loop_no]
		if now != last:
			_out("  %s tick=%d epoch=%d delay=%d t=%d" % [now, game.tick, game.net.epoch, game.net.delay, Time.get_ticks_msec() - t1])
			last = now
		if role == "host" and st == "BRIEFING" and started < game.loop_no and game.loop_no <= LOOPS and game.level_index == LevelGen.JOB0:
			started = game.loop_no
			game.net.request("start")
			continue          # (the host runs it at once: look again next frame)
		if game.net.epoch >= LOOPS and st != "PLAYING" and st != "REWIND" and game.level_index == LevelGen.JOB0:
			break
		if game.net.epoch >= 1 and st in ["WON", "FAILED", "OUT_OF_TURNS"]:
			break
	var got := "%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()]
	_out("ONLINE  " + got + "  desync=" + str(game.net.desynced))
	# give the host time to compare the last hashes before anyone leaves
	var t2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t2 < 4000:
		await get_tree().process_frame
	var ok: bool = got == want and not game.net.desynced and (role != "host" or game.net.desync_log.is_empty())
	_finish(ok, "seat %s %s" % [Gfx.SEATS[game.net.local_idx], got])
