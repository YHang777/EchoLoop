class_name GuardTypes
extends RefCounted
## Guard archetypes (docs/GADGETS.md "Guards"). A guard's "type" is data on its level
## entry ({"type": "hound", ...}); this file gives each type its stats and its behaviour
## through small hooks the Level calls (init, reset, pre/post update, sight, hearing).
## Everything is a pure function of sim state and ticks: it is hashed and replayed exactly.
##
##   guard    the classic round night guard (level.gd)
##   sleepy   SNOOZER: naps on a fixed cycle where he stands (eyes shut: blind); any noise
##            near him wakes him for a while. Darts make him nap at once.
##   hound    SNIFFER: a low robot pup with short sight and a big nose. Crossing a fresh scent
##            trail (live crew AND echoes leave one) it follows it, fresher and fresher,
##            until the trail ends. Smoke wipes scent; boxes and veils don't fool the nose.
##   chief    RADIO CHIEF: anything that makes him curious, he radios in: every curious guard
##            within 9 tiles comes to look too. Hears the radio lure from twice as far, and
##            spots napping colleagues. The Signal Jammer cuts his radio.
##   drone    LAMP DRONE: flies its route over chasms and crates; sees a round pool of light
##            just ahead of it (not a cone). Deaf, can't be darted or gooed: EMP it.
##   pup      GUARD PUP (the "guard dog" heist twist, twists.gd): a quick cartoon pup on a
##            hall beat. Hears noise like a smart guard and follows fresh scent like the
##            Sniffer (the same trail rules), a little slower on the trail, short sight.
##            Only the LIVE crew's scent and sprints: it ignores echoes' trails and running
##            (its own scent map, Level.scent_live), so an echo crossing its hall every loop
##            doesn't send it down the route.
##   watcher  NIGHT OWL: a posted lookout whose long, narrow gaze sweeps back and forth on
##            a timetable. Seeing two of the same crew member at once (you and your echo),
##            its suspicion fills three times as fast.
##   cat      NIGHT CAT (the "night cat" heist twist, twists.gd): a soft little cat on a hall
##            beat with a wide, long gaze that only sees what MOVES: a body standing still is
##            invisible to it unless it bumps right into it (its whiskers). Moving bodies
##            fill its meter faster. It can't resist a laser dot (Gadgets "laser_pointer"):
##            one it can see, it chases, blind and deaf to everything else, until the dot
##            goes out; then it grooms for a moment and strolls back to its beat (its patrol
##            clock paused all the while, like any guard off his route). Echoes' dots too.

const TILE := 32.0
const G_TRACK := 6                       # hound state: following a scent trail
const G_POUNCE := 10                     # cat state: chasing a laser dot (then grooming)

const TYPES := {
	"guard": {"name": "Night Guard", "label": "the guard"},
	"sleepy": {"name": "Snoozer", "label": "the Snoozer", "range": 3.5, "fov": 70.0, "hear": 3.0,
		"awake": 7.0, "nap": 4.5, "wake": 5.0,
		"tip": "Naps on a timer where he stands. Noise wakes him."},
	"hound": {"name": "Sniffer", "label": "the Sniffer", "range": 2.75, "fov": 120.0, "hear": 3.5, "smart": true,
		"fresh": 7.0, "track_k": 1.25, "max_track": 40,
		"tip": "Follows fresh scent trails, your echoes' too. Smoke wipes them."},
	"pup": {"name": "Guard Pup", "label": "the guard pup", "range": 2.5, "fov": 110.0, "hear": 4.5, "smart": true,
		"fresh": 6.0, "track_k": 1.1, "max_track": 30,
		"tip": "A speedy pup on patrol. It hears you and follows your fresh footsteps, not your echoes'."},
	"chief": {"name": "Radio Chief", "label": "the Radio Chief", "range": 4.5, "fov": 75.0, "hear": 3.5, "smart": true,
		"call": 9.0, "lure_k": 2.0,
		"tip": "Whatever he hears, his whole crew comes to look. Jam his radio."},
	"drone": {"name": "Lamp Drone", "label": "a lamp drone", "range": 1.5, "fov": 360.0, "ahead": 1.25, "hear": 0.0,
		"tip": "Flies over gaps; sees a pool of light ahead. EMP it."},
	"watcher": {"name": "Night Owl", "label": "the Night Owl", "range": 7.0, "fov": 40.0, "sweep": 65.0, "period": 5.0,
		"odd_k": 3.0, "tip": "A long sweeping gaze. Hates seeing double: you AND your echo."},
	"cat": {"name": "Night Cat", "label": "the Night Cat", "range": 5.0, "fov": 140.0, "hear": 3.0,
		"whisker": 0.6, "sus_k": 1.5, "pounce_k": 1.6, "groom": 1.5, "dot_pad": 1.5,
		"sniff": 1.5, "sniff_cd": 2.0, "sniff_fill": 3.0, "bump_fill": 0.75,
		"tip": "Only sees what moves: freeze and it looks right past you. It can't resist a laser dot."},
}


