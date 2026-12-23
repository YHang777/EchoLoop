extends "res://tests/run_tests.gd"
## Sim equivalence: plays fixed scenarios through the real game (every hand-made heist's
## reference plans for crews 1-4, and dealt jobs of every tier with wandering echoes) and
## compares a per-tick digest against tests/sim_hash_golden.txt, recorded on the code before
## the sim optimisations (docs/PERFORMANCE.md "Sim tick") and re-recorded when the sim moved to
## deterministic trig (scripts/dmath.gd, for desktop <-> browser cross-play). The digest is world_hash() (what
## peers compare online) plus the exact float state of every actor, guard and item, so a
## change of a single bit anywhere in the sim shows up.
## Run:    godot --headless --path . -s res://tests/sim_hash_test.gd -- --no-save
## Record: godot --headless --path . -s res://tests/sim_hash_test.gd -- --no-save write

const GOLDEN := "res://tests/sim_hash_golden.txt"
const CHECK_EVERY := 60       # one checkpoint (a rolling digest of every tick) per second

var _glines: PackedStringArray = []
var _hroll := 0
var _nt := 0
var _scn := ""


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_sgo.call_deferred()


func _sgo() -> void:
	var t0 := Time.get_ticks_msec()
	var write := "write" in OS.get_cmdline_user_args()
	var prof := 0
	for h in 4:
		for n in [1, 2, 3, 4]:
			_sbegin("H%d crew %d" % [h + 1, n])
			game.set_players(n)
			game.load_level(h)
			var tu := Time.get_ticks_usec()
			for plans in ref_plans(h, n)["loops"]:
				game.start_turn()
				_srun(plans, 1 << 30)
				if game.state_name() != "BRIEFING":
					break
			prof += Time.get_ticks_usec() - tu
			_send()
	game.variant_override = {}
	for tier in LevelGen.TIER_COUNT:
		for n in [1, 2, 4]:
			_sbegin("job tier %d crew %d" % [tier, n])
			game.set_players(n)
			game.run_cmd("level", (LevelGen.JOB0 + tier) | ((777 + tier * 31 + n) << 8))
			var rng := RandomNumberGenerator.new()
			rng.seed = 1000 + tier * 10 + n
			var tu := Time.get_ticks_usec()
			for k in game.max_loops():
				game.start_turn()
				game.freeze_ticks = 0
				_srun(_swander(rng, n), 30 * 60)
				if game.is_playing():
					var e := []
					for i in game.lives.size():
						e.append(Actor.NEUTRAL | Actor.END)
					_stick(e)
				if game.state_name() == "REWIND":
					game._show_briefing()
				if game.state_name() != "BRIEFING":
					break
			prof += Time.get_ticks_usec() - tu
			_send()
	print("sim time (bots + sim + digests): %.0f ms" % (prof / 1000.0))
	if write:
		var f := FileAccess.open(GOLDEN, FileAccess.WRITE)
		f.store_string("\n".join(_glines) + "\n")
		f.close()
		print("wrote %d checkpoints to %s" % [_glines.size(), GOLDEN])
	else:
		var want := FileAccess.get_file_as_string(GOLDEN).strip_edges().split("\n")
		var bad := 0
		var shown := {}
		for i in maxi(want.size(), _glines.size()):
			var a: String = want[i].strip_edges() if i < want.size() else "<missing>"
			var b: String = _glines[i] if i < _glines.size() else "<missing>"
			if a != b:
				bad += 1
				var sc := a.get_slice("|", 0)
				if not shown.has(sc):
					shown[sc] = true
					print("FAIL  first divergence: want %s\n                         got  %s" % [a, b])
		if bad == 0 and want.size() > 0:
			print("PASS  sim digest identical at all %d checkpoints (%d scenarios)" % [want.size(), _nscen])
		else:
			failures += 1
			print("FAIL  %d of %d checkpoints differ" % [bad, want.size()])
	print("sim_hash_test: %d failures, %.1f s" % [failures, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failures > 0 else 0)


var _nscen := 0


func _sbegin(n: String) -> void:
	_scn = n
	_hroll = 0
	_nt = 0
	_nscen += 1


func _send() -> void:
	print("  %s: %d ticks, %s" % [_scn, _nt, game.state_name()])
	_glines.append("%s|end t%d|%d|%s" % [_scn, _nt, _hroll, game.state_name()])


func _swander(rng: RandomNumberGenerator, n: int) -> Array:
	var cells: Array = []
	var lv: Level = game.level
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.tile_at(c) == Level.FLOOR and not lv._solid.has(c):
				cells.append(c)
	var plans: Array = []
	for i in n:
		var p: Array = [{"sneak": i % 2 == 0}]
		for k in 8:
			p.append({"go": cells[rng.randi() % cells.size()]})
		plans.append(p)
	return plans


func _srun(plans: Array, until_tick: int) -> void:
	var sts: Array = []
	for i in game.lives.size():
		sts.append({"step": 0})
	var g := 0
	while game.is_playing() and g < 100000 and game.tick < until_tick:
		g += 1
		_stick(bot_inputs(plans, sts))


func _stick(inputs: Array) -> void:
	game.sim_tick(inputs)
	_hroll = hash([_hroll, game.world_hash(), _sdeep()])
	_nt += 1
	if _nt % CHECK_EVERY == 0:
		_glines.append("%s|t%d|%d" % [_scn, _nt, _hroll])


## Exact (float-bit) sim state that world_hash quantises or leaves out. Only plain values:
## an object's hash would differ between runs. Keys starting with "_" are caches, not state.
func _sdeep() -> int:
	var v: Array = [game.tick, game.state_name(), game.level.tick, game.level.police_ticks]
	for a in game.ghosts + game.lives:
		v.append_array([a.position, a.prev_position, a.vel, a.push, a.facing, a.cuffed, a.climb, a.frame_i,
			a.sprinting, a.use_held, a.walking, a.shove_cd, a.alert])
	for g in game.level.guards:
		_splain(g, v)
	for it in game.level.items:
		_splain(it, v)
	for cr in game.level.crates:
		_splain(cr, v)
	for c in game.level.cams:
		_splain(c, v)
	v.append(game.level.events.size())
	return hash(v)


func _splain(d: Dictionary, v: Array) -> void:
	var keys := d.keys()
	keys.sort()
	for k in keys:
		if str(k).begins_with("_"):
			continue
		var x = d[k]
		match typeof(x):
			TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_STRING:
				v.append(k)
				v.append(x)
			TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
				v.append(k)
				v.append(x)
