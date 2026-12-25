class_name Predeal
extends RefCounted
## Host / solo: proves dealt jobs off the main thread, ahead of time when it can.
##
## LevelGen.deal() (generator + static extraction checks + the solver bot playing the job)
## takes ~0.5 s on Casing and up to ~15 s on Legend with every modifier. None of it runs on the
## main thread: each proof is a WorkerThreadPool task (the solver only builds off-tree Level /
## Actor nodes and pure dictionaries; LevelGen's caches sit behind its mutex). While the crew is
## on the title, in the lobby, the hideout or a result screen, the host also deals the next job
## of every unlocked difficulty (and the current mode's forced job) in the background, one at
## a time, so taking a contract is usually instant.
##
## Same answer as a synchronous deal: deal() is a pure function of (tier, crew, seed, mods); a
## pre-deal only picks the random seed earlier (tests/deal_thread_test.gd checks it). Online only
## the host deals and sends the full seed; clients never run this.

var game
var ready := {}          # "t:crew:mods" -> {"sd": layout seed picked, "full": proven full seed (-1: not dealt, a landmark seed)}
var tasks: Array = []    # running: {"id", "key", "t", "crew", "sd", "mods", "forced", "out": [full]}
const MAX_BACKGROUND := 1     # background proofs at a time (the solver is CPU-heavy)
const MAX_READY := 24


static func key(t: int, crew: int, mods: int) -> String:
	return "%d:%d:%d" % [t, crew, mods]


## A ready job for (tier, crew, mods), removed from the cache; {} if none.
func take(t: int, crew: int, mods: int) -> Dictionary:
	var k := key(t, crew, mods)
	if DemoMode.active():
		return DemoMode.pinned(t, crew, game.prog if game != null else null)    # proven offline: no solver in the browser
	var e: Dictionary = ready.get(k, {})
	ready.erase(k)
	return e


## The running proof of this standard job (or of this forced seed), {} if none.
func running(t: int, crew: int, mods: int, sd := -1) -> Dictionary:
	for tk in tasks:
		if tk["t"] == t and tk["crew"] == crew and tk["mods"] == mods and (sd < 0 and not tk["forced"] or tk["sd"] == sd and tk["forced"]):
			return tk
	return {}


## Starts proving (t, crew, sd, mods) on a worker thread. forced: a mode's seed (cached in Modes).
func start(t: int, crew: int, sd: int, mods: int, forced: bool) -> Dictionary:
	var out := [-1, false]
	var tk := {"key": key(t, crew, mods), "t": t, "crew": crew, "sd": sd, "mods": mods, "forced": forced, "out": out}
	var tw: int = game.twist_rule(LevelGen.JOB0 + t, forced) if game != null and game.has_method("twist_rule") else -1   # (the heist twist is proved too)
	tk["id"] = WorkerThreadPool.add_task(func() -> void:
		var r := LevelGen.deal_ex(t, crew, sd, true, 8, mods, 15 if forced else -1, tw)    # [full, proven]: no shared static written
		out[0] = r[0]
		out[1] = r[1], false, "deal")
	tasks.append(tk)
	return tk


## Collects finished proofs; returns them (the game hands a waited-for one to its caller).
## A finished background proof goes to the ready cache (or the mode's deal cache).
func poll() -> Array:
	var done: Array = []
	for tk in tasks.duplicate():
		if not WorkerThreadPool.is_task_completed(tk["id"]):
			continue
		WorkerThreadPool.wait_for_task_completion(tk["id"])     # (completed: returns at once)
		tasks.erase(tk)
		tk["full"] = int(tk["out"][0])
		tk["proven"] = bool(tk["out"][1])
		done.append(tk)
	return done


## Files a finished proof nobody waited for.
func store(tk: Dictionary) -> void:
	if not bool(tk.get("proven", true)) and not tk["forced"]:
		return          # no fair job from that seed: deal a fresh one next time
	if tk["forced"]:
		game.modes.cache_deal(tk["t"], tk["sd"], tk["crew"], tk["full"])
		return
	if ready.size() >= MAX_READY:
		ready.clear()
	ready[tk["key"]] = {"sd": tk["sd"], "full": tk["full"]}


## Every frame (host / solo): starts the next background proof when the crew is on a menu.
func tick() -> void:
	var g = game
	if DemoMode.active() or DemoMode.web():
		return      # the demo deals pinned jobs; a no-threads web build would run a proof on the main thread
	if g.test_mode or g.bot_driven or not g.deal_solves or (g.net.active and not g.net.is_host) or g.intro != null:
		return      # (bots and benches: no background CPU load under the measurements)
	if tasks.size() >= MAX_BACKGROUND:
		return
	# only where a fresh job is asked for next and nothing is being played or planned: the
	# title, the lobby, the hideout (the Job Board) and the result screens
	var st: int = g.state
	var hideout_open: bool = g.prog.hideout != null and g.prog.hideout.visible
	if not (st in [g.State.TITLE, g.State.LOBBY, g.State.WON, g.State.FAILED, g.State.OUT_OF_TURNS] or hideout_open):
		return
	var crew: int = g._crew_now()
	var fj: int = g.modes.forced_job()
	if fj >= 0:
		if LevelGen.is_dealt(fj):
			var ft := LevelGen.tier_of(fj)
			var fsd: int = g.modes.forced_seed(fj)
			var fm: int = g.modes.mods()
			if fsd >= 0 and g.modes.cached_deal(ft, fsd, crew) < 0 and running(ft, crew, fm, fsd).is_empty():
				start(ft, crew, fsd, fm, true)
		return
	var mods: int = g.modes.mods()
	for t in LevelGen.TIER_COUNT:
		if not g.prog.tier_unlocked(t) or ready.has(key(t, crew, mods)) or not running(t, crew, mods).is_empty():
			continue
		var sd := randi() & LevelGen.SEED_MASK
		if LevelGen.landmark_for(t, sd) >= 0:
			ready[key(t, crew, mods)] = {"sd": sd, "full": -1}     # a landmark seed: dealt only if training isn't done
			continue
		start(t, crew, sd, mods, false)
		return
