class_name LevelSolver
extends RefCounted
## The fairness validator for dealt heists (docs/LEVELGEN.md "Fairness"). It proves a
## level can be won within its loop budget by the given crew, using echoes:
##   1. every placed device (level["gen"]["devices"]) becomes solver TASKS through its
##      registry solver hook (solve_* below, or a device script's hook)
##   2. tasks become BODIES: one body per sustained post (plates, spokes, a brace, a talk
##      hatch...), sorted by zone so an echo only relies on gates opened by earlier echoes or
##      by its own loop; bodies fill loops lane by lane; the last loop is the robber plus
##      helpers for the one-moment jobs (the second dual key)
##   3. bots play every loop in the REAL simulation (Level + Actor, the code game.sim_tick
##      runs: ghosts replay exact inputs, live bots path-find, sneak on the guards' and
##      cameras' timetables, wait at closed doors, type keypad codes). One-moment jobs (dual
##      keys, the talk hatch) are timed by a second pass from the arrivals of the first.
## In the final loop the robber waits the tier's crack budget before cracking the safe, so
## a WON result proves a careful human has that long. It reports police slack (police
## time left at the escape) and the crack budget (that wait + loop time left), like
## tests/playtest/slack.gd.

const SEATS := ["A", "B", "C", "D"]
const SNEAK_LOOK := 150

var def: Dictionary
var crew := 1
var lv: Level
var tick := 0
var loop_ticks := 0
var recordings: Array = []     # {"player", "frames"}
var ghosts: Array = []
var lives: Array = []
var cur: Array = []
var sync_t := {}               # group -> tick (pass 2+)
var arrivals := {}             # group -> [ticks] (this pass)
var crack_wait := 0.0
var log_lines: Array = []
var frames_log: Array = []     # per loop: [frames per lane] (for replays through game.sim_tick)
var verbose := false
var _cam_cells := {}
var _sneak_cache := {}
var _risk := {}
var _kp_claim := {}
var prof := {}
var _cache := {}
var _probe_keys: Array = []
var _pups: Array = []          # guard pups (twists.gd) and their beats: _pup_setup
static var pup_aware := true   # tests/playtest: false = the old bots that ignore the pup (A/B numbers)
var _grab_cache := {}          # the pup twist's grab delays, per moment (the passes replay them)
var _esc_tries := 0            # ...replays of it this solve (at most 1: each costs a final loop)
var _esc := {}                 # the guard pup twist: the last final loop's escape (_esc_retry)
var _esc_rec := {}             # ...as this final loop records it: grab tick, zone entry, target
var _pup_seen := {}            # this loop: first tick a pup left its beat, per state (for reports)
var mods := 0                  # contract modifiers (Modes.M_*) the run is played under (0: none)
# Human-model profile (design pass 2, docs/LEVELGEN.md "Tuning"): the bot walks whenever a
# guard is within HUMAN_WALK_TILES, pauses HUMAN_BEAT ticks before each device action, and the
# tier's crack wait is a simulated human's p90. tune() adds HUMAN_ROUTE x the robber's moving
# time (people don't route optimally) before setting the clocks.
var human := false
const HUMAN_WALK_TILES := 5.0
const HUMAN_BEAT := 18          # 0.3 s
const HUMAN_ROUTE := 0.15
var move_ticks := 0            # final loop: ticks the robber was moving
var move_after := 0            # ...of them after the alarm


## Solves a level for a crew. opts: {"crack": seconds (default: the tier's), "max_ticks",
## "mods": contract modifier bits (Modes.M_*): the sim gets a Gear with them, like game.gd)}.
static func solve(d: Dictionary, n: int, opts := {}) -> Dictionary:
	var s := LevelSolver.new()
	return s._solve(d, n, opts)


## Host / test convenience: does this level pass for the crew? (a Callable for LevelGen.deal)
static func passes(d: Dictionary, n: int) -> bool:
	return bool(solve(d, n).get("ok", false))


func _solve(d: Dictionary, n: int, opts: Dictionary) -> Dictionary:
	def = d
	crew = clampi(n, 1, 4)
	var gen: Dictionary = d.get("gen", {})
	crack_wait = float(opts.get("crack", gen.get("crack", 8.0)))
	verbose = bool(opts.get("verbose", false))
	mods = int(opts.get("mods", 0)) & Modes.MOD_MASK
	human = bool(opts.get("human", false))
	var tasks := _tasks()
	var plan := _assign(tasks)
	var rep := {}
	for pass_i in 4:
		arrivals = {}
		rep = _run(plan)
		rep["pass"] = pass_i + 1
		var groups: Array = plan["groups"]
		if groups.is_empty():
			break
		var changed := false
		for gname in groups:
			var arr: Array = arrivals.get(gname, [])
			if arr.is_empty():
				continue
			var want: int
			var rob: Array = arrivals.get(str(gname) + ":rob", [])
			if not rob.is_empty():
				# the talker starts just before the robber reaches the strongroom door
				want = maxi(int(arr[0]), int(rob[0]) - 30)
			else:
				var m := 0
				for a in arr:
					m = maxi(m, int(a))
				want = m + 20
			if int(sync_t.get(gname, -1)) != want:
				sync_t[gname] = want
				changed = true
		if (not changed and pass_i > 0) or (pass_i > 0 and rep["ok"]):
			break
	rep["prof"] = prof
	rep["frames"] = frames_log
	rep["loops_planned"] = (plan["loops"] as Array).size()
	rep["bodies"] = plan["bodies"]
	rep["human"] = human
	return rep


# ---------------------------------------------------------------- tasks (registry hooks)

func _tasks() -> Array:
	var reg := LevelGen.registry()
	var out: Array = []
	for dv in def.get("gen", {}).get("devices", []):
		var spec: Dictionary = reg.get(dv["kind"], {})
		var hook = spec.get("solve", "")
		var res = LevelGen.call_hook(hook, self, [dv])
		if res is Array:
			for t in res:
				out.append(t)
	return out


## Plates, dead-man plates, plate-held vault doors: one body stands on each.
func solve_posts(dv: Dictionary) -> Array:
	var out: Array = []
	for c in dv.get("posts", []):
		out.append({"t": "post", "cell": c, "zone": int(dv["zone"]), "hold": false})
	return out


## Keypads: whoever reaches the door first types the code (the bots do it on the way).
func solve_keypad(_dv: Dictionary) -> Array:
	return []


## Leg-up vent: a bracer holds E under the grille; the climber climbs, flips the lever inside.
func solve_vent(dv: Dictionary) -> Array:
	var d := Vector2(Vector2i(dv["dir"][0], dv["dir"][1]))
	return [{"t": "post", "cell": dv["front"], "zone": int(dv["zone"]), "hold": true, "face": d, "order": 0},
		{"t": "climb", "cell": dv["front"], "zone": int(dv["zone"]), "vent": dv["vent"], "lever": dv["lever"], "order": 1}]


## Vault wheel: echoes hold every spoke but one; the robber takes the last until it latches.
func solve_wheel(dv: Dictionary) -> Array:
	var out: Array = []
	for s in dv.get("held", []):
		out.append({"t": "post", "cell": s, "zone": int(dv["zone"]), "hold": true})
	out.append({"t": "rob", "step": "spin", "cell": dv["rob_spoke"], "ch": int(dv["ch"]), "order": 20})
	return out


## Dual keys: two bodies turn them at one moment: the robber and a helper (solo: an echo).
func solve_dualkey(dv: Dictionary) -> Array:
	var fr: Array = dv["fronts"]
	return [{"t": "rob", "step": "sync", "cell": fr[0], "group": "dk", "order": 10},
		{"t": "sync", "cell": fr[1], "group": "dk", "zone": int(dv["zone"])}]


## Relay chain: one body per switch, pressed in order. The timing comes from the device's
## own solver helper (Devices.plan_for: role i presses at T0 + 0.6 gap i); T0 is set by the
## second pass from everyone's arrivals, so echoes from earlier loops can take the early ones.
func solve_relay(dv: Dictionary) -> Array:
	var cells: Array = dv["cells"]
	var plan := Devices.plan_for({"kind": "relay", "cells": cells, "ch": int(dv["ch"]), "params": {"gap": float(dv["gap"]), "at": 0.0}}, null)
	var out: Array = []
	var roles: Array = plan["roles"]
	for i in roles.size():
		var t := 0.0
		for st in roles[i]:
			if st.has("until"):
				t = float(st["until"])
		out.append({"t": "press", "cell": dv["fronts"][i], "zone": int(dv["zone"]), "group": "relay%d" % int(dv["ch"]),
			"offset": int(round(t * 60.0)), "order": i})
	return out


## Breaker: no body of its own. Whoever reaches the live beams reads the fuse map and flips
## the fuses (Devices.plan_for "fuse" at play time, see _do_detour) for a power cut.
func solve_breaker(_dv: Dictionary) -> Array:
	return []


## Twin palm scanner: the SAME player palms both panels at one loop time T, in two
## different loops (you, then your echo's partner). Devices.plan_for gives the roles
## (same_player); _assign puts both bodies in one seat's lane, in successive loops, and T
## comes from the second pass like the relay's.
func solve_twin(dv: Dictionary) -> Array:
	var plan := Devices.plan_for({"kind": "twin", "cells": dv["cells"], "ch": int(dv["ch"]), "stands": dv["fronts"],
		"params": {"at": 0.0, "window": float(dv.get("window", 0.75))}}, null)
	var out: Array = []
	var roles: Array = plan["roles"]
	for i in roles.size():
		var go: Vector2i = roles[i][0]["go"]
		out.append({"t": "press", "cell": go, "zone": int(dv["zone"]), "group": "twin%d" % int(dv["ch"]), "offset": 0,
			"order": i, "same": "twin%d" % int(dv["ch"]) if plan["same_player"] else "", "part": i})
	return out


## Keycard pickpocket: one body sneaks up behind the guard at his screens, holds E until
## the card is lifted, walks it to the reader and swipes it (the gate latches for the loop).
func solve_keycard(dv: Dictionary) -> Array:
	var plan := Devices.plan_for({"kind": "reader", "cells": [dv["reader"]], "ch": int(dv["ch"]), "stands": [dv["front"]],
		"params": {"guard": int(dv["guard"]), "hold": false, "valid": float(dv.get("valid", 20.0))}}, null)
	return [{"t": "steps", "cell": dv["front"], "zone": int(dv["zone"]), "steps": plan["roles"][0], "order": 0}]