static func type_of(g: Dictionary) -> String:
	return String(g.get("type", "guard"))


static func info(t: String) -> Dictionary:
	return TYPES.get(t, TYPES["guard"])


static func label(g: Dictionary) -> String:
	return String(info(type_of(g))["label"])


## Sniffs scent trails (and isn't fooled by boxes and veils): the Sniffer and the guard pup.
static func has_nose(g: Dictionary) -> bool:
	var t := type_of(g)
	return t == "hound" or t == "pup"


## Sees only bodies that move (and anyone it bumps into): the Night Cat.
static func is_cat(g: Dictionary) -> bool:
	return type_of(g) == "cat"


## Would this cat notice actor a at all this tick? Moving, or within whisker reach.
static func cat_notices(g: Dictionary, a: Actor) -> bool:
	return a.walking or a.position.distance_squared_to(g["pos"]) <= _whisker2(g)


static func _whisker2(g: Dictionary) -> float:
	var r := float(TYPES["cat"]["whisker"]) * TILE
	return r * r


## Within whisker reach of this cat (it touches what stands there, moving or not).
static func in_whiskers(g: Dictionary, p: Vector2) -> bool:
	return p.distance_squared_to(g["pos"]) <= _whisker2(g)


## A cat with its nose down over a body it bumped into ("Sniff sniff?"): it stands still,
## sees nothing, and only what stays in its whiskers fills its meter (slowly).
static func sniffing(g: Dictionary) -> bool:
	return int(g.get("sniff_t", 0)) > 0


## Meter per tick for a body the cat only touches (standing still in its whiskers): slow while
## it sniffs (TYPES "sniff_fill": full after this many s), a little quicker while it walks into
## you ("bump_fill"). Stay put right in its way and it still counts; step off and you're safe.
static func whisker_fill(g: Dictionary) -> float:
	return 1.0 / (60.0 * float(TYPES["cat"]["sniff_fill" if sniffing(g) else "bump_fill"]))


## Ignores echoes (their scent and their sprints): the guard pup.
static func live_only(g: Dictionary) -> bool:
	return type_of(g) == "pup"


## Level.load_level: the archetype's defaults for anything the level entry doesn't set.
static func init(level: Level, g: Dictionary, gd: Dictionary) -> void:
	var t := String(gd.get("type", "guard"))
	if not TYPES.has(t):
		t = "guard"
	g["type"] = t
	var T: Dictionary = TYPES[t]
	if not gd.has("range") and T.has("range"):
		g["range"] = float(T["range"]) * TILE
	if not gd.has("fov") and T.has("fov"):
		g["fov"] = deg_to_rad(float(T["fov"]))
	if not gd.has("hear") and T.has("hear"):
		g["hear"] = float(T["hear"]) * TILE
	if not gd.has("smart") and T.has("smart"):
		g["smart"] = bool(T["smart"])
	match t:
		"drone":
			g["smart"] = false
			g["ahead"] = float(gd.get("ahead", T["ahead"])) * TILE
		"sleepy":
			g["awake_t"] = maxi(1, int(float(gd.get("awake", T["awake"])) * 60.0))
			g["nap_t"] = maxi(1, int(float(gd.get("nap", T["nap"])) * 60.0))
			g["nap_phase"] = int(float(gd.get("nap_phase", 0.0)) * 60.0)
		"watcher":
			g["sweep"] = deg_to_rad(float(gd.get("sweep", T["sweep"])))
			g["period"] = maxf(1.0, float(gd.get("period", T["period"])) * 60.0)
		"cat":
			level.has_cat = true
			g["smart"] = bool(gd.get("smart", false))
		"hound", "pup":
			if t == "pup":
				level.has_pup = true      # the live crew's scent only (Level.scent_live)
			else:
				level.has_hound = true
			if gd.has("fresh"):      # (a softened guard pup, twists.gd: only the freshest trails)
				g["fresh_t"] = maxi(1, int(float(gd["fresh"]) * 60.0))
	reset(g)


