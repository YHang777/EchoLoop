class_name RushPvp
## The Rush with guard players (docs/TAKE_IT_BACK.md): who guards in which round, what a guard
## can do (grab by touch, the freeze shot), the clues they get, and the score of a match.
## Everything here but the match's totals is sim state: the same on every PC.

const BIT := 1 << 15           # in a run's seed, above the building number: guards are players
const ROUND_SHIFT := 16        # and above that the round of the match (0-7)
const ICE := 90                # ticks a frozen thief stands still (1.5 s)
const ICE_CD := 1200           # ticks until the next freeze shot (20 s)
const HEAD_START := 480        # ticks guard players wait before they may move (8 s)
const AIM := 30                # ticks between the key and the shot: a moment to dodge
const LOCK := 15               # ...and from here on the aim is settled: a sidestep now gets out of it
const REACH := 10.0 * 32.0     # px the shot flies
const WIDTH := 20.0            # px from its line that still hit
const HOLD := Rush.GRAB + 20   # ticks a guard player stands still after grabbing
const FLOORED := 150           # ticks a guard player lies on the floor after a shove
const KEEP_OFF := 4.0 * 32.0   # px guard players stay away from the van
const LINGER := 600            # ticks a thief may stay around the van before it protects them no more
const CAMP := 480              # ticks a guard may wait around the van before they can't catch anyone there
const CAMP_R := 6.0 * 32.0     # px from the van that count as waiting there
const KEYS := 90               # ticks a door stays open for a guard player (they have keys)
const PRINT := 480             # ticks a paw print lasts
const PRINT_EVERY := 9         # ticks between two of them
const PRINT_LATE := 60         # ticks before a guard sees one: where you were, not where you are
const QUIET := 360             # ticks without a clue before a guard hears a noise somewhere
const CLUE := 480              # ticks a clue lasts
const CATCH := 400             # $ for putting a thief in the cell: one gold bar
const ASSIST := 200            # $ for freezing a thief a mate then catches
const GOAL := 0.4              # of what thieves need against computer guards
const GOAL_2 := 0.32           # ...against two guard players
const SAVED := 0.15            # share of the loot still in the building, split by the guards


static func head_start(lv: Level) -> int:
	return lv.def.get("head_start", HEAD_START)


static func on(sd: int) -> bool:
	return sd & BIT != 0


static func round_of(sd: int) -> int:
	return (sd >> ROUND_SHIFT) & 7


static func seed_for(building: int, n: int) -> int:
	return Rush.seed_for(building) | BIT | ((n & 7) << ROUND_SHIFT)


## May a player ask for this seed? (A match starts at round 1 and goes on one round at a time.)
static func may_ask(sd: int, m: Dictionary) -> bool:
	return not on(sd) or round_of(sd) == 0 or (not m.is_empty() and round_of(sd) - int(m["round"]) in [0, 1] and round_of(sd) < rounds(m["order"].size()))


## The host's fresh seed for what somebody asked for: the same building, kind and round.
static func redeal(sd: int) -> int:
	return seed_for(Rush.building_of(sd), round_of(sd)) if on(sd) else Rush.seed_for(Rush.building_of(sd))


const THAW := 180             # ticks after a freeze in which the same thief can't be frozen again


## The seats in the order they guard, drawn from the first round's seed.
static func order_for(sd: int, players: Array) -> Array:
	var out := players.duplicate()
	out.sort_custom(func(a, b): return Level.h3(sd & 8191, "guards" + a, 3) < Level.h3(sd & 8191, "guards" + b, 3))
	return out


static func guards_at_once(n: int) -> int:
	return 1 if n < 4 else 2


## Rounds until everyone has guarded once.
static func rounds(n: int) -> int:
	return ceili(float(n) / guards_at_once(n))


static func guards(order: Array, n: int) -> Array:
	var k := guards_at_once(order.size())
	return order.slice(n * k, (n + 1) * k)


## How often thieves were caught this round, and how many catches win it for the guards.
static func catches(lives: Array) -> int:
	return lives.reduce(func(n, a): return n + (0 if a.cop else a.caught), 0)


static func goal(lives: Array) -> int:
	var cops := lives.filter(func(a): return a.cop).size()
	return goal_for(lives.size() - cops, cops)


## (Two guards catch about twice as fast: two more for the second one.)
static func goal_for(thieves: int, cops: int) -> int:
	return 3 * thieves + 2 * cops


## The building for a round with guard players: one or two computer guards help them, and the
## thieves need less.
static func thin_out(d: Dictionary, cops: int, thieves := 2) -> Dictionary:
	d = d.duplicate(true)
	d["guards"] = (d["guards"] as Array).filter(func(g): return int(g.get("wake", 0)) == 0).slice(0, 2 if cops < 2 else 1)
	if d.has("pvp_goals"):
		d["target"] = d["pvp_goals"][clampi(thieves, 1, 4) - 1]
		return d
	d["target"] = ceili(int(d["target"]) * (GOAL if cops < 2 else GOAL_2) / 500.0) * 500
	d["goal"] = "Carry %s out" % RushUi.money(d["target"])
	return d