## Mirror relay: one body holds E next to the spring mirror, off the beam, for the loop.
func solve_mirror(dv: Dictionary) -> Array:
	var plan := Devices.plan_for({"kind": "mirror", "cells": [dv["mirror"]], "stands": [dv["stand"]], "params": {}}, null)
	var role: Array = plan["roles"][0]
	var t := {"t": "post", "cell": role[0]["go"], "zone": int(dv["zone"]), "hold": true}
	for st in role:
		if st.has("face"):
			t["face"] = st["face"]
	return [t]


## Shuttle switches: one body paces between the two switches, pressing each in turn, for the
## whole loop (a moving echo task; the gate is open while either timer runs).
func solve_shuttle(dv: Dictionary) -> Array:
	return [{"t": "shuttle", "cell": dv["fronts"][0], "fronts": dv["fronts"], "zone": int(dv["zone"]),
		"group": "shuttle%d" % int(dv["ch"])}]


## Small Talk: a body chats the strongroom minder up through the hatch while the robber works.
func solve_talk(dv: Dictionary) -> Array:
	return [{"t": "post", "cell": dv["spot"], "zone": int(dv["zone"]), "hold": true, "face": Vector2(0, 1), "group": "talk"},
		{"t": "rob", "step": "talk", "cell": dv["wait"], "group": "talk", "order": 30}]


# ---------------------------------------------------------------- bodies and loops

func _assign(tasks: Array) -> Dictionary:
	var posts: Array = []
	var rob_steps: Array = []
	var syncs: Array = []
	for t in tasks:
		match str(t["t"]):
			"post", "climb", "press", "steps", "shuttle":
				posts.append(t)
			"rob":
				rob_steps.append(t)
			"sync":
				syncs.append(t)
	posts.sort_custom(func(a, b): return int(a["zone"]) * 10 + int(a.get("order", 0)) < int(b["zone"]) * 10 + int(b.get("order", 0)))
	# a same-player pair (twin scanner) stays together in the queue
	var ordered: Array = []
	for p in posts:
		if str(p.get("same", "")) != "" and int(p.get("part", 0)) > 0:
			continue
		ordered.append(p)
		if str(p.get("same", "")) != "":
			for q2 in posts:
				if str(q2.get("same", "")) == str(p["same"]) and int(q2.get("part", 0)) > 0:
					ordered.append(q2)
	rob_steps.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	var bodies: Array = []
	for p in ordered:
		bodies.append({"plan": _body_plan(p), "zone": int(p["zone"]), "group": str(p.get("group", "")) if str(p["t"]) in ["press", "shuttle"] else "",
			"same": str(p.get("same", "")), "part": int(p.get("part", 0))})
	var helpers: Array = []
	for s in syncs:
		if crew >= 2:
			helpers.append(_body_plan(s))
		else:
			bodies.append({"plan": _body_plan(s), "zone": 99, "group": "", "same": "", "part": 0})   # solo: an echo of its own
	var loops: Array = []
	for F in 15:
		loops = _fit(bodies, helpers, _robber_plan(rob_steps), F)
		if not loops.is_empty():
			break
	if loops.is_empty():
		loops = [[_robber_plan(rob_steps)]]
		for i in 15:
			loops.push_front([])
	var groups: Array = []
	for t in tasks:
		if t.has("group") and not groups.has(t["group"]):
			groups.append(t["group"])
	return {"loops": loops, "groups": groups, "bodies": posts.size() + syncs.size() + 1}


## Bodies into loops 0..F (F = the robber's loop), one lane per seat. In order (sorted by
## zone): each body takes the earliest free lane from the current loop on. A same-player
## pair takes one lane in two loops (the second later). A press group (relay, twin) opens
## its gate only in the last loop that holds one of its bodies, so bodies for later zones
## come no earlier than that loop. [] if they don't fit in F + 1 loops.
func _fit(bodies: Array, helpers: Array, robber: Array, F: int) -> Array:
	if crew - 1 - helpers.size() < 0:
		return []
	var slots: Array = []
	for l in F + 1:
		var row: Array = []
		row.resize(crew)
		slots.append(row)
	slots[F][0] = robber
	for h in helpers.size():
		slots[F][crew - 1 - h] = helpers[h]
	var cursor := 0
	var group_at := {}        # group -> [zone, last loop]
	var pair_at := {}         # same-player id -> [loop, lane]
	for b in bodies:
		var lo := cursor
		for gk in group_at:
			if int(b["zone"]) > int(group_at[gk][0]) and str(b["group"]) != str(gk):
				lo = maxi(lo, int(group_at[gk][1]))
		var got := Vector2i(-1, -1)
		var same := str(b["same"])
		if same != "" and pair_at.has(same):
			var lane: int = pair_at[same][1]
			for l in range(maxi(lo, int(pair_at[same][0]) + 1), F + 1):
				if slots[l][lane] == null:
					got = Vector2i(l, lane)
					break
		elif same != "":
			for l in range(lo, F):
				for k in crew:
					var lane := crew - 1 - k
					if slots[l][lane] != null:
						continue
					for l2 in range(l + 1, F + 1):
						if slots[l2][lane] == null:
							got = Vector2i(l, lane)
							break
					if got.x >= 0:
						break
				if got.x >= 0:
					break
			if got.x >= 0:
				pair_at[same] = [got.x, got.y]
		else:
			for l in range(lo, F + 1):
				for lane in crew:
					if slots[l][lane] == null:
						got = Vector2i(l, lane)
						break
				if got.x >= 0:
					break
		if got.x < 0:
			return []
		slots[got.x][got.y] = b["plan"]
		if same == "" or int(b["part"]) == 0:
			cursor = maxi(cursor, got.x)
		if str(b["group"]) != "":
			var prev: Array = group_at.get(b["group"], [int(b["zone"]), 0])
			group_at[b["group"]] = [int(b["zone"]), maxi(int(prev[1]), got.x)]
	var loops: Array = []
	for l in F + 1:
		var row: Array = slots[l]
		var n := 0
		for lane in crew:
			if row[lane] != null:
				n = lane + 1
		var plans: Array = []
		for lane in n:
			plans.append(row[lane] if row[lane] != null else [])
		loops.append(plans)
	return loops


func _body_plan(t: Dictionary) -> Array:
	var c: Vector2i = t["cell"]
	if str(t["t"]) == "steps":      # a device's own role (Devices.plan_for), as it is
		return [{"sneak": true}] + (t["steps"] as Array)
	var p: Array = [{"sneak": true}, {"go": c}]
	match str(t["t"]):
		"post":
			if t.has("face"):
				p.append({"face": t["face"]})
			if t.has("group"):
				p.append({"sync_hold": t["group"]})
			elif t.get("hold", false):
				p.append({"hold": true})
		"climb":
			p.append({"until_brace": t["vent"]})
			p.append({"use": 1})
			p.append({"until_climbed": 1})
			p.append({"go": t["lever"]})
			p.append({"use": 1})
		"sync":
			p.append({"sync": t["group"]})
		"shuttle":
			p.append({"shuttle": t["fronts"]})
		"press":
			p.append({"sync": t["group"], "offset": int(t.get("offset", 0))})
			if t.has("ring"):
				p.append({"ring": t["ring"]})     # a cryptex ring: keep turning to its notch
	return p


func _robber_plan(steps: Array) -> Array:
	var p: Array = [{"sneak": true}]
	var after: Array = []        # device steps once the loot is in hand (scale, mail belt)
	for s in steps:
		if s.get("after", false):
			after += s.get("plan", [])
			continue
		match str(s["step"]):
			"sync":
				p += [{"go": s["cell"]}, {"sync": s["group"]}]
			"spin":
				p += [{"go": s["cell"]}, {"hold": true}, {"until_latched": s["ch"]}, {"hold": false}]
			"talk":
				p += [{"go": s["cell"]}, {"arrive": s["group"]}, {"until_talk": 1}]
	p += [{"loot": 1}, {"wait": crack_wait}, {"crack": 1}]
	if pup_aware and int(def.get("twist", {}).get("id", 0)) == Twists.DOG:
		p.append({"pup_grab": 1})     # the guard pup twist: time the grab so the escape meets it least
	p += [{"use": 1}]
	p += after
	p += [{"exit": 1}]
	return p


# ---------------------------------------------------------------- the simulation