static func reset(g: Dictionary) -> void:
	for k in ["sleep_t", "stuck_t", "emp_t", "look_t", "wake_t", "call_t", "track_n", "odd_t"]:
		g[k] = 0
	g["look_at"] = g["pos"]
	g["trail_t"] = -1
	if type_of(g) == "cat":
		g["groom_t"] = 0
		g["dot_t0"] = -1
		g["dot_by"] = ""
		g["dot_c"] = Vector2i(-9999, -9999)
		g["dot_rt"] = 0
		g["sniff_t"] = 0
		g["sniff_cd"] = 0
		g["sniff_at"] = g["pos"]


# ---------------------------------------------------------------- state

static func napping(level: Level, g: Dictionary) -> bool:
	if type_of(g) != "sleepy" or int(g["wake_t"]) > 0 or int(g["state"]) != Level.G_PATROL:
		return false
	var cyc: int = int(g["awake_t"]) + int(g["nap_t"])
	return posmod(level.tick + int(g["nap_phase"]), cyc) >= int(g["awake_t"])


## Eyes open this tick? (not darted, not EMP'd, not napping)
static func can_see(level: Level, g: Dictionary) -> bool:
	return int(g["sleep_t"]) == 0 and int(g["emp_t"]) == 0 and int(g["state"]) != G_POUNCE and not napping(level, g)


## Ears open (a drone has none).
static func can_hear(level: Level, g: Dictionary) -> bool:
	return type_of(g) != "drone" and can_see(level, g)


## Does the patrol timetable run this tick?
static func clock_runs(level: Level, g: Dictionary) -> bool:
	return int(g["sleep_t"]) == 0 and int(g["stuck_t"]) == 0 and int(g["emp_t"]) == 0 and not napping(level, g) \
		and int(g.get("sniff_t", 0)) == 0      # (a Night Cat sniffing someone: its beat waits)


## Hearing radius that matters to sneaking bots (0: deaf for practical purposes).
static func ear(g: Dictionary) -> float:
	var t := type_of(g)
	if t == "drone":
		return 0.0
	# every guard with ears hears a sprint 4 tiles away (Level.SPRINT_NOISE); smart ones
	# also come running at landing items within their own "hear"
	if bool(g["smart"]) or t == "sleepy":
		return maxf(float(g["hear"]), Level.SPRINT_NOISE)
	return Level.SPRINT_NOISE


## Lure range multiplier (the radio lure device).
static func lure_k(g: Dictionary) -> float:
	return float(TYPES["chief"]["lure_k"]) if type_of(g) == "chief" else 1.0


# ---------------------------------------------------------------- per tick

## Level._update_world, before the guards move: scent trails (only on levels with a hound).
static func world(level: Level, actors: Array) -> void:
	if not level.has_hound and not level.has_pup:
		return
	for a in actors:
		if a.cuffed or a.climb > 0 or level.crawl.has(a.cell()):
			continue
		if level.has_hound:
			level.scent[a.cell()] = level.tick
		if level.has_pup and not a.is_ghost:
			level.scent_live[a.cell()] = level.tick


static func wipe_scent(level: Level, p: Vector2, r: float) -> void:
	for sc in [level.scent, level.scent_live]:
		for c in (sc as Dictionary).keys():
			if Level.center(c).distance_to(p) <= r + 8.0:
				(sc as Dictionary).erase(c)


## Top of Level._update_guard. True: this guard is handled for the tick (frozen or tracking).
static func pre_update(level: Level, g: Dictionary, _actors: Array) -> bool:
	for k in ["look_t", "call_t", "wake_t", "odd_t"]:
		if int(g[k]) > 0:
			g[k] = int(g[k]) - 1
	if int(g["sleep_t"]) > 0:
		g["sleep_t"] = int(g["sleep_t"]) - 1
		g["sus"] = 0.0
		if int(g["sleep_t"]) == 0:
			level.sounds.append(["huh", g["pos"]])
		return true
	if int(g["stuck_t"]) > 0:
		g["stuck_t"] = int(g["stuck_t"]) - 1
		return true
	if int(g["emp_t"]) > 0:
		g["emp_t"] = int(g["emp_t"]) - 1
		g["sus"] = 0.0
		return true
	if napping(level, g):
		g["sus"] = 0.0
		return true
	if has_nose(g):
		return _hound(level, g)
	if type_of(g) == "cat":
		return _cat(level, g)
	return false