## Is `a` on the other side from `me`, and out of sight (or: whatever `me` sees)? Render only.
static func hidden(me: Actor, a: Actor, always := false) -> bool:
	if me == null or a == null or me.cop == a.cop:
		return false
	if a.bin >= 0:
		return true
	return always or not me.level._clear_line(me.position, a.position)


static func van_dist(lv: Level, p: Vector2) -> float:
	var d := INF
	for e in lv.exit_cells:
		d = minf(d, p.distance_to(Level.center(e)))
	return d


## Nobody may turn the van into a standoff: a thief who stays there too long is fair game, and a
## guard who waits there too long can't catch until they have been away for a while.
static func overstayed(a: Actor) -> bool:
	return a.van_t >= (CAMP if a.cop else LINGER)


## A thief this guard sees and could catch: then being near the van is a chase, not waiting.
static func chasing(lv: Level, c: Actor, actors: Array) -> bool:
	return actors.any(func(t): return not t.cop and not t.jailed and c.position.distance_to(t.position) < 7.0 * 32.0 \
		and not Rush.at_van(lv, t) and lv._clear_line(c.position, t.position))


static func _linger(lv: Level, a: Actor, actors: Array) -> void:
	if a.jailed or lv.tick < head_start(lv):
		a.van_t = 0
		return
	var most := CAMP if a.cop else LINGER
	if van_dist(lv, a.position) < (CAMP_R if a.cop else KEEP_OFF):
		if a.cop and chasing(lv, a, actors):
			return      # (the clock stands still: it never runs out in a chase, and a chase never winds it back)
		a.van_t = mini(most + 120, a.van_t + 1)
	else:
		a.van_t = maxi(0, a.van_t - 3)


static func speed(a: Actor) -> float:
	return 0.98 + 0.03 * (Rush.level_of(a.level) - 1)


const SPARED := 180        # a shot at a thief who can't be frozen: ready again soon


## The throw key: the freeze shot goes off a moment later, where you look then.
static func act(a: Actor) -> String:
	if a.ice_cd > 0 or a.wind > 0 or a.ice > HOLD or overstayed(a):
		return ""
	var me: int = a.level._actors.find(a)
	if a.ice > 0 and a.level._actors.any(func(t): return t.grab_t > 0 and t.grab_cop == me):
		return ""      # (hands full)
	a.ice_cd = ICE_CD + a.ice
	a.wind = AIM + a.ice      # (pressed a moment after a thief slipped away: it goes off once you can move)
	a.level.sounds.append(["windup", a.position])
	return "aim"


static func _shoot(lv: Level, a: Actor, actors: Array) -> void:
	var hit: Actor = null
	var best := REACH
	var spared := false
	for t in actors:
		if t.cop or t.jailed or t.down > 0 or t.grab_t > 0 or t.bin >= 0 or Rush.at_van(lv, t):
			continue
		var to: Vector2 = t.position - a.position
		var ahead := to.dot(a.shot)
		if ahead > 0.0 and ahead < best and absf(to.cross(a.shot)) < WIDTH and lv._clear_line(a.position, t.position):
			if t.safe > 0 or t.ice_cd > 0:      # (ice_cd on a thief: just thawed, the cold doesn't take)
				spared = true
				continue
			best = ahead
			hit = t
	if hit == null and spared:
		a.ice_cd = mini(a.ice_cd, SPARED)
	var end := a.position + a.shot * best
	if hit == null:
		var d := 16.0
		while d < REACH and lv._clear_line(a.position, a.position + a.shot * d):
			d += 16.0
		end = a.position + a.shot * minf(d, REACH)
	lv.rush_shots.append({"from": a.position, "to": end, "t": lv.tick, "hit": hit != null, "spared": spared})
	lv.sounds.append(["dart", a.position])
	if hit == null:
		return
	hit.ice = ICE
	hit.ice_cd = ICE + THAW
	hit.iced_by = actors.find(a)
	hit.vel = Vector2.ZERO
	hit.walking = false
	hit.drill_t = 0
	a.hits += 1
	lv.events.append("%s froze %s" % [a.tag, hit.tag])
	lv.sounds.append(["emp", hit.position])


## A shove, a charge, a bomb or flying loot: a guard player lies on the floor for a while.
static func floor_cop(lv: Level, a: Actor, who: String) -> void:
	if a.down > 0 or a.safe > 0:
		return
	a.down = FLOORED
	a.wind = 0
	a.ice = 0
	a.vel = Vector2.ZERO
	a.walking = false
	lv.events.append("%s flattened %s" % [who, a.tag])
	lv.sounds.append(["shove", a.position])


