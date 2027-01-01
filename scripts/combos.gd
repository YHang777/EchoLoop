class_name EchoCombos
extends RefCounted
## Echo combos (docs/COOP_DESIGN.md "Co-op interaction pass"): a live player and an echo pull
## off a timed move together. Sim state: Level.combos (this loop) is a pure function of the
## sim, folded into the world hash, so every PC counts the same combos and the payout bonus
## agrees online. Each moment counts once a loop (kind + live tag + what it was about).
##   boost    you vault over a ledge (or climb into a vent) off your echo's back
##   keys     you and your echo turn the twin keys inside their window
##   catch    you catch something your echo threw
##   handoff  your echo hands you something
##   carry    you and your echo lift the heavy crate together
##   rescue   your echo frees you from the cuffs
##   plate    you walk through a door your echo holds open on a plate
##   slip     you slip past a guard while your echo chats him up or lured him off
##   cat      you walk past the Night Cat while it chases your echo's laser dot (Cat-sitter)
## Pure static helpers: nothing here keeps state of its own.

const KINDS := {
	"boost": {"name": "Echo boost", "line": "%s vaulted off the back of echo %s"},
	"keys": {"name": "In sync", "line": "%s and echo %s turned the keys together"},
	"catch": {"name": "Echo catch", "line": "%s caught the throw from echo %s"},
	"handoff": {"name": "Echo hand-off", "line": "%s took it from the hands of echo %s"},
	"carry": {"name": "Heavy lifting", "line": "%s and echo %s lifted the crate"},
	"rescue": {"name": "Echo rescue", "line": "%s was freed by echo %s"},
	"plate": {"name": "Held for you", "line": "%s walked through the door held by echo %s"},
	"slip": {"name": "Slipped past", "line": "%s slipped past while echo %s kept the guard busy"},
	"cat": {"name": "Cat-sitter", "line": "%s strolled past the cat while echo %s kept it chasing the dot"},
}
const BONUS_PCT := 0.05        # +5 % of the take per combo in the winning loop...
const BONUS_MAX := 6           # ...for up to 6 of them (+30 %)
const SLIP_R := 3.0 * 32.0     # px: passing this close to a busy guard is a slip
const CAT_R := 4.0 * 32.0      # px: walking this close to a cat that chases an echo's dot


static func name_of(kind: String) -> String:
	return String(KINDS.get(kind, {}).get("name", kind))


## The feed / recap line of one combo ({"kind", "tag", "echo"}).
static func line_of(c: Dictionary) -> String:
	return String(KINDS.get(c["kind"], {}).get("line", "%s and %s")) % [c["tag"], c["echo"]]


## Counts a combo: `live` is a live player, `echo` an echo (anything else: no combo). Once a
## loop per kind, live player and `subject` (a door, a guard...).
static func add(lv: Level, kind: String, live: Actor, echo: Actor, pos: Vector2, subject := "") -> void:
	if live == null or echo == null or live.is_ghost or not echo.is_ghost or not KINDS.has(kind):
		return
	var key := "%s|%s|%s" % [kind, live.tag, subject]
	if lv.combo_keys.has(key):
		return
	lv.combo_keys[key] = true
	var c := {"kind": kind, "tick": lv.tick, "tag": live.tag, "echo": echo.tag, "pos": pos}
	lv.combos.append(c)
	lv.events.append("Echo combo! %s: %s" % [name_of(kind), line_of(c)])


## Either order: a live player and an echo among the two.
static func pair(lv: Level, kind: String, x: Actor, y: Actor, pos: Vector2, subject := "") -> void:
	if x == null or y == null:
		return
	if x.is_ghost and not y.is_ghost:
		add(lv, kind, y, x, pos, subject)
	elif y.is_ghost and not x.is_ghost:
		add(lv, kind, x, y, pos, subject)


## The payout bonus for `n` combos in the winning loop, on `take`.
static func bonus(take: int, n: int) -> int:
	return roundi(take * BONUS_PCT * mini(maxi(n, 0), BONUS_MAX))


## Once a tick, after the world moved: the moves that are about where people are.
##   plate: a live player steps into an open door's cell whose channel only echoes hold
##     (every plate wired to it that someone stands on is an echo's).
##   slip:  a live player passes within SLIP_R of a guard chatting with an echo at a hatch,
##     or of a guard an echo lured off (he investigates a noise an echo made).
static func update(lv: Level, actors: Array) -> void:
	var ghost_ch := {}
	var live_ch := {}
	for p in lv.plates:
		for a: Actor in actors:
			if a.cell() == p["cell"]:
				if a.is_ghost:
					ghost_ch[p["ch"]] = a
				else:
					live_ch[p["ch"]] = true
	if not ghost_ch.is_empty():
		for dr in lv.doors:
			if not dr["open"] or dr["invert"]:
				continue
			var holder: Actor = null
			for c in dr["chs"]:
				if ghost_ch.has(c) and not live_ch.has(c):
					holder = ghost_ch[c]
			if holder == null:
				continue
			for a: Actor in actors:
				if not a.is_ghost and not a.cuffed and a.cell() == dr["cell"] and Level.cell_of(a.prev_position) != dr["cell"]:
					add(lv, "plate", a, holder, Level.center(dr["cell"]), "door%s" % dr["cell"])
	for gi in lv.guards.size():
		var g: Dictionary = lv.guards[gi]
		var busy: Actor = null
		if int(g["state"]) == Level.G_TALK and int(g["talk_by"]) >= 0 and int(g["talk_by"]) < lv._actors.size():
			busy = lv._actors[int(g["talk_by"])]
		elif int(g["state"]) in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE, Level.G_LOOK] \
				and int(g.get("lured_by", -1)) >= 0 and int(g["lured_by"]) < lv._actors.size():
			busy = lv._actors[int(g["lured_by"])]
		var kind := "slip"
		var rr := SLIP_R
		if int(g["state"]) == GuardTypes.G_POUNCE and int(g.get("groom_t", 0)) == 0 \
				and int(g.get("lured_by", -1)) >= 0 and int(g["lured_by"]) < lv._actors.size():
			busy = lv._actors[int(g["lured_by"])]
			kind = "cat"
			rr = CAT_R
		if busy == null or not busy.is_ghost:
			continue
		for a: Actor in actors:
			if a.is_ghost or a.cuffed or a.position.distance_squared_to(g["pos"]) >= rr * rr:
				continue
			if kind == "cat" and not a.walking:
				continue          # (walking right by it: standing still near a cat is no trick)
			add(lv, kind, a, busy, g["pos"], "guard%d" % gi)