## Bottom of Level._update_guard: staring at a decoy, the chief's rounds.
static func post_update(level: Level, g: Dictionary) -> void:
	if int(g["look_t"]) > 0 and int(g["state"]) in [Level.G_PATROL, Level.G_RETURN]:
		var to: Vector2 = g["look_at"] - g["pos"]
		if to.length() > 1.0:
			g["dir"] = to.normalized()
	if type_of(g) == "chief":
		for o in level.guards:
			if o == g or int(o["sleep_t"]) <= 0:
				continue
			var d: float = (o["pos"] as Vector2).distance_to(g["pos"])
			if d < 1.3 * TILE:
				o["sleep_t"] = mini(int(o["sleep_t"]), 20)          # "Wake up!"
				g["call_t"] = 60
			elif int(g["state"]) == Level.G_PATROL and can_see(level, g) \
					and level._sees(g["pos"], DMath.angle(g["dir"]), g["fov"], g["range"], o["pos"]):
				level.events.append("The Radio Chief spotted a guard napping on the job")
				level._investigate(g, o["pos"])


## Level._investigate, once a guard turned curious: a Radio Chief calls his crew over.
static func on_investigate(level: Level, g: Dictionary, p: Vector2) -> void:
	if type_of(g) != "chief" or int(g["call_t"]) > 0:
		return
	if level.gear != null and level.gear.jammed(g["pos"]):
		g["call_t"] = 30
		level.sounds.append(["static", g["pos"]])
		return
	g["call_t"] = 100
	level.sounds.append(["radio", g["pos"]])
	var called := 0
	for o in level.guards:
		if o == g or not bool(o["smart"]) or type_of(o) == "chief" or not can_hear(level, o):
			continue
		if (o["pos"] as Vector2).distance_to(g["pos"]) <= float(TYPES["chief"]["call"]) * TILE:
			level._investigate(o, p)
			called += 1
	if called > 0:
		level.events.append("The Radio Chief called %d guard%s over" % [called, "" if called == 1 else "s"])


## Level._hear (any guard that has ears): a napping Snoozer wakes on any noise near him.
static func hear_wake(level: Level, g: Dictionary, heard: Array, actors: Array) -> void:
	if not napping(level, g):
		return
	var r: float = g["hear"]
	for p in heard:
		if (p as Vector2).distance_to(g["pos"]) <= r:
			wake(level, g)
			return
	var rs := Level.SPRINT_NOISE     # a sprint carries 4 tiles (design rule change)
	for a in actors:
		if a.sprinting and not a.cuffed and a.position.distance_to(g["pos"]) <= (level.gear.noise_range(a, rs) if level.gear else rs):
			wake(level, g)
			return


static func wake(level: Level, g: Dictionary) -> void:
	if type_of(g) == "sleepy" and napping(level, g):
		g["wake_t"] = int(float(TYPES["sleepy"]["wake"]) * 60.0)
		level.sounds.append(["huh", g["pos"]])
		level.events.append("The Snoozer woke up with a start!")


# ---------------------------------------------------------------- sight

## Does this guard see point p from eye, facing ang? (drones: a pool of light ahead)
static func sees(level: Level, g: Dictionary, eye: Vector2, ang: float, p: Vector2, pad_fov := 0.0, pad_rng := 0.0) -> bool:
	if type_of(g) == "drone":
		var c: Vector2 = eye + DMath.from_angle(ang) * float(g["ahead"])
		if p.distance_to(c) > float(g["range"]) + pad_rng:
			return false
		if level.gear != null:
			for cl in level.gear.clouds:
				if p.distance_to(cl["pos"]) < float(cl.get("r", Gear.SMOKE_RADIUS)):
					return false
		return level._clear_line(eye, p)
	return level._sees(eye, ang, float(g["fov"]) + pad_fov, float(g["range"]) + pad_rng, p)