static func clue(lv: Level, a: Actor, pts: PackedVector2Array) -> void:
	if a.power != "sneak" or pts.size() > 1:
		lv.rush_clues.append({"pts": pts, "t": lv.tick})


## Thieves who sprint leave paw prints (a Sneak doesn't); and when a guard has had nothing to go on for
## a while, a noise says in which part of the building somebody is. (A newcomer stood in a doorway for
## half a round: there was nothing to hunt.)
static func _tracks(lv: Level, actors: Array) -> void:
	lv.rush_prints = lv.rush_prints.filter(func(q): return lv.tick - int(q["t"]) < PRINT)
	if not actors.any(func(a): return a.cop):
		return
	for i in actors.size():
		var a: Actor = actors[i]
		if not a.cop and not a.jailed and a.sprinting and a.power != "sneak" and (lv.tick + i * 2) % PRINT_EVERY == 0:
			lv.rush_prints.append({"p": a.position, "d": a.position - a.prev_position, "t": lv.tick})
	var last := head_start(lv)
	for q in [lv.rush_clues, lv.rush_prints]:
		if not q.is_empty():
			last = maxi(last, int(q.back()["t"]))
	if not lv.rush_hint.is_empty():
		last = maxi(last, int(lv.rush_hint["t"]))
	if lv.tick - last < QUIET:
		return
	for a in actors:
		if not a.cop and not a.jailed and a.power != "sneak" and not Rush.near_van(lv, a.position):
			var c: Vector2i = Level.cell_of(a.position)
			var at := Vector2((clampi(c.x * 3 / lv.w, 0, 2) + 0.5) * lv.w / 3.0, (clampi(c.y * 3 / lv.h, 0, 2) + 0.5) * lv.h / 3.0)
			lv.rush_hint = {"c": at * Level.TILE, "cell": c, "t": lv.tick}
			return


## Where a thief crawls out of the cell's vent: of a few places that can be walked to without opening
## a door, the one furthest from any guard.
static var _vents_for = null
static var _vents: Array = []


static func vents(lv: Level, from: Vector2i) -> Array:
	if _vents_for == lv.def and not _vents.is_empty():
		return _vents
	_vents_for = lv.def
	var seen := {from: true}
	var todo: Array = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not seen.has(n) and lv.tile_at(n) == Level.FLOOR and not lv._door_at.has(n):
				seen[n] = true
				todo.append(n)
	_vents = [from]
	for sx in 3:
		for sy in 2:
			var mid := Vector2i((sx * 2 + 1) * lv.w / 6, (sy * 2 + 1) * lv.h / 4)
			var best := from
			for c in seen:
				if (c - mid).length_squared() < (best - mid).length_squared() and not lv.blocks_box(Level.center(c)):
					best = c
			if not best in _vents:
				_vents.append(best)
	return _vents


static func vent(lv: Level, a: Actor) -> Vector2:
	var home: Vector2 = lv.spawns.get(a.player, Rush.cell_at(lv))
	var best := home
	var far := -1.0
	for c in vents(lv, Level.cell_of(home)):
		var p := Level.center(c)
		var near := INF
		for o in lv._actors:
			if o.cop:
				near = minf(near, p.distance_squared_to(o.position))
		for g in lv.guards:
			if int(g["sleep_t"]) == 0:
				near = minf(near, p.distance_squared_to(g["pos"]))
		if near > far:
			far = near
			best = p
	return best