func _run(plan: Dictionary) -> Dictionary:
	lv = Level.new()
	lv.crew_size = crew
	lv.level_seed = int(def.get("gen", {}).get("seed", 0))
	if mods != 0:
		lv.gear = Gear.new()          # modifiers the sim reads (Double Patrols, Glass Cannon, Greedy, Ghost)
		lv.gear.mode_bits = mods
	lv.load_level(def)
	_cam_cells = {}
	_risk = {}
	for cm in lv.cams:
		var cc := Level.cell_of(cm["pos"])
		_cam_cells[cc] = true
		var rr := int(ceil(float(cm["range"]) / 32.0)) + 1
		for y in range(cc.y - rr, cc.y + rr + 1):
			for x in range(cc.x - rr, cc.x + rr + 1):
				for k in 9:
					if lv._sees(cm["pos"], lerpf(cm["a0"], cm["a1"], k / 8.0), cm["fov"], cm["range"] + 4.0, Level.center(Vector2i(x, y))):
						_risk[Vector2i(x, y)] = true
						break
	_pup_setup()
	loop_ticks = int(float(def["loop_seconds"]) * 60)
	recordings = []
	frames_log = []
	var loops: Array = plan["loops"]
	_probe_keys = []
	for gname in plan["groups"]:
		if not sync_t.has(gname):
			for p in loops.back():
				for st in p:
					if st.get("sync", st.get("sync_hold", "")) == gname and not _probe_keys.has(gname):
						_probe_keys.append(gname)
					if st.get("arrive", "") == gname:
						_probe_keys.append(gname + ":rob")
	var rep := {"ok": false, "reason": "", "loops": loops.size(), "max_loops": mini(int(def["max_loops"]), 1 + 12 / crew),
		"loop_ticks": loop_ticks, "plan_ticks": []}
	if mods & Modes.M_TIGHT:
		rep["max_loops"] = mini(int(rep["max_loops"]), int(def.get("par_solo" if crew == 1 else "par", rep["max_loops"])))   # One Take (game.max_loops)
	if loops.size() > int(rep["max_loops"]):
		rep["reason"] = "needs %d loops, budget %d" % [loops.size(), rep["max_loops"]]
		_free()
		return rep
	for li in loops.size():
		var final: bool = li == loops.size() - 1
		if final:
			# a group timed only by echoes (a twin pair in loops 1 and 2) has all its
			# arrivals by now: no need to play the final loop before it has its moment
			var early := false
			for gname in plan["groups"]:
				if not sync_t.has(gname) and not _probe_keys.has(gname) and arrivals.has(gname):
					early = true
			if early:
				rep["reason"] = "probe"
				break
		if not final and _cache.has(li) and not _has_sync(loops[li]):
			var c: Dictionary = _cache[li]
			recordings += c["recs"]
			frames_log.append(c["frames"])
			(rep["plan_ticks"] as Array).append(c["tick"])
			continue
		var n_rec := recordings.size()
		var n_fl := frames_log.size()
		_esc = {}
		_esc_rec = {}
		var arr0: Dictionary = arrivals.duplicate(true) if final and not _pups.is_empty() else {}
		var res := _play_loop(loops[li], final)
		if final and not _pups.is_empty() and _esc_rec.has("entry") and _esc_tries < 1 and _esc_retry(res):
			_esc_tries += 1
			# the guard pup twist: replay the final loop with the grab timed from the escape just
			# seen (when the robber met the pup's zone), on the pup's timetable
			_esc = _esc_rec
			_esc_rec = {}
			recordings.resize(n_rec)
			frames_log.resize(n_fl)
			arrivals = arr0
			res = _play_loop(loops[li], final)
			_esc = {}
		if not final and res["state"] == "DONE":
			_cache[li] = {"recs": recordings.slice(n_rec), "frames": frames_log.back(), "tick": res["tick"]}
		(rep["plan_ticks"] as Array).append(res["tick"])
		if final:
			rep["state"] = res["state"]
			rep["escape_tick"] = res["tick"]
			rep["police_left"] = res["police_left"]
			rep["alarm_tick"] = res["alarm"]
			rep["move_ticks"] = move_ticks
			rep["move_after"] = move_after
			if res["state"] == "WON":
				rep["ok"] = true
				rep["police_slack"] = float(res["police_left"]) / 60.0
				rep["crack_budget"] = crack_wait + float(loop_ticks - int(res["tick"])) / 60.0
				var pmin := float(def.get("gen", {}).get("police_min", 0.0))
				if float(rep["police_slack"]) < pmin:
					rep["ok"] = false
					rep["reason"] = "police slack %.1f s < %.1f s" % [rep["police_slack"], pmin]
			else:
				rep["reason"] = "final loop: %s %s" % [res["state"], res.get("why", "")]
		elif res["state"] != "DONE":
			rep["reason"] = "loop %d: %s %s" % [li + 1, res["state"], res.get("why", "")]
			break
	_free()
	return rep


func _has_sync(plans: Array) -> bool:
	for p in plans:
		for s in p:
			if s.has("sync") or s.has("sync_hold") or s.has("arrive"):
				return true
	return false


func _free() -> void:
	for a in ghosts + lives:
		a.free()
	ghosts = []
	lives = []
	if lv:
		lv.free()
		lv = null


func _spawn(seat: String, ghost: bool) -> Actor:
	var a := Actor.new()
	a.level = lv
	a.player = seat
	a.tag = seat
	a.is_ghost = ghost
	a.position = lv.spawns.get(seat, Vector2(48, 48))
	a.prev_position = a.position
	return a


## One loop: ghosts replay, live bots play their plans. Mirrors game.sim_tick.
func _play_loop(plans: Array, final: bool) -> Dictionary:
	for a in ghosts + lives:
		a.free()
	ghosts = []
	lives = []
	cur = []
	_kp_claim = {}
	lv.reset()
	tick = 0
	_pup_seen = {}
	for rec in recordings:
		var g := _spawn(rec["player"], true)
		g.frames = rec["frames"]
		ghosts.append(g)
	var sts: Array = []
	for i in plans.size():
		var a := _spawn(SEATS[i], false)
		lives.append(a)
		cur.append(PackedInt32Array())
		sts.append({"step": 0, "plan": plans[i]})
	var out := {"state": "TIMEOUT", "tick": 0, "police_left": -1, "alarm": -1}
	move_ticks = 0
	move_after = 0
	var steady := 0
	var still := 0
	var last_pos: Array = []
	while tick < loop_ticks:
		if (tick & 63) == 0 and LevelGen.aborting():
			break          # the game is closing: give up (the answer is thrown away)
		lv._actors = ghosts + lives
		for g in ghosts:
			if g.cuffed:
				_apply(g, Actor.NEUTRAL)
			elif g.frame_i < g.frames.size():
				_apply(g, g.frames[g.frame_i])
				g.frame_i += 1
			else:
				g.prev_position = g.position
				g.walking = false
		var all_done := true
		for i in lives.size():
			var a: Actor = lives[i]
			var f := _frame(sts[i], a)
			if a.cuffed:
				f = (f & 1023) | Actor.NEUTRAL
			cur[i].append(f)
			_apply(a, f)
			if not _finished(sts[i], a):
				all_done = false
		if final and not lives.is_empty() and lives[0].walking:
			move_ticks += 1
			if lv.police_ticks > 0:
				move_after += 1
		var tu := Time.get_ticks_usec()
		var police0 := lv.police_ticks
		var seen := lv.step(ghosts + lives)
		prof["step"] = int(prof.get("step", 0)) + Time.get_ticks_usec() - tu
		if verbose and tick % 60 == 0:
			var ps := []
			for i in lives.size():
				ps.append("%s%s s%d %s" % [SEATS[i], lives[i].cell(), sts[i]["step"], str(sts[i].get("path", []))])
			for gd in lv.guards:
				if GuardTypes.live_only(gd):
					ps.append("pup%s st%d" % [Level.cell_of(gd["pos"]), int(gd["state"])])
			print("t%d " % tick, " | ".join(ps))
		var evs := lv.take_events()
		if verbose:
			for e in evs:
				print("  ev t%d %s" % [tick, e])
		lv.sounds.clear()
		if not _pups.is_empty():
			_pup_note()
		tick += 1
		if out["alarm"] < 0 and lv.police_ticks > 0:
			out["alarm"] = tick
		for a in ghosts + lives:
			if a.cuffed:
				out["state"] = "CUFFED"
				out["why"] = "%s%s" % [a.tag, "(echo)" if a.is_ghost else ""]
				if not _pup_seen.is_empty():
					out["why"] += " %s" % str(_pup_seen)
				out["tick"] = tick
				_record(plans.size())
				return out
		if not seen.is_empty() or _mode_bust(police0):
			out["state"] = "BUSTED"
			out["tick"] = tick
			return out
		if final and not _probe_keys.is_empty():
			var all_in := true
			for k in _probe_keys:
				if not arrivals.has(k):
					all_in = false
			if all_in:
				out["state"] = "PROBE"
				out["tick"] = tick
				return out
		if lv.loot_escaped():
			out["state"] = "WON"
			out["tick"] = tick
			out["police_left"] = lv.police_ticks
			_record(plans.size())
			return out
		var pos_now: Array = []
		for a in ghosts + lives:
			pos_now.append(a.position)
		still = still + 1 if pos_now == last_pos and not all_done else 0
		if not _pups.is_empty() and still > 0 and _waiting_on_time(sts):
			still = 0          # (the pup twist's long timed waits: the stall clock starts after them)
		last_pos = pos_now
		if still > 1200 and not _waiting_on_time(sts):
			out["state"] = "STUCK"
			out["tick"] = tick
			var where := []
			for i in lives.size():
				where.append("%s%s step %d %s" % [SEATS[i], lives[i].cell(), sts[i]["step"], _step_str(sts[i])])
			out["why"] = ", ".join(where)
			_record(plans.size())
			return out
		if not final:
			steady = steady + 1 if all_done else 0
			if steady >= 3:
				out["state"] = "DONE"
				out["tick"] = tick
				_record(plans.size(), true)
				return out
	out["tick"] = tick
	if not final:
		out["state"] = "DONE"     # (ran to the timer: fine for an echo loop)
		var stuck := []
		for i in lives.size():
			if not _finished(sts[i], lives[i]) and not _cycling(sts[i]):
				stuck.append("%s at step %d %s" % [SEATS[i], sts[i]["step"], _step_str(sts[i])])
		if not stuck.is_empty():
			out["state"] = "STUCK"
			out["why"] = ", ".join(stuck)
		_record(plans.size(), true)
	else:
		var where := []
		for i in lives.size():
			where.append("%s step %d %s" % [SEATS[i], sts[i]["step"], _step_str(sts[i])])
		out["why"] = ", ".join(where)
	return out


## Glass Cannon / Ghost (game._mode_alarms): a cuff, or under Ghost any alarm but lifting the
## loot, is a bust.
func _mode_bust(police0: int) -> bool:
	var gear: Gear = lv.gear
	if gear == null or lv.police_ticks == 0:
		return false
	if gear.bust_now:
		return true
	return gear.has_mod(Modes.M_GHOST) and police0 < 0 and lv.police_ticks > 0 and not lv.theft_alarm


## Keep this loop's inputs as recordings (filled with the steady frame to the loop's end:
## an echo keeps holding its plate / spoke / hatch for the whole next loop).
func _record(n: int, fill := false) -> void:
	var lane_frames: Array = []
	for i in n:
		var fr: PackedInt32Array = cur[i]
		if fill and not fr.is_empty():
			var last := fr[fr.size() - 1] & ~(Actor.INTERACT | Actor.CRACK | Actor.DIGIT_MASK | Actor.THROW)
			var k := fr.size()
			fr.resize(loop_ticks)
			for t in range(k, loop_ticks):
				fr[t] = last
		recordings.append({"player": SEATS[i], "frames": fr})
		lane_frames.append(fr)
	frames_log.append(lane_frames)