## Suspicion fill multiplier: the Night Owl seeing double.
static func sus_k(level: Level, g: Dictionary, seen: Actor, actors: Array) -> float:
	if seen == null:
		return 1.0
	var t := type_of(g)
	if t == "cat":
		return float(TYPES["cat"]["sus_k"])     # a cat pounces on movement: quick to fill
	if t != "watcher":
		return 1.0
	var ang := DMath.angle(g["dir"])
	for a in actors:
		if a != seen and a.player == seen.player and sees(level, g, g["pos"], ang, a.position):
			if int(g["odd_t"]) == 0:
				level.sounds.append(["hoot", g["pos"]])
			g["odd_t"] = 30
			return float(TYPES["watcher"]["odd_k"])
	return 1.0


## Posted guards' facing at this clock (the Night Owl sweeps).
static func posted_dir(g: Dictionary, clock: int) -> Vector2:
	if not g.has("sweep"):
		return g["face"]
	var a := DMath.angle(g["face"]) + float(g["sweep"]) * 0.5 * DMath.sin(TAU * clock / float(g["period"]))
	return DMath.from_angle(a)


# ---------------------------------------------------------------- prediction (solver, bots)

static func _pause(g: Dictionary) -> int:
	return maxi(maxi(int(g["sleep_t"]), int(g["stuck_t"])), int(g["emp_t"]))


## The patrol clock at level tick t (>= now), counting the pauses (darts, goo, naps).
static func clock_at(level: Level, g: Dictionary, t: int) -> int:
	var c: int = g["clock"]
	var from: int = level.tick + _pause(g)
	if t <= from:
		return c
	if type_of(g) != "sleepy":
		return c + t - from
	var n := 0
	var cyc: int = int(g["awake_t"]) + int(g["nap_t"])
	var k := from
	var woke_until: int = level.tick + int(g["wake_t"])
	while k < t:
		if k < woke_until or posmod(k + int(g["nap_phase"]), cyc) < int(g["awake_t"]):
			n += 1
		k += 1
	return c + n


## Eyes open at tick t (>= now)?
static func awake_at(level: Level, g: Dictionary, t: int) -> bool:
	if t < level.tick + maxi(int(g["sleep_t"]), int(g["emp_t"])):
		return false
	if int(g["state"]) == G_POUNCE and t < level.tick + 60:
		return false          # (chasing a dot: blind for now; a bot doesn't count on more)
	if type_of(g) == "sleepy" and int(g["state"]) == Level.G_PATROL and t >= level.tick + int(g["wake_t"]):
		var cyc: int = int(g["awake_t"]) + int(g["nap_t"])
		return posmod(t + int(g["nap_phase"]), cyc) < int(g["awake_t"])
	return true


## [pos, dir] at tick t: the timetable while patrolling, else where he is now.
static func pose_at(level: Level, g: Dictionary, t: int) -> Array:
	if int(g["state"]) == Level.G_PATROL:
		return level.guard_pose(g, clock_at(level, g, t))
	return [g["pos"], g["dir"]]


## Would this guard see p at tick t? (prediction: solver and test bots)
static func sees_at(level: Level, g: Dictionary, p: Vector2, t: int, pad_fov := 0.1, pad_rng := 4.0) -> bool:
	if not awake_at(level, g, t):
		return false
	var pose := pose_at(level, g, t)
	return sees(level, g, pose[0], DMath.angle(pose[1]), p, pad_fov, pad_rng)


# ---------------------------------------------------------------- the hound

static func _hound(level: Level, g: Dictionary) -> bool:
	var T: Dictionary = TYPES[type_of(g)]
	var scent: Dictionary = level.scent_live if live_only(g) else level.scent
	var st: int = g["state"]
	if st == Level.G_PATROL:
		if int(g["radio_t"]) > 0:
			return false
		var c := Level.cell_of(g["pos"])
		var t: int = scent.get(c, -1)
		if t >= 0 and t > level.tick - int(g.get("fresh_t", int(float(T["fresh"]) * 60.0))) and t > int(g["trail_t"]):
			g["home"] = g["pos"]
			g["state"] = G_TRACK
			g["trail_t"] = t
			g["track_n"] = 0
			g["route"] = [Level.center(c)]
			g["ri"] = 0
			g["target"] = g["pos"]
			level.sounds.append(["sniff", g["pos"]])
			return true
		return false
	if st != G_TRACK:
		return false
	var sp: float = g["speed"]
	g["speed"] = sp * float(T["track_k"])
	var done := level._walk_route(g)
	g["speed"] = sp
	if not done:
		return true
	var c := Level.cell_of(g["pos"])
	var best = null
	var best_t: int = g["trail_t"]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = c + d
		var t: int = scent.get(n, -1)
		if t > best_t and level._guard_walkable(n):
			best = n
			best_t = t
	g["track_n"] = int(g["track_n"]) + 1
	if best == null or int(g["track_n"]) > int(T["max_track"]):
		g["state"] = Level.G_LOOK
		g["timer"] = Level.LOOK_TICKS
		g["look0"] = DMath.angle(g["dir"])
		g["target"] = g["pos"]
		level.sounds.append(["sniff", g["pos"]])
		return true
	g["trail_t"] = best_t
	g["route"] = [Level.center(best)]
	g["ri"] = 0
	g["target"] = Level.center(best)
	return true