static func step(lv: Level, actors: Array) -> void:
	lv.rush_clues = lv.rush_clues.filter(func(c): return lv.tick - int(c["t"]) < CLUE)
	_tracks(lv, actors)
	lv.rush_shots = lv.rush_shots.filter(func(s): return lv.tick - int(s["t"]) < 30)
	for a in actors:
		a.ice = maxi(0, a.ice - 1)
		a.ice_cd = maxi(0, a.ice_cd - 1)
		_linger(lv, a, actors)
	var open: bool = actors.any(func(t): return not t.cop and not t.jailed and overstayed(t))
	for i in actors.size():
		var c: Actor = actors[i]
		if not c.cop or c.down > 0:
			continue
		if c.wind > 0:
			if c.wind == LOCK:
				c.shot = c.facing
			c.wind -= 1
			if c.wind == 0:
				_shoot(lv, c, actors)
		# not in front of the van: thieves must be able to get there (one they froze on the way is theirs)
		var iced: bool = actors.any(func(t): return not t.cop and t.ice > 0 and not t.jailed and c.position.distance_to(t.position) < 4.0 * 32.0 and not Rush.at_van(lv, t))
		for e in lv.exit_cells:
			var at := Level.center(e)
			if not open and not iced and c.position.distance_to(at) < KEEP_OFF and c.position.distance_to(at) < c.prev_position.distance_to(at):
				c.position = c.prev_position
				c.vel = Vector2.ZERO
		for dr in lv.doors:      # they have the keys (not to the cracked doors)
			if not dr["open"] and not dr["chs"][0] in lv.def["weak"] and not lv.def.has("drill") and c.walking and lv._near(c, dr["cell"], 1.5):
				lv.rush_open[dr["chs"][0]] = maxi(int(lv.rush_open.get(dr["chs"][0], 0)), lv.tick + KEYS)
				lv.latched[dr["chs"][0]] = true
				lv.sounds.append(["unlock", c.position])
		for t in actors:
			if t.cop or t.jailed or t.down > 0 or t.grab_t > 0 or t.bin >= 0 or t.position.distance_to(c.position) > 22.0 or not lv._reach(c.position, t.position):
				continue
			if t.power == "bruiser" and Rush.charging(t) and c.safe == 0 and t.safe == 0:      # (nobody can touch you: you touch nobody)
				t.shove_cd = Rush.CHARGE_CD
				t.floored += 1
				floor_cop(lv, c, t.tag)
				break
			if c.ice == 0 and t.safe == 0 and not overstayed(c) and not Rush.at_van(lv, t):
				t.grab_t = Rush.GRAB
				t.grab_by = -1
				t.grab_cop = i
				c.ice = HOLD
				lv.events.append("%s grabbed %s!" % [c.tag, t.tag])
				lv.sounds.append(["crew_eep", t.position])
				break


## $ each body earned this round: thieves what they carried out, guards for catches and what is left.
static func score(lv: Level, lives: Array) -> Dictionary:
	var share := saved(lv, lives)
	var out := {}
	for a in lives:
		out[a.player] = a.nabbed * CATCH + a.assists * ASSIST + share if a.cop else int(lv.rush_by.get(a.tag, 0))
	return out


## Each guard's share of the loot still in the building.
static func saved(lv: Level, lives: Array) -> int:
	if lv.called_off:      # (nobody kept anything in)
		return 0
	var left := 0
	for it in lv.items:
		if not it["gone"]:
			left += Rush.worth(it)
	for a in lives:
		for it in a.pocket:
			left += Rush.worth(it)
	var cops: int = lives.filter(func(a): return a.cop).size()
	return int(left * SAVED / maxi(1, cops) / 10.0) * 10


## The round is over: what everyone earned goes on the match's totals.
static func bank(g) -> void:
	if g.rush_match.is_empty():
		return
	if int(g.rush_match.get("banked", -1)) == int(g.rush_match["round"]):      # (the same round once more: it replaces the old one)
		for p in g.rush_match["last"]:
			g.rush_match["total"][p] = int(g.rush_match["total"][p]) - int(g.rush_match["last"][p])
	g.rush_match["banked"] = g.rush_match["round"]
	g.rush_match["last"] = score(g.level, g.lives)
	for p in g.rush_match["last"]:
		g.rush_match["total"][p] = int(g.rush_match["total"].get(p, 0)) + int(g.rush_match["last"][p])


## Is this the match's last round?
static func final(m: Dictionary) -> bool:
	return int(m["round"]) + 1 >= rounds(m["order"].size())


static func hash_into(lv: Level, parts: Array) -> void:
	for a in lv._actors:
		parts.append(a.ice * 3 + a.ice_cd * 7 + a.wind * 11 + a.nabbed * 1009 + a.assists * 2003 + a.van_t * 13 + a.iced_by * 31 + int(a.shot.x * 512.0) * 37 + int(a.cop) * 17)
	parts.append(lv.rush_clues.size() + lv.rush_prints.size() * 101 + int(lv.rush_hint.get("t", 0)) * 7)


## A match as it comes from another PC (a snapshot): null when it isn't one.
static func valid_match(m: Variant) -> Dictionary:
	if not (m is Dictionary) or not (m.get("order") is Array) or not (m.get("total") is Dictionary) or m["order"].size() > Gfx.SEATS.size():
		return {}
	if not m["order"].all(func(p): return p is String and p in Gfx.SEATS) or typeof(m.get("round")) != TYPE_INT \
			or typeof(m.get("cops")) != TYPE_INT:
		return {}
	var total := {}
	for p in m["total"]:
		if not (p is String and p in Gfx.SEATS) or typeof(m["total"][p]) != TYPE_INT:
			return {}
		total[p] = clampi(m["total"][p], 0, 1000000)
	return {"order": m["order"].duplicate(), "total": total, "round": clampi(m["round"], 0, 7), "cops": clampi(m["cops"], 0, 2), "keep": true}