func _apply(a: Actor, f: int) -> void:
	a.apply_move(f)
	if f & Actor.INTERACT:
		lv.interact(a)
	if f & Actor.CRACK:
		lv.crack(a)
	var digit := Actor.digit_of(f)
	if digit >= 0:
		lv.keypad_input(a, digit)
	if f & Actor.THROW:
		lv.throw(a)


# ---------------------------------------------------------------- bots

## A body on an endless task (pacing shuttle switches): never "finished", never stuck.
func _cycling(st: Dictionary) -> bool:
	var plan: Array = st["plan"]
	return int(st["step"]) < plan.size() and (plan[st["step"]] as Dictionary).has("shuttle")


func _finished(st: Dictionary, a: Actor) -> bool:
	return int(st["step"]) >= (st["plan"] as Array).size() and not st.has("path") and not st.has("detour") \
		and a.vel.length_squared() < 0.0001 and a.climb == 0 and (st.get("typing", []) as Array).is_empty()


func _frame(st: Dictionary, a: Actor) -> int:
	var f := _step(st, a)
	if st.has("yaw") and (f >> 10) & 63 == (Actor.NEUTRAL >> 10) & 63:
		f = (f & ~1023) | int(st["yaw"])
	if st.get("hold", false):
		f |= Actor.USE_HELD
	var ty: Array = st.get("typing", [])
	if not ty.is_empty():
		f |= Actor.digit_bits(int(ty.pop_front()))
	return f


func _step(st: Dictionary, a: Actor) -> int:
	var idle := Actor.encode(0, 0, 0, false, false, false)
	if a.climb > 0:
		return idle
	if not (st.get("typing", []) as Array).is_empty():
		return idle
	if st.has("loot_i") and not lv.twist.is_empty():
		_rehome(st)        # the moving-safe twist: the safe rolled off, so go where it is now
	if st.has("path"):
		return _follow(st, a)
	var plan: Array = st["plan"]
	if int(st["step"]) >= plan.size():
		return idle
	var s: Dictionary = plan[st["step"]]
	if s.has("go"):
		_route(st, a, s["go"])
		st["step"] += 1
		return _follow(st, a) if st.has("path") else idle
	if s.has("loot"):
		var loot: Dictionary = lv.items.filter(func(it): return it["kind"] == "loot")[0]
		if lv.twist.is_empty():
			_route(st, a, Level.cell_of(loot["start"]))
		else:
			# a heist twist (twists.gd) may wheel the safe off: head for where it stands now
			# and keep an eye on it until it is cracked (_rehome)
			var home := Level.cell_of(Twists.safe_home(lv, loot))
			st["loot_i"] = int(st["step"])
			st["loot_to"] = home
			_route(st, a, home)
		st["step"] += 1
		return _follow(st, a) if st.has("path") else idle
	if s.has("exit"):
		var best := Vector2i(-1, -1)
		var bd := 1 << 30
		var dist := _dist_map(a.cell())
		for c in lv.exit_cells:
			if dist.has(c) and int(dist[c]) < bd:
				bd = int(dist[c])
				best = c
		if best.x < 0:
			return idle
		_route(st, a, best)
		st["step"] += 1
		return _follow(st, a) if st.has("path") else idle
	if s.has("sneak"):
		st["sneak"] = s["sneak"]
		st["step"] += 1
		return _step(st, a)
	if s.has("face"):
		st["yaw"] = Actor.yaw_to_q(DMath.angle(Vector2(s["face"])))
		st["step"] += 1
		return _step(st, a)
	if s.has("hold"):
		st["hold"] = s["hold"]
		st["step"] += 1
		return _step(st, a)
	if s.has("use"):
		if human and not _beat(st):
			return idle
		st["step"] += 1
		return Actor.encode(0, 0, 0, true, false, false)
	if s.has("shuttle"):
		return _shuttle(st, a, s["shuttle"])
	if s.has("crack"):
		st["step"] += 1
		return idle | Actor.CRACK
	if s.has("pup_grab"):
		if not st.has("pg_t"):
			var dl := 0
			if not _pups.is_empty():
				var gk := "%d|%s|%s" % [tick, a.cell(), str(_esc)]     # (passes replay the same moment)
				if not _grab_cache.has(gk):
					_grab_cache[gk] = _pup_grab_delay(a) if _esc.is_empty() else _pup_grab_delay2(a)
				dl = int(_grab_cache[gk])
			st["pg_t"] = tick + dl
			if verbose:
				print("  t%d %s grabs at t%d" % [tick, a.tag, st["pg_t"]])
		if tick >= int(st["pg_t"]):
			st.erase("pg_t")
			_esc_rec["grab"] = tick
			st["step"] += 1
			return _step(st, a)
		return idle
	if s.has("wait"):
		if not st.has("w0"):
			st["w0"] = tick
		if tick - int(st["w0"]) >= int(float(s["wait"]) * 60.0):
			st.erase("w0")
			st["step"] += 1
		return idle
	if s.has("lift"):
		# stalk the guard from behind and hold E until his keycard is ours (Devices)
		if a.held != null and String(a.held.get("kind", "")) == "card":
			st["step"] += 1
			return _step(st, a)
		var gd: Dictionary = lv.guards[int(s["lift"])]
		var behind := Level.cell_of(gd["pos"] - (gd["dir"] as Vector2) * 32.0)
		if a.cell() != behind or a.position.distance_to(Level.center(behind)) > 6.0:
			_route(st, a, behind)
			return _follow(st, a) if st.has("path") else idle
		return idle | Actor.USE_HELD
	if s.has("throw"):
		st["step"] += 1
		return Actor.encode(0, 0, Actor.yaw_to_q(DMath.angle(Vector2(s["throw"]))), false, true, false)
	if s.has("fetch"):
		return _fetch(st, a, s)
	if s.has("ring"):
		# a cryptex ring: one turn a frame until it shows this attempt's notch
		for r in lv.dev.rings:
			if r["cell"] == s["ring"]:
				if int(r["pos"]) != int(r["want"]) and not lv.dev.cryptexes[r["group"]]["done"]:
					return Actor.encode(0, 0, 0, true, false, false)
		st["step"] += 1
		return _step(st, a)
	if s.has("until_latched"):
		if lv.latched.has(int(s["until_latched"])):
			st["step"] += 1
			return _step(st, a)
		return idle
	if s.has("until_talk"):
		for gd in lv.guards:
			if gd["state"] == Level.G_TALK:
				st["step"] += 1
				return _step(st, a)
		return idle
	if s.has("until_brace"):
		for v in lv.vents:
			if v["cell"] == s["until_brace"] and int(v["brace"]) >= lv.tick - 1 and v["brace_by"] != a:
				st["step"] += 1
				return _step(st, a)
		return idle
	if s.has("until_climbed"):
		if a.climb == 0:
			st["step"] += 1
		return idle
	if s.has("arrive"):
		_arrive(str(s["arrive"]) + ":rob", st)
		st["step"] += 1
		return _step(st, a)
	if s.has("sync"):
		var gname := str(s["sync"])
		var off := int(s.get("offset", 0))
		if not st.has("arrived"):
			st["arrived"] = true
			_arrive(gname, st, off)
		if not sync_t.has(gname) or tick >= int(sync_t[gname]) + off:
			st["step"] += 1
			st.erase("arrived")
			return Actor.encode(0, 0, 0, true, false, false)
		return idle
	if s.has("sync_hold"):
		var gname := str(s["sync_hold"])
		if not st.has("arrived"):
			st["arrived"] = true
			_arrive(gname, st)
		if not sync_t.has(gname) or tick >= int(sync_t[gname]):
			st["hold"] = true
			st["step"] += 1
			st.erase("arrived")
		return idle
	st["step"] += 1
	return idle


## The moving-safe twist: while the safe is still locked and loose, a robber on the way to it
## (or waiting by it) who sees it rolled somewhere else turns round and goes to the new spot.
## Levels without a twist never get here (st has no "loot_i").
func _rehome(st: Dictionary) -> void:
	var loot: Dictionary = lv.items.filter(func(it): return it["kind"] == "loot")[0]
	if not loot["locked"] or loot["carrier"] != null:
		st.erase("loot_i")
		return
	var home := Level.cell_of(Twists.safe_home(lv, loot))
	if home == st["loot_to"]:
		return
	st["step"] = int(st["loot_i"])
	st.erase("path")
	st.erase("cells")
	st.erase("w0")
	st.erase("beat0")


## The human beat before a device action: true once HUMAN_BEAT ticks have passed standing here.
func _beat(st: Dictionary) -> bool:
	if not st.has("beat0"):
		st["beat0"] = tick
	if tick - int(st["beat0"]) < HUMAN_BEAT:
		return false
	st.erase("beat0")
	return true


## Pace between the shuttle switches: walk to the next one, press it, turn round. Forever.
func _shuttle(st: Dictionary, a: Actor, fronts: Array) -> int:
	var idle := Actor.encode(0, 0, 0, false, false, false)
	var i := int(st.get("sh_i", 0))
	var to: Vector2i = fronts[i]
	if a.cell() != to or a.position.distance_to(Level.center(to)) > 6.0:
		if int(st.get("sh_go", -1)) != i:
			st["sh_go"] = i
			_route(st, a, to)
			return _follow(st, a) if st.has("path") else idle
		st["sh_go"] = -1      # (pushed off the spot: route again next tick)
		return idle
	if a.vel.length_squared() > 0.0001:
		return idle
	if human and not _beat(st):
		return idle
	st["sh_i"] = 1 - i
	st["sh_go"] = -1
	return Actor.encode(0, 0, 0, true, false, false)


## Pick the loot back up wherever it came down (a throw over a floor scale) or, with a
## cell, once it has ridden a mail belt into that tray.
func _fetch(st: Dictionary, a: Actor, s: Dictionary) -> int:
	var idle := Actor.encode(0, 0, 0, false, false, false)
	var loot: Dictionary = lv.items.filter(func(it): return it["kind"] == "loot")[0]
	if loot["carrier"] == a:
		st["step"] += 1
		st.erase("fetch_t")
		return _step(st, a)
	var to: Vector2i = s["fetch"] if s["fetch"] is Vector2i else Level.cell_of(loot["pos"])
	if a.cell() != to and a.position.distance_to(loot["pos"]) > 30.0:
		if int(st.get("fetch_t", -999)) == tick:
			return idle
		st["fetch_t"] = tick
		_route(st, a, to)
		return _follow(st, a) if st.has("path") else idle
	if float(loot["fly"]) > 0.0 or loot["carrier"] != null or a.position.distance_to(loot["pos"]) > 30.0:
		return idle            # still in the air, still on the belt (or someone else has it)
	return Actor.encode(0, 0, 0, true, false, false)