# ---------------------------------------------------------------- the night cat

## Laser dots on the map (Gadgets "laser_pointer"): gear.fx entries {"k": "dot", pos, t0, by}.
static func _dots(level: Level) -> Array:
	var out: Array = []
	if level.gear == null:
		return out
	for e in level.gear.fx:
		if e["k"] == "dot" and int(e["until"]) > level.tick:
			out.append(e)
	return out


## Can this cat see the dot at p? Its own cone (a little further: the dot glows), or anything
## right next to it; never through walls.
static func sees_dot(level: Level, g: Dictionary, p: Vector2) -> bool:
	var to: Vector2 = p - g["pos"]
	var rng: float = float(g["range"]) + float(TYPES["cat"]["dot_pad"]) * TILE
	if to.length_squared() > rng * rng:
		return false
	if to.length_squared() > 4.0 * TILE * TILE and absf(DMath.angle_difference(DMath.angle(g["dir"]), DMath.angle(to))) > float(g["fov"]) * 0.5:
		return false
	return level._clear_line(g["pos"], p)


## The dot this cat goes for: the one it chases while that one is lit; a NEWER dot it can see
## steals it (a crewmate takes over: the relay); otherwise the newest it can see.
static func _pick_dot(level: Level, g: Dictionary, dots: Array) -> Variant:
	var cur = null
	for e in dots:
		if int(e["t0"]) == int(g["dot_t0"]) and String(e["by"]) == String(g["dot_by"]):
			cur = e
	var best = cur
	for e in dots:
		if best != null and int(e["t0"]) <= int(best["t0"]):
			continue
		if e != cur and sees_dot(level, g, e["pos"]):
			best = e
	return best


static func _actor_index(level: Level, tag: String) -> int:
	for i in level._actors.size():
		if (level._actors[i] as Actor).tag == tag:
			return i
	return -1


## Top of the cat's tick (pre_update). True: handled (chasing / grooming).
static func _cat(level: Level, g: Dictionary) -> bool:
	var st: int = g["state"]
	var dots := _dots(level)
	if st != G_POUNCE:
		if dots.is_empty() or st in [Level.G_TALK, GuardSmarts.G_HOLD, GuardSmarts.G_SWEEP]:
			return _sniff(level, g)
		var e = _pick_dot(level, g, dots)
		if e == null:
			return _sniff(level, g)
		g["sniff_t"] = 0         # (a dot beats any sniffing)
		if st == Level.G_PATROL:
			g["home"] = g["pos"]
		g["ward"] = -1           # (a cat standing over a cuffed crewmate: the dot draws it off)
		g["say"] = ""
		g["sus"] = 0.0
		g["state"] = G_POUNCE
		_chase(level, g, e)
		level.sounds.append(["meow", g["pos"]])
		level.events.append("The Night Cat spotted the laser dot!")
		return true
	if dots.is_empty() and int(g["groom_t"]) == 0 and int(g["dot_t0"]) < 0:
		_cat_home(level, g)
		return true
	var e = _pick_dot(level, g, dots)
	if e != null and (int(e["t0"]) != int(g["dot_t0"]) or String(e["by"]) != String(g["dot_by"])):
		_chase(level, g, e)             # a fresh dot (a crewmate's, the relay) or back from grooming
	elif e == null and int(g["dot_t0"]) >= 0:
		# the dot went out: a moment of grooming, eyes shut, then back to the beat
		g["dot_t0"] = -1
		g["dot_by"] = ""
		g["groom_t"] = maxi(1, int(float(TYPES["cat"]["groom"]) * 60.0))
		g["route"] = []
		g["ri"] = 0
		level.sounds.append(["purr", g["pos"]])
	if int(g["groom_t"]) > 0:
		g["groom_t"] = int(g["groom_t"]) - 1
		if int(g["groom_t"]) == 0:
			_cat_home(level, g)
		return true
	# chasing: re-route when the dot moved to another cell (at most every 6 ticks)
	var p: Vector2 = e["pos"]
	var c := Level.cell_of(p)
	if int(g["dot_rt"]) > 0:
		g["dot_rt"] = int(g["dot_rt"]) - 1
	if c != g["dot_c"] and int(g["dot_rt"]) == 0:
		g["dot_c"] = c
		g["dot_rt"] = 6
		var from := Level.cell_of(g["pos"])
		g["route"] = level._guard_route(from, c) if level._guard_walkable(c) else []
		g["ri"] = 1 if (g["route"] as Array).size() > 1 else 0
	var route: Array = g["route"]
	if int(g["ri"]) < route.size():
		var sp: float = g["speed"]
		g["speed"] = sp * float(TYPES["cat"]["pounce_k"])
		level._walk_route(g)
		g["speed"] = sp
	else:
		var to: Vector2 = p - g["pos"]
		if to.length() > 1.0:
			g["dir"] = to.normalized()     # batting at it / staring at it where it can't go
	return true


## Not chasing a dot: a cat that walks into someone standing still stops and sniffs them for
## TYPES "sniff" s ("Sniff sniff?"), its beat paused, then strolls on past (no second stop for
## TYPES "sniff_cd" s). Its meter meanwhile: Level._detect (whisker_fill). True: it stands.
static func _sniff(level: Level, g: Dictionary) -> bool:
	if int(g["sniff_t"]) > 0:
		g["sniff_t"] = int(g["sniff_t"]) - 1
		var to: Vector2 = (g["sniff_at"] as Vector2) - g["pos"]
		if to.length() > 1.0:
			g["dir"] = to.normalized()
		if int(g["sniff_t"]) == 0:
			g["sniff_cd"] = int(float(TYPES["cat"]["sniff_cd"]) * 60.0)
		return true
	if int(g["sniff_cd"]) > 0:
		g["sniff_cd"] = int(g["sniff_cd"]) - 1
		return false
	var st: int = g["state"]
	if st != Level.G_PATROL and st != Level.G_RETURN:
		return false
	var b := _bumped(level, g)
	if b == null:
		return false
	g["sniff_t"] = int(float(TYPES["cat"]["sniff"]) * 60.0)
	g["sniff_at"] = b.position
	var to: Vector2 = b.position - g["pos"]
	if to.length() > 1.0:
		g["dir"] = to.normalized()
	level.sounds.append(["sniff", g["pos"]])
	level.events.append("The Night Cat bumped into %s. Sniff sniff?" % b.tag)
	return true


## The body standing still right in front of the cat's nose (within its whiskers, in its cone,
## nothing between), or null. Movers are its eyes' business (Level._detect).
static func _bumped(level: Level, g: Dictionary) -> Actor:
	var ang := DMath.angle(g["dir"])
	for x in level._actors:
		var a: Actor = x
		if a.walking or a.cuffed or a.climb > 0 or level.crawl.has(a.cell()) or not in_whiskers(g, a.position):
			continue
		if level.gear != null and level.gear.hidden(level, a, false):
			continue
		if sees(level, g, g["pos"], ang, a.position):
			return a
	return null


static func _chase(level: Level, g: Dictionary, e: Dictionary) -> void:
	g["dot_t0"] = int(e["t0"])
	g["dot_by"] = String(e["by"])
	g["lured_by"] = _actor_index(level, String(e["by"]))     # (an echo's dot: the "cat" combo)
	g["groom_t"] = 0
	g["dot_c"] = Vector2i(-9999, -9999)
	g["dot_rt"] = 0
	g["route"] = []
	g["ri"] = 0
	var to: Vector2 = (e["pos"] as Vector2) - g["pos"]
	if to.length() > 1.0:
		g["dir"] = to.normalized()