## Someone is waiting for a set tick (a dual-key moment, the crack wait): not a stall.
func _waiting_on_time(sts: Array) -> bool:
	for st in sts:
		if st.has("pplan"):
			return true          # (a timed path round the guard pup, waiting for its moment)
		var plan: Array = st["plan"]
		if int(st["step"]) < plan.size():
			var s: Dictionary = plan[st["step"]]
			if s.has("wait") or s.has("pup_grab") or ((s.has("sync") or s.has("sync_hold")) and sync_t.has(s.get("sync", s.get("sync_hold")))):
				return true
	return false


func _arrive(gname: String, _st: Dictionary, off := 0) -> void:
	if not arrivals.has(gname):
		arrivals[gname] = []
	(arrivals[gname] as Array).append(tick - off)


## Walking distances over walkable cells (doors count, locks / secret doors / chasm don't).
func _walkable(c: Vector2i) -> bool:
	if lv.tile_at(c) != Level.FLOOR or lv._solid.has(c) or lv._lock_at.has(c):
		return false
	if lv._door_at.has(c) and lv.secrets.has(c):
		return false
	return not _cam_cells.has(c)       # (a camera's own spot sees everything at point-blank range)


func _dist_map(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var q: Array = [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if dist.has(n) or not _walkable(n):
				continue
			dist[n] = int(dist[c]) + 1
			q.append(n)
	return dist


## Cheapest 4-neighbour route as full cells (and the turn points the bot steers by).
## Cells a camera can ever see cost more, so bots hug the far wall like a person would.
func _route(st: Dictionary, a: Actor, to: Vector2i) -> void:
	var from := a.cell()
	var cost := {from: 0}
	var prev := {from: from}
	var buckets := {0: [from]}
	var cur_c := 0
	var left := 1
	while left > 0 and cur_c < 100000:
		var bucket: Array = buckets.get(cur_c, [])
		buckets.erase(cur_c)
		left -= bucket.size()
		for c in bucket:
			if int(cost[c]) != cur_c:
				continue
			if c == to:
				left = 0
				break
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not _walkable(n):
					continue
				var nc: int = cur_c + 1 + (6 if _risk.has(n) else 0)
				if not _pups.is_empty():
					nc += _pup_cost(n)
				if not cost.has(n) or nc < int(cost[n]):
					cost[n] = nc
					prev[n] = c
					if not buckets.has(nc):
						buckets[nc] = []
					buckets[nc].append(n)
					left += 1
		cur_c += 1
	if not prev.has(to):
		st["path"] = [to]
		st["cells"] = [to]
		return
	var cells: Array = [to]
	while cells[0] != from:
		cells.push_front(prev[cells[0]])
	var pts: Array = []
	for i in range(1, cells.size()):
		if i == cells.size() - 1 or (cells[i + 1] - cells[i]) != (cells[i] - cells[i - 1]):
			pts.append(cells[i])
	if pts.is_empty():
		pts = [to]
	st["path"] = pts
	st["cells"] = cells.slice(1)


## Is the next stretch blocked by a shut door or a live laser? Handles keypads on the way.
func _blocked(st: Dictionary, a: Actor) -> bool:
	var cells: Array = st.get("cells", [])
	var here := a.cell()
	var i := cells.find(here)
	for k in range(i + 1, mini(i + 3, cells.size())):
		var c: Vector2i = cells[k]
		if lv._door_at.has(c) and not lv._door_at[c]["open"]:
			if lv._door_at[c].get("shut", false):
				st["reopen"] = c       # pulled shut by hand (an echo closing it behind them): push it open
				return true
			var kp := _keypad_for(lv._door_at[c])
			if not kp.is_empty() and not st.has("detour"):
				st["detour"] = {"keypad": kp}
			return true
		for lz in lv.lasers:
			if lz["cell"] == c and lz["active"]:
				var grp := _breaker_for(lz, a)
				if grp != "" and not st.has("detour"):
					st["detour"] = {"breaker": grp}
				return true
	return false


## The breaker group whose power cut switches this laser off ("" if none).
## Of several banks on that channel, the one whose fuses are nearest (reachable from this side).
func _breaker_for(lz: Dictionary, a: Actor) -> String:
	if lv.dev == null:
		return ""
	var best := ""
	var bd := INF
	for grp in lv.dev.breakers:
		if not int(lv.dev.breakers[grp]["ch"]) in lz["chs"]:
			continue
		for f in lv.dev.fuses:
			if f["group"] == grp:
				var dd := a.position.distance_to(Level.center(f["cell"]))
				if dd < bd:
					bd = dd
					best = grp
	return best


## Flip the fuses the map lights (Devices.plan_for gives the fuse steps), one at a time,
## then pick the old route up again once the power is cut.
func _do_breaker(st: Dictionary, a: Actor) -> int:
	var idle := Actor.encode(0, 0, 0, false, false, false)
	var dt: Dictionary = st["detour"]
	var grp := str(dt["breaker"])
	if lv.channels.get(int(lv.dev.breakers[grp]["ch"]), false):
		st.erase("detour")
		_kp_claim.erase(grp)
		var goal: Vector2i = (st["cells"] as Array).back() if not (st.get("cells", []) as Array).is_empty() else a.cell()
		_route(st, a, goal)
		return idle
	var claim := int(_kp_claim.get(grp, 0))
	if claim != 0 and claim != a.get_instance_id():
		return idle       # (a crewmate is at the fuse box)
	if claim == 0:
		for o in ghosts:
			for f in lv.dev.fuses:
				if f["group"] == grp and o.position.distance_to(Level.center(f["cell"])) < 2.5 * 32.0:
					return idle    # (an echo is flipping them)
	_kp_claim[grp] = a.get_instance_id()
	if not dt.has("todo"):
		var cells: Array = []
		for f in lv.dev.fuses:
			if f["group"] == grp:
				cells.append(f["cell"])
		var plan := Devices.plan_for({"kind": "fuse", "cells": cells}, lv)
		var todo: Array = []
		for stp in plan["roles"][0]:
			if stp.has("go"):
				todo.append(stp["go"])
		# fuses that are up but shouldn't be go down too
		for f in lv.dev.fuses:
			if f["group"] == grp and f["up"] and not f["want"]:
				todo.append(Devices.stand_cell(lv, f["cell"]))
		dt["todo"] = todo
	var todo2: Array = dt["todo"]
	while not todo2.is_empty():
		var fc: Vector2i = todo2[0]
		var fz := _fuse_from(fc, grp)
		if fz.is_empty() or fz["up"] == fz["want"]:
			todo2.pop_front()
			dt.erase("pts")
			continue
		break
	if todo2.is_empty():
		dt.erase("todo")     # (all set: the cut starts next tick; or re-read the box)
		return idle
	var target: Vector2i = todo2[0]
	if not dt.has("pts"):
		var sub := {}
		_route(sub, a, target)
		dt["pts"] = sub.get("path", [target])
	var pts: Array = dt["pts"]
	if not pts.is_empty():
		return _seek(pts, a, false)
	if a.vel.length_squared() > 0.0001:
		return idle
	if dt.get("pressed", -1) == lv.tick - 1:
		return idle
	dt["pressed"] = lv.tick
	return Actor.encode(0, 0, 0, true, false, false)


func _fuse_from(front: Vector2i, grp: String) -> Dictionary:
	for f in lv.dev.fuses:
		if f["group"] == grp and Devices.stand_cell(lv, f["cell"]) == front:
			return f
	return {}


func _keypad_for(dr: Dictionary) -> Dictionary:
	for kp in lv.keypads:
		if not kp["solved"] and kp["ch"] in dr["chs"]:
			return kp
	return {}


func _follow(st: Dictionary, a: Actor) -> int:
	var idle := Actor.encode(0, 0, 0, false, false, false)
	if st.has("detour"):
		return _do_breaker(st, a) if st["detour"].has("breaker") else _do_detour(st, a)
	var path: Array = st["path"]
	if path.is_empty():
		st.erase("path")
		st.erase("cells")
		return idle
	if _blocked(st, a):
		if st.has("detour"):
			return _do_breaker(st, a) if st["detour"].has("breaker") else _do_detour(st, a)
		if st.has("reopen"):
			return _reopen(st, a)
		return _brake(a)
	if not _pups.is_empty():
		var pf := _pup_plan_follow(st, a)
		if pf != -1:
			return pf
	var run := not _near_smart_guard(a) and lv.can_sprint(a) and not a.winded
	if st.get("sneak", false):
		var hide := _sneak_wait(path, a)
		if hide == 1:
			if verbose and tick % 30 == 0:
				print("  t%d %s sneak-wait" % [tick, a.tag])
			return _brake(a)
		if hide == 2:
			run = false
	if not _pups.is_empty() and _pup_wait(st, a, run):
		if verbose and tick % 30 == 0:
			print("  t%d %s pup-wait" % [tick, a.tag])
		return _brake(a)
	return _seek(path, a, run)


## A door someone shut by hand (guards/guard_smarts.gd) on the way: face it, step up, [use].
func _reopen(st: Dictionary, a: Actor) -> int:
	var c: Vector2i = st["reopen"]
	st.erase("reopen")
	var to: Vector2 = Level.center(c) - a.position
	var yaw := Actor.yaw_to_q(DMath.angle(to))
	var dn := GuardSmarts.door_near(lv, a)
	if not dn.is_empty() and dn["d"]["cell"] == c and tick % 2 == 0:
		return Actor.encode(0, 0, yaw, true, false, false)
	return Actor.encode(1 if to.length() > 34.0 else 0, 0, yaw, false, false, false)


## Detour to a keypad's front, type the code, then pick the old route up again.
func _do_detour(st: Dictionary, a: Actor) -> int:
	var dt: Dictionary = st["detour"]
	var kp: Dictionary = dt["keypad"]
	var kc: Vector2i = kp["cell"]
	var sides: Array = lv.mounted.get(kc, [Vector2i(0, 1)])
	var front: Vector2i = kc + sides[0]
	for sd in sides:
		var cand: Vector2i = kc + sd
		if a.cell().distance_squared_to(cand) < a.cell().distance_squared_to(front):
			front = cand
	if kp["solved"]:
		st.erase("detour")
		var goal: Vector2i = (st["cells"] as Array).back() if not (st.get("cells", []) as Array).is_empty() else a.cell()
		_route(st, a, goal)
		return Actor.encode(0, 0, 0, false, false, false)
	if not dt.has("pts"):
		var sub := {}
		_route(sub, a, front)
		dt["pts"] = sub.get("path", [front])
	var pts: Array = dt["pts"]
	if not pts.is_empty():
		return _seek(pts, a, false)
	if a.vel.length_squared() > 0.0001:
		return _brake(a)
	var claim := int(_kp_claim.get(kc, 0))
	if claim != 0 and claim != a.get_instance_id():
		return Actor.encode(0, 0, 0, false, false, false)     # (a crewmate is typing: one buffer)
	if claim == 0:
		for o in ghosts:
			if o.position.distance_to(Level.center(kc)) < 1.6 * 32.0 or _ghost_types_at(o, kc):
				return Actor.encode(0, 0, 0, false, false, false)     # (someone else has it)
	_kp_claim[kc] = a.get_instance_id()
	if (st.get("typing", []) as Array).is_empty() and not dt.get("typed", false):
		var digits: Array = [Actor.DIGIT_CLEAR]
		for d in lv.codes[kp["code"]]:
			digits.append(int(d))
		st["typing"] = digits
		dt["typed"] = true
	elif (st.get("typing", []) as Array).is_empty() and not kp["solved"]:
		dt["typed"] = false     # (a wrong code? try again)
	return Actor.encode(0, 0, 0, false, false, false)


## Will this echo still type a code near this keypad later in its recording?
func _ghost_types_at(g: Actor, _kc: Vector2i) -> bool:
	for i in range(g.frame_i, g.frames.size()):
		if Actor.digit_of(g.frames[i]) >= 0:
			return true
	return false


func _brake(_a: Actor) -> int:
	return Actor.encode(0, 0, 0, false, false, false)


func _seek(path: Array, a: Actor, run: bool) -> int:
	var target: Vector2i = path[0]
	var d: Vector2 = Vector2(target) * 32.0 + Vector2(16, 16) - a.position
	var brake := Actor.RUN / Actor.STOP_TICKS
	var last: bool = path.size() == 1
	var bx := a.vel.x * a.vel.x / (2.0 * brake) + absf(a.vel.x)
	var by := a.vel.y * a.vel.y / (2.0 * brake) + absf(a.vel.y)
	var dx := 0 if absf(d.x) < maxf(1.5, bx if last else 3.0) else int(signf(d.x))
	var dy := 0 if absf(d.y) < maxf(1.5, by if last else 3.0) else int(signf(d.y))
	var tol := 2.5 if last else 6.0
	if absf(d.x) < tol and absf(d.y) < tol:
		path.pop_front()
	return Actor.encode(dx, dy, 0, false, false, false, run and (dx != 0 or dy != 0))


## Would a sprint here be heard? (every guard with ears hears one within Level.SPRINT_NOISE).
## The human profile walks whenever any guard is within HUMAN_WALK_TILES.
func _near_smart_guard(a: Actor) -> bool:
	for gd in lv.guards:
		var e := GuardTypes.ear(gd)
		if human and GuardTypes.type_of(gd) != "drone":
			e = maxf(e, HUMAN_WALK_TILES * 32.0)
		if e > 0.0 and (gd["pos"] as Vector2).distance_to(a.position) < e + 40.0:   # archetype hook
			return true
	return false


## Waits in a safe spot until the next stretch of the route is safe from every guard's and
## camera's sight (their routes and sweeps are a timetable). Like a human, it accepts a
## glimpse: the watcher's suspicion meter (fills in 0.4 s of sight, drains slower) must stay
## under half. 0 go, 1 wait, 2 go but walk. Re-decided every 3 ticks.
func _sneak_wait(path: Array, a: Actor) -> int:
	if lv.guards.is_empty() and lv.cams.is_empty():
		return 0
	var tu := Time.get_ticks_usec()
	var r := _sneak_wait2(path, a)
	prof["sneak"] = int(prof.get("sneak", 0)) + Time.get_ticks_usec() - tu
	return r


func _sneak_wait2(path: Array, a: Actor) -> int:
	var key := "sneak_%d" % a.get_instance_id()
	if _sneak_cache.has(key) and tick - int(_sneak_cache[key][0]) < 3:
		return int(_sneak_cache[key][1])
	var pts: Array = [a.position]
	for c in path:
		pts.append(Level.center(c))
	var quiet := false
	for gd in lv.guards:
		var ear: float = maxf(Level.SPRINT_NOISE + 40.0, GuardTypes.ear(gd) + 40.0)   # archetype hook (sleepers wake too)
		if (gd["pos"] as Vector2).distance_to(a.position) < ear:
			quiet = true
	var run_ok := lv.can_sprint(a) and not a.winded and not (human and _near_smart_guard(a))
	var v: float = (Actor.WALK if quiet or not run_ok else Actor.RUN) * lv.speed_mult(a)
	var res := 2 if quiet else 0
	if _risky(func(k): return _along(pts, v * k), a.position, v * SNEAK_LOOK) and not _still_risky(a):
		res = 1
	_sneak_cache[key] = [tick, res]
	return res


var _still := false           # _risky is judging a bot that stands still (the Night Cat can't see it)


## Is standing still right here risky? (A Night Cat only sees bodies that move, or bumps into
## them: so near a cat the bot freezes while it looks its way, and lets it stroll past.)
func _still_risky(a: Actor) -> bool:
	_still = true
	var r := _risky(func(_k): return a.position, a.position, 0.0)
	_still = false
	return r


## Would following pos_at(k) for the next SNEAK_LOOK ticks fill any watcher's meter past half?
func _risky(pos_at: Callable, from: Vector2, reach: float) -> bool:
	var watchers: Array = []
	for c in lv.cams:
		if c["on"] and (c["pos"] as Vector2).distance_to(from) < float(c["range"]) + reach + 16.0:
			watchers.append(c)
	for gd in lv.guards:
		if (gd["pos"] as Vector2).distance_to(from) < float(gd["range"]) + reach + 80.0:
			watchers.append(gd)
	if watchers.is_empty():
		return false
	var sus: Array = []
	for w in watchers:
		sus.append(float(w["sus"]))
	var limit := 0.35 if human else 0.6     # a careful human only accepts a glimpse
	for k in range(0, SNEAK_LOOK, 3):
		var p: Vector2 = pos_at.call(k)
		for i in watchers.size():
			if _sees_at(watchers[i], p, lv.tick + k):
				var eye: Vector2 = watchers[i]["pos"] if watchers[i].has("a0") else GuardTypes.pose_at(lv, watchers[i], lv.tick + k)[0]
				sus[i] += 3.0 * Level.sus_fill(p.distance_to(eye), float(watchers[i]["range"]))
				if sus[i] > limit:
					return true
			else:
				sus[i] = maxf(0.0, sus[i] - 3.0 * Level.SUS_DECAY)
	return false


func _sees_at(w: Dictionary, p: Vector2, t: int) -> bool:
	if w.has("a0"):
		var ang := lerpf(w["a0"], w["a1"], 0.5 - 0.5 * DMath.cos(TAU * t / float(w["period"])))
		return lv._sees(w["pos"], ang, w["fov"] + 0.06, w["range"] + 4.0, p)
	if _still and lv.has_cat and GuardTypes.is_cat(w):
		if not GuardTypes.awake_at(lv, w, t):
			return false
		var wr := float(GuardTypes.TYPES["cat"]["whisker"]) * Level.TILE + 6.0
		return (GuardTypes.pose_at(lv, w, t)[0] as Vector2).distance_to(p) <= wr
	return GuardTypes.sees_at(lv, w, p, t)   # archetype hook: naps, darts, drones' light pools, the owl's sweep


func _along(pts: Array, d: float) -> Vector2:
	for i in range(1, pts.size()):
		var seg: float = (pts[i - 1] as Vector2).distance_to(pts[i])
		if d <= seg:
			return (pts[i - 1] as Vector2).lerp(pts[i], d / maxf(seg, 0.001))
		d -= seg
	return pts[pts.size() - 1]




# ---------------------------------------------------------------- the guard pup (twists.gd)
# The pup tracks a live crew trail when, patrolling, it steps on a cell the live crew stood on
# less than its "fresh" time ago (GuardTypes._hound; it only ever sniffs its own cell). Its
# patrol is a timetable on a straight beat, so the bot knows, for every beat cell, when the
# pup will stand on it: routes avoid beat cells (dearer the shorter their longest gap between
# visits), and a bot about to step on the beat waits (somewhere the guards can't see it) until
# its trail there will have gone stale before the pup comes by. Levels without a pup never get
# here (_pups empty), so plain proofs are unchanged.

const PUP_COST := 24           # route cost of a beat cell the pup leaves alone long enough
const PUP_COST_NEVER := 160    # ...and of one it comes back to too soon to ever cross unseen
const PUP_COST_ZONE := 5      # ...and of a cell it can see from its beat (side rooms are better)
const PUP_LOOK := 7            # cells ahead of the bot checked against the pup's timetable
const PUP_PAD := 40            # ticks of slack around the bot's estimated time on a beat cell


func _pup_note() -> void:
	for pp in _pups:
		var stt := int(pp["g"]["state"])
		if stt != Level.G_PATROL:
			var k := "track" if stt == GuardTypes.G_TRACK else "st%d" % stt
			if not _pup_seen.has(k):
				_pup_seen[k] = tick


func _pup_setup() -> void:
	_pups = []
	if not pup_aware:
		return
	for gd in lv.guards:
		if not GuardTypes.live_only(gd) or (gd["pts"] as Array).size() < 2 or float(gd["speed"]) <= 0.0:
			continue
		var T: Dictionary = GuardTypes.info("pup")
		var fresh := int(gd.get("fresh_t", int(float(T["fresh"]) * 60.0)))
		var period := int(ceil(2.0 * float(gd["total"]) / float(gd["speed"])))
		var pp := {"g": gd, "fresh": fresh, "period": period, "cell": {}, "beat": {}, "cost": {}}
		var visits := {}
		for k in period:
			var c := _pup_cell(pp, k)
			if not visits.has(c):
				visits[c] = []
			(visits[c] as Array).append(k)
		var tpc := int(ceil(32.0 / Actor.WALK))
		for c in visits:
			var v: Array = visits[c]
			var gap: int = int(v[0]) + period - int(v[v.size() - 1])
			for i in range(1, v.size()):
				gap = maxi(gap, int(v[i]) - int(v[i - 1]))
			pp["beat"][c] = gap
			pp["cost"][c] = PUP_COST if gap > fresh + 2 * tpc + 2 * PUP_PAD else PUP_COST_NEVER
		# its sight zone: cells it can see from somewhere on the beat
		var zone := {}
		var rr := int(ceil(float(gd["range"]) / 32.0)) + 1
		for b in visits:
			var bc := Level.center(b)
			for y in range(b.y - rr, b.y + rr + 1):
				for x in range(b.x - rr, b.x + rr + 1):
					var c := Vector2i(x, y)
					if zone.has(c) or lv.tile_at(c) != Level.FLOOR:
						continue
					if bc.distance_to(Level.center(c)) <= float(gd["range"]) + 20.0 and lv._clear_line(bc, Level.center(c)):
						zone[c] = true
		pp["zone"] = zone
		for c in zone:
			if not pp["cost"].has(c):
				pp["cost"][c] = PUP_COST_ZONE
		_pups.append(pp)


## The pup's cell at patrol clock k (cached: the timetable is fixed).
func _pup_cell(pp: Dictionary, k: int) -> Vector2i:
	var cc: Dictionary = pp["cell"]
	if cc.has(k):
		return cc[k]
	var c := Level.cell_of(lv.guard_pose(pp["g"], k)[0])
	cc[k] = c
	return c


func _pup_cost(c: Vector2i) -> int:
	var n := 0
	for pp in _pups:
		n += int(pp["cost"].get(c, 0))
	return n


## Will the patrolling pup stand on cell c at some level tick in [t1, t2]?
func _pup_on(pp: Dictionary, c: Vector2i, t1: int, t2: int) -> bool:
	var g: Dictionary = pp["g"]
	var c0 := GuardTypes.clock_at(lv, g, maxi(t1, lv.tick))
	var n := t2 - maxi(t1, lv.tick)
	for k in range(0, n + 1, 2):
		if _pup_cell(pp, c0 + k) == c:
			return true
	return false


## Should the bot hold here so its trail on the pup's beat goes stale before the pup comes by?
## Only while every pup patrols (a tracking / investigating pup isn't on its timetable), only
## when standing here is safe from every watcher, and never on the beat itself.
func _pup_wait(st: Dictionary, a: Actor, run: bool) -> bool:
	var key := "pup_%d" % a.get_instance_id()
	if _sneak_cache.has(key) and tick - int(_sneak_cache[key][0]) < 3:
		return bool(_sneak_cache[key][1])
	var res := _pup_wait2(st, a, run)
	_sneak_cache[key] = [tick, res]
	return res


func _pup_wait2(st: Dictionary, a: Actor, run: bool) -> bool:
	var here := a.cell()
	var cells: Array = st.get("cells", [])
	var i := cells.find(here)
	var v := (Actor.RUN if run else Actor.WALK) * lv.speed_mult(a)
	var tpc := 32.0 / maxf(v, 0.1)
	var clash := false
	if _pup_long_risky(st, a, cells, i):
		clash = true
	for pp in _pups:
		var g: Dictionary = pp["g"]
		if clash or pp["beat"].has(here) or int(g["state"]) != Level.G_PATROL:
			continue
		for k in range(i + 1, mini(i + 1 + PUP_LOOK, cells.size())):
			var c: Vector2i = cells[k]
			if not pp["beat"].has(c):
				continue
			var t_on := tick + int(float(k - i - 1) * tpc)
			var t_off := tick + int(float(k - i + 1) * tpc)
			if _pup_on(pp, c, t_on - PUP_PAD, t_off + int(pp["fresh"]) + PUP_PAD):
				clash = true
				break
		if clash:
			break
	if not clash:
		st.erase("cw0")
		return false
	# a bounded wait: a crossing the pup never leaves long enough is taken anyway after a beat
	var goal: Vector2i = cells.back() if not cells.is_empty() else here
	if not st.has("cw0") or st.get("cw_goal", here) != goal:
		st["cw0"] = tick
		st["cw_goal"] = goal
	var period := 0
	for pp in _pups:
		period = maxi(period, int(pp["period"]))
	if tick - int(st["cw0"]) > period + 60:
		return false
	return not _risky(func(_k): return a.position, a.position, 0.0)


## A timed path through a pup's sight zone (space-time search on the timetables): the route is
## about to enter the zone, so plan cell by cell, with waits, to where it leaves it, never in
## sight of the pup (or any other watcher) and never on a beat cell the pup will sniff while
## the trail is fresh. -1: no plan (the bot goes on as usual), else this tick's input.
const PUP_SLIP := 24           # ticks behind the plan before it is re-planned
const PUP_RETRY := 60          # ticks before a bot that found no plan tries again
const PUP_MARGIN := 4          # cells round the zone the plan may use (side rooms, doorways)


func _pup_plan_follow(st: Dictionary, a: Actor) -> int:
	if st.has("pplan"):
		return _pplan_step(st, a)
	if tick < int(st.get("pfail", -999)) + PUP_RETRY:
		return -1
	var cells: Array = st.get("cells", [])
	if cells.is_empty():
		return -1
	var here := a.cell()
	var i := cells.find(here)
	var k0 := -1
	for pp in _pups:
		if int(pp["g"]["state"]) != Level.G_PATROL:
			return -1
	for k in range(maxi(i, 0), mini(i + 4, cells.size())):
		if _in_zone(cells[k]):
			k0 = k
			break
	if k0 < 0 and not _in_zone(here):
		return -1
	var k1 := maxi(k0, i + 1)
	while k1 < cells.size() and _in_zone(cells[k1]):
		k1 += 1
	k1 = mini(k1, cells.size() - 1)
	for k in range(maxi(i + 1, 0), k1 + 1):
		if _shut(cells[k]):
			k1 = k - 1           # (a shut door or a live laser on the way: plan up to it)
			break
	if k1 <= i:
		return -1
	var target: Vector2i = cells[k1]
	if _esc_rec.has("grab") and not _esc_rec.has("entry") and not lives.is_empty() and a == lives[0]:
		_esc_rec["entry"] = here
		_esc_rec["entry_t"] = tick
		_esc_rec["target"] = target
	var tu := Time.get_ticks_usec()
	var plan := _pup_search(_pup_step_ticks(lv.speed_mult(a)), here, target, tick)
	prof["pup_plan"] = int(prof.get("pup_plan", 0)) + Time.get_ticks_usec() - tu
	prof["pup_plans"] = int(prof.get("pup_plans", 0)) + 1
	if plan.is_empty():
		if verbose:
			print("  t%d %s pup plan %s -> %s: none" % [tick, a.tag, here, target])
		st["pfail"] = tick
		return -1
	plan["goal"] = cells.back()
	plan["i"] = 0
	st["pplan"] = plan
	if verbose:
		print("  t%d %s pup plan %s -> %s: %s" % [tick, a.tag, here, target, plan["cells"]])
	return _pplan_step(st, a)


func _shut(c: Vector2i) -> bool:
	if lv._door_at.has(c) and not lv._door_at[c]["open"]:
		return true
	for lz in lv.lasers:
		if lz["cell"] == c and lz["active"]:
			return true
	return false


func _in_zone(c: Vector2i) -> bool:
	for pp in _pups:
		if pp["zone"].has(c):
			return true
	return false


func _pplan_step(st: Dictionary, a: Actor) -> int:
	var idle := Actor.encode(0, 0, 0, false, false, false)
	var P: Dictionary = st["pplan"]
	var i := int(P["i"])
	var c: Vector2i = P["cells"][i]
	if a.cell() != c or a.position.distance_to(Level.center(c)) > 4.0:
		if tick > int(P["arr"][i]) + PUP_SLIP:
			st.erase("pplan")         # (fell behind: plan again from here next tick)
			_route(st, a, P["goal"])
			return idle
		return _seek([c], a, false)
	if tick < int(P["dep"][i]):
		return _seek([c], a, false) if a.vel.length_squared() > 0.0001 else idle
	i += 1
	if i >= (P["cells"] as Array).size():
		st.erase("pplan")
		var goal: Vector2i = P["goal"]
		if goal != c:
			_route(st, a, goal)
		else:
			st["path"] = [c]
			st["cells"] = []
		return idle
	P["i"] = i
	return _seek([P["cells"][i]], a, false)


## Watchers' poses at tick t: [kind, dict, eye, angle] (kind 0 guard, 1 camera).
func _poses_at(ws: Array, t: int) -> Array:
	var out: Array = []
	for w in ws:
		if w.has("a0"):
			if w["on"]:
				out.append([1, w, w["pos"], lerpf(w["a0"], w["a1"], 0.5 - 0.5 * DMath.cos(TAU * t / float(w["period"])))])
		elif GuardTypes.awake_at(lv, w, t):
			var pose := GuardTypes.pose_at(lv, w, t)
			out.append([0, w, pose[0], DMath.angle(pose[1])])
	return out


## The region cells the watchers (poses at one tick) can see.
func _seen_map(poses: Array, region: Dictionary) -> Dictionary:
	var out := {}
	for q in poses:
		var w: Dictionary = q[1]
		var eye: Vector2 = q[2]
		var r := float(w["range"]) + 12.0
		if int(q[0]) == 0 and GuardTypes.type_of(w) == "drone":
			r += float(w["ahead"])
		var c0 := Level.cell_of(eye)
		var rr := int(ceil(r / 32.0))
		for y in range(c0.y - rr, c0.y + rr + 1):
			for x in range(c0.x - rr, c0.x + rr + 1):
				var c := Vector2i(x, y)
				if out.has(c) or not region.has(c):
					continue
				var p := Level.center(c)
				if eye.distance_to(p) > r + 23.0:
					continue
				if int(q[0]) == 1:
					if lv._sees(eye, q[3], w["fov"] + 0.1, w["range"] + 8.0, p):
						out[c] = true
				elif GuardTypes.sees(lv, w, eye, q[3], p, 0.1, 4.0):
					out[c] = true
	return out


## Ticks a walking bot takes per cell in a plan (at this speed multiplier).
func _pup_step_ticks(mult: float) -> int:
	return int(ceil(32.0 / (Actor.WALK * maxf(mult, 0.1)))) + 1


func _pup_search(S: int, start: Vector2i, target: Vector2i, t0: int, h_max := 140) -> Dictionary:
	var period := 0
	var fresh := 0
	var beat := {}
	var region := {}
	var q: Array = []
	for pp in _pups:
		period = maxi(period, int(pp["period"]))
		fresh = maxi(fresh, int(pp["fresh"]))
		for c in pp["beat"]:
			beat[c] = true
		for c in pp["zone"]:
			if not region.has(c) and _walkable(c) and not _shut(c):
				region[c] = 0
				q.append(c)
	for c in [start, target]:
		if not region.has(c) and _walkable(c) and not _shut(c):
			region[c] = 0
			q.append(c)
	# ...and the cells a few steps round it (side rooms and doorways to wait in)
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if int(region[c]) >= PUP_MARGIN:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not region.has(n) and _walkable(n) and not _shut(n):
				region[n] = int(region[c]) + 1
				q.append(n)
	if not region.has(start) or not region.has(target):
		return {}
	var lo := start
	var hi := start
	for c in region:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	var mid := Vector2((lo + hi) * 16)
	var reach := Vector2(hi - lo).length() * 16.0 + 160.0
	var ws: Array = []
	for cm in lv.cams:
		if (cm["pos"] as Vector2).distance_to(mid) < reach + float(cm["range"]):
			ws.append(cm)
	for gd in lv.guards:
		if (gd["pos"] as Vector2).distance_to(mid) < reach + float(gd["range"]) + 400.0:
			ws.append(gd)
	var H := mini((2 * period + fresh) / S + 24, h_max)
	var layers: Array = [{start: start}]
	var frontier: Array = [start]
	var dirs := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for s in range(1, H + 1):
		var t := t0 + s * S
		var sm := _seen_map(_poses_at(ws, t - S / 2), region)
		var se := _seen_map(_poses_at(ws, t), region)
		var nf := {}
		for c in frontier:
			if sm.has(c):
				continue
			for d in dirs:
				var n: Vector2i = c + d
				if nf.has(n) or not region.has(n) or se.has(n) or sm.has(n):
					continue
				if beat.has(n):
					if d == Vector2i.ZERO:
						continue          # (never stand on the beat)
					var ok := true
					for pp in _pups:
						if pp["beat"].has(n) and int(pp["g"]["state"]) == Level.G_PATROL \
								and _pup_on(pp, n, t - S - PUP_PAD, t + S + int(pp["fresh"]) + PUP_PAD):
							ok = false
					if not ok:
						continue
				nf[n] = c
		if nf.is_empty():
			return {}
		layers.append(nf)
		if nf.has(target):
			var seq: Array = [target]
			for k in range(s, 0, -1):
				seq.push_front(layers[k][seq[0]])
			var pc: Array = []
			var pd: Array = []
			var pa: Array = []
			for k in seq.size():
				if pc.is_empty() or pc.back() != seq[k]:
					pc.append(seq[k])
					pa.append(t0 + k * S)
					pd.append(t0 + k * S)
				else:
					pd[pd.size() - 1] = t0 + k * S
			return {"cells": pc, "dep": pd, "arr": pa}
		frontier = nf.keys()
	return {}


## The guard pup twist, at the cracked safe: how long to wait before grabbing the loot (the
## alarm) so that the escape through the pup's zone costs the least police time. Tries grab
## ticks over one beat period on the timetables (the escape route, at the money bag's pace).
func _pup_grab_delay(a: Actor) -> int:
	var best := Vector2i(-1, -1)
	var bd := 1 << 30
	var dist := _dist_map(a.cell())
	for c in lv.exit_cells:
		if dist.has(c) and int(dist[c]) < bd:
			bd = int(dist[c])
			best = c
	if best.x < 0:
		return 0
	var sub := {}
	_route(sub, a, best)
	var cells: Array = sub.get("cells", [])
	var k0 := -1
	for k in cells.size():
		if _in_zone(cells[k]):
			k0 = k
			break
	if k0 < 0:
		return 0
	var k1 := k0
	while k1 < cells.size() - 1 and _in_zone(cells[k1]):
		k1 += 1
	var start: Vector2i = cells[k0 - 1] if k0 > 0 else a.cell()
	var target: Vector2i = cells[k1]
	var S := _pup_step_ticks(float(Level.ITEMS["loot"]["weight"]))
	var period := 0
	var fresh := 0
	for pp in _pups:
		period = maxi(period, int(pp["period"]))
		fresh = maxi(fresh, int(pp["fresh"]))
	var best_d := 0
	var best_cost := 1 << 30
	var tu := Time.get_ticks_usec()
	var hm := (period + fresh) / S + 16
	for d in range(0, period + 1, 45):
		var T := tick + d + HUMAN_BEAT + 2
		var ta := T + k0 * S
		var plan := _pup_search(S, start, target, ta, hm)
		if plan.is_empty():
			continue
		var ex := int((plan["arr"] as Array).back())
		var cost := ex - T + d / 2
		if cost < best_cost:
			best_cost = cost
			best_d = d
		if ex - ta <= ((plan["cells"] as Array).size() - 1) * S:
			break                 # (straight through, no waiting: can't do better)
	prof["pup_grab"] = int(prof.get("pup_grab", 0)) + Time.get_ticks_usec() - tu
	return best_d


## Worth replaying the final loop with a timed grab? (lost, or won short of the police slack)
func _esc_retry(res: Dictionary) -> bool:
	if res["state"] == "PROBE":
		return false
	if res["state"] != "WON":
		return true
	return float(res["police_left"]) / 60.0 < float(def.get("gen", {}).get("police_min", 0.0)) + 1.0


## The grab delay from the escape last seen (_esc): the robber met the pup's zone `off` ticks
## after the grab, at `entry`; plan from there to its far side for each grab tick over a beat.
func _pup_grab_delay2(a: Actor) -> int:
	var off := int(_esc["entry_t"]) - int(_esc["grab"])
	var S := _pup_step_ticks(float(Level.ITEMS["loot"]["weight"]))
	var period := 0
	var fresh := 0
	for pp in _pups:
		period = maxi(period, int(pp["period"]))
		fresh = maxi(fresh, int(pp["fresh"]))
	var best_d := 0
	var best_cost := 1 << 30
	var tu := Time.get_ticks_usec()
	var hm := (period + fresh) / S + 16
	for d in range(0, period + 1, 30):
		var T := tick + d
		var plan := _pup_search(S, _esc["entry"], _esc["target"], T + off, hm)
		if plan.is_empty():
			continue
		var ex := int((plan["arr"] as Array).back())
		var cost := ex - T + d / 4
		if cost < best_cost:
			best_cost = cost
			best_d = d
		if ex - (T + off) <= ((plan["cells"] as Array).size() - 1) * S:
			break                 # (straight through, no waiting: can't do better)
	prof["pup_grab"] = int(prof.get("pup_grab", 0)) + Time.get_ticks_usec() - tu
	if verbose:
		print("  t%d grab delay %d (escape meets the zone %d ticks after the grab)" % [tick, best_d, off])
	return best_d


## About to walk into a pup's sight zone: would the whole stretch through it (to where the
## route leaves it, or ends) get the bot seen, on the pup's timetable? A bot outside the zone
## then waits for a clear window, at most one beat period (then it goes with the short look).
func _pup_long_risky(st: Dictionary, a: Actor, cells: Array, i: int) -> bool:
	var here := a.cell()
	var goal: Vector2i = cells.back() if not cells.is_empty() else here
	if st.get("pw_skip", Vector2i(-9, -9)) == goal:
		return false
	for pp in _pups:
		var g: Dictionary = pp["g"]
		var zone: Dictionary = pp["zone"]
		if zone.has(here) or int(g["state"]) != Level.G_PATROL:
			continue
		var k0 := -1
		for k in range(i + 1, mini(i + 1 + 3, cells.size())):
			if zone.has(cells[k]):
				k0 = k
				break
		if k0 < 0:
			continue
		var pts: Array = [a.position]
		var k1 := k0
		while k1 < cells.size() and zone.has(cells[k1]):
			k1 += 1
		for k in range(i + 1, mini(k1 + 1, cells.size())):
			pts.append(Level.center(cells[k]))
		var v := Actor.WALK * lv.speed_mult(a)
		var length := 0.0
		for k in range(1, pts.size()):
			length += (pts[k - 1] as Vector2).distance_to(pts[k])
		var n := mini(int(length / v) + (240 if k1 >= cells.size() else 30), 1200)
		var sus := float(g["sus"])
		var risky := false
		for k in range(0, n, 3):
			var p := _along(pts, v * k)
			if GuardTypes.sees_at(lv, g, p, lv.tick + k):
				var eye: Vector2 = GuardTypes.pose_at(lv, g, lv.tick + k)[0]
				sus += 3.0 * Level.sus_fill(p.distance_to(eye), float(g["range"]))
				if sus > 0.3:
					risky = true
					break
			else:
				sus = maxf(0.0, sus - 3.0 * Level.SUS_DECAY)
		if not risky:
			st.erase("pw0")
			continue
		if not st.has("pw0") or st.get("pw_goal", here) != goal:
			st["pw0"] = tick
			st["pw_goal"] = goal
		if tick - int(st["pw0"]) > int(pp["period"]) + 60:
			st["pw_skip"] = goal       # no clear window in a whole beat: go (the short look decides)
			st.erase("pw0")
			return false
		return true
	return false


func _step_str(st: Dictionary) -> String:
	var plan: Array = st["plan"]
	return "idle" if plan.is_empty() else str(plan[mini(int(st["step"]), plan.size() - 1)])