## Back to where it left its beat (the patrol clock resumes from where it paused).
static func _cat_home(level: Level, g: Dictionary) -> void:
	g["dot_t0"] = -1
	g["dot_by"] = ""
	g["groom_t"] = 0
	g["lured_by"] = -1
	g["route"] = level._guard_route(Level.cell_of(g["pos"]), Level.cell_of(g["home"]), 1 << 30) + [g["home"]]
	g["ri"] = 0
	g["state"] = Level.G_RETURN
	g["say"] = ""


static func hash_parts(level: Level, parts: Array) -> void:
	for g in level.guards:
		parts.append(int(g["sleep_t"]) * 7 + int(g["stuck_t"]) * 11 + int(g["emp_t"]) * 13 + int(g["wake_t"]) * 17)
		parts.append(int(g["look_t"]) * 3 + int(g["call_t"]) * 5 + int(g["track_n"]) * 19 + int(g["trail_t"]) % 100000)
	if level.has_hound:
		var s := 0
		for c in level.scent:
			s = (s + (c as Vector2i).x * 131 + (c as Vector2i).y * 7 + int(level.scent[c])) % 1000000007
		parts.append(level.scent.size())
		parts.append(s)
	if level.has_cat:
		for g in level.guards:
			if type_of(g) == "cat":
				parts.append(int(g["groom_t"]) * 7 + int(g["dot_t0"]) % 1000003 * 3 + int(g["dot_rt"]))
				parts.append(int(g["sniff_t"]) * 5 + int(g["sniff_cd"]) * 3)
				parts.append((g["dot_c"] as Vector2i).x * 37 + (g["dot_c"] as Vector2i).y + String(g["dot_by"]).length() * 5)
	if level.has_pup:
		var s := 0
		for c in level.scent_live:
			s = (s + (c as Vector2i).x * 131 + (c as Vector2i).y * 7 + int(level.scent_live[c])) % 1000000007
		parts.append(level.scent_live.size())
		parts.append(s)


# ---------------------------------------------------------------- levelgen hook

## LevelGen registry hook (role "guard_type"): may turn one placed guard into this archetype.
## Seeded from the job seed (never the generator's RNG, so other placements don't shift).
## ctx: {"spec": registry entry, "kind": "sleepy_guard"...}. Patrols walk vertical spine
## lines, room guards pace horizontally; talk guards are never touched.
static func gen_assign(gen, ctx: Dictionary) -> Dictionary:
	var spec: Dictionary = ctx["spec"]
	var kind := String(ctx["kind"])
	var t := kind.trim_suffix("_guard")
	var tier: int = gen.tier
	var chances: Array = spec.get("tier_chance", [])
	var ch: float = float(chances[tier]) if tier < chances.size() else 0.0
	if ch <= 0.0 or Level.h3(gen.seed, "gtype:%s:%d" % [kind, gen.crew], tier) % 1000 >= int(ch * 1000.0):
		return {}
	var want_room: bool = "room_guard" in spec.get("needs", [])
	var cands: Array = []
	for gd in gen.guards:
		if gd.get("talk", false) or gd.has("type") or not gd.has("path"):
			continue
		var p: Array = gd["path"]
		var room: bool = int(p[0][1]) == int(p[p.size() - 1][1])
		if room == want_room:
			cands.append(gd)
	if cands.is_empty():
		return {}
	var gd: Dictionary = cands[Level.h3(gen.seed, "gtype-pick:" + kind, tier) % cands.size()]
	gd["type"] = t
	match t:
		"sleepy":
			gd.erase("range")          # the Snoozer's own sight (3.5 tiles)
			gd["smart"] = false
			gd.erase("hear")
			gd["nap_phase"] = float(Level.h3(gen.seed, "nap", tier) % 50) / 10.0
		"drone":
			gd.erase("range")
			gd.erase("fov")
			gd["smart"] = false
			gd.erase("hear")
		"chief":
			gd["smart"] = true          # keeps the room guard's range: only the radio is new
			gd["hear"] = 3.0
		"hound":
			gd.erase("fov")
			gd["range"] = 2.75
			gd["smart"] = true
			gd["hear"] = 3.0
		"watcher":
			# stands at one end of his room and sweeps it lengthwise
			var p: Array = gd["path"]
			gd.erase("path")
			gd["post"] = p[0]
			gd["face"] = 0.0
			gd["range"] = minf(6.0, float(int(p[1][0]) - int(p[0][0])) + 1.0)
			gd["smart"] = false
			gd.erase("hear")
	gen.intel_lines.append(String(spec.get("intel", "")))
	return gd
